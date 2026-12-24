package com.ryzen.ryzengx.gfn

import okhttp3.MediaType.Companion.toMediaType
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject

/**
 * Biblioteca da conta NVIDIA: só os jogos que a pessoa possui na Steam ou na Epic Games e que o
 * GeForce NOW reconhece (conta vinculada + sincronizada). Mesma consulta GraphQL do OpenNOW
 * (filtro "library.status != NOT_OWNED"), paginada.
 */
class GfnLibrary(private val auth: GfnAuth) {
    private val http = Http.client
    private val jsonType = "application/json".toMediaType()

    @Volatile private var vpcCache: Pair<String, String>? = null // userId -> vpcId

    private companion object {
        const val GRAPHQL = "https://games.geforce.com/graphql"
        const val PAGE = 100
        const val MAX_PAGES = 30
        const val SORT = "variants.gfn.library.lastPlayedDate:DESC,computedValues.libraryAddedDate:DESC,sortName:ASC"
        const val UA = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/128.0.0.0 Safari/537.36 GFN-PC/2.0.87.131"
        const val QUERY =
            "query GetLibraryApps(\$vpcId: String!, \$locale: String!, \$sortString: String!, " +
                "\$fetchCount: Int!, \$cursor: String!, \$filters: AppFilterFields!) { " +
                "apps(vpcId: \$vpcId, language: \$locale, orderBy: \$sortString, first: \$fetchCount, after: \$cursor, filters: \$filters) { " +
                "pageInfo { hasNextPage endCursor } " +
                "items { id title genres images { GAME_BOX_ART KEY_ART KEY_IMAGE TV_BANNER HERO_IMAGE } " +
                "variants { id appStore gfn { library { status selected } } } } } }"
    }

    // ---------- região (vpcId) ----------

    private fun vpcId(token: String, userId: String, base: String): String {
        vpcCache?.let { if (it.first == userId) return it.second }
        val b = if (base.endsWith("/")) base else "$base/"
        val req = Request.Builder().url("${b}v2/serverInfo")
            .header("Accept", "application/json")
            .header("User-Agent", GfnConst.UA_WS)
            .header("Authorization", "GFNJWT $token")
            .header("nv-client-id", GfnConst.LCARS_CLIENT_ID)
            .header("nv-client-type", "BROWSER")
            .header("nv-client-streamer", "WEBRTC")
            .header("nv-client-version", GfnConst.CLIENT_VERSION)
            .header("nv-device-os", "WINDOWS")
            .header("nv-device-type", "DESKTOP")
            .header("x-device-id", auth.deviceId)
            .get().build()
        http.newCall(req).execute().use { r ->
            if (r.code == 401 || r.code == 403) throw GfnException("auth", "A NVIDIA recusou o login (HTTP ${r.code}). Entre de novo.")
            if (!r.isSuccessful) throw GfnException("library", "Falha ao descobrir a região da conta (HTTP ${r.code})")
            val id = try {
                JSONObject(r.body?.string().orEmpty()).getJSONObject("requestStatus").getString("serverId")
            } catch (_: Throwable) { "" }
            if (id.isBlank()) throw GfnException("library", "A NVIDIA não informou a região da conta.")
            vpcCache = userId to id
            return id
        }
    }

    // ---------- consulta ----------

    private fun post(token: String, vars: JSONObject): JSONObject {
        val body = JSONObject().put("query", QUERY).put("variables", vars).toString()
        val req = Request.Builder().url(GRAPHQL)
            .header("Accept", "application/json, text/plain, */*")
            .header("Authorization", "GFNJWT $token")
            .header("Origin", GfnConst.ORIGIN).header("Referer", GfnConst.ORIGIN + "/")
            .header("User-Agent", UA)
            .header("nv-client-id", GfnConst.LCARS_CLIENT_ID).header("nv-client-type", "NATIVE")
            .header("nv-client-version", GfnConst.CLIENT_VERSION).header("nv-client-streamer", "NVIDIA-CLASSIC")
            .header("nv-device-os", "WINDOWS").header("nv-device-type", "DESKTOP")
            .header("nv-device-make", "GENERIC").header("nv-device-model", "PC")
            .header("nv-browser-type", "CHROME")
            .post(body.toRequestBody(jsonType)).build()
        http.newCall(req).execute().use { r ->
            val raw = r.body?.string().orEmpty()
            if (r.code == 401 || r.code == 403) throw GfnException("auth", "A NVIDIA recusou o login (HTTP ${r.code}). Entre de novo.")
            if (!r.isSuccessful) throw GfnException("library", "Falha ao ler a biblioteca (HTTP ${r.code})")
            val o = try { JSONObject(raw) } catch (_: Throwable) { throw GfnException("library", "Resposta inesperada da NVIDIA ao ler a biblioteca") }
            val data = o.optJSONObject("data")?.optJSONObject("apps")
            if (data == null) {
                val msg = o.optJSONArray("errors")?.optJSONObject(0)?.optString("message").orEmpty()
                throw GfnException("library", if (msg.isNotEmpty()) "A NVIDIA recusou a consulta: $msg" else "A NVIDIA não devolveu a biblioteca")
            }
            return data
        }
    }

    private fun storeOf(appStore: String): String? {
        val s = appStore.uppercase()
        return when {
            s.contains("STEAM") -> "STEAM"
            s.contains("EPIC") -> "EPIC"
            else -> null
        }
    }

    private fun firstImage(images: JSONObject?, vararg keys: String): String {
        if (images == null) return ""
        for (k in keys) {
            val v = images.opt(k)
            val s = when (v) {
                is String -> v
                is JSONArray -> if (v.length() > 0) v.optString(0) else ""
                else -> ""
            }.trim()
            if (s.startsWith("http")) return s
        }
        return ""
    }

    /** { "games": [ { title, cover, banner } ] } de todos os jogos, para os que não têm capa na Steam. */
    fun covers(): String {
        val a = auth.ensureFresh()
        val token = a.serviceToken
        val vpc = vpcId(token, a.userId, a.provider.streamingUrl)
        val out = JSONArray()
        var cursor = ""
        for (page in 0 until MAX_PAGES) {
            val vars = JSONObject().put("vpcId", vpc).put("locale", "en_US").put("sortString", "sortName:ASC")
                .put("fetchCount", PAGE).put("cursor", cursor).put("filters", JSONObject())
            val apps = post(token, vars)
            val items = apps.optJSONArray("items") ?: JSONArray()
            for (i in 0 until items.length()) {
                val app = items.optJSONObject(i) ?: continue
                val images = app.optJSONObject("images")
                val cover = firstImage(images, "GAME_BOX_ART", "KEY_ART", "KEY_IMAGE")
                if (cover.isEmpty()) continue
                out.put(
                    JSONObject().put("title", app.optString("title").trim()).put("cover", cover)
                        .put("banner", firstImage(images, "TV_BANNER", "HERO_IMAGE", "KEY_IMAGE", "KEY_ART")),
                )
            }
            val info = apps.optJSONObject("pageInfo")
            if (info == null || !info.optBoolean("hasNextPage", false)) break
            val next = info.optString("endCursor")
            if (next.isEmpty() || next == cursor) break
            cursor = next
        }
        return JSONObject().put("games", out).toString()
    }

    /** { "games": [ { title, appId, cover, banner, genres[], store } ] } só com Steam e Epic. */
    fun list(): String {
        val a = auth.ensureFresh()
        val token = a.serviceToken
        val vpc = vpcId(token, a.userId, a.provider.streamingUrl)
        val out = JSONArray()
        val seen = HashSet<String>()
        var cursor = ""
        for (page in 0 until MAX_PAGES) {
            val filters = JSONObject().put(
                "variants",
                JSONObject().put("gfn", JSONObject().put("library", JSONObject().put("status", JSONObject().put("notEquals", "NOT_OWNED")))),
            )
            val vars = JSONObject().put("vpcId", vpc).put("locale", "en_US").put("sortString", SORT)
                .put("fetchCount", PAGE).put("cursor", cursor).put("filters", filters)
            val apps = post(token, vars)
            val items = apps.optJSONArray("items") ?: JSONArray()
            for (i in 0 until items.length()) {
                val app = items.optJSONObject(i) ?: continue
                val title = app.optString("title").trim()
                if (title.isEmpty()) continue
                // variante que a pessoa possui, na Steam ou na Epic, com id numérico (o id de lançamento)
                var pick: JSONObject? = null
                var pickStore = ""
                val vs = app.optJSONArray("variants") ?: JSONArray()
                for (j in 0 until vs.length()) {
                    val v = vs.optJSONObject(j) ?: continue
                    val st = storeOf(v.optString("appStore")) ?: continue
                    val lib = v.optJSONObject("gfn")?.optJSONObject("library") ?: continue
                    val status = lib.optString("status")
                    if (status.isEmpty() || status == "NOT_OWNED" || status == "null") continue
                    val id = v.optString("id")
                    if (id.isEmpty() || !id.all { it.isDigit() }) continue
                    if (pick == null || lib.optBoolean("selected", false)) {
                        pick = v; pickStore = st
                        if (lib.optBoolean("selected", false)) break
                    }
                }
                val v = pick ?: continue
                val appId = v.optString("id")
                if (!seen.add(appId)) continue
                val images = app.optJSONObject("images")
                out.put(
                    JSONObject().put("title", title).put("appId", appId).put("store", pickStore)
                        .put("cover", firstImage(images, "GAME_BOX_ART", "KEY_ART", "KEY_IMAGE"))
                        .put("banner", firstImage(images, "TV_BANNER", "HERO_IMAGE", "KEY_IMAGE", "KEY_ART"))
                        .put("genres", app.optJSONArray("genres") ?: JSONArray()),
                )
            }
            val info = apps.optJSONObject("pageInfo")
            if (info == null || !info.optBoolean("hasNextPage", false)) break
            val next = info.optString("endCursor")
            if (next.isEmpty() || next == cursor) break
            cursor = next
        }
        return JSONObject().put("games", out).toString()
    }
}

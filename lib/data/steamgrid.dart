import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import '../models.dart';

/// Arte do SteamGridDB (API v2). A chave vem do build:
///   flutter build apk --dart-define=STEAMGRIDDB_KEY=sua_chave
/// Sem chave, ou se nada for achado, o app continua com as capas de antes.
class SteamGrid {
  static const _key = String.fromEnvironment('STEAMGRIDDB_KEY');
  static const _host = 'www.steamgriddb.com';
  static const _store = 'sgdb_v1';

  static final Map<String, Future<String?>> _pending = {};
  static Map<String, String>? _saved;

  /// Imagem quadrada (card da fileira de cima).
  static Future<String?> square(CloudItem g) => _cached('sq', g, _findSquare);

  /// Banner horizontal 920x430 ou 460x215 (card da Lunar Store).
  static Future<String?> banner(CloudItem g) => _cached('bn', g, _findBanner);

  static Future<String?> _cached(String kind, CloudItem g, Future<String?> Function(CloudItem) find) {
    if (_key.isEmpty) return Future.value(null);
    final id = '$kind:${g.appId}';
    return _pending[id] ??= () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final saved = _saved ??= _load(prefs.getString(_store));
        if (saved[id] != null) return saved[id];
        final url = await find(g);
        if (url != null) {
          saved[id] = url;
          await prefs.setString(_store, jsonEncode(saved));
        }
        return url;
      } catch (_) {
        _pending.remove(id)?.ignore(); // sem rede ou chave recusada: tenta de novo depois
        return null;
      }
    }();
  }

  static Map<String, String> _load(String? raw) {
    try {
      return Map<String, String>.from(jsonDecode(raw ?? '{}') as Map);
    } catch (_) {
      return {};
    }
  }

  /// Devolve a lista "data" da resposta; vazia quando o jogo não existe (404).
  static Future<List<dynamic>> _get(String path, [Map<String, String>? query]) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await c.getUrl(Uri.https(_host, '/api/v2/$path', query));
      req.headers.set('Authorization', 'Bearer $_key');
      final res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode == 404) return const [];
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      final body = jsonDecode(await res.transform(utf8.decoder).join()) as Map;
      return body['data'] as List? ?? const [];
    } finally {
      c.close(force: true);
    }
  }

  /// "steam/<appid>" para jogos da Steam; para os outros, "game/<id>" achado pelo nome.
  static Future<String?> _target(CloudItem g) async {
    if (g.steamId != null) return 'steam/${g.steamId}';
    String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');
    final name = g.title.replaceAll(RegExp(r'[™®©]|\([^)]*\)|/'), '').trim();
    final found = await _get('search/autocomplete/$name');
    if (found.isEmpty) return null;
    final game = found.firstWhere((e) => norm('${e['name']}') == norm(name), orElse: () => found.first);
    return 'game/${game['id']}';
  }

  static String? _first(List<dynamic> data) => data.isEmpty ? null : data.first['url'] as String?;

  static const _safe = {'types': 'static', 'nsfw': 'false', 'humor': 'false'};

  static Future<String?> _findSquare(CloudItem g) async {
    final t = await _target(g);
    if (t == null) return null;
    const size = {'dimensions': '1024x1024,512x512'};
    // 1) quadrada sem moldura; 2) ícone em PNG (o Flutter não abre .ico); 3) qualquer quadrada
    return _first(await _get('grids/$t', {..._safe, ...size, 'styles': 'alternate,no_logo'})) ??
        _first(await _get('icons/$t', {..._safe, 'mimes': 'image/png'})) ??
        _first(await _get('grids/$t', {..._safe, ...size}));
  }

  static Future<String?> _findBanner(CloudItem g) async {
    final t = await _target(g);
    if (t == null) return null;
    return _first(await _get('grids/$t', {..._safe, 'dimensions': '920x430,460x215'}));
  }
}

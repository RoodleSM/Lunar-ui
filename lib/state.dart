import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'data/catalog.dart';
import 'gfn/gfn.dart';
import 'models.dart';

const kChips = ['Todos', 'Favoritos'];

/// O que a fileira da tela principal mostra.
enum LibraryStatus { loading, noAccount, empty, error, ready }

/// Texto sem acentos de marca e pontuação, para comparar títulos de jogos.
String _normTitle(String t) =>
    t.toLowerCase().replaceAll(RegExp(r'[™®©]'), '').replaceAll(RegExp(r'[^a-z0-9]+'), '');

int _cl(int v, int max) => v < 0 ? 0 : (v > max ? max : v);

const kResolutions = ['720p', '1080p'];
const kFpsOptions = [30, 60];
const kBitrates = [10, 20, 30, 50]; // Mbps
const kCodecs = ['H264', 'H265', 'AV1'];

class AppState extends ChangeNotifier {
  late SharedPreferences _p;

  int landscapeMode = 0; // 0 automático, 1 esquerda, 2 direita
  double mouseSens = 6.0; // multiplicador do mouse (1 a 30); 6 = 100%
  // Imagem
  int sharp = 2; // 0 desligada, 1 leve, 2 média, 3 forte (nitidez adaptativa, estilo FSR/CAS)
  bool fill = false; // preencher a tela (corta as bordas)
  // Qualidade do stream
  int resolution = 1; // índice de kResolutions
  int fps = 60;
  int bitrate = 30; // Mbps
  String codec = 'H264';
  String region = 'auto'; // 'auto' = melhor ping e menor fila; ou o id da zona (ex.: NP-AMS-04)
  // Controles
  bool vpad = true; // controle virtual na tela
  bool touchMouse = true; // toque como mouse
  Map<String, List<double>> padLayout = {}; // HUD: botão -> [dx, dy, escala] (editor do controle)
  Set<String> tipsSeen = {}; // cartões de ajuda que já apareceram

  // Conta NVIDIA
  bool loggedIn = false;
  String userName = '';

  // Perfil (salvo neste aparelho)
  String nickname = '';
  String bio = '';
  int status = 0; // índice de kStatusNames
  int avatarColor = 0;
  Uint8List? photoBytes;
  int sessions = 0;
  Map<String, int> playSeconds = {}; // título -> segundos com o jogo conectado
  DateTime profileSince = DateTime.now();

  int chip = 0;
  String query = '';

  Set<String> favs = {};
  Map<String, int> played = {};
  List<CloudItem> all = []; // biblioteca da conta (Steam/Epic)
  List<CloudItem> freeGames = []; // Loja: jogos gratuitos do GeForce NOW
  List<CloudItem> catalog = []; // Loja > Todos: catálogo completo do GeForce NOW (inclui os pagos)
  bool storeAll = false; // Loja: false = só gratuitos, true = todos os jogos
  bool catalogAllLoading = false;
  bool catalogLoading = false;
  bool freeLoading = false;
  String? libraryError; // motivo de a biblioteca não ter carregado (aparece na tela vazia)
  bool? hasStore; // há Steam/Epic conectada? null = ainda não se sabe
  int _gen = 0; // muda na troca de conta: resposta antiga que chegar depois é descartada
  bool _again = false; // pediram para recarregar enquanto já carregava

  /// O mesmo jogo aparece uma vez por loja no catálogo: fica só o primeiro de cada título.
  static final Map<String, String> _keys = {}; // memória: esta lista é refeita a cada redesenho
  static String _key(String title) => _keys[title] ??= _normTitle(title.replaceAll(RegExp(r'\([^)]*\)'), ''));

  List<CloudItem> _unique(Iterable<CloudItem> list) {
    final seen = <String>{};
    return [
      for (final g in list)
        if (seen.add(_key(g.title))) _withArt(g)
    ];
  }

  Map<String, List<String>> _art = {}; // título -> [capa, banner] oficiais da NVIDIA
  bool _artLoading = false;

  CloudItem _withArt(CloudItem g) {
    final a = _art[_normTitle(g.title)];
    if (a == null || g.steamId != null || g.cover.isNotEmpty) return g;
    return CloudItem(g.title, a[0], g.appId, g.genre, g.gfnId, a[1]);
  }

  /// Capas dos jogos que não vêm da Steam (Fortnite, Rocket League...). Uma vez por dia.
  Future<void> refreshArt() async {
    if (_artLoading || !loggedIn) return;
    final last = _p.getInt('art_ts') ?? 0;
    if (_art.isNotEmpty && DateTime.now().millisecondsSinceEpoch - last < const Duration(hours: 24).inMilliseconds) return;
    _artLoading = true;
    try {
      final r = await Gfn.covers().timeout(const Duration(seconds: 120));
      final m = _parseArt(r);
      if (m.isNotEmpty) {
        _art = m;
        await _p.setString('art_v1', jsonEncode(r));
        await _p.setInt('art_ts', DateTime.now().millisecondsSinceEpoch);
        notifyListeners();
      }
    } catch (_) {
      // sem rede: ficam os cartões com o título
    } finally {
      _artLoading = false;
    }
  }

  Map<String, List<String>> _parseArt(Map<String, dynamic> r) => {
        for (final e in (r['games'] as List? ?? const []))
          if (e is Map) _normTitle('${e['title']}'): ['${e['cover']}', '${e['banner']}']
      };

  /// Tudo o que o app conhece: biblioteca da conta + jogos gratuitos da Loja (sem repetir).
  List<CloudItem> get _pool => _unique([...all, ...freeGames, ...catalog]);

  /// Último jogo jogado (ou o primeiro da biblioteca), para o "Jogar agora". null = sem jogos.
  CloudItem? get quickPlay {
    final games = homeGames;
    return games.isEmpty ? null : games.first;
  }

  LibraryStatus get libraryStatus {
    if (all.isNotEmpty) return LibraryStatus.ready;
    if (catalogLoading) return LibraryStatus.loading;
    if (hasStore == false) return LibraryStatus.noAccount;
    if (libraryError != null) return LibraryStatus.error;
    return LibraryStatus.empty;
  }

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    landscapeMode = _cl(_p.getInt('landscapeMode') ?? 0, 2);
    loggedIn = _p.getBool('gfn_loggedIn') ?? false;
    userName = _p.getString('gfn_user') ?? '';
    final ms = _p.getDouble('mouseSens2') ?? 6.0;
    mouseSens = ms < 1.0 ? 1.0 : (ms > 30.0 ? 30.0 : ms);
    sharp = _cl(_p.getInt('sharp') ?? 2, 3);
    fill = _p.getBool('fill') ?? false;
    resolution = _cl(_p.getInt('gfn_res') ?? 1, kResolutions.length - 1);
    fps = kFpsOptions.contains(_p.getInt('gfn_fps')) ? _p.getInt('gfn_fps')! : 60;
    bitrate = kBitrates.contains(_p.getInt('gfn_br')) ? _p.getInt('gfn_br')! : 30;
    codec = kCodecs.contains(_p.getString('gfn_codec')) ? _p.getString('gfn_codec')! : 'H264';
    region = _p.getString('gfn_region') ?? 'auto';
    vpad = _p.getBool('vpad') ?? true;
    tipsSeen = (_p.getStringList('tips_seen') ?? const <String>[]).toSet();
    final pl = _p.getString('pad_layout');
    if (pl != null) {
      try {
        padLayout = (jsonDecode(pl) as Map)
            .map((k, v) => MapEntry(k as String, [for (final n in (v as List)) (n as num).toDouble()]));
      } catch (_) {
        padLayout = {};
      }
    }
    touchMouse = _p.getBool('touchMouse') ?? true;
    favs = {...(_p.getStringList('favs_gfn') ?? <String>[])};
    try {
      _art = _parseArt(Map<String, dynamic>.from(jsonDecode(_p.getString('art_v1') ?? '{}') as Map));
    } catch (_) {}
    all = Catalog.decode(_p.getString('library_gfn_v1')); // só os jogos da Steam/Epic da conta
    freeGames = Catalog.decode(_p.getString('free_gfn_v1')); // gratuitos da Loja (última lista baixada)
    catalog = Catalog.decode(_p.getString('catalog_gfn_all_v1')); // catálogo completo (última lista baixada)
    _loadProfile();
    final raw = _p.getString('played_gfn');
    if (raw != null) {
      try {
        played = (jsonDecode(raw) as Map).map((k, v) => MapEntry(k as String, (v as num).toInt()));
      } catch (_) {
        played = {};
      }
    }
  }

  void _loadProfile() {
    nickname = _p.getString('profile_name') ?? '';
    bio = _p.getString('profile_bio') ?? '';
    status = _cl(_p.getInt('profile_status') ?? 0, 3);
    avatarColor = _cl(_p.getInt('profile_color') ?? 0, 5);
    sessions = _p.getInt('profile_sessions') ?? 0;
    try {
      final ph = _p.getString('profile_photo');
      photoBytes = ph == null ? null : base64Decode(ph);
      playSeconds = (jsonDecode(_p.getString('profile_time') ?? '{}') as Map)
          .map((k, v) => MapEntry(k as String, (v as num).toInt()));
    } catch (_) {}
    final since = _p.getInt('profile_since');
    if (since == null) {
      _p.setInt('profile_since', profileSince.millisecondsSinceEpoch);
    } else {
      profileSince = DateTime.fromMillisecondsSinceEpoch(since);
    }
  }

  String get displayName =>
      nickname.isNotEmpty ? nickname : (userName.trim().isNotEmpty ? userName.trim() : 'Jogador');

  int get totalPlaySeconds => playSeconds.values.fold(0, (a, b) => a + b);
  int playSecondsOf(CloudItem g) => playSeconds[g.title] ?? 0;

  /// Jogos abertos, do mais recente para o mais antigo.
  List<CloudItem> get recentGames {
    final l = _pool.where((g) => (played[g.title] ?? 0) > 0).toList()
      ..sort((a, b) => played[b.title]!.compareTo(played[a.title]!));
    return l.take(12).toList();
  }

  void saveProfile(String name, String newBio, int newStatus) {
    nickname = name.trim();
    bio = newBio.trim();
    status = _cl(newStatus, 3);
    _p.setString('profile_name', nickname);
    _p.setString('profile_bio', bio);
    _p.setInt('profile_status', status);
    notifyListeners();
  }

  void setPhoto(Uint8List bytes) {
    photoBytes = bytes;
    _p.setString('profile_photo', base64Encode(bytes));
    notifyListeners();
  }

  /// Volta ao avatar com a inicial, na cor escolhida.
  void setAvatarColor(int c) {
    avatarColor = c;
    photoBytes = null;
    _p.setInt('profile_color', c);
    _p.remove('profile_photo');
    notifyListeners();
  }

  /// Fim de uma sessão em que o jogo chegou a conectar.
  void addSession(CloudItem g, Duration time) {
    sessions++;
    playSeconds[g.title] = playSecondsOf(g) + time.inSeconds;
    _p.setInt('profile_sessions', sessions);
    _p.setString('profile_time', jsonEncode(playSeconds));
  }

  void Function()? onSessionLost; // fecha as telas abertas quando o login cai

  /// Se o login da NVIDIA caiu, volta para a tela de entrada (mantém favoritos e histórico).
  Future<void> checkSession() async {
    if (!loggedIn) return;
    try {
      final a = await Gfn.authState();
      if (a['loggedIn'] == true) return;
    } catch (_) {
      return; // sem resposta: não desconecta por isso
    }
    loggedIn = false;
    hasStore = null;
    _gen++;
    await _p.setBool('gfn_loggedIn', false);
    onSessionLost?.call();
    notifyListeners();
  }

  Future<void> setLoggedIn(bool v, {String name = ''}) async {
    loggedIn = v;
    userName = v ? name : '';
    await _p.setBool('gfn_loggedIn', v);
    await _p.setString('gfn_user', userName);
    if (v) {
      notifyListeners();
      refreshCatalog(force: true); // busca a biblioteca da conta que acabou de entrar
      return;
    }
    _gen++;
    _again = false;
    hasStore = null;
    libraryError = null;
    await _p.remove('accounts_sig');
    await _clearLibrary();
    notifyListeners();
  }

  /// Apaga a biblioteca guardada e o histórico dos jogos dela (eram da conta anterior).
  Future<void> _clearLibrary() async {
    for (final g in all) {
      played.remove(g.title);
    }
    all = [];
    await _p.setString('played_gfn', jsonEncode(played));
    await _p.remove('library_gfn_v1');
    await _p.remove('library_gfn_ts2');
  }

  /// Consulta as lojas ligadas. Devolve true se mudou desde a última vez (conectou, trocou ou saiu).
  Future<bool> _checkAccounts(int gen) async {
    try {
      final r = await Gfn.accountsList().timeout(const Duration(seconds: 30));
      if (gen != _gen) return false;
      final linked = [
        for (final a in (r['accounts'] as List? ?? const []))
          if (a is Map && a['connected'] == true && a['expired'] != true) '${a['provider']}:${a['displayName']}'
      ];
      hasStore = linked.isNotEmpty;
      final sig = linked.join('|');
      final old = _p.getString('accounts_sig');
      if (old == sig) return false;
      if (old != null) await _clearLibrary();
      await _p.setString('accounts_sig', sig);
      return true;
    } catch (_) {
      return false; // sem rede: fica o que já se sabia
    }
  }

  /// Chamado pela tela de contas depois de conectar, sincronizar ou desconectar.
  void accountsChanged() {
    refreshCatalog(force: true);
    // a NVIDIA leva alguns segundos para atualizar a biblioteca: confere de novo
    Future.delayed(const Duration(seconds: 20), () => refreshCatalog(force: true));
  }

  bool isFav(CloudItem g) => favs.contains(g.id);
  List<CloudItem> get favorites => _pool.where(isFav).toList();

  /// Biblioteca das contas conectadas. Os jogados aqui vêm primeiro (o mais recente na frente);
  /// o resto segue a ordem da NVIDIA (último jogado, depois adicionado).
  List<CloudItem> get myGames {
    final games = _unique(all);
    final order = List.generate(games.length, (i) => i)
      ..sort((a, b) {
        final c = (played[games[b].title] ?? 0).compareTo(played[games[a].title] ?? 0);
        return c != 0 ? c : a.compareTo(b);
      });
    return [for (final i in order) games[i]];
  }

  int get libraryCount => myGames.length;

  /// Lista da aba Biblioteca (com o filtro Todos / Favoritos).
  List<CloudItem> get library => chip == 1 ? favorites : myGames;

  /// Lista da aba Loja: os jogos gratuitos do GeForce NOW (ou o catálogo todo, em "Todos"), com a pesquisa.
  List<CloudItem> get store {
    final src = _unique(storeAll ? catalog : freeGames);
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return src;
    return src.where((g) => g.title.toLowerCase().contains(q)).toList();
  }

  void setStoreAll(bool v) {
    if (storeAll == v) return;
    storeAll = v;
    notifyListeners();
    if (v) refreshAllGames();
  }

  bool isFree(CloudItem g) => freeGames.any((f) => f.id == g.id);

  /// Dá para jogar sem comprar: é gratuito ou está na biblioteca da conta (Steam/Epic).
  bool isOwned(CloudItem g) {
    if (isFree(g)) return true;
    final t = _normTitle(g.title);
    return all.any((o) => o.id == g.id || _normTitle(o.title) == t);
  }

  static const _popular = [
    'fortnite', 'counterstrike2', 'apexlegends', 'destiny2', 'warframe', 'rocketleague', 'marvelrivals',
    'genshinimpact', 'thefinals', 'pathofexile2',
  ];

  /// Ordem de sugestão: favoritos e recentes, biblioteca da conta, gratuitos conhecidos e o resto.
  List<CloudItem> get _suggested {
    int rank(CloudItem g) {
      final i = _popular.indexOf(_normTitle(g.title));
      return i < 0 ? _popular.length : i;
    }

    final free = [...freeGames]..sort((a, b) => rank(a).compareTo(rank(b)));
    return _unique([...myGames, ...all, ...free]);
  }

  /// Fileira da tela principal: os 6 primeiros da biblioteca.
  List<CloudItem> get homeGames => myGames.take(6).toList();

  /// Três jogos da Lunar Store. A cada [turn] mostra os três seguintes entre os gratuitos que
  /// não estão na fileira de cima, voltando ao começo quando a lista acaba.
  List<CloudItem> storeShowcase(int turn) {
    final top = homeGames.map((g) => g.id).toSet();
    var pool = _suggested.where((g) => !top.contains(g.id) && isFree(g)).toList();
    if (pool.length < 3) pool = _suggested;
    if (pool.length <= 3) return pool;
    return [for (var i = 0; i < 3; i++) pool[(turn * 3 + i) % pool.length]];
  }

  /// Baixa a biblioteca da conta (só jogos que a pessoa possui na Steam e na Epic Games e que o
  /// GeForce NOW reconhece). No máximo a cada 1 h, ou quando as contas mudam, ou com force.
  Future<void> refreshCatalog({bool force = false}) async {
    refreshArt();
    refreshFree(force: force); // a lista da Loja é pública e baixa em paralelo
    if (!loggedIn) return;
    if (catalogLoading) {
      if (force) _again = true;
      return;
    }
    catalogLoading = true;
    notifyListeners();
    final gen = _gen;
    try {
      final changed = await _checkAccounts(gen);
      if (gen != _gen) return;
      final last = _p.getInt('library_gfn_ts2') ?? 0;
      final fresh = DateTime.now().millisecondsSinceEpoch - last < const Duration(hours: 1).inMilliseconds;
      if (!force && !changed && fresh && all.isNotEmpty) return;
      final r = await Gfn.library().timeout(const Duration(seconds: 90));
      if (gen != _gen) return;
      final lib = Catalog.fromLibrary(r);
      libraryError = null;
      all = lib; // vazio também vale: conta sem jogos sincronizados ou lojas desconectadas
      await _p.setString('library_gfn_v1', Catalog.encode(lib));
      await _p.setInt('library_gfn_ts2', DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      // sem internet ou NVIDIA fora do ar: fica a lista que já havia
      final m = e is PlatformException ? (e.message ?? e.code) : e.toString();
      libraryError = m.length > 160 ? '${m.substring(0, 160)}…' : m;
      if (e is PlatformException && e.code == 'auth') checkSession();
    } finally {
      catalogLoading = false;
      notifyListeners();
      if (_again) {
        _again = false;
        refreshCatalog(force: true);
      }
    }
  }

  /// Baixa a lista de jogos gratuitos do catálogo público da NVIDIA (no máximo a cada 12 h, ou sempre com force).
  Future<void> refreshFree({bool force = false}) async {
    if (freeLoading) return;
    final last = _p.getInt('free_gfn_ts1') ?? 0;
    final fresh = DateTime.now().millisecondsSinceEpoch - last < const Duration(hours: 12).inMilliseconds;
    if (!force && fresh && freeGames.isNotEmpty) return;
    freeLoading = true;
    notifyListeners();
    try {
      final l = await Catalog.fetchFree();
      freeGames = l;
      await _p.setString('free_gfn_v1', Catalog.encode(l));
      await _p.setInt('free_gfn_ts1', DateTime.now().millisecondsSinceEpoch);
    } catch (_) {
      // sem internet ou NVIDIA fora do ar: fica a lista que já havia
    } finally {
      freeLoading = false;
      notifyListeners();
    }
  }

  /// Baixa o catálogo completo do GeForce NOW (aba Loja > Todos). No máximo a cada 12 h, ou sempre com force.
  Future<void> refreshAllGames({bool force = false}) async {
    if (catalogAllLoading) return;
    final last = _p.getInt('catalog_gfn_all_ts1') ?? 0;
    final fresh = DateTime.now().millisecondsSinceEpoch - last < const Duration(hours: 12).inMilliseconds;
    if (!force && fresh && catalog.isNotEmpty) return;
    catalogAllLoading = true;
    notifyListeners();
    try {
      final l = await Catalog.fetch();
      catalog = l;
      await _p.setString('catalog_gfn_all_v1', Catalog.encode(l));
      await _p.setInt('catalog_gfn_all_ts1', DateTime.now().millisecondsSinceEpoch);
    } catch (_) {
      // sem internet ou NVIDIA fora do ar: fica a lista que já havia
    } finally {
      catalogAllLoading = false;
      notifyListeners();
    }
  }

  void toggleFav(CloudItem g) {
    if (!favs.remove(g.id)) favs.add(g.id);
    _p.setStringList('favs_gfn', favs.toList());
    notifyListeners();
  }

  void markPlayed(CloudItem g) {
    played[g.title] = DateTime.now().millisecondsSinceEpoch;
    _p.setString('played_gfn', jsonEncode(played));
  }

  void setChip(int c) {
    chip = c;
    notifyListeners();
  }

  void setQuery(String q) {
    query = q;
    notifyListeners();
  }

  void setLandscapeMode(int m) {
    landscapeMode = m;
    _p.setInt('landscapeMode', m);
    notifyListeners();
  }

  void setMouseSens(double v) {
    mouseSens = v < 1.0 ? 1.0 : (v > 30.0 ? 30.0 : v);
    _p.setDouble('mouseSens2', mouseSens);
    notifyListeners();
  }

  /// Atalho do menu do jogo: 2x → 4x → 6x → 8x → 12x → 16x → 20x → 30x → 2x.
  void cycleSens() {
    const steps = [2.0, 4.0, 6.0, 8.0, 12.0, 16.0, 20.0, 30.0];
    var next = steps.first;
    for (final v in steps) {
      if (v > mouseSens + 0.01) {
        next = v;
        break;
      }
    }
    setMouseSens(next);
  }

  void setSharp(int v) {
    sharp = _cl(v, 3);
    _p.setInt('sharp', sharp);
    notifyListeners();
  }

  /// Atalho do menu do jogo: desligada → leve → média → forte → desligada.
  void cycleSharp() => setSharp(sharp >= 3 ? 0 : sharp + 1);

  void setFill(bool v) {
    fill = v;
    _p.setBool('fill', v);
    notifyListeners();
  }

  void setResolution(int i) {
    resolution = _cl(i, kResolutions.length - 1);
    _p.setInt('gfn_res', resolution);
    notifyListeners();
  }

  void setFps(int v) {
    fps = v;
    _p.setInt('gfn_fps', v);
    notifyListeners();
  }

  void setBitrate(int v) {
    bitrate = v;
    _p.setInt('gfn_br', v);
    notifyListeners();
  }

  void setCodec(String c) {
    codec = c;
    _p.setString('gfn_codec', c);
    notifyListeners();
  }

  void setRegion(String r) {
    region = r;
    _p.setString('gfn_region', r);
    notifyListeners();
  }

  void setVpad(bool v) {
    vpad = v;
    _p.setBool('vpad', v);
    notifyListeners();
  }

  bool tipSeen(String id) => tipsSeen.contains(id);

  void markTip(String id) {
    if (tipsSeen.add(id)) _p.setStringList('tips_seen', tipsSeen.toList());
  }

  void resetTips() {
    tipsSeen = {};
    _p.remove('tips_seen');
  }

  /// Salva o HUD do controle. Não avisa os ouvintes: o editor já está com os valores na tela.
  void savePadLayout(Map<String, List<double>> m) {
    padLayout = {for (final e in m.entries) e.key: [...e.value]};
    _p.setString('pad_layout', jsonEncode(padLayout));
  }

  void setTouchMouse(bool v) {
    touchMouse = v;
    _p.setBool('touchMouse', v);
    notifyListeners();
  }

  /// Num celular comprido (20:9, 19,5:9...), pede o modo 21:9 que a NVIDIA oferece
  /// (2560x1080 no 1080p, 1680x720 no 720p) em vez de 16:9. Vale com ou sem "preencher a tela":
  /// sem preencher, a imagem aparece inteira (sem corte) com barras finas; preenchendo, corta pouco.
  /// A NVIDIA só aceita resoluções da lista dela, então não dá para pedir a medida exata da tela.
  int _streamWidth(int height) {
    final base = height == 720 ? 1280 : 1920;
    try {
      final views = WidgetsBinding.instance.platformDispatcher.views;
      if (views.isEmpty) return base;
      final s = views.first.physicalSize;
      final long = s.width > s.height ? s.width : s.height;
      final short = s.width > s.height ? s.height : s.width;
      if (short <= 0 || long / short < 1.95) return base;
      return height == 720 ? 1680 : 2560;
    } catch (_) {
      return base;
    }
  }

  /// Parâmetros da sessão enviados ao motor.
  Map<String, dynamic> sessionArgs(CloudItem g) => {
        'appId': g.appId,
        'title': g.title,
        'width': _streamWidth(resolution == 0 ? 720 : 1080),
        'height': resolution == 0 ? 720 : 1080,
        'fps': fps,
        'maxKbps': bitrate * 1000,
        'codec': codec,
        'region': region,
        'sens': mouseSens / 6.0, // 6x (padrão) = 100%
      };

  /// Orientações permitidas enquanto um jogo está aberto.
  List<DeviceOrientation> get gameOrientations {
    switch (landscapeMode) {
      case 1:
        return [DeviceOrientation.landscapeLeft];
      case 2:
        return [DeviceOrientation.landscapeRight];
      default:
        return [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight];
    }
  }
}

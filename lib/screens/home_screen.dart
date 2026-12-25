import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/notices.dart';
import '../data/sample_data.dart';
import '../gfn/gfn.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../ui/art.dart';
import '../ui/avatar.dart';
import '../ui/motion.dart';
import '../ui/widgets.dart';
import 'accounts_screen.dart';
import 'community_screen.dart';
import 'details.dart';
import 'library_screen.dart';
import 'notices_screen.dart';
import 'profile_screen.dart';
import 'settings_screen.dart';
import 'support_screen.dart';

/// Tela principal do Lunar. Desenhada em uma grade de 1672 x 941 (16:9) e escalada para a tela;
/// em outras proporções a área cresce para os lados ou para baixo, sem deformar.
class HomeScreen extends StatefulWidget {
  final AppState state;
  const HomeScreen({super.key, required this.state});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _sel = 0; // card selecionado da fileira grande
  DateTime _now = DateTime.now();
  Map<String, dynamic> _storage = const {};
  Timer? _clock;
  Timer? _rotation;
  int _storeTurn = 0; // muda a cada minuto e troca os jogos da Lunar Store

  AppState get _s => widget.state;

  @override
  void initState() {
    super.initState();
    Gfn.init();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      final n = DateTime.now();
      if (n.minute != _now.minute && mounted) setState(() => _now = n);
    });
    _rotation = Timer.periodic(const Duration(minutes: 1), (_) {
      // não troca com outra tela por cima (inclusive durante o jogo)
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) setState(() => _storeTurn++);
    });
    Gfn.storage().then((v) {
      if (mounted) setState(() => _storage = v);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _clock?.cancel();
    _rotation?.cancel();
    super.dispose();
  }

  void _push(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  void _library({bool store = false, bool search = false}) {
    if (search) _s.setStoreAll(true); // a busca procura no catálogo todo
    _push(LibraryScreen(state: _s, store: store, search: search));
  }

  void _settings([int page = 0]) => _push(SettingsScreen(state: _s, initialPage: page));

  void _accounts() => _push(AccountsScreen(onChanged: _s.accountsChanged));

  /// Toque no card que aparece no lugar dos jogos (e no "Jogar agora" sem jogos).
  void _fixLibrary() {
    switch (_s.libraryStatus) {
      case LibraryStatus.noAccount:
        _accounts();
      case LibraryStatus.error:
        _s.refreshCatalog(force: true);
      case LibraryStatus.empty:
        showLunarMenu(context, 'Biblioteca vazia', [
          (Icons.lock_open_rounded, 'Steam: em Privacidade, deixe "Detalhes dos jogos" como Público e depois toque em Sincronizar', null),
          (Icons.link_rounded, 'Abrir contas de jogos', _accounts),
          (Icons.refresh_rounded, 'Tentar de novo', () => _s.refreshCatalog(force: true)),
        ]);
      case LibraryStatus.loading:
      case LibraryStatus.ready:
        break;
    }
  }

  void _play() {
    final g = _s.quickPlay;
    g == null ? _fixLibrary() : openCloud(context, _s, g);
  }

  void _more() {
    final g = _s.quickPlay;
    if (g == null) {
      showLunarMenu(context, 'Lunar', [
        (Icons.link_rounded, 'Contas de jogos', _accounts),
        (Icons.shopping_bag_outlined, 'Abrir a Lunar Store', () => _library(store: true)),
      ]);
      return;
    }
    showLunarMenu(context, g.title, [
      (Icons.info_outline_rounded, 'Detalhes do jogo', () => showDetails(context, _s, g)),
      (
        _s.isFav(g) ? Icons.favorite : Icons.favorite_border,
        _s.isFav(g) ? 'Remover dos favoritos' : 'Favoritar',
        () => _s.toggleFav(g),
      ),
      (Icons.grid_view_rounded, 'Abrir biblioteca', _library),
      (Icons.shopping_bag_outlined, 'Abrir a Lunar Store', () => _library(store: true)),
    ]);
  }

  void _support() => showSupport(context, _s);

  void _profile() => _push(ProfileScreen(state: _s));

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.gameButtonLeft1 || k == LogicalKeyboardKey.gameButtonRight1) {
      if (k == LogicalKeyboardKey.gameButtonRight1) _support();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.gameButtonX) {
      _library(store: true, search: true);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _key,
        child: Stack(children: [
          const Positioned.fill(child: LunarWallpaper()),
          Positioned.fill(
            child: SafeArea(
              child: LayoutBuilder(builder: (context, box) {
                final k = box.maxWidth / 1672 < box.maxHeight / 941 ? box.maxWidth / 1672 : box.maxHeight / 941;
                return FittedBox(
                  fit: BoxFit.fill, // mesma escala nos dois eixos: a área já tem a proporção da tela
                  child: SizedBox(
                    width: box.maxWidth / k,
                    height: box.maxHeight / k,
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
                      child: Stack(children: [
                        Positioned.fill(
                          child: Stack(children: _games()),
                        ),
                        ..._header(),
                      ]),
                    ),
                  ),
                );
              }),
            ),
          ),
        ]),
      ),
    );
  }

  TextStyle _t(double size, {Color color = kInk, FontWeight weight = FontWeight.w500, double? height}) =>
      TextStyle(fontSize: size, color: color, fontWeight: weight, height: height);

  List<Widget> _header() {
    Widget tab(String label, bool on, VoidCallback f) => Tap(
          radius: 10,
          onTap: f,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: _t(30, color: on ? kInk : kInkSoft, weight: on ? FontWeight.w700 : FontWeight.w500)),
              const SizedBox(height: 4),
              Container(width: 26, height: 3, color: on ? kInk : Colors.transparent),
            ]),
          ),
        );
    Widget icon(IconData i, String label, VoidCallback f) => Semantics(
          button: true,
          label: label,
          child: Tap(
            radius: 30,
            onTap: f,
            child: SizedBox(width: 56, height: 56, child: Icon(i, color: kInk, size: 36)),
          ),
        );
    String two(int n) => n.toString().padLeft(2, '0');
    return [
      Positioned(left: 64, top: 26, child: Row(children: [tab('Jogos', true, () {}), const SizedBox(width: 38), tab('Suporte', false, _support), const SizedBox(width: 38), tab('Comunidade', false, () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CommunityScreen(state: _s))))])),
      Positioned(
        right: 52,
        top: 24,
        child: Row(children: [
          icon(Icons.search_rounded, 'Buscar', () => _library(store: true, search: true)),
          const SizedBox(width: 31),
          icon(Icons.settings_rounded, 'Configurações', _settings),
          const SizedBox(width: 34),
          Semantics(
            button: true,
            label: 'Perfil',
            child: Tap(
              radius: 30,
              onTap: _profile,
              child: LunarAvatar(state: _s),
            ),
          ),
          const SizedBox(width: 66),
          Text('${two(_now.hour)}:${two(_now.minute)}', style: _t(30)),
        ]),
      ),
    ];
  }

  /// Card grande da fileira de cima. O selecionado cresce e ganha o brilho branco.
  Widget _bigCard(int i, String label, Widget child, VoidCallback onTap,
      {bool small = false, double? width, VoidCallback? onLongPress}) {
    final on = _sel == i;
    final w = width ?? (on ? 184.0 : (small ? 124.0 : 150.0));
    final h = on ? 184.0 : (small ? 126.0 : 150.0); // jogos: card quadrado
    return Padding(
      padding: const EdgeInsets.only(right: 16),
      child: Appear(
        delay: 60 + i * 45,
        child: Semantics(
        button: true,
        label: label,
        child: Tap(
          ring: false,
          radius: 20,
          autofocus: i == 0,
          onTap: onTap,
          onLongPress: onLongPress,
          onHighlight: (f) {
            if (f && _sel != i) setState(() => _sel = i);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: w,
            height: h,
            padding: EdgeInsets.all(on ? 3 : 0),
            decoration: BoxDecoration(
              color: kCard,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: on ? Colors.white : kRim, width: on ? 3 : 1),
              boxShadow: on ? const [BoxShadow(color: Color(0x88ffffff), blurRadius: 22)] : null,
            ),
            child: ClipRRect(borderRadius: BorderRadius.circular(15), child: child),
          ),
        ),
      )),
    );
  }

  Widget _storeCard(CloudItem g) => Semantics(
        button: true,
        label: g.title,
        child: Tap(
          radius: 16,
          onTap: () => showDetails(context, _s, g),
          onLongPress: () => _s.toggleFav(g),
          child: Container(
            width: 290,
            height: 136,
            decoration: cardBox(16),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 600),
                child: SizedBox.expand(key: ValueKey(g.id), child: BannerArt(g)),
              ),
            ),
          ),
        ),
      );

  Widget _sidePanel({required Widget leading, required String title, required Widget below, Widget? trailing, required VoidCallback onTap}) =>
      Tap(
        radius: 16,
        onTap: onTap,
        child: Container(
          width: 352,
          height: 78,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: cardBox(16),
          child: Row(children: [
            SizedBox(width: 34, child: Center(child: leading)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 1, style: _t(17, weight: FontWeight.w700)),
                const SizedBox(height: 6),
                below,
              ]),
            ),
            if (trailing != null) trailing,
          ]),
        ),
      );

  Widget _stateCard() {
    final (IconData icon, String title, String text) = switch (_s.libraryStatus) {
      LibraryStatus.noAccount => (Icons.link_rounded, 'Nenhuma conta conectada', 'Toque para conectar Steam ou Epic'),
      LibraryStatus.empty => (Icons.videogame_asset_off_outlined, 'Biblioteca vazia', 'Toque para ver como resolver'),
      LibraryStatus.error => (Icons.cloud_off_rounded, 'Não foi possível carregar', 'Toque para tentar de novo'),
      _ => (Icons.hourglass_empty_rounded, 'Carregando seus jogos…', 'Aguarde um instante'),
    };
    return _bigCard(
      1,
      title,
      width: 480,
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 26),
        child: Row(children: [
          SizedBox(
            width: 48,
            height: 48,
            child: _s.libraryStatus == LibraryStatus.loading
                ? const CircularProgressIndicator(color: kAccent)
                : Icon(icon, color: kInk, size: 48),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, style: _t(22, weight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(text, maxLines: 2, style: _t(17, color: kInkSoft)),
            ]),
          ),
        ]),
      ),
      _fixLibrary,
    );
  }

  List<Widget> _games() {
    final games = _s.homeGames;
    final store = _s.storeShowcase(_storeTurn);
    final used = (_storage['used'] as num?)?.toDouble() ?? 0;
    final total = (_storage['total'] as num?)?.toDouble() ?? 0;
    String gb(double b) => (b / 1e9).toStringAsFixed(0);
    return [
      // fileira de cards grandes: Início, jogos, biblioteca e controles
      Positioned(
        left: 66,
        top: 98,
        height: 184,
        child: Row(children: [
          _bigCard(0, 'Início', const Padding(padding: EdgeInsets.all(34), child: LunarLogo()), () {}),
          if (games.isEmpty) _stateCard(),
          for (var i = 0; i < games.length; i++)
            _bigCard(i + 1, games[i].title, SquareArt(games[i]), () => showDetails(context, _s, games[i]),
                onLongPress: () => _s.toggleFav(games[i])),
          _bigCard(7, 'Biblioteca', const Icon(Icons.grid_view_rounded, color: kInk, size: 56), _library, small: true),
          _bigCard(8, 'Controles', const Icon(Icons.sports_esports_outlined, color: kInk, size: 64),
              () => _settings(1), small: true),
        ]),
      ),
      // destaque
      Positioned(
        left: 75,
        top: 349,
        child: Appear(delay: 180, child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          decoration: cardBox(20),
          child: Text('Em destaque', style: _t(17, weight: FontWeight.w600)),
        )),
      ),
      Positioned(left: 75, top: 400, child: Appear(delay: 240, child: Text('Bem-vindo de volta!', style: _t(54, weight: FontWeight.w800)))),
      Positioned(
        left: 75,
        top: 473,
        child: Appear(
            delay: 300,
            child: Text('Explore novos jogos, descubra conteúdos\nincríveis e aproveite ao máximo sua experiência.',
                style: _t(24, color: const Color(0xffc7cad6), height: 1.35))),
      ),
      Positioned(
        left: 75,
        top: 564,
        child: Appear(delay: 360, child: Row(children: [
          Tap(
            radius: 30,
            onTap: _play,
            child: Container(
              width: 250,
              height: 57,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30)),
              child: Text('Jogar agora', style: _t(23, color: Colors.black, weight: FontWeight.w700)),
            ),
          ),
          const SizedBox(width: 18),
          Semantics(
            button: true,
            label: 'Mais opções',
            child: Tap(
              radius: 30,
              onTap: _more,
              child: Container(
                width: 58,
                height: 58,
                decoration: cardBox(29),
                child: const Icon(Icons.more_horiz_rounded, color: kInk, size: 32),
              ),
            ),
          ),
        ])),
      ),
      // Lunar Store
      Positioned(left: 64, bottom: 210, child: Text('Lunar Store', style: _t(24, weight: FontWeight.w700))),
      Positioned(
        left: 62,
        bottom: 55,
        child: Row(children: [
          for (final (i, g) in store.indexed) ...[
            Appear(delay: 420 + i * 60, child: _storeCard(g)),
            const SizedBox(width: 11),
          ],
          Tap(
            radius: 16,
            onTap: () => _library(store: true),
            child: Container(
              width: 276,
              height: 136,
              padding: const EdgeInsets.symmetric(horizontal: 30),
              decoration: cardBox(16),
              child: Row(children: [
                const LunarLogo(size: 60),
                const SizedBox(width: 20),
                Expanded(child: Text('Ver loja', style: _t(21, weight: FontWeight.w700))),
                const Icon(Icons.chevron_right_rounded, color: kInkSoft, size: 30),
              ]),
            ),
          ),
        ]),
      ),
      // painéis
      Positioned(
        right: 50,
        bottom: 46,
        child: Appear(delay: 500, child: Column(children: [
          _sidePanel(
            leading: Container(width: 16, height: 16, decoration: const BoxDecoration(color: kOnline, shape: BoxShape.circle)),
            title: 'Amigos online',
            below: Text('${sampleFriends.length} online', style: _t(14, color: kInkSoft)),
            trailing: Row(children: [
              for (final f in sampleFriends)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: CircleAvatar(radius: 19, backgroundColor: const Color(0xff2b2f40), child: Text(f[0], style: _t(16))),
                ),
            ]),
            onTap: () => showLunarMenu(context, 'Amigos online (exemplo)',
                [for (final f in sampleFriends) (Icons.person_rounded, f, null)]),
          ),
          const SizedBox(height: 8),
          ListenableBuilder(
            listenable: Notices.instance,
            builder: (context, _) {
              final n = Notices.instance.unread;
              return _sidePanel(
                leading: const Icon(Icons.notifications_rounded, color: kInk, size: 30),
                title: 'Notificações',
                below: Text(n == 0 ? 'Nenhuma nova' : (n == 1 ? '1 nova' : '$n novas'), style: _t(14, color: kInkSoft)),
                trailing: n == 0
                    ? null
                    : Container(width: 16, height: 16, decoration: const BoxDecoration(color: kAccent, shape: BoxShape.circle)),
                onTap: () => _push(const NoticesScreen()),
              );
            },
          ),
          const SizedBox(height: 8),
          _sidePanel(
            leading: const Icon(Icons.storage_rounded, color: kInk, size: 30),
            title: 'Armazenamento do console',
            below: Row(children: [
              SizedBox(
                width: 140,
                child: LinearProgressIndicator(
                  value: total > 0 ? used / total : 0,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(4),
                  color: kAccent,
                  backgroundColor: const Color(0xff2b2f40),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(child: Text(total > 0 ? '${gb(used)} GB / ${gb(total)} GB' : '-- GB', maxLines: 1, style: _t(14))),
            ]),
            onTap: () {},
          ),
        ])),
      ),
    ];
  }

}

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'gfn/gfn.dart';
import 'screens/home_tab.dart';
import 'screens/library_tab.dart';
import 'screens/login_gate.dart';
import 'screens/settings_tab.dart';
import 'state.dart';
import 'widgets/common.dart';
import 'widgets/device_stats.dart';
import 'widgets/home_wallpaper.dart';
import 'widgets/pad_nav.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Diagnóstico: em vez do quadrado cinza/azul sem explicação, mostra o erro de interface na tela.
  ErrorWidget.builder = (FlutterErrorDetails d) {
    final st = (d.stack?.toString() ?? '').split('\n').take(6).join('\n');
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xff0b102e),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text('Erro na interface:\n${d.exceptionAsString()}\n\n$st',
              maxLines: 14,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xffe5e8f5), fontSize: 11, decoration: TextDecoration.none)),
        ),
      ),
    );
  };
  // Erros assíncronos soltos: registra no logcat (tag flutter) em vez de passarem em branco.
  WidgetsBinding.instance.platformDispatcher.onError = (Object e, StackTrace st) {
    debugPrint('ROODLE erro assíncrono: $e\n$st');
    return true;
  };
  PadMode.init(); // detecta se a pessoa está usando controle ou toque
  // O app é na horizontal, em tela cheia (a barra do topo tem relógio, bateria e rede próprios).
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  final state = AppState();
  await state.load();
  state.refreshCatalog(); // baixa o catálogo do GeForce NOW em segundo plano
  runApp(RoodleApp(state: state));
}

class RoodleApp extends StatelessWidget {
  final AppState state;
  const RoodleApp({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => MaterialApp(
        title: 'Roodle Gaming',
        debugShowCheckedModeBanner: false,
        navigatorKey: padNavKey,
        shortcuts: padShortcuts(), // setas/direcional movem o foco, A confirma, B volta
        actions: padActions(),
        theme: ThemeData(
          focusColor: const Color(0x334fd2ff),
          brightness: Brightness.dark,
          scaffoldBackgroundColor: kBgMid,
          colorScheme: const ColorScheme.dark(primary: kGold, secondary: kGold),
          snackBarTheme: const SnackBarThemeData(
            backgroundColor: Color(0xff141a5a),
            behavior: SnackBarBehavior.floating,
            contentTextStyle: TextStyle(color: kInk),
          ),
        ),
        // Pede o login da NVIDIA ao abrir o app, para os jogos não pedirem depois.
        home: state.loggedIn ? Shell(state: state) : LoginGate(state: state),
      ),
    );
  }
}

/// Casca do app: papel de parede, a aba aberta e a barra do topo por cima.
class Shell extends StatelessWidget {
  final AppState state;
  const Shell({super.key, required this.state});

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.gameButtonLeft1) {
      state.setTab(state.tab > 0 ? state.tab - 1 : 0);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.gameButtonRight1) {
      state.setTab(state.tab < 3 ? state.tab + 1 : 3);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.gameButtonB && state.tab != 0) {
      state.setTab(0); // B volta para o Início
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.gameButtonX && state.tab == 0) {
      state.setTab(2); // X abre a Loja (busca)
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final k = mq.size.height / 941.0;
    final Widget body;
    switch (state.tab) {
      case 1:
        body = LibraryTab(state: state);
        break;
      case 2:
        body = LibraryTab(state: state, store: true);
        break;
      case 3:
        body = SettingsTab(state: state);
        break;
      default:
        body = HomeTab(state: state);
    }
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Focus(
        canRequestFocus: false, // só escuta as teclas; o foco fica nos itens de cada tela
        onKeyEvent: _key,
        child: Stack(children: [
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              child: state.tab == 0
                  ? const HomeWallpaper(key: ValueKey('home-wallpaper')) // arte com o cabelo ao vento
                  : const GlassBackground(key: ValueKey('bg')),
            ),
          ),
          Positioned.fill(
            child: state.tab == 0
                ? body
                : Padding(padding: EdgeInsets.only(top: mq.padding.top + 120 * k), child: body),
          ),
          Positioned(left: 0, right: 0, top: 0, child: TopNav(state: state)),
        ]),
      ),
    );
  }
}

/// Barra do topo: estatísticas do aparelho, abas em pílula, bluetooth / rede / bateria, hora.
class TopNav extends StatefulWidget {
  final AppState state;
  const TopNav({super.key, required this.state});
  @override
  State<TopNav> createState() => _TopNavState();
}

class _TopNavState extends State<TopNav> {
  Timer? _timer;
  DateTime _now = DateTime.now();
  Map<String, dynamic> _st = const {'bt': true, 'net': 'wifi', 'battery': 100, 'charging': false};

  @override
  void initState() {
    super.initState();
    Gfn.init();
    _poll();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (mounted) setState(() => _now = DateTime.now());
    try {
      final st = await Gfn.deviceStatus();
      if (mounted && st.isNotEmpty) setState(() => _st = {..._st, ...st});
    } catch (_) {}
  }

  IconData _batteryIcon() {
    if (_st['charging'] == true) return Icons.battery_charging_full;
    final l = (_st['battery'] as num?)?.toInt() ?? 100;
    if (l < 0) return Icons.battery_full;
    if (l >= 90) return Icons.battery_full;
    if (l >= 75) return Icons.battery_6_bar;
    if (l >= 60) return Icons.battery_5_bar;
    if (l >= 45) return Icons.battery_4_bar;
    if (l >= 30) return Icons.battery_3_bar;
    if (l >= 15) return Icons.battery_2_bar;
    return Icons.battery_alert;
  }

  IconData _netIcon() {
    switch (_st['net']) {
      case 'mobile':
        return Icons.signal_cellular_alt;
      case 'none':
        return Icons.wifi_off;
      default:
        return Icons.wifi;
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final k = mq.size.height / 941.0;
    double d(double px) => px * k;
    final s = widget.state;
    final time =
        '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}';
    final tabs = <(IconData, String)>[
      (Icons.home_rounded, 'INÍCIO'),
      (Icons.menu_book_outlined, 'BIBLIOTECA (${s.libraryCount})'),
      (Icons.shopping_bag_outlined, 'LOJA'),
      (Icons.settings, 'CONFIGURAÇÕES'),
    ];

    Widget tab(int i) {
      final on = s.tab == i;
      final col = on ? Colors.white : const Color(0xffc3caf5);
      void pick() {
        if (i == 1) s.chip = 0;
        s.setTab(i);
      }

      return PadFocus(
        radius: d(39),
        onActivate: pick,
        child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          FocusManager.instance.primaryFocus?.unfocus();
          pick();
        },
        child: Container(
          height: d(78),
          padding: EdgeInsets.symmetric(horizontal: d(38)),
          decoration: BoxDecoration(
            gradient: on ? const LinearGradient(colors: [kBlue, kViolet]) : null,
            borderRadius: BorderRadius.circular(d(39)),
            boxShadow: on ? const [BoxShadow(color: Color(0x802f4bff), blurRadius: 16, offset: Offset(0, 4))] : null,
          ),
          child: Stack(alignment: Alignment.center, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(tabs[i].$1, color: col, size: ic(35, k)),
              SizedBox(width: d(14) < 5 ? 5 : d(14)),
              Text(tabs[i].$2,
                  style: TextStyle(
                      color: col,
                      fontSize: ft(22, k),
                      fontWeight: on ? FontWeight.w700 : FontWeight.w600,
                      letterSpacing: 0.3)),
            ]),
          ]),
        ),
      ));
    }

    Widget sep(int i) {
      final hide = s.tab == i || s.tab == i + 1;
      return Container(
        width: 1,
        height: d(36),
        color: hide ? Colors.transparent : const Color(0x33b4c2ff),
      );
    }

    const iconCol = Color(0xffe5e8f5);
    return Padding(
      padding: EdgeInsets.fromLTRB(
          mq.padding.left + d(46), mq.padding.top + d(25), mq.padding.right + d(47), 0),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        DeviceStatsChips(k: k, netIcon: _netIcon()), // GPU, CPU e rede em tempo real
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: d(36)),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: const Alignment(-0.2, 0),
              child: Container(
          height: d(78),
          decoration: BoxDecoration(
            color: const Color(0xb30a1040),
            borderRadius: BorderRadius.circular(d(39)),
            border: Border.all(color: kRim, width: 1),
            boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 18, offset: Offset(0, 6))],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < tabs.length; i++) ...[
              tab(i),
              if (i < tabs.length - 1) sep(i),
            ],
          ]),
        ),
            ),
          ),
        ),
        if (_st['bt'] != false) ...[
          Icon(Icons.bluetooth, color: iconCol, size: ic(37, k)),
          SizedBox(width: d(26)),
        ],
        Icon(_netIcon(), color: iconCol, size: ic(39, k)),
        SizedBox(width: d(24)),
        Icon(_batteryIcon(), color: iconCol, size: ic(44, k)),
        SizedBox(width: d(22)),
        Container(width: 1, height: d(38), color: const Color(0x33b4c2ff)),
        SizedBox(width: d(22)),
        Text(time, style: TextStyle(color: kInk, fontSize: ft(25, k), fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

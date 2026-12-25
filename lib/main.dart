import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'data/notices.dart';
import 'screens/home_screen.dart';
import 'screens/login_gate.dart';
import 'screens/notices_screen.dart';
import 'state.dart';
import 'theme.dart';
import 'ui/notice_toast.dart';
import 'widgets/pad_nav.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Diagnóstico: em vez do quadrado cinza/azul sem explicação, mostra o erro de interface na tela.
  ErrorWidget.builder = (FlutterErrorDetails d) {
    final st = (d.stack?.toString() ?? '').split('\n').take(6).join('\n');
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: kBg,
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
    debugPrint('LUNAR erro assíncrono: $e\n$st');
    return true;
  };
  PadMode.init(); // detecta se a pessoa está usando controle ou toque
  // O app é na horizontal, em tela cheia (a tela principal tem o próprio relógio).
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
  Notices.instance.start(); // sem await: não atrasa a abertura
  state.onSessionLost = () => padNavKey.currentState?.popUntil((r) => r.isFirst);
  // ao voltar para o app, confere o login (e a biblioteca, se já passou 1 h)
  AppLifecycleListener(onResume: () {
    state.checkSession();
    state.refreshCatalog();
  });
  runApp(LunarApp(state: state));
}

class LunarApp extends StatelessWidget {
  final AppState state;
  const LunarApp({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => MaterialApp(
        title: 'Lunar',
        debugShowCheckedModeBanner: false,
        navigatorKey: padNavKey,
        shortcuts: padShortcuts(), // setas movem o foco, Enter/A confirma, Esc/B volta
        actions: padActions(),
        theme: lunarTheme(),
        // Card de notificação por cima de qualquer tela.
        builder: (context, child) => Stack(children: [
          child!,
          Positioned.fill(
            child: NoticeToast(
              onOpen: () => padNavKey.currentState?.push(MaterialPageRoute(builder: (_) => const NoticesScreen())),
            ),
          ),
        ]),
        // Pede o login da NVIDIA ao abrir o app, para os jogos não pedirem depois.
        home: state.loggedIn ? HomeScreen(state: state) : LoginGate(state: state),
      ),
    );
  }
}

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../gfn/gfn.dart';
import '../models.dart';
import '../state.dart';
import '../data/notices.dart';
import '../theme.dart';
import '../widgets/loading_overlay.dart';
import '../widgets/controller_pad.dart';
import '../widgets/pad_nav.dart';

const _kViewType = 'ryzen/gfn_view';

/// Jogo rodando pelo GeForce NOW: sessão e WebRTC no motor Kotlin; o vídeo é uma view nativa
/// (com nitidez adaptativa). Teclado, mouse e controle físicos vão direto ao servidor.
class GfnPlayer extends StatefulWidget {
  final CloudItem item;
  final AppState state;
  const GfnPlayer({super.key, required this.item, required this.state});
  @override
  State<GfnPlayer> createState() => _GfnPlayerState();
}

class _GfnPlayerState extends State<GfnPlayer> {
  final DateTime _t0 = DateTime.now();
  StreamSubscription<GfnEvent>? _sub;
  StreamSubscription<void>? _menuSub;
  StreamSubscription<bool>? _pipSub;
  MethodChannel? _viewCh;

  String _status = 'Verificando sua conta…';
  String? _queue;
  String? _diag; // linha de diagnóstico da sessão (status, fila, etapa)
  String? _error;
  bool _connected = false;
  final Stopwatch _playing = Stopwatch(); // tempo com o jogo conectado
  bool _menu = false;
  bool _showStats = false;
  bool _padEdit = false; // editor de HUD do controle na tela
  bool _pip = false; // jogo na janela flutuante: só o vídeo, sem controles
  int _sel = 0;
  final ScrollController _menuScroll = ScrollController();
  final List<GlobalKey> _rowKeys = List.generate(8, (_) => GlobalKey());
  Map<String, dynamic> _stats = const {};

  AppState get _s => widget.state;


  @override
  void initState() {
    super.initState();
    _s.markPlayed(widget.item);
    Notices.instance.inGame = true;
    SystemChrome.setPreferredOrientations(_s.gameOrientations);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable();
    Gfn.init();
    _sub = Gfn.events.listen(_onEvent);
    _menuSub = Gfn.menu.listen((_) => mounted ? _setMenu(!_menu) : null);
    _pipSub = Gfn.pip.listen((v) {
      if (mounted) setState(() => _pip = v);
    });
    Gfn.start(_s.sessionArgs(widget.item)).catchError((e) => _fail(e));
  }

  @override
  void dispose() {
    if (_playing.elapsed > Duration.zero) _s.addSession(widget.item, _playing.elapsed);
    Notices.instance.inGame = false;
    _sub?.cancel();
    _menuSub?.cancel();
    _pipSub?.cancel();
    _menuScroll.dispose();
    Gfn.stop().catchError((_) {});
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations(
        [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    super.dispose();
  }

  void _fail(Object e) {
    if (!mounted) return;
    final m = e.toString().replaceFirst('PlatformException', '').trim();
    setState(() => _error = m);
  }

  void _onEvent(GfnEvent ev) {
    if (!mounted) return;
    final d = ev.data;
    switch (ev.name) {
      case 'stage':
        const names = {
          'auth': 'Verificando sua conta…',
          'region': 'Procurando o melhor servidor…',
          'session': 'Reservando um servidor…',
          'queue': 'Na fila…',
          'signaling': 'Conectando ao servidor…',
          'webrtc': 'Negociando a conexão…',
          'ice': 'Abrindo o vídeo…',
          'connected': 'Conectado',
        };
        setState(() => _status = names[d['stage']] ?? _status);
        break;
      case 'region':
        final ping = (d['ping'] as num?)?.toInt() ?? -1;
        final q = (d['queue'] as num?)?.toInt() ?? -1;
        setState(() => _status = 'Servidor ${d['name']}'
            '${ping >= 0 ? ' · $ping ms' : ''}${q > 0 ? ' · fila $q' : ''}');
        break;
      case 'poll':
        setState(() => _diag = 'Sessão: status ${d['status']} · fila ${d['queue']} · etapa ${d['step']} · '
            'sinalização ${d['signal'] == true ? 'ok' : 'aguardando'}');
        break;
      case 'queue':
        final pos = (d['position'] as num?)?.toInt() ?? 0;
        setState(() => _queue = pos > 0 ? 'Na fila · posição $pos' : 'Alocando o servidor…');
        break;
      case 'state':
        final st = (d['state'] ?? '').toString();
        if (st == 'connected') {
          _playing.start();
          setState(() {
            _connected = true;
            _queue = null;
          });
        } else if (st == 'closed') {
          _playing.stop();
          setState(() => _error = _connected
              ? 'A conexão com o jogo foi encerrada.'
              : 'O servidor encerrou a conexão (${d['message'] ?? ''}).');
        }
        break;
      case 'error':
        setState(() => _error = (d['message'] ?? 'Erro ao iniciar o jogo').toString());
        break;
      case 'stats':
        if (_showStats) setState(() => _stats = d);
        break;
    }
  }

  // ---------- menu (Home do controle, Select+Start, botão ☰ ou Voltar) ----------

  void _setMenu(bool v) {
    setState(() {
      _menu = v;
      _sel = 0;
    });
    if (v && _menuScroll.hasClients) _menuScroll.jumpTo(0);
    Gfn.keysGate(!v).catchError((_) {});
  }

  List<_MenuEntry> _items() {
    const sharpNames = ['Desligada', 'Leve', 'Média', 'Forte'];
    return [
      _MenuEntry(Icons.play_arrow_rounded, 'Continuar', () => _setMenu(false), primary: true),
      _MenuEntry(Icons.sports_esports_rounded, 'Controle na tela', () => _s.setVpad(!_s.vpad),
          section: 'CONTROLES', on: _s.vpad),
      _MenuEntry(Icons.open_with_rounded, 'Editar HUD', () {
        _s.setVpad(true);
        _setMenu(false);
        setState(() => _padEdit = true);
        Gfn.keysGate(false).catchError((_) {});
      }, hint: 'Mover os botões', chevron: true),
      _MenuEntry(Icons.touch_app_rounded, 'Toque como mouse', () => _s.setTouchMouse(!_s.touchMouse),
          on: _s.touchMouse),
      _MenuEntry(Icons.mouse_rounded, 'Sensibilidade do mouse', () {
        _s.cycleSens();
        Gfn.setSens(_s.mouseSens / 6.0).catchError((_) {});
      }, value: '${_s.mouseSens.toStringAsFixed(0)}x'),
      _MenuEntry(Icons.fit_screen_rounded, 'Esticar tela', () {
        _s.setFill(!_s.fill);
        _viewCh?.invokeMethod('fill', _s.fill).catchError((_) => null);
      }, section: 'IMAGEM', on: _s.fill),
      _MenuEntry(Icons.auto_awesome_rounded, 'Nitidez', () {
        _s.cycleSharp();
        _viewCh?.invokeMethod('sharp', _s.sharp).catchError((_) => null);
      }, value: sharpNames[_s.sharp]),
      _MenuEntry(Icons.speed_rounded, 'Estatísticas', () => setState(() => _showStats = !_showStats),
          on: _showStats),
      _MenuEntry(Icons.logout_rounded, 'Sair e voltar', () => Navigator.of(context).pop(), danger: true),
    ];
  }

  void _endPadEdit() {
    setState(() => _padEdit = false);
    Gfn.keysGate(true).catchError((_) {});
  }

  void _revealSel() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _sel >= _rowKeys.length) return;
      final ctx = _rowKeys[_sel].currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx,
            duration: const Duration(milliseconds: 160), alignment: 0.5, curve: Curves.easeOut);
      }
    });
  }

  KeyEventResult _menuKey(FocusNode node, KeyEvent e) {
    if (!_menu || e is! KeyDownEvent) return KeyEventResult.ignored;
    final items = _items();
    final count = items.length;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown) {
      setState(() => _sel = (_sel + 1) % count);
      _revealSel();
    } else if (k == LogicalKeyboardKey.arrowUp) {
      setState(() => _sel = (_sel - 1 + count) % count);
      _revealSel();
    } else if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.gameButtonA) {
      items[_sel].onTap();
      setState(() {});
    } else if (k == LogicalKeyboardKey.gameButtonB || k == LogicalKeyboardKey.escape) {
      _setMenu(false);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // ---------- tela ----------

  Widget _video() {
    final params = <String, dynamic>{'sharp': _s.sharp, 'fill': _s.fill};
    return PlatformViewLink(
      viewType: _kViewType,
      surfaceFactory: (context, controller) => AndroidViewSurface(
        controller: controller as AndroidViewController,
        gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
        hitTestBehavior: PlatformViewHitTestBehavior.transparent,
      ),
      onCreatePlatformView: (p) {
        return PlatformViewsService.initExpensiveAndroidView(
          id: p.id,
          viewType: _kViewType,
          layoutDirection: TextDirection.ltr,
          creationParams: params,
          creationParamsCodec: const StandardMessageCodec(),
          onFocus: () => p.onFocusChanged(true),
        )
          ..addOnPlatformViewCreatedListener((id) {
            p.onPlatformViewCreated(id);
            _viewCh = MethodChannel('ryzen/gfn_view_$id');
          })
          ..create();
      },
    );
  }

  Widget _touchMouse() {
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onPanUpdate: (d) => Gfn.mouseMove((d.delta.dx * 1.6).round(), (d.delta.dy * 1.6).round()).catchError((_) {}),
        onTap: () async {
          await Gfn.mouseButton(1, true);
          await Gfn.mouseButton(1, false);
        },
        onLongPress: () async {
          await Gfn.mouseButton(3, true);
          await Gfn.mouseButton(3, false);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = _connected;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          if (_padEdit) {
            _endPadEdit();
          } else {
            _setMenu(!_menu);
          }
        }
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: _menuKey,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(children: [
            Positioned.fill(child: _video()),
            if (ready && !_pip && !_menu && _s.touchMouse && !_padEdit) _touchMouse(),
            if (ready && !_pip && !_menu && _s.vpad)
              Positioned.fill(child: ControllerPad(state: _s, editing: _padEdit, onDone: _endPadEdit)),
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 450),
                child: ready && _error == null
                    ? const SizedBox.shrink()
                    : LoadingOverlay(
                        key: const ValueKey('loading'),
                        item: widget.item,
                        status: _error != null
                            ? 'Não foi possível abrir o jogo'
                            : _queue != null
                                ? 'Na fila…'
                                : _status,
                        progress: null,
                        startedAt: _t0,
                        queueText: _error == null ? [_queue, _diag].whereType<String>().join('\n') : null,
                        errorText: _error,
                      ),
              ),
            ),
            if (_showStats && ready && !_pip) _statsBox(),
            if (!_pip)
              Positioned(
              top: 6,
              left: 6,
              child: SafeArea(
                child: GestureDetector(
                  onTap: () => _setMenu(!_menu),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: const BoxDecoration(color: Color(0x66000000), shape: BoxShape.circle),
                    child: const Icon(Icons.menu, color: Colors.white70, size: 20),
                  ),
                ),
              ),
            ),
            if (!_pip) _menuOverlay(),
          ]),
        ),
      ),
    );
  }

  Widget _statsBox() {
    final s = _stats;
    final lines = <String>[
      if (s['w'] != null) '${s['w']}x${s['h']} @ ${s['fps'] ?? '-'} fps',
      if (s['kbps'] != null) '${((s['kbps'] as num) / 1000).toStringAsFixed(1)} Mbps',
      if (s['rttMs'] != null) 'ping ${s['rttMs']} ms',
      if (s['lost'] != null) 'perdidos ${s['lost']}',
    ];
    return Positioned(
      top: 8,
      right: 12,
      child: SafeArea(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(10)),
          child: Text(lines.join('\n'),
              textAlign: TextAlign.right, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
        ),
      ),
    );
  }

  Widget _menuOverlay() {
    final items = _items();
    final pad = MediaQuery.of(context).padding;
    final w = (MediaQuery.of(context).size.width * 0.40).clamp(300.0, 380.0).toDouble();
    final open = _menu;

    Widget row(int i) {
      final e = items[i];
      return _MenuRow(
        key: i < _rowKeys.length ? _rowKeys[i] : null,
        entry: e,
        selected: i == _sel,
        onDown: () => setState(() => _sel = i),
        onTap: () {
          e.onTap();
          setState(() {});
        },
      );
    }

    final list = <Widget>[];
    for (var i = 0; i < items.length - 1; i++) {
      final e = items[i];
      if (e.section != null) {
        list.add(Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 6),
          child: Text(e.section!,
              style: const TextStyle(
                  color: kInkSoft, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.4)),
        ));
      }
      list.add(row(i));
      list.add(const SizedBox(height: 4));
    }

    final panel = Container(
      width: w + pad.left,
      decoration: BoxDecoration(
        color: const Color(0xf211131c),
        borderRadius: const BorderRadius.horizontal(right: Radius.circular(28)),
        border: Border.all(color: kRim, width: 1),
        boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 32, offset: Offset(10, 0))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad.left + 14, math.max(pad.top, 10.0) + 6, 14, math.max(pad.bottom, 10.0) + 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // cabeçalho: jogo em andamento + fechar
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 0, 6),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(widget.item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: kInk, fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: 0.2)),
                    const SizedBox(height: 2),
                    const Text('Menu do jogo', style: TextStyle(color: kInkSoft, fontSize: 12)),
                  ]),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _setMenu(false),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(color: Color(0x14ffffff), shape: BoxShape.circle),
                    child: const Icon(Icons.close_rounded, color: kInkSoft, size: 19),
                  ),
                ),
              ]),
            ),
            Expanded(
              child: ListView(
                controller: _menuScroll,
                padding: EdgeInsets.zero,
                physics: const ClampingScrollPhysics(),
                children: list,
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Divider(height: 1, thickness: 1, color: kRim),
            ),
            row(items.length - 1),
          ]),
        ),
      ),
    );

    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !open,
        child: Stack(children: [
          // fundo escurecido; toque fora fecha o menu
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _setMenu(false),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 220),
                opacity: open ? 1 : 0,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [Color(0xb3000000), Color(0x33000000)]),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              offset: open ? Offset.zero : const Offset(-1.05, 0),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: open ? 1 : 0,
                child: panel,
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Uma opção do menu lateral.
class _MenuEntry {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? section; // título do grupo (aparece acima desta linha)
  final String? hint; // linha pequena abaixo do nome
  final String? value; // valor à direita (ex.: 6x, Média)
  final bool? on; // se não for nulo, mostra um interruptor
  final bool chevron; // seta à direita (abre outra tela)
  final bool primary; // botão de destaque
  final bool danger; // ação de saída
  const _MenuEntry(this.icon, this.label, this.onTap,
      {this.section, this.hint, this.value, this.on, this.chevron = false, this.primary = false, this.danger = false});
}

class _MenuRow extends StatelessWidget {
  final _MenuEntry entry;
  final bool selected;
  final VoidCallback onDown;
  final VoidCallback onTap;
  const _MenuRow({super.key, required this.entry, required this.selected, required this.onDown, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final e = entry;
    if (e.primary) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => onDown(),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: 48,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? Colors.white : Colors.transparent, width: 2),
            boxShadow: selected ? const [BoxShadow(color: Color(0x88ffffff), blurRadius: 18)] : null,
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(e.icon, color: Colors.black, size: 24),
            const SizedBox(width: 8),
            Text(e.label, style: const TextStyle(color: Colors.black, fontSize: 15.5, fontWeight: FontWeight.w700)),
          ]),
        ),
      );
    }

    const red = Color(0xffff8a95);
    final accent = e.danger ? red : kAccent;
    final iconCol = selected ? accent : (e.danger ? red : kInkSoft);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => onDown(),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        constraints: const BoxConstraints(minHeight: 46),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? accent.withAlpha(31) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? accent.withAlpha(115) : Colors.transparent, width: 1.2),
        ),
        child: Row(children: [
          Icon(e.icon, color: iconCol, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(e.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: e.danger ? red : (selected ? kInk : const Color(0xffdadce4)),
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500)),
              if (e.hint != null)
                Text(e.hint!, style: const TextStyle(color: kInkSoft, fontSize: 11.5, height: 1.2)),
            ]),
          ),
          if (e.on != null) _MiniSwitch(on: e.on!),
          if (e.value != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: const Color(0x260a84ff), borderRadius: BorderRadius.circular(10)),
              child: Text(e.value!, style: const TextStyle(color: kAccent, fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
          if (e.chevron) const Icon(Icons.chevron_right_rounded, color: kInkSoft, size: 22),
        ]),
      ),
    );
  }
}

class _MiniSwitch extends StatelessWidget {
  final bool on;
  const _MiniSwitch({required this.on});
  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 38,
      height: 22,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: on ? kAccent : const Color(0xff2b2f40),
        borderRadius: BorderRadius.circular(11),
      ),
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        alignment: on ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(color: on ? Colors.white : kInkSoft, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

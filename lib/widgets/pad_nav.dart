import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state.dart';

const Color _ringCol = Colors.white;

/// Chave do navegador principal: o botão B do controle usa para voltar.
final GlobalKey<NavigatorState> padNavKey = GlobalKey<NavigatorState>();

/// Intenção "voltar" (botão B do controle).
class PadBackIntent extends Intent {
  const PadBackIntent();
}

/// Atalhos do app: os padrões do Flutter (setas, Enter, Tab) + A confirma e B volta.
Map<ShortcutActivator, Intent> padShortcuts() => {
      ...WidgetsApp.defaultShortcuts,
      const SingleActivator(LogicalKeyboardKey.gameButtonA): const ActivateIntent(),
      const SingleActivator(LogicalKeyboardKey.gameButtonB): const PadBackIntent(),
      const SingleActivator(LogicalKeyboardKey.escape): const PadBackIntent(),
    };

Map<Type, Action<Intent>> padActions() => {
      ...WidgetsApp.defaultActions,
      PadBackIntent: CallbackAction<PadBackIntent>(onInvoke: (_) {
        padNavKey.currentState?.maybePop();
        return null;
      }),
    };

/// Modo de navegação: ligado quando a pessoa usa controle/teclado (mostra o anel de foco),
/// desligado quando toca na tela. A primeira tecla só revela o foco, sem mover (como nos consoles).
class PadMode {
  PadMode._();
  static final ValueNotifier<bool> on = ValueNotifier<bool>(false);
  static bool reveal = false;
  static bool _started = false;

  static bool _isMove(LogicalKeyboardKey k) =>
      k == LogicalKeyboardKey.arrowUp ||
      k == LogicalKeyboardKey.arrowDown ||
      k == LogicalKeyboardKey.arrowLeft ||
      k == LogicalKeyboardKey.arrowRight;

  static bool _isAct(LogicalKeyboardKey k) =>
      k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.gameButtonA;

  static bool _isPad(LogicalKeyboardKey k) =>
      _isMove(k) ||
      k == LogicalKeyboardKey.tab ||
      _isAct(k) ||
      k == LogicalKeyboardKey.gameButtonB ||
      k == LogicalKeyboardKey.gameButtonX ||
      k == LogicalKeyboardKey.gameButtonY ||
      k == LogicalKeyboardKey.gameButtonLeft1 ||
      k == LogicalKeyboardKey.gameButtonRight1;

  static void init() {
    if (_started) return;
    _started = true;
    HardwareKeyboard.instance.addHandler((KeyEvent e) {
      if (e is KeyDownEvent && _isPad(e.logicalKey) && !on.value) {
        on.value = true;
        if (_isMove(e.logicalKey) || _isAct(e.logicalKey)) {
          reveal = true;
          scheduleMicrotask(() => reveal = false);
        }
      }
      return false;
    });
    GestureBinding.instance.pointerRouter.addGlobalRoute((PointerEvent e) {
      if (e is PointerDownEvent && on.value) on.value = false;
    });
  }
}

/// Deixa qualquer elemento navegável pelo controle: foco com anel, A confirma, Y/X opcionais
/// e rola a tela até o elemento focado.
class PadFocus extends StatefulWidget {
  final Widget? child;
  final Widget Function(BuildContext context, bool focused)? builder;
  final VoidCallback? onActivate; // A / Enter
  final VoidCallback? onX;
  final VoidCallback? onY;
  final ValueChanged<bool>? onFocusChange;
  final ValueChanged<bool>? onHover; // mouse por cima
  final bool autofocus;
  final bool ring;
  final double radius;
  final FocusNode? focusNode;

  const PadFocus({
    super.key,
    this.child,
    this.builder,
    this.onActivate,
    this.onX,
    this.onY,
    this.onFocusChange,
    this.onHover,
    this.autofocus = false,
    this.ring = true,
    this.radius = 16,
    this.focusNode,
  }) : assert(child != null || builder != null);

  @override
  State<PadFocus> createState() => _PadFocusState();
}

class _PadFocusState extends State<PadFocus> {
  bool _focused = false;
  bool _hover = false;

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final move = k == LogicalKeyboardKey.arrowUp ||
        k == LogicalKeyboardKey.arrowDown ||
        k == LogicalKeyboardKey.arrowLeft ||
        k == LogicalKeyboardKey.arrowRight;
    final act = k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.gameButtonA;
    if (PadMode.reveal && (move || act)) return KeyEventResult.handled; // só mostra o foco
    if (act && widget.onActivate != null) {
      widget.onActivate!();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.gameButtonY && widget.onY != null) {
      widget.onY!();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.gameButtonX && widget.onX != null) {
      widget.onX!();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onKeyEvent: _key,
      onFocusChange: (f) {
        if (mounted) setState(() => _focused = f);
        widget.onFocusChange?.call(f);
        if (f) _reveal();
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) {
          setState(() => _hover = true);
          widget.onHover?.call(true);
        },
        onExit: (_) {
          setState(() => _hover = false);
          widget.onHover?.call(false);
        },
        child: ValueListenableBuilder<bool>(
        valueListenable: PadMode.on,
        builder: (context, on, _) {
          final show = (_focused && on) || _hover;
          final inner = widget.builder != null ? widget.builder!(context, show) : widget.child!;
          if (!widget.ring) return inner;
          return AnimatedScale(
              scale: show ? 1.04 : 1,
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOut,
              child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              boxShadow: show ? const [BoxShadow(color: Color(0x88ffffff), blurRadius: 18)] : const [],
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              border: Border.all(color: show ? _ringCol : Colors.transparent, width: 2.4),
            ),
            child: inner,
          ));
        },
      ),
    ));
  }
}

// ---------------------------------------------------------------------------------------------
// Cartões de ajuda temporários ("dicas") que aparecem no primeiro contato.
// ---------------------------------------------------------------------------------------------

class PadTip {
  final String title;
  final List<(String, String)> hints; // (botão, o que faz)
  const PadTip(this.title, this.hints);
}

/// Mostra uma sequência de cartões pequenos, um de cada vez, só na primeira vez ([id] fica salvo).
/// Tocar no cartão passa para o próximo; o X fecha todos. Precisa estar dentro de um Stack.
class TipOverlay extends StatefulWidget {
  final AppState state;
  final String id;
  final List<PadTip> tips;
  final Duration delay;
  final Duration each;
  final Alignment alignment;
  final EdgeInsets margin;
  const TipOverlay({
    super.key,
    required this.state,
    required this.id,
    required this.tips,
    this.delay = const Duration(milliseconds: 1200),
    this.each = const Duration(seconds: 7),
    this.alignment = Alignment.topCenter,
    this.margin = const EdgeInsets.all(16),
  });

  @override
  State<TipOverlay> createState() => _TipOverlayState();
}

class _TipOverlayState extends State<TipOverlay> {
  int _i = -1;
  bool _done = false;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    if (widget.state.tipSeen(widget.id)) {
      _done = true;
    } else {
      _t = Timer(widget.delay, () => _show(0));
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _show(int i) {
    _t?.cancel();
    if (!mounted) return;
    if (i >= widget.tips.length) {
      _finish();
      return;
    }
    setState(() => _i = i);
    _t = Timer(widget.each, () => _show(i + 1));
  }

  void _finish() {
    _t?.cancel();
    widget.state.markTip(widget.id);
    if (mounted) {
      setState(() {
        _i = -1;
        _done = true;
      });
    }
  }

  Widget _glyph(String g) => Container(
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        padding: const EdgeInsets.symmetric(horizontal: 7),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: const Color(0xfff3f2f6), borderRadius: BorderRadius.circular(12)),
        child: Text(g,
            style: const TextStyle(color: Color(0xff05060a), fontSize: 11, fontWeight: FontWeight.w800)),
      );

  Widget _card(int i) {
    final t = widget.tips[i];
    return Material(
      key: ValueKey(i),
      type: MaterialType.transparency,
      child: GestureDetector(
        onTap: () => _show(i + 1),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 560),
          padding: const EdgeInsets.fromLTRB(14, 8, 6, 10),
          decoration: BoxDecoration(
            color: const Color(0xf211131c),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0x33ffffff)),
            boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 18, offset: Offset(0, 6))],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.tips_and_updates_outlined, size: 16, color: _ringCol),
              const SizedBox(width: 6),
              Flexible(
                child: Text(t.title,
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 10),
              Text('${i + 1}/${widget.tips.length}',
                  style: const TextStyle(color: Color(0xffa3a7b5), fontSize: 11)),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _finish,
                child: const Padding(
                  padding: EdgeInsets.all(6),
                  child: Icon(Icons.close, size: 16, color: Color(0xffa3a7b5)),
                ),
              ),
            ]),
            const SizedBox(height: 4),
            Wrap(spacing: 16, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final h in t.hints)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  _glyph(h.$1),
                  const SizedBox(width: 7),
                  Text(h.$2, style: const TextStyle(color: Color(0xffe5e8f5), fontSize: 12.5)),
                ]),
            ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return const SizedBox.shrink();
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: _i < 0,
        child: Align(
          alignment: widget.alignment,
          child: Padding(
            padding: widget.margin,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(begin: const Offset(0, -0.15), end: Offset.zero).animate(anim),
                  child: child,
                ),
              ),
              child: _i < 0 ? const SizedBox.shrink(key: ValueKey(-1)) : _card(_i),
            ),
          ),
        ),
      ),
    );
  }
}

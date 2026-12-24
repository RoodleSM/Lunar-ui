import 'package:flutter/material.dart';

/// Entrada suave: aparece subindo um pouco, depois de [delay] milissegundos.
class Appear extends StatelessWidget {
  final int delay;
  final Widget child;
  const Appear({super.key, this.delay = 0, required this.child});

  @override
  Widget build(BuildContext context) {
    final total = delay + 420;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (_, t, c) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 28 * (1 - t)), child: c),
      ),
    );
  }
}

/// Afunda um pouco enquanto o dedo (ou o mouse) está apertando.
class PressScale extends StatefulWidget {
  final Widget child;
  const PressScale({super.key, required this.child});
  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool v) {
    if (mounted && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down ? 0.93 : 1,
          duration: const Duration(milliseconds: 130),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      );
}

/// Troca de tela com esmaecer e leve aproximação.
class LunarTransitions extends PageTransitionsBuilder {
  const LunarTransitions();
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    final a = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: Tween<double>(begin: 0.94, end: 1).animate(a), child: child),
    );
  }
}

/// Janela que "salta" na tela.
Future<T?> showLunarDialog<T>({required BuildContext context, required WidgetBuilder builder}) =>
    showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fechar',
      barrierColor: const Color(0xaa000000),
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (ctx, _, __) => SafeArea(child: builder(ctx)),
      transitionBuilder: (_, animation, __, child) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.85, end: 1)
              .animate(CurvedAnimation(parent: animation, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn)),
          child: child,
        ),
      ),
    );

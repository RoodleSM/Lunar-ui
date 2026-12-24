import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'motion.dart';
import '../theme.dart';
import '../widgets/pad_nav.dart';

/// Elemento clicável: toque/mouse e teclado/controle, com brilho branco quando focado.
class Tap extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onLongPress; // também é o botão Y do controle
  final ValueChanged<bool>? onHighlight; // ganhou foco ou o mouse passou por cima
  final double radius;
  final bool autofocus;
  final bool ring;
  const Tap({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.onHighlight,
    this.radius = 14,
    this.autofocus = false,
    this.ring = true,
  });

  void _tap() {
    HapticFeedback.selectionClick();
    onTap();
  }

  @override
  Widget build(BuildContext context) => PressScale(
          child: PadFocus(
        radius: radius,
        autofocus: autofocus,
        ring: ring,
        onActivate: _tap,
        onY: onLongPress,
        onFocusChange: onHighlight,
        onHover: onHighlight,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _tap,
          onLongPress: onLongPress,
          child: child,
        ),
      ));
}

BoxDecoration cardBox([double radius = 18]) => BoxDecoration(
      color: kCard,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: kRim),
    );

class LunarPanel extends StatelessWidget {
  final Widget? child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  const LunarPanel({super.key, this.child, this.radius = 18, this.padding});
  @override
  Widget build(BuildContext context) => Container(padding: padding, decoration: cardBox(radius), child: child);
}

/// Botão em pílula: o principal é branco com texto preto.
class LunarButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final bool primary;
  final bool autofocus;
  const LunarButton(
      {super.key, required this.label, required this.onTap, this.icon, this.primary = false, this.autofocus = false});

  @override
  Widget build(BuildContext context) {
    final fg = primary ? Colors.black : kInk;
    return Tap(
      radius: 30,
      autofocus: autofocus,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        decoration: BoxDecoration(
          color: primary ? Colors.white : kCard,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: primary ? Colors.white : kRim),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
          if (icon != null) ...[Icon(icon, color: fg, size: 18), const SizedBox(width: 8)],
          Flexible(
            child: Text(label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: fg, fontSize: 14, fontWeight: FontWeight.w700)),
          ),
        ]),
      ),
    );
  }
}

/// A lua com nuvens (assets/img/wallpaper.png), posicionada como no desenho de 1672 x 941.
class LunarWallpaper extends StatefulWidget {
  final double dim; // 0 = sem escurecer
  const LunarWallpaper({super.key, this.dim = 0});
  @override
  State<LunarWallpaper> createState() => _LunarWallpaperState();
}

class _LunarWallpaperState extends State<LunarWallpaper> with SingleTickerProviderStateMixin {
  late final AnimationController _drift =
      AnimationController(vsync: this, duration: const Duration(seconds: 18))..repeat(reverse: true);

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dim = widget.dim;
    final still = MediaQuery.of(context).disableAnimations;
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth, h = box.maxHeight;
      // em telas largas a lua não cresce junto com a largura
      final s = w / 1850 > h / 941 ? w / 1850 : h / 941;
      final right = w - 1691 * s; // telas mais altas: mantém a lua à direita
      final left = right;
      return ClipRect(
        child: ColoredBox(
          color: kBg,
          child: Stack(children: [
            Positioned(
              left: left,
              top: -194 * s,
              width: 1839 * s,
              height: 1035 * s,
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _drift,
                  child: Image.asset('assets/img/wallpaper.png', fit: BoxFit.fill, filterQuality: FilterQuality.medium),
                  builder: (_, image) {
                    final t = still ? 0.0 : Curves.easeInOut.transform(_drift.value);
                    return Transform.scale(scale: 1 + 0.035 * t, alignment: const Alignment(0.3, 0), child: image);
                  },
                ),
              ),
            ),
            // escurece a esquerda (texto) e a base (loja)
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(stops: [0, 0.55], colors: [Color(0xb305060a), Color(0x0005060a)]),
                ),
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.62, 0.9],
                    colors: [Color(0x0005060a), kBg],
                  ),
                ),
              ),
            ),
            if (dim > 0) Positioned.fill(child: ColoredBox(color: kBg.withAlpha((dim * 255).round()))),
          ]),
        ),
      );
    });
  }
}

class LunarLogo extends StatelessWidget {
  final double size;
  const LunarLogo({super.key, this.size = 48});
  @override
  Widget build(BuildContext context) =>
      Image.asset('assets/img/logo.png', width: size, height: size, filterQuality: FilterQuality.medium);
}

/// Página interna (biblioteca, loja, configurações, contas): fundo, voltar e título.
class LunarPage extends StatelessWidget {
  final String title;
  final Widget child;
  const LunarPage({super.key, required this.title, required this.child});

  @override
  Widget build(BuildContext context) => Scaffold(
        resizeToAvoidBottomInset: false,
        body: Stack(children: [
          const Positioned.fill(child: LunarWallpaper(dim: 0.72)),
          SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(children: [
                  Tap(
                    radius: 22,
                    onTap: () => Navigator.of(context).maybePop(),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: cardBox(20),
                      child: const Icon(Icons.arrow_back_rounded, color: kInk, size: 20),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text(title, style: const TextStyle(color: kInk, fontSize: 20, fontWeight: FontWeight.w800)),
                ]),
              ),
              Expanded(child: child),
            ]),
          ),
        ]),
      );
}

/// Janela de opções (menu "...", perfil, painéis), navegável por controle.
Future<void> showLunarMenu(BuildContext context, String title, List<(IconData, String, VoidCallback?)> items) {
  return showLunarDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: kCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: const BorderSide(color: kRim)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(12), children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Text(title, style: const TextStyle(color: kInk, fontSize: 17, fontWeight: FontWeight.w800)),
          ),
          for (var i = 0; i < items.length; i++)
            Tap(
              autofocus: i == 0,
              onTap: () {
                Navigator.of(ctx).pop();
                items[i].$3?.call();
              },
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Icon(items[i].$1, color: kInkSoft, size: 20),
                  const SizedBox(width: 12),
                  Expanded(child: Text(items[i].$2, style: const TextStyle(color: kInk, fontSize: 14))),
                ]),
              ),
            ),
        ]),
      ),
    ),
  );
}

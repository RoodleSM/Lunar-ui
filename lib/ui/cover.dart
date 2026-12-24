import 'package:flutter/material.dart';
import '../data/catalog.dart';
import '../models.dart';
import '../theme.dart';

/// Capa do jogo: arte oficial da GeForce NOW (com a da Steam como reserva);
/// sem nenhuma imagem (ou se todas falharem) mostra um cartão com o título.
class Cover extends StatelessWidget {
  /// Sem rede (captura de tela automática): mostra só o cartão com o título.
  static bool offline = false;

  final CloudItem item;
  final double radius;
  final BoxFit fit;
  final Alignment alignment;
  final bool wide; // pede a imagem horizontal (banner) primeiro
  const Cover(this.item,
      {super.key, this.radius = 16, this.fit = BoxFit.cover, this.alignment = Alignment.center, this.wide = false});

  Widget _card(BuildContext c) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff262a3a), kCard],
        ),
      ),
      padding: const EdgeInsets.all(8),
      alignment: Alignment.center,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(item.isApp ? Icons.public : Icons.sports_esports, color: Colors.white70, size: 30),
        const SizedBox(height: 6),
        Text(item.title,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
      ]),
    );
  }

  /// Último recurso: arte guardada no app (Fortnite) ou o cartão com o título.
  Widget _last(BuildContext c) {
    if (item.title.toLowerCase().contains('fortnite')) {
      return Image.asset('assets/img/fortnite.jpg',
          fit: fit, alignment: alignment, width: double.infinity, height: double.infinity);
    }
    return _card(c);
  }

  @override
  Widget build(BuildContext context) {
    if (offline) return ClipRRect(borderRadius: BorderRadius.circular(radius), child: _card(context));
    final urls = item.coverUrls(wide: wide);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: _NetCover(item: item, urls: urls, fit: fit, alignment: alignment, fallback: _last),
    );
  }
}

/// Imagem da rede que tenta cada endereço da lista, na ordem, até um carregar.
/// Se todos falharem, busca a capa oficial na Steam (uma vez) e tenta com ela.
class _NetCover extends StatefulWidget {
  final CloudItem item;
  final List<String> urls;
  final BoxFit fit;
  final Alignment alignment;
  final Widget Function(BuildContext) fallback;
  const _NetCover(
      {required this.item, required this.urls, required this.fit, required this.alignment, required this.fallback});
  @override
  State<_NetCover> createState() => _NetCoverState();
}

class _NetCoverState extends State<_NetCover> {
  int _i = 0;
  String? _extra; // capa achada na Steam
  bool _asked = false;

  @override
  void didUpdateWidget(covariant _NetCover old) {
    super.didUpdateWidget(old);
    if (old.urls.join('|') != widget.urls.join('|') || old.item.appId != widget.item.appId) {
      _i = 0;
      _extra = null;
      _asked = false;
    }
  }

  void _askSteam() {
    if (_asked) return;
    _asked = true;
    Catalog.steamHeader(widget.item).then((u) {
      if (u != null && mounted && !widget.urls.contains(u)) setState(() => _extra = u);
    });
  }

  @override
  Widget build(BuildContext context) {
    final urls = [...widget.urls, if (_extra != null) _extra!];
    if (_i >= urls.length) {
      _askSteam();
      return widget.fallback(context);
    }
    final url = urls[_i];
    return Image.network(
      url,
      key: ValueKey(url),
      cacheWidth: 600, // as capas da Steam vêm em 1200x1800; sem isso cada uma ocupa ~8 MB decodificada
      fit: widget.fit,
      alignment: widget.alignment,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (c, __, ___) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _i++);
        });
        return widget.fallback(c);
      },
      // a capa surge esmaecendo quando chega da rede
      frameBuilder: (c, child, frame, sync) => sync || frame == null
          ? child
          : TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 350),
              child: child,
              builder: (_, t, img) => Opacity(opacity: t, child: img),
            ),
      loadingBuilder: (c, child, p) => p == null ? child : widget.fallback(c),
    );
  }
}


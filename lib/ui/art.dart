import 'package:flutter/material.dart';
import '../data/steamgrid.dart';
import '../models.dart';
import '../theme.dart';
import 'cover.dart';

/// Card da biblioteca: a imagem aparece inteira, sem nenhum corte.
class SquareArt extends StatelessWidget {
  final CloudItem item;
  const SquareArt(this.item, {super.key});
  @override
  Widget build(BuildContext context) => _Art(
        future: SteamGrid.square(item),
        fit: BoxFit.contain,
        fallback: Cover(item, radius: 0, fit: BoxFit.contain),
      );
}

/// Card da Lunar Store: o card tem a mesma proporção do banner (920x430), então preenche sem distorcer.
class BannerArt extends StatelessWidget {
  final CloudItem item;
  const BannerArt(this.item, {super.key});
  @override
  Widget build(BuildContext context) => _Art(
        future: SteamGrid.banner(item),
        fit: BoxFit.cover,
        fallback: Cover(item, radius: 0, wide: true),
      );
}

class _Art extends StatelessWidget {
  final Future<String?> future;
  final BoxFit fit;
  final Widget fallback;
  const _Art({required this.future, required this.fit, required this.fallback});

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
        future: future,
        builder: (context, snap) {
          final url = snap.data;
          if (url == null) return fallback;
          return ColoredBox(
            color: kCard,
            child: Image.network(
              url,
              fit: fit,
              width: double.infinity,
              height: double.infinity,
              cacheWidth: 600,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => fallback,
            ),
          );
        },
      );
}

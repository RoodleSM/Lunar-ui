import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/hair_wind.dart';
import 'common.dart';

/// Papel de parede da aba Início: a arte do Roodle Gaming com o cabelo do menino balançando ao
/// vento, em loop. A imagem toda é desenhada uma vez; só a região do cabelo é redesenhada por
/// uma malha cujas coordenadas de textura são deslocadas (sem duplicar o cabelo parado).
class HomeWallpaper extends StatefulWidget {
  const HomeWallpaper({super.key});
  @override
  State<HomeWallpaper> createState() => _HomeWallpaperState();
}

class _HomeWallpaperState extends State<HomeWallpaper> with SingleTickerProviderStateMixin {
  static const _asset = 'assets/img/home_wallpaper.jpg';

  /// Duração de um ciclo do vento. Todas as ondas são múltiplos inteiros dele: o loop emenda sem pulo.
  late final AnimationController _ctl = AnimationController(vsync: this, duration: const Duration(seconds: 6));
  ui.Image? _img;
  ui.ImageShader? _shader;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await rootBundle.load(_asset);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      final shader = ui.ImageShader(frame.image, TileMode.clamp, TileMode.clamp, Matrix4.identity().storage);
      setState(() {
        _img = frame.image;
        _shader = shader;
      });
      _ctl.repeat();
    } catch (_) {
      // sem a imagem fica o fundo padrão
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    _shader?.dispose();
    _img?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final img = _img;
    final shader = _shader;
    if (img == null || shader == null) return const GlassBackground();
    return Stack(fit: StackFit.expand, children: [
      RepaintBoundary(
        child: SizedBox.expand(
          child: CustomPaint(painter: _WindPainter(img, shader, _ctl)),
        ),
      ),
      // escurece de leve a esquerda e a base, para o texto e as dicas continuarem legíveis
      const IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0x80040618), Color(0x00040618)],
              stops: [0.0, 0.5],
            ),
          ),
        ),
      ),
      const IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Color(0x99040618), Color(0x00040618)],
              stops: [0.0, 0.28],
            ),
          ),
        ),
      ),
    ]);
  }
}

class _WindPainter extends CustomPainter {
  final ui.Image image;
  final ui.ImageShader shader;
  final Animation<double> t;

  final Paint _base = Paint()..filterQuality = FilterQuality.low;
  late final Paint _mesh = Paint()..shader = shader;
  late final double _k = image.width / 1536.0; // a grade foi medida na imagem de 1536 px de largura
  late final Float32List _pos = _positions();
  late final Uint16List _idx = _indices();
  final Float32List _tex = Float32List(kHairCols * kHairRows * 2);

  _WindPainter(this.image, this.shader, this.t) : super(repaint: t);

  Float32List _positions() {
    final p = Float32List(kHairCols * kHairRows * 2);
    var n = 0;
    for (var r = 0; r < kHairRows; r++) {
      for (var c = 0; c < kHairCols; c++) {
        p[n++] = (kHairX0 + c * kHairCell) * _k;
        p[n++] = (kHairY0 + r * kHairCell) * _k;
      }
    }
    return p;
  }

  Uint16List _indices() {
    final list = <int>[];
    for (var r = 0; r < kHairRows - 1; r++) {
      for (var c = 0; c < kHairCols - 1; c++) {
        final a = r * kHairCols + c;
        final b = a + 1;
        final d = a + kHairCols;
        final e = d + 1;
        list.addAll([a, b, d, b, e, d]);
      }
    }
    return Uint16List.fromList(list);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final iw = image.width.toDouble();
    final ih = image.height.toDouble();
    final s = math.max(size.width / iw, size.height / ih); // "cover"
    final ox = (size.width - iw * s) * 0.5;
    final oy = (size.height - ih * s) * 0.375; // mostra um pouco mais do topo (cabeça) que da base
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(ox, oy);
    canvas.scale(s);
    canvas.drawImage(image, Offset.zero, _base);
    _hair(canvas, t.value);
    canvas.restore();
  }

  void _hair(Canvas canvas, double u) {
    const w = 2 * math.pi;
    const amp = 10.0; // em pixels da imagem de 1536 px: o vento sopra para a esquerda
    var n = 0;
    for (var r = 0; r < kHairRows; r++) {
      final y = (kHairY0 + r * kHairCell).toDouble();
      for (var c = 0; c < kHairCols; c++) {
        final x = (kHairX0 + c * kHairCell).toDouble();
        final wt = kHairWeights[r * kHairCols + c] / 100.0;
        var dx = 0.0;
        var dy = 0.0;
        if (wt > 0) {
          final gust = 0.5 + 0.5 * math.sin(w * u - 0.035 * y + 0.012 * x); // rajada que sobe pelo cabelo
          final flut = math.sin(w * 3 * u - 0.09 * y + 0.02 * x + 1.1); // tremor rápido nas pontas
          dx = -amp * wt * (0.25 + 0.75 * gust + 0.18 * flut);
          dy = amp * 0.3 * wt * math.sin(w * 2 * u + 0.05 * x + 0.04 * y);
        }
        _tex[n++] = (x - dx) * _k;
        _tex[n++] = (y - dy) * _k;
      }
    }
    final v = ui.Vertices.raw(ui.VertexMode.triangles, _pos, textureCoordinates: _tex, indices: _idx);
    canvas.drawVertices(v, BlendMode.srcOver, _mesh);
    v.dispose();
  }

  @override
  bool shouldRepaint(covariant _WindPainter old) => old.image != image;
}

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../gfn/gfn.dart';
import '../state.dart';
import 'pad_nav.dart';

// Botões no padrão XInput (o mesmo que o servidor espera).
const int _kA = 0x1000, _kB = 0x2000, _kX = 0x4000, _kY = 0x8000;
const int _kLb = 0x0100, _kRb = 0x0200;
const int _kStart = 0x0010, _kBack = 0x0020, _kGuide = 0x0400;
const int _kL3 = 0x0040, _kR3 = 0x0080;
const int _kUp = 0x0001, _kDown = 0x0002, _kLeft = 0x0004, _kRight = 0x0008;

// Tela de referência do layout (1568 x 705). Tudo é escalado a partir daqui.
const double _refW = 1568, _refH = 705;

const Color _fill = Color(0xcc202e89);
const Color _fillOn = Color(0xff2738a5);
const Color _ring = Color(0x26FFFFFF);
const Color _edge = Color(0x66FFFFFF);

const Map<String, String> _names = {
  'lt': 'LT', 'lb': 'LB', 'rt': 'RT', 'rb': 'RB',
  'l3': 'Analógico esquerdo', 'r3': 'Analógico direito', 'dpad': 'Direcional',
  'y': 'Y', 'x': 'X', 'b': 'B', 'a': 'A',
  'home': 'Home', 'view': 'View', 'menu': 'Menu',
};

/// Controle na tela no estilo do layout do PDF, com editor de HUD: no modo [editing] os botões
/// não mandam nada ao jogo; arraste para mover e use o controle deslizante para mudar o tamanho.
/// A posição de cada botão fica salva no aparelho (AppState.padLayout: id -> [dx, dy, escala]).
class ControllerPad extends StatefulWidget {
  final AppState state;
  final bool editing;
  final VoidCallback? onDone;
  const ControllerPad({super.key, required this.state, this.editing = false, this.onDone});
  @override
  State<ControllerPad> createState() => _ControllerPadState();
}

class _ControllerPadState extends State<ControllerPad> {
  int _buttons = 0, _lt = 0, _rt = 0, _lx = 0, _ly = 0, _rx = 0, _ry = 0;
  String _last = '';
  late Map<String, List<double>> _lay;
  String? _selId;

  @override
  void initState() {
    super.initState();
    _lay = {for (final e in widget.state.padLayout.entries) e.key: [...e.value]};
  }

  void _save() => widget.state.savePadLayout(_lay);

  void _send() {
    final key = '$_buttons/$_lt/$_rt/$_lx/$_ly/$_rx/$_ry';
    if (key == _last) return;
    _last = key;
    Gfn.vpad(_buttons, _lt, _rt, _lx, _ly, _rx, _ry).catchError((_) {});
  }

  void _btn(int mask, bool down) {
    _buttons = down ? (_buttons | mask) : (_buttons & ~mask);
    _send();
  }

  @override
  void dispose() {
    Gfn.vpad(0, 0, 0, 0, 0, 0, 0).catchError((_) {});
    super.dispose();
  }

  Widget _panel() {
    final id = _selId;
    final sc = (id == null ? 1.0 : (_lay[id]?[2] ?? 1.0)).clamp(0.6, 1.8).toDouble();
    const st = TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600);
    return Material(
      color: const Color(0xee151e59),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(id == null ? 'Editar HUD: arraste os botões' : 'Tamanho · ${_names[id]}', style: st),
          SizedBox(
            width: 180,
            child: Slider(
              min: 0.6,
              max: 1.8,
              value: sc,
              onChanged: id == null
                  ? null
                  : (v) => setState(() {
                        final o = _lay[id] ?? [0.0, 0.0, 1.0];
                        _lay[id] = [o[0], o[1], v];
                      }),
              onChangeEnd: id == null ? null : (_) => _save(),
            ),
          ),
          TextButton(
            onPressed: () {
              setState(() {
                _lay.clear();
                _selId = null;
              });
              _save();
            },
            child: const Text('Resetar'),
          ),
          const SizedBox(width: 6),
          FilledButton(onPressed: widget.onDone, child: const Text('Concluir')),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.editing;
    return SafeArea(
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth, h = c.maxHeight;
        final k = math.min(h / _refH, w / 1100);

        // Posição pelo centro (cx, cy) na tela de referência + deslocamento e escala do editor.
        // Esquerda/direita ancoram na borda certa; o centro, no meio; ombros em cima, o resto embaixo.
        Widget el(String id, double cx, double cy, double sw, double sh, Widget Function(double ks) build,
            {bool top = false}) {
          final o = _lay[id] ?? const [0.0, 0.0, 1.0];
          final sc = o[2];
          final bw = sw * k * sc, bh = sh * k * sc;
          final baseL = (cx < 700
                  ? cx * k - sw * k / 2
                  : cx > 868
                      ? w - (_refW - cx) * k - sw * k / 2
                      : w / 2 + (cx - 784) * k - sw * k / 2) -
              (bw - sw * k) / 2;
          final baseT = (top ? cy * k - sh * k / 2 : h - (_refH - cy) * k - sh * k / 2) - (bh - sh * k) / 2;
          final left = (baseL + o[0] * k).clamp(0.0, math.max(0.0, w - bw)).toDouble();
          final t = (baseT + o[1] * k).clamp(0.0, math.max(0.0, h - bh)).toDouble();

          Widget child = build(k * sc);
          if (edit) {
            final sel = _selId == id;
            child = GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) => setState(() => _selId = id),
              onPanStart: (_) => setState(() => _selId = id),
              onPanUpdate: (d) {
                final nl = (left + d.delta.dx).clamp(0.0, math.max(0.0, w - bw)).toDouble();
                final nt = (t + d.delta.dy).clamp(0.0, math.max(0.0, h - bh)).toDouble();
                setState(() => _lay[id] = [(nl - baseL) / k, (nt - baseT) / k, sc]);
              },
              onPanEnd: (_) => _save(),
              child: Stack(fit: StackFit.expand, children: [
                IgnorePointer(child: child),
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: sel ? Colors.amber : Colors.white54, width: sel ? 2.5 : 1),
                    ),
                  ),
                ),
              ]),
            );
          }
          return Positioned(left: left, top: t, width: bw, height: bh, child: child);
        }

        Widget shoulder(String id, String t, double cx, double cy, ValueChanged<bool> f) => el(
            id, cx, cy, 135, 70,
            (ks) => _Key(radius: BorderRadius.circular(16 * ks), onChange: f, child: _txt(t, 22 * ks)),
            top: true);

        Widget face(String id, String t, Color col, double cx, double cy, int mask) => el(id, cx, cy, 88, 88,
            (ks) => _Key(onChange: (d) => _btn(mask, d), child: _txt(t, 30 * ks, color: col)));

        Widget small(String id, IconData i, double cx, double cy, int mask) => el(id, cx, cy, 70, 70,
            (ks) => _Key(onChange: (d) => _btn(mask, d), child: Icon(i, color: Colors.white, size: 30 * ks)));

        return Stack(children: [
          // ombros
          shoulder('lt', 'LT', 107.5, 153, (d) {
            _lt = d ? 255 : 0;
            _send();
          }),
          shoulder('lb', 'LB', 107.5, 238, (d) => _btn(_kLb, d)),
          shoulder('rt', 'RT', 1460, 153, (d) {
            _rt = d ? 255 : 0;
            _send();
          }),
          shoulder('rb', 'RB', 1460, 238, (d) => _btn(_kRb, d)),
          // esquerda: L3 e direcional
          el(
              'l3',
              212,
              423,
              195,
              195,
              (ks) => _Stick(
                    size: 195 * ks,
                    label: 'L3',
                    onMove: (x, y) {
                      _lx = (x * 32767).round();
                      _ly = (-y * 32767).round();
                      _send();
                    },
                    onClick: (d) => _btn(_kL3, d),
                  )),
          el('dpad', 441, 571, 182, 182, (ks) => _Dpad(size: 182 * ks, onChange: _btn)),
          // direita: ABXY e R3
          face('y', 'Y', const Color(0xFFF2D24A), 1355, 322, _kY),
          face('x', 'X', const Color(0xff5b7bff), 1270, 407, _kX),
          face('b', 'B', const Color(0xFFE0605A), 1440, 407, _kB),
          face('a', 'A', const Color(0xFF5FD068), 1355, 492, _kA),
          el(
              'r3',
              1127,
              570,
              180,
              180,
              (ks) => _Stick(
                    size: 180 * ks,
                    label: 'R3',
                    onMove: (x, y) {
                      _rx = (x * 32767).round();
                      _ry = (-y * 32767).round();
                      _send();
                    },
                    onClick: (d) => _btn(_kR3, d),
                  )),
          // centro: Home em cima; View e Menu embaixo
          small('home', Icons.home_outlined, 784, 568, _kGuide),
          small('view', Icons.filter_none, 705, 652, _kBack),
          small('menu', Icons.menu, 862, 652, _kStart),
          if (edit) Positioned(top: 4, left: 0, right: 0, child: Center(child: _panel())),
        ]);
      }),
    );
  }
}

Widget _txt(String t, double size, {Color color = Colors.white}) => Text(t,
    textAlign: TextAlign.center,
    style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: size.clamp(11, 40).toDouble()));

/// Botão apertado enquanto houver um dedo em cima. Círculo, ou retângulo se [radius] for dado.
class _Key extends StatefulWidget {
  final BorderRadius? radius;
  final Widget child;
  final ValueChanged<bool> onChange;
  const _Key({required this.child, required this.onChange, this.radius});
  @override
  State<_Key> createState() => _KeyState();
}

class _KeyState extends State<_Key> {
  bool _down = false;

  void _set(bool v) {
    if (v == _down) return;
    setState(() => _down = v);
    widget.onChange(v);
  }

  @override
  void dispose() {
    if (_down) widget.onChange(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: widget.radius == null ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: widget.radius,
          color: _down ? _fillOn : _fill,
          border: Border.all(color: _edge, width: 1.2),
        ),
        child: widget.child,
      ),
    );
  }
}

/// Analógico com L3/R3 no miolo: arrastar move; toque rápido sem arrastar = clique do analógico.
class _Stick extends StatefulWidget {
  final double size;
  final String label;
  final void Function(double x, double y) onMove; // -1..1, y para baixo positivo
  final ValueChanged<bool> onClick;
  const _Stick({required this.size, required this.label, required this.onMove, required this.onClick});
  @override
  State<_Stick> createState() => _StickState();
}

class _StickState extends State<_Stick> {
  Offset _knob = Offset.zero;
  int? _ptr;
  bool _moved = false, _lit = false;
  DateTime _t0 = DateTime.now();

  double get _r => widget.size / 2;
  double get _lim => _r * 0.62;

  void _update(Offset local) {
    var d = local - Offset(_r, _r);
    final dist = d.distance;
    if (!_moved && dist > _r * 0.2) _moved = true;
    if (!_moved) {
      widget.onMove(0, 0);
      return;
    }
    if (dist > _lim) d = d * (_lim / dist);
    setState(() => _knob = d);
    widget.onMove(d.dx / _lim, d.dy / _lim);
  }

  void _end() {
    final quick = DateTime.now().difference(_t0).inMilliseconds < 300;
    _ptr = null;
    if (!_moved && quick) {
      widget.onClick(true);
      setState(() => _lit = true);
      Future.delayed(const Duration(milliseconds: 90), () {
        widget.onClick(false);
        if (mounted) setState(() => _lit = false);
      });
    }
    _moved = false;
    setState(() => _knob = Offset.zero);
    widget.onMove(0, 0);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return Listener(
      onPointerDown: (e) {
        if (_ptr != null) return;
        _ptr = e.pointer;
        _moved = false;
        _t0 = DateTime.now();
        _update(e.localPosition);
      },
      onPointerMove: (e) {
        if (e.pointer == _ptr) _update(e.localPosition);
      },
      onPointerUp: (e) {
        if (e.pointer == _ptr) _end();
      },
      onPointerCancel: (e) {
        if (e.pointer == _ptr) _end();
      },
      child: Container(
        width: s,
        height: s,
        decoration: BoxDecoration(shape: BoxShape.circle, color: _ring, border: Border.all(color: _edge, width: 1.4)),
        child: Center(
          child: Transform.translate(
            offset: _knob,
            child: Container(
              width: s * 0.5,
              height: s * 0.5,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _lit ? _fillOn : const Color(0xd91b2671),
                border: Border.all(color: _lit ? Colors.white70 : const Color(0x55FFFFFF), width: 1.4),
              ),
              child: _txt(widget.label, s * 0.09, color: _lit ? Colors.white : Colors.white70),
            ),
          ),
        ),
      ),
    );
  }
}

/// Direcional em cruz, com diagonais.
class _Dpad extends StatefulWidget {
  final double size;
  final void Function(int mask, bool down) onChange;
  const _Dpad({required this.size, required this.onChange});
  @override
  State<_Dpad> createState() => _DpadState();
}

class _DpadState extends State<_Dpad> {
  static const _all = [_kUp, _kDown, _kLeft, _kRight];
  int _cur = 0;
  int? _ptr;

  void _update(Offset p, bool end) {
    var m = 0;
    if (!end) {
      final s = widget.size;
      final d = p - Offset(s / 2, s / 2);
      if (d.distance > s * 0.1) {
        final ax = d.dx.abs(), ay = d.dy.abs();
        if (ax >= ay * 0.5) m |= d.dx > 0 ? _kRight : _kLeft;
        if (ay >= ax * 0.5) m |= d.dy > 0 ? _kDown : _kUp;
      }
    }
    if (m == _cur) return;
    final off = _cur & ~m, on = m & ~_cur;
    for (final b in _all) {
      if (off & b != 0) widget.onChange(b, false);
    }
    for (final b in _all) {
      if (on & b != 0) widget.onChange(b, true);
    }
    setState(() => _cur = m);
  }

  @override
  void dispose() {
    for (final b in _all) {
      if (_cur & b != 0) widget.onChange(b, false);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (e) {
        if (_ptr != null) return;
        _ptr = e.pointer;
        _update(e.localPosition, false);
      },
      onPointerMove: (e) {
        if (e.pointer == _ptr) _update(e.localPosition, false);
      },
      onPointerUp: (e) {
        if (e.pointer == _ptr) {
          _ptr = null;
          _update(e.localPosition, true);
        }
      },
      onPointerCancel: (e) {
        if (e.pointer == _ptr) {
          _ptr = null;
          _update(e.localPosition, true);
        }
      },
      child: SizedBox(width: widget.size, height: widget.size, child: CustomPaint(painter: _DpadPainter(_cur))),
    );
  }
}

class _DpadPainter extends CustomPainter {
  final int mask;
  _DpadPainter(this.mask);

  @override
  void paint(Canvas c, Size sz) {
    final s = sz.width;
    final ctr = Offset(s / 2, s / 2);
    final arm = s * 0.34;
    final rad = Radius.circular(s * 0.08);
    final path = Path.combine(
      PathOperation.union,
      Path()..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: ctr, width: arm, height: s), rad)),
      Path()..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: ctr, width: s, height: arm), rad)),
    );
    c.drawPath(path, Paint()..color = _fill);

    final on = Paint()..color = _fillOn;
    c.save();
    c.clipPath(path);
    if (mask & _kUp != 0) c.drawRect(Rect.fromLTRB(ctr.dx - arm / 2, 0, ctr.dx + arm / 2, ctr.dy), on);
    if (mask & _kDown != 0) c.drawRect(Rect.fromLTRB(ctr.dx - arm / 2, ctr.dy, ctr.dx + arm / 2, s), on);
    if (mask & _kLeft != 0) c.drawRect(Rect.fromLTRB(0, ctr.dy - arm / 2, ctr.dx, ctr.dy + arm / 2), on);
    if (mask & _kRight != 0) c.drawRect(Rect.fromLTRB(ctr.dx, ctr.dy - arm / 2, s, ctr.dy + arm / 2), on);
    c.restore();

    c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = _edge);

    void tri(Offset at, double angle, bool active) {
      final t = s * 0.06;
      c.save();
      c.translate(at.dx, at.dy);
      c.rotate(angle);
      final p = Path()
        ..moveTo(0, -t)
        ..lineTo(t * 0.95, t * 0.6)
        ..lineTo(-t * 0.95, t * 0.6)
        ..close();
      c.drawPath(p, Paint()..color = active ? Colors.white : const Color(0xAAFFFFFF));
      c.restore();
    }

    final d = s * 0.3;
    tri(Offset(ctr.dx, ctr.dy - d), 0, mask & _kUp != 0);
    tri(Offset(ctr.dx + d, ctr.dy), math.pi / 2, mask & _kRight != 0);
    tri(Offset(ctr.dx, ctr.dy + d), math.pi, mask & _kDown != 0);
    tri(Offset(ctr.dx - d, ctr.dy), -math.pi / 2, mask & _kLeft != 0);
  }

  @override
  bool shouldRepaint(covariant _DpadPainter o) => o.mask != mask;
}

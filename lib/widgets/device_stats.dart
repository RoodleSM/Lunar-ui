import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../gfn/gfn.dart';
import 'common.dart';

/// Chips do topo do app: temperatura da GPU e da CPU, frequência da CPU e velocidade da rede,
/// lidos do aparelho a cada segundo. O que o aparelho não deixar ler aparece como "--".
class DeviceStatsChips extends StatefulWidget {
  final double k; // escala da tela (altura / 941)
  final IconData netIcon; // wifi, dados móveis...
  const DeviceStatsChips({super.key, required this.k, this.netIcon = Icons.wifi});

  @override
  State<DeviceStatsChips> createState() => _DeviceStatsChipsState();
}

class _DeviceStatsChipsState extends State<DeviceStatsChips> with WidgetsBindingObserver {
  static const _purple = Color(0xffb47bff);
  static const _cyan = Color(0xff3fe0ff);

  Timer? _timer;
  bool _busy = false;
  double? _gpu, _cpu, _ghz, _mbps;
  int? _lastRx, _lastMs;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  void _start() {
    _timer?.cancel();
    _tick();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // com o app em segundo plano não gasta bateria lendo sensores
    if (state == AppLifecycleState.resumed) {
      _lastRx = null;
      _lastMs = null;
      _start();
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _tick() async {
    if (_busy) return;
    _busy = true;
    try {
      final m = await Gfn.deviceStats();
      if (!mounted) return;
      var mbps = _mbps;
      final rx = (m['rx'] as num?)?.toInt();
      final t = (m['t'] as num?)?.toInt();
      if (rx != null && rx >= 0 && t != null) {
        final lastRx = _lastRx, lastMs = _lastMs;
        if (lastRx != null && lastMs != null && t > lastMs) {
          final v = math.max(0.0, (rx - lastRx) * 8.0 / ((t - lastMs) / 1000.0) / 1e6);
          mbps = mbps == null ? v : mbps * 0.4 + v * 0.6; // suaviza o pulo de um segundo para outro
        }
        _lastRx = rx;
        _lastMs = t;
      }
      setState(() {
        _gpu = (m['gpuTemp'] as num?)?.toDouble();
        _cpu = (m['cpuTemp'] as num?)?.toDouble();
        _ghz = (m['cpuGhz'] as num?)?.toDouble();
        _mbps = mbps;
      });
    } catch (_) {
      // sem leitura neste segundo: mantém o que já estava na tela
    } finally {
      _busy = false;
    }
  }

  String _temp(double? v) => v == null ? '--' : '${v.round()}°C';
  String _freq(double? v) => v == null ? '--' : '${v.toStringAsFixed(2)} GHz';
  String _net(double? v) {
    if (v == null) return '--';
    return '${v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(1)} Mbps';
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.k;
    final h = math.max(41.0 * k, 22.0);
    final w = math.max(150.0 * k, 104.0);
    final gap = math.max(6.0 * k, 3.0);
    final twoLines = h >= 30; // em tela pequena vira uma linha só: "GPU 52°C"

    Widget chip(IconData icon, Color color, String label, String value) {
      final labelStyle = TextStyle(
          color: kInkSoft, fontSize: math.max(9.0, 13 * k * 1.2), fontWeight: FontWeight.w600, height: 1.05);
      final valueStyle = TextStyle(
          color: Colors.white, fontSize: math.max(10.0, 17 * k * 1.2), fontWeight: FontWeight.w700, height: 1.05);
      return Container(
        width: w,
        height: h,
        padding: EdgeInsets.symmetric(horizontal: math.max(8.0, 11 * k)),
        decoration: BoxDecoration(
          color: const Color(0x990a1040),
          borderRadius: BorderRadius.circular(h * 0.38),
          border: Border.all(color: kRim, width: 1),
        ),
        child: Row(children: [
          Icon(icon, color: color, size: math.max(14.0, h * 0.58)),
          SizedBox(width: math.max(5.0, 9 * k)),
          Expanded(
            child: twoLines
                ? Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label, style: labelStyle, maxLines: 1),
                    Text(value, style: valueStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ])
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text.rich(TextSpan(children: [
                      TextSpan(text: '$label ', style: labelStyle),
                      TextSpan(text: value, style: valueStyle),
                    ]), maxLines: 1),
                  ),
          ),
        ]),
      );
    }

    return IgnorePointer(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          chip(Icons.thermostat_rounded, _purple, 'GPU', _temp(_gpu)),
          SizedBox(width: gap),
          chip(Icons.memory_rounded, _cyan, 'CPU', _temp(_cpu)),
        ]),
        SizedBox(height: gap),
        Row(mainAxisSize: MainAxisSize.min, children: [
          chip(Icons.speed_rounded, _purple, 'CPU', _freq(_ghz)),
          SizedBox(width: gap),
          chip(widget.netIcon, _cyan, 'NET', _net(_mbps)),
        ]),
      ]),
    );
  }
}

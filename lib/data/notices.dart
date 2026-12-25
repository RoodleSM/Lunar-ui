import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';
import '../build_info.dart';

const _repo = 'RoodleSM/Lunar-ui';

class Notice {
  final String id;
  final String title;
  final String message;
  final String url; // vazio = sem link
  final bool update; // aviso de atualização do app
  const Notice(this.id, this.title, this.message, {this.url = '', this.update = false});
}

/// Notificações do app: atualizações (Shorebird e APK novo) e os avisos escritos em avisos.json,
/// na raiz do repositório.
class Notices extends ChangeNotifier {
  Notices._();
  static final instance = Notices._();

  SharedPreferences? _p;
  final _updater = ShorebirdUpdater();
  Timer? _timer;
  bool checking = false;
  bool inGame = false; // não procura nem baixa nada durante o jogo

  bool showUpdates = true;
  bool showCustom = true;
  Set<String> _read = {};
  Set<String> _popped = {}; // já apareceram no card do canto
  List<Notice> _custom = [];
  Notice? _patch;
  Notice? _apk;
  int? patchNumber;

  List<Notice> get items => [
        if (showUpdates && _apk != null) _apk!,
        if (showUpdates && _patch != null) _patch!,
        if (showCustom) ..._custom,
      ];
  bool isRead(Notice n) => _read.contains(n.id);
  int get unread => items.where((n) => !isRead(n)).length;

  Future<void> start() async {
    if (_timer != null) return;
    // avisos a cada minuto; atualizações a cada 5 (a API do GitHub limita as consultas por hora)
    _timer = Timer.periodic(const Duration(minutes: 1), (t) => t.tick % 5 == 0 ? refresh() : _refreshCustom());
    try {
      final p = _p = await SharedPreferences.getInstance();
      _read = (p.getStringList('notices_read') ?? const <String>[]).toSet();
      _popped = (p.getStringList('notices_popped') ?? const <String>[]).toSet();
      showUpdates = p.getBool('notices_updates') ?? true;
      showCustom = p.getBool('notices_custom') ?? true;
      _custom = _parse(p.getString('notices_cache') ?? '[]');
      notifyListeners();
    } catch (_) {}
    await refresh();
  }

  Future<void> refresh() async {
    if (checking || inGame) return;
    checking = true;
    notifyListeners();
    await Future.wait([_checkCustom(), _checkPatch(), _checkApk()]);
    checking = false;
    notifyListeners();
  }

  Future<void> _refreshCustom() async {
    if (checking || inGame) return;
    await _checkCustom();
    notifyListeners();
  }

  Future<String> _get(Uri url) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await c.getUrl(url);
      final res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      return await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 15));
    } finally {
      c.close(force: true);
    }
  }

  List<Notice> _parse(String raw) {
    try {
      return [
        for (final e in jsonDecode(raw) as List)
          if (e is Map && '${e['titulo'] ?? ''}'.isNotEmpty)
            Notice('${e['id'] ?? e['titulo']}', '${e['titulo']}', '${e['mensagem'] ?? ''}', url: '${e['link'] ?? ''}')
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _checkCustom() async {
    try {
      final raw = await _get(Uri.https('raw.githubusercontent.com', '/$_repo/main/avisos.json'));
      jsonDecode(raw); // arquivo com erro de digitação não apaga os avisos anteriores
      _custom = _parse(raw);
      await _p?.setString('notices_cache', raw);
    } catch (_) {}
  }

  Future<void> _checkPatch() async {
    if (!_updater.isAvailable) return; // build sem Shorebird
    try {
      patchNumber = (await _updater.readCurrentPatch())?.number;
      var status = await _updater.checkForUpdate();
      if (status == UpdateStatus.outdated) {
        _patch = const Notice('patch-baixando', 'Atualização encontrada', 'Baixando em segundo plano…', update: true);
        notifyListeners();
        await _updater.update();
        status = UpdateStatus.restartRequired;
      }
      if (status == UpdateStatus.restartRequired) {
        final next = (await _updater.readNextPatch())?.number;
        _patch = Notice('patch-$kBuild-$next', 'Atualização pronta',
            'Feche o Lunar por completo e abra de novo para aplicar.',
            update: true);
      } else {
        _patch = null;
      }
    } catch (_) {
      // sem rede, ou o download automático já está em andamento: tenta de novo depois
    }
  }

  Future<void> _checkApk() async {
    if (kBuild == 0) return;
    try {
      final r = jsonDecode(await _get(Uri.https('api.github.com', '/repos/$_repo/releases/latest'))) as Map;
      final number = int.tryParse('${r['tag_name']}'.split('-').last) ?? 0;
      _apk = '${r['tag_name']}'.startsWith('sb-') && number > kBuild
          ? Notice('apk-$number', 'Nova versão do Lunar', 'Toque para baixar o APK e instale por cima.',
              url: '${r['html_url']}', update: true)
          : null;
    } catch (_) {}
  }

  /// Próxima notificação nova para mostrar no canto da tela (cada uma aparece uma única vez).
  Notice? takePopup() {
    if (inGame) return null;
    for (final n in items) {
      if (n.id == 'patch-baixando' || isRead(n) || !_popped.add(n.id)) continue;
      _p?.setStringList('notices_popped', _popped.toList());
      return n;
    }
    return null;
  }

  void markRead(Iterable<Notice> list) {
    _read.addAll(list.map((n) => n.id));
    _p?.setStringList('notices_read', _read.toList());
    notifyListeners();
  }

  void setShow({bool? updates, bool? custom}) {
    showUpdates = updates ?? showUpdates;
    showCustom = custom ?? showCustom;
    _p?.setBool('notices_updates', showUpdates);
    _p?.setBool('notices_custom', showCustom);
    notifyListeners();
  }
}

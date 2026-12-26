import 'dart:convert';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../session.dart';
import '../state.dart';
import '../theme.dart';
import '../ui/widgets.dart';


/// Abre o chat numa barra lateral à direita, com metade da largura e a altura toda.
/// O app continua visível à esquerda; tocar lá, no X ou em voltar fecha o painel.
Future<void> showSupport(BuildContext context, AppState state) => showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fechar suporte',
      barrierColor: const Color(0x55000000),
      transitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (context, _, __) => Align(
        alignment: Alignment.centerRight,
        child: FractionallySizedBox(
          widthFactor: 0.5,
          heightFactor: 1,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: const BoxDecoration(border: Border(left: BorderSide(color: kAccent, width: 2))),
            child: SupportScreen(state: state),
          ),
        ),
      ),
      transitionBuilder: (context, animation, _, child) => SlideTransition(
        position: Tween(begin: const Offset(0.5, 0), end: Offset.zero).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic)),
        child: FadeTransition(opacity: animation, child: child),
      ),
    );

class SupportScreen extends StatefulWidget {
  final AppState state;
  const SupportScreen({super.key, required this.state});
  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final _text = TextEditingController();
  late Future<String> _uid = entrar();
  Stream<QuerySnapshot<Map<String, dynamic>>>? _msgs;

  DocumentReference<Map<String, dynamic>> _chat(String uid) =>
      FirebaseFirestore.instance.collection('chats').doc(uid);

  Future<void> _photo(String uid) async {
    try {
      final file = await ImagePicker().pickImage(
          source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024, imageQuality: 60);
      if (file == null) return;
      final img = base64Encode(await file.readAsBytes());
      if (img.length > 700000) throw Exception('grande');
      await _send(uid, img);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Não foi possível enviar a foto.')));
    }
  }

  Future<void> _send(String uid, [String? img]) async {
    final t = img == null ? _text.text.trim() : '📷 Foto';
    if (t.isEmpty) return;
    if (img == null) _text.clear();
    final batch = FirebaseFirestore.instance.batch();
    batch.set(_chat(uid), {'name': widget.state.displayName, 'last': t, 'at': FieldValue.serverTimestamp()});
    batch.set(_chat(uid).collection('msgs').doc(), {'text': t, if (img != null) 'img': img, 'from': 'user', 'at': FieldValue.serverTimestamp()});
    try {
      await batch.commit();
    } catch (_) {
      if (!mounted) return;
      if (img == null) _text.text = t;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Mensagem não enviada.')));
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: kCard,
          title: const Row(children: [
            Icon(Icons.support_agent_rounded, color: kAccent),
            SizedBox(width: 10),
            Text('Suporte'),
          ]),
          actions: [
            IconButton(
                tooltip: 'Fechar', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop()),
          ],
        ),
        body: Stack(fit: StackFit.expand, children: [
          const LunarWallpaper(dim: .55),
          SafeArea(
          left: false,
          child: FutureBuilder<String>(
            future: _uid,
            builder: (context, login) {
              if (login.hasError) {
                return Center(
                  child: FilledButton(
                    onPressed: () => setState(() => _uid = entrar()),
                    child: const Text('Sem conexão. Tentar de novo'),
                  ),
                );
              }
              final uid = login.data;
              if (uid == null) return const Center(child: CircularProgressIndicator());
              _msgs ??= _chat(uid).collection('msgs').orderBy('at', descending: true).limit(100).snapshots();
              return Column(children: [
                Expanded(
                  child: StreamBuilder(
                    stream: _msgs,
                    builder: (context, snap) {
                      if (snap.hasError) return const Center(child: Text('Não foi possível carregar o chat.'));
                      final docs = snap.data?.docs ?? [];
                      if (docs.isEmpty) return const Center(child: Text('Conte o que aconteceu.'));
                      return ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.all(12),
                        itemCount: docs.length,
                        itemBuilder: (context, i) {
                          final m = docs[i].data();
                          final me = m['from'] == 'user';
                          return Align(
                            alignment: me ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 420),
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: me ? kAccent : kCard.withAlpha(235),
                                border: Border.all(color: kRim),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: m['img'] == null
                                  ? Text('${m['text']}', style: const TextStyle(color: kInk))
                                  : GestureDetector(
                                      onTap: () => showDialog<void>(
                                          context: context,
                                          builder: (_) => Dialog(child: InteractiveViewer(child: Image.memory(base64Decode(m['img'] as String))))),
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(maxWidth: 160, maxHeight: 130),
                                        child: Image.memory(base64Decode(m['img'] as String), fit: BoxFit.contain, gaplessPlayback: true),
                                      ),
                                    ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(children: [
                    IconButton(tooltip: 'Enviar foto', icon: const Icon(Icons.photo_rounded), onPressed: () => _photo(uid)),
                    Expanded(
                      child: TextField(
                        controller: _text,
                        maxLength: 1000,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(uid),
                        decoration: const InputDecoration(hintText: 'Escreva sua mensagem', counterText: ''),
                      ),
                    ),
                    IconButton(tooltip: 'Enviar', icon: const Icon(Icons.send_rounded), onPressed: () => _send(uid)),
                  ]),
                ),
              ]);
            },
          ),
        ),
        ]),
      );
}

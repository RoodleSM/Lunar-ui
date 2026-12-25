import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../state.dart';
import '../theme.dart';

/// Conecta ao Firebase só quando o suporte é aberto e devolve o id deste aparelho.
Future<String> _entrar() async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: 'AIzaSyCFhJAkV1NR2tHzxAYCxz0PWQ3WwMmbsB4',
        appId: '1:542395764950:android:b2494401dc227fdb503977',
        messagingSenderId: '542395764950',
        projectId: 'lunar-suporte',
      ),
    );
  }
  final auth = FirebaseAuth.instance;
  final user = auth.currentUser ?? (await auth.signInAnonymously()).user!;
  return user.uid;
}

class CommunityScreen extends StatefulWidget {
  final AppState state;
  const CommunityScreen({super.key, required this.state});
  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  late final Future<String> _uid = _entrar();
  Stream<QuerySnapshot<Map<String, dynamic>>>? _posts;

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Não deu certo. Tente de novo.')));
    }
  }

  /// Janela de escrever; com [photo] também permite anexar uma imagem.
  Future<void> _write(CollectionReference<Map<String, dynamic>> to, String uid, {required bool photo}) async {
    var text = '';
    String? img;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => AlertDialog(
          backgroundColor: kCard,
          scrollable: true,
          title: Text(photo ? 'Nova publicação' : 'Comentar'),
          content: TextField(maxLength: 500, maxLines: 3, minLines: 1, onChanged: (v) => text = v),
          actions: [
            if (photo)
              TextButton(
                onPressed: () => _run(() async {
                  final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024, imageQuality: 60);
                  if (f == null) return;
                  final b = base64Encode(await f.readAsBytes());
                  if (b.length > 700000) throw Exception('grande');
                  set(() => img = b);
                }),
                child: Text(img == null ? 'Foto' : 'Foto anexada'),
              ),
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Publicar')),
          ],
        ),
      ),
    );
    if (ok != true || (text.trim().isEmpty && img == null)) return;
    await _run(() => to.add({
          'uid': uid,
          'name': widget.state.displayName,
          'text': text.trim(),
          if (img != null) 'img': img,
          if (photo) 'likes': <String>[],
          'at': FieldValue.serverTimestamp(),
        }));
  }

  void _comments(DocumentReference<Map<String, dynamic>> post, String uid) {
    final col = post.collection('comments');
    final stream = col.orderBy('at').limit(100).snapshots();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kCard,
      builder: (context) => Column(children: [
        Expanded(
          child: StreamBuilder(
            stream: stream,
            builder: (context, snap) => ListView(children: [
              for (final d in snap.data?.docs ?? [])
                ListTile(title: Text('${d.data()['name']}'), subtitle: Text('${d.data()['text']}')),
            ]),
          ),
        ),
        TextButton(onPressed: () => _write(col, uid, photo: false), child: const Text('Escrever comentário')),
      ]),
    );
  }

  Widget _card(QueryDocumentSnapshot<Map<String, dynamic>> d, String uid) {
    final p = d.data();
    final likes = List<String>.from(p['likes'] ?? const []);
    final liked = likes.contains(uid);
    return Center(
      child: Container(
        width: 560,
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${p['name']}', style: const TextStyle(color: kInk, fontWeight: FontWeight.w700)),
          if ('${p['text']}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${p['text']}')),
          if (p['img'] != null)
            Padding(padding: const EdgeInsets.only(top: 8), child: Image.memory(base64Decode(p['img'] as String), gaplessPlayback: true)),
          Row(children: [
            TextButton.icon(
              icon: Icon(liked ? Icons.favorite_rounded : Icons.favorite_border_rounded),
              label: Text('${likes.length}'),
              onPressed: () => _run(() => d.reference.update(
                  {'likes': liked ? FieldValue.arrayRemove([uid]) : FieldValue.arrayUnion([uid])})),
            ),
            TextButton.icon(
              icon: const Icon(Icons.chat_bubble_outline_rounded),
              label: const Text('Comentar'),
              onPressed: () => _comments(d.reference, uid),
            ),
            const Spacer(),
            if (p['uid'] == uid)
              IconButton(tooltip: 'Apagar', icon: const Icon(Icons.delete_outline_rounded), onPressed: () => _run(d.reference.delete)),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
        future: _uid,
        builder: (context, login) {
          final uid = login.data;
          final col = uid == null ? null : FirebaseFirestore.instance.collection('posts');
          if (col != null) _posts ??= col.orderBy('at', descending: true).limit(20).snapshots();
          return Scaffold(
            backgroundColor: kBg,
            appBar: AppBar(title: const Text('Comunidade'), backgroundColor: kCard),
            floatingActionButton: col == null
                ? null
                : FloatingActionButton.extended(
                    onPressed: () => _write(col, uid!, photo: true),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Publicar'),
                  ),
            body: login.hasError
                ? const Center(child: Text('Sem conexão. Volte e abra de novo.'))
                : StreamBuilder(
                    stream: _posts,
                    builder: (context, snap) {
                      if (snap.hasError) return const Center(child: Text('Não foi possível carregar.'));
                      if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                      final docs = snap.data!.docs;
                      if (docs.isEmpty) return const Center(child: Text('Seja o primeiro a publicar.'));
                      return ListView.builder(
                        padding: const EdgeInsets.only(bottom: 90),
                        itemCount: docs.length,
                        itemBuilder: (context, i) => _card(docs[i], uid!),
                      );
                    },
                  ),
          );
        },
      );
}

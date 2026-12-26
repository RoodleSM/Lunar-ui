import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import '../state.dart';
import '../theme.dart';
import '../ui/avatar.dart';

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

const _blue = Color(0xff0066ff);
typedef _Doc = QueryDocumentSnapshot<Map<String, dynamic>>;
BoxDecoration _box() => BoxDecoration(
    color: const Color(0xee050b18), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xff14305f)));

String _ago(Object? at) {
  if (at is! Timestamp) return 'Agora mesmo';
  final d = DateTime.now().difference(at.toDate());
  if (d.inMinutes < 1) return 'Agora mesmo';
  if (d.inHours < 1) return 'Há ${d.inMinutes} min';
  if (d.inDays < 1) return 'Há ${d.inHours} h';
  return 'Há ${d.inDays} d';
}

class _Stripes extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    c.drawColor(const Color(0xff01030a), BlendMode.src);
    final p = Paint()
      ..color = const Color(0x33004cff)
      ..strokeWidth = 38;
    for (final x in [0.0, s.width * .78, s.width]) {
      c.drawLine(Offset(x + 90, -20), Offset(x - 150, 220), p);
      c.drawLine(Offset(x + 90, s.height * .45), Offset(x - 250, s.height + 40), p);
    }
  }

  @override
  bool shouldRepaint(_Stripes old) => false;
}

class CommunityScreen extends StatefulWidget {
  final AppState state;
  /// Quando preenchido, mostra o perfil desse usuário.
  final String? profile;
  const CommunityScreen({super.key, required this.state, this.profile});
  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _images = <String, Uint8List>{};
  String? _img, _query;
  bool _busy = false;
  late final Future<String> _uid = _start();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _posts, _users;

  Uint8List _bytes(String s) => _images.putIfAbsent(s, () => base64Decode(s));

  Future<String> _start() async {
    final uid = await _entrar();
    final db = FirebaseFirestore.instance;
    final s = widget.state;
    final photo = s.photoBytes == null ? null : base64Encode(s.photoBytes!);
    await _run(() => db.collection('users').doc(uid).set({
          'name': s.displayName,
          'bio': s.bio,
          'color': s.avatarColor,
          if (photo != null && photo.length <= 700000) 'photo': photo,
        }));
    final posts = db.collection('posts');
    _posts = (widget.profile == null
            ? posts.orderBy('at', descending: true).limit(50)
            : posts.where('uid', isEqualTo: widget.profile).limit(50))
        .snapshots();
    _users = db.collection('users').limit(200).snapshots();
    return uid;
  }

  /// Liga o perfil anônimo a um e-mail (mantém o mesmo id e os posts) ou entra num já salvo.
  Future<void> _account() async {
    var email = '', pass = '';
    final enter = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: kCard,
        scrollable: true,
        title: const Text('Salvar ou recuperar perfil'),
        content: Column(children: [
          TextField(onChanged: (v) => email = v.trim(), keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'E-mail')),
          TextField(onChanged: (v) => pass = v, obscureText: true, decoration: const InputDecoration(labelText: 'Senha (mínimo 6)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Recuperar')),
          FilledButton(onPressed: () => Navigator.pop(context, false), child: const Text('Salvar este perfil')),
        ],
      ),
    );
    if (enter == null || !mounted) return;
    final auth = FirebaseAuth.instance;
    String message;
    try {
      if (enter) {
        final uid = (await auth.signInWithEmailAndPassword(email: email, password: pass)).user!.uid;
        final data = (await FirebaseFirestore.instance.collection('users').doc(uid).get()).data();
        if (data != null) {
          final s = widget.state;
          s.saveProfile('${data['name']}', '${data['bio'] ?? ''}', s.status);
          s.setAvatarColor(data['color'] as int? ?? 0);
          if (data['photo'] != null) s.setPhoto(base64Decode(data['photo'] as String));
        }
        message = 'Perfil recuperado.';
      } else {
        await auth.currentUser!.linkWithCredential(EmailAuthProvider.credential(email: email, password: pass));
        message = 'Perfil salvo. Guarde o e-mail e a senha.';
      }
    } on FirebaseAuthException catch (e) {
      message = 'Não deu certo (${e.code}).';
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (enter && message == 'Perfil recuperado.') Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Não deu certo. Tente de novo.')));
    }
  }

  Future<void> _pick() => _run(() async {
        final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024, imageQuality: 60);
        if (f == null) return;
        final b = base64Encode(await f.readAsBytes());
        if (b.length > 700000) throw Exception('grande');
        setState(() => _img = b);
      });

  Future<void> _publish(String uid) async {
    final text = _text.text.trim();
    if (_busy || (text.isEmpty && _img == null)) return;
    setState(() => _busy = true);
    await _run(() async {
      await FirebaseFirestore.instance.collection('posts').add({
        'uid': uid,
        'name': widget.state.displayName,
        'text': text,
        if (_img != null) 'img': _img,
        'likes': <String>[],
        'at': FieldValue.serverTimestamp(),
      });
      _text.clear();
      _img = null;
    });
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _share(Map<String, dynamic> p) => _run(() async {
        final text = '${p['name']} no Lunar: ${p['text']}';
        final img = p['img'] as String?;
        await SharePlus.instance.share(ShareParams(
            text: text, files: img == null ? null : [XFile.fromData(_bytes(img), mimeType: 'image/jpeg', name: 'lunar.jpg')]));
      });

  void _profile(String id) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => CommunityScreen(state: widget.state, profile: id)));

  Widget _avatar(Map<String, dynamic>? u, String name, [double r = 24]) {
    final photo = u?['photo'] as String?;
    return CircleAvatar(
      radius: r,
      backgroundColor: kAvatarColors[(u?['color'] as int? ?? 0) % kAvatarColors.length],
      backgroundImage: photo == null ? null : MemoryImage(_bytes(photo)),
      child: photo != null ? null : Text(name.characters.take(1).toString().toUpperCase(), style: const TextStyle(color: kInk)),
    );
  }

  void _comments(DocumentReference<Map<String, dynamic>> post, String uid) {
    final col = post.collection('comments');
    final stream = col.orderBy('at').limit(100).snapshots();
    var text = '';
    final field = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: kCard,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * .55,
          child: Column(children: [
            Expanded(
              child: StreamBuilder(
                stream: stream,
                builder: (context, snap) => ListView(children: [
                  for (final d in snap.data?.docs ?? <_Doc>[])
                    ListTile(
                      title: Text('${d.data()['name']}'),
                      subtitle: Text('${d.data()['text']}'),
                      onTap: () => _profile('${d.data()['uid']}'),
                    ),
                ]),
              ),
            ),
            TextField(
              controller: field,
              maxLength: 500,
              onChanged: (v) => text = v,
              decoration: InputDecoration(
                hintText: 'Escreva um comentário',
                counterText: '',
                suffixIcon: IconButton(
                  icon: const Icon(Icons.send_rounded, color: _blue),
                  onPressed: () {
                    final t = text.trim();
                    if (t.isEmpty) return;
                    field.clear();
                    text = '';
                    _run(() => col.add({'uid': uid, 'name': widget.state.displayName, 'text': t, 'at': FieldValue.serverTimestamp()}));
                  },
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _card(_Doc d, String uid, Map<String, Map<String, dynamic>> users) {
    final p = d.data();
    final author = '${p['uid']}';
    final name = '${users[author]?['name'] ?? p['name']}';
    final likes = List<String>.from(p['likes'] ?? const []);
    final liked = likes.contains(uid);
    final mine = author == uid;
    void delete() => _run(d.reference.delete);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 2),
      decoration: _box(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: InkWell(
              onTap: () => _profile(author),
              child: Row(children: [
                _avatar(users[author], name, 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, style: const TextStyle(color: kInk, fontWeight: FontWeight.w700)),
                    Text('${_ago(p['at'])} • Público', style: const TextStyle(color: kInkSoft, fontSize: 12)),
                  ]),
                ),
              ]),
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (v) => v == 'del' ? delete() : v == 'share' ? _share(p) : _profile(author),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'see', child: Text('Ver perfil')),
              const PopupMenuItem(value: 'share', child: Text('Compartilhar')),
              if (mine) const PopupMenuItem(value: 'del', child: Text('Excluir')),
            ],
          ),
        ]),
        if ('${p['text']}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${p['text']}')),
        if (p['img'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: GestureDetector(
              onTap: () => _zoom(p['img'] as String),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(_bytes(p['img'] as String), height: 100, fit: BoxFit.cover, gaplessPlayback: true),
              ),
            ),
          ),
        Row(children: [
          TextButton.icon(
            icon: Icon(liked ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: _blue),
            label: Text('${likes.length}'),
            onPressed: () => _run(() => d.reference.update(
                {'likes': liked ? FieldValue.arrayRemove([uid]) : FieldValue.arrayUnion([uid])})),
          ),
          StreamBuilder(
            stream: d.reference.collection('comments').limit(100).snapshots(),
            builder: (context, s) => TextButton.icon(
              icon: const Icon(Icons.chat_bubble_outline_rounded),
              label: Text('${s.data?.docs.length ?? 0}'),
              onPressed: () => _comments(d.reference, uid),
            ),
          ),
          IconButton(tooltip: 'Compartilhar', icon: const Icon(Icons.reply_rounded, textDirection: TextDirection.rtl), onPressed: () => _share(p)),
          const Spacer(),
          if (mine) IconButton(tooltip: 'Excluir', icon: const Icon(Icons.delete_outline_rounded), onPressed: delete),
        ]),
      ]),
    );
  }

  void _zoom(String img) => showDialog<void>(context: context, builder: (_) => Dialog(child: InteractiveViewer(child: Image.memory(_bytes(img)))));

  Widget _side(String uid, List<_Doc> docs, Map<String, Map<String, dynamic>> users) {
    final top = docs.where((d) => d.data()['img'] != null).toList()
      ..sort((a, b) => (b.data()['likes'] as List).length.compareTo((a.data()['likes'] as List).length));
    Widget thumb(_Doc d) => GestureDetector(
          onTap: () => _zoom(d.data()['img'] as String),
          child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(_bytes(d.data()['img'] as String), fit: BoxFit.cover)),
        );
    final user = users[widget.profile];
    return ListView(padding: const EdgeInsets.all(14), children: [
      if (widget.profile != null)
        Container(
          padding: const EdgeInsets.all(20),
          decoration: _box(),
          child: Column(children: [
            _avatar(user, '${user?['name'] ?? '?'}', 48),
            const SizedBox(height: 10),
            Text('${user?['name'] ?? 'Jogador'}', style: const TextStyle(color: kInk, fontSize: 22, fontWeight: FontWeight.w700)),
            if ('${user?['bio'] ?? ''}'.isNotEmpty) Text('${user!['bio']}'),
            Text('${docs.length} publicações', style: const TextStyle(color: kInkSoft)),
          ]),
        )
      else ...[
        Container(
          padding: const EdgeInsets.all(6),
          decoration: _box(),
          child: Row(children: [
            IconButton(icon: Icon(_img == null ? Icons.photo_camera_rounded : Icons.check_circle_rounded, color: _blue), onPressed: _pick),
            Expanded(
              child: TextField(
                controller: _text,
                focusNode: _focus,
                maxLength: 500,
                decoration: const InputDecoration(hintText: 'O que você gostaria de compartilhar?', counterText: '', border: InputBorder.none),
              ),
            ),
            IconButton(icon: const Icon(Icons.send_rounded, color: _blue), onPressed: _busy ? null : () => _publish(uid)),
          ]),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: _box(),
          child: Column(children: [
            Row(children: [
              const Icon(Icons.local_fire_department_rounded, color: _blue),
              const SizedBox(width: 8),
              const Expanded(child: Text('Destaques', style: TextStyle(color: kInk, fontWeight: FontWeight.w700))),
              TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => Dialog(
                    child: SizedBox(width: 600, child: GridView.count(crossAxisCount: 3, padding: const EdgeInsets.all(12), crossAxisSpacing: 8, mainAxisSpacing: 8, children: [for (final d in top) thumb(d)])),
                  ),
                ),
                child: const Text('Ver mais >', style: TextStyle(color: _blue)),
              ),
            ]),
            if (top.isEmpty)
              const Text('As fotos mais curtidas aparecem aqui.')
            else
              Row(children: [
                for (var i = 0; i < 4; i++)
                  Expanded(child: Padding(padding: const EdgeInsets.all(4), child: AspectRatio(aspectRatio: 2, child: i < top.length ? thumb(top[i]) : null))),
              ]),
          ]),
        ),
      ],
    ]);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
        future: _uid,
        builder: (context, login) {
          final uid = login.data;
          final own = widget.profile == null;
          return Scaffold(
            backgroundColor: kBg,
            appBar: AppBar(
              backgroundColor: const Color(0xff01030a),
              title: _query != null
                  ? TextField(
                      autofocus: true,
                      onChanged: (v) => setState(() => _query = v),
                      decoration: const InputDecoration(hintText: 'Pesquisar usuários e posts'),
                    )
                  : Row(children: [
                      const Icon(Icons.groups_rounded, color: _blue, size: 32),
                      const SizedBox(width: 12),
                      Text(own ? 'Comunidade' : 'Perfil'),
                    ]),
              actions: [
                IconButton(icon: Icon(_query == null ? Icons.search_rounded : Icons.close_rounded), onPressed: () => setState(() => _query = _query == null ? '' : null)),
                if (own && uid != null) IconButton(tooltip: 'Salvar ou recuperar perfil', icon: const Icon(Icons.account_circle_rounded), onPressed: _account),
                if (own) IconButton(icon: const Icon(Icons.edit_square), onPressed: _focus.requestFocus),
              ],
            ),
            floatingActionButton: own && uid != null
                ? FloatingActionButton(backgroundColor: _blue, shape: const CircleBorder(), onPressed: _pick, child: const Icon(Icons.image_rounded, color: kInk))
                : null,
            body: CustomPaint(
              painter: _Stripes(),
              child: login.hasError
                  ? const Center(child: Text('Sem conexão. Volte e abra de novo.'))
                  : uid == null
                      ? const Center(child: CircularProgressIndicator())
                      : StreamBuilder(
                          stream: _users,
                          builder: (context, us) => StreamBuilder(
                            stream: _posts,
                            builder: (context, ps) {
                              if (ps.hasError) return const Center(child: Text('Não foi possível carregar.'));
                              if (!ps.hasData) return const Center(child: CircularProgressIndicator());
                              final users = {for (final d in us.data?.docs ?? <_Doc>[]) d.id: d.data()};
                              final all = ps.data!.docs.toList();
                              if (!own) {
                                int when(_Doc d) => (d.data()['at'] as Timestamp?)?.millisecondsSinceEpoch ?? 1 << 52;
                                all.sort((a, b) => when(b).compareTo(when(a)));
                              }
                              final q = (_query ?? '').trim().toLowerCase();
                              final found = q.isEmpty
                                  ? <String>[]
                                  : users.keys.where((k) => '${users[k]!['name']}'.toLowerCase().contains(q)).toList();
                              final docs = all.where((d) => '${d.data()['name']} ${d.data()['text']}'.toLowerCase().contains(q)).toList();
                              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Expanded(
                                  flex: 4,
                                  child: ListView(padding: const EdgeInsets.fromLTRB(24, 12, 12, 24), children: [
                                    for (final k in found)
                                      ListTile(leading: _avatar(users[k], '${users[k]!['name']}'), title: Text('${users[k]!['name']}'), onTap: () => _profile(k)),
                                    for (final d in docs) KeyedSubtree(key: ValueKey(d.id), child: _card(d, uid, users)),
                                    if (docs.isEmpty && found.isEmpty) const Center(child: Text('Nada por aqui ainda.')),
                                  ]),
                                ),
                                Expanded(flex: 6, child: _side(uid, all, users)),
                              ]);
                            },
                          ),
                        ),
            ),
          );
        },
      );
}

import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../session.dart';
import '../theme.dart';
import '../ui/widgets.dart';

typedef _Doc = QueryDocumentSnapshot<Map<String, dynamic>>;
FirebaseFirestore get _db => FirebaseFirestore.instance;
String _pair(String a, String b) => a.compareTo(b) < 0 ? '${a}_$b' : '${b}_$a';
Stream<QuerySnapshot<Map<String, dynamic>>> _mine(String me) =>
    _db.collection('friendships').where('users', arrayContains: me).snapshots();
String _other(Map<String, dynamic> f, String me) => (f['users'] as List).firstWhere((u) => u != me) as String;
bool _online(Map<String, dynamic>? u) {
  final seen = u?['seen'];
  return seen is Timestamp && DateTime.now().difference(seen.toDate()).inMinutes < 5;
}

/// Botão de amizade mostrado no perfil de outra pessoa.
class FriendButton extends StatefulWidget {
  final String me, other, name;
  const FriendButton({super.key, required this.me, required this.other, required this.name});
  @override
  State<FriendButton> createState() => _FriendButtonState();
}

class _FriendButtonState extends State<FriendButton> {
  late final _stream = _mine(widget.me);
  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: _stream,
        builder: (context, snap) {
          if (!snap.hasData) return const SizedBox.shrink();
          final id = _pair(widget.me, widget.other);
          final ref = _db.collection('friendships').doc(id);
          final f = snap.data!.docs.where((d) => d.id == id).firstOrNull?.data();
          final (label, VoidCallback action) = f == null
              ? (
                  'Adicionar amigo',
                  () => ref.set({
                        'users': [widget.me, widget.other]..sort(),
                        'from': widget.me,
                        'status': 'pending'
                      })
                )
              : f['status'] == 'accepted'
                  ? (
                      'Conversar',
                      () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => PrivateChat(id: id, me: widget.me, name: widget.name)))
                    )
                  : f['from'] == widget.me
                      ? ('Cancelar pedido', () => ref.delete())
                      : ('Aceitar pedido', () => ref.update({'status': 'accepted'}));
          return Padding(
            padding: const EdgeInsets.only(top: 10),
            child: FilledButton(onPressed: action, child: Text(label)),
          );
        },
      );
}

/// Mantém o card da tela principal com os amigos reais e marca que você está online.
class FriendsCard extends StatefulWidget {
  final Widget Function(String subtitle, List<String> names, VoidCallback open) builder;
  const FriendsCard({super.key, required this.builder});
  @override
  State<FriendsCard> createState() => _FriendsCardState();
}

class _FriendsCardState extends State<FriendsCard> {
  String? _me;
  List<_Doc> _links = [], _users = [];
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _beat;

  @override
  void initState() {
    super.initState();
    _connect();
    _beat = Timer.periodic(const Duration(minutes: 2), (_) => _connect());
  }

  Future<void> _connect() async {
    try {
      final me = await entrar();
      if (!mounted) return;
      if (me != _me) {
        for (final s in _subs) {
          s.cancel();
        }
        _me = me;
        _subs
          ..clear()
          ..add(_mine(me).listen((q) => setState(() => _links = q.docs), onError: (_) {}))
          ..add(_db.collection('users').limit(200).snapshots().listen((q) => setState(() => _users = q.docs), onError: (_) {}));
      }
      await _db.collection('users').doc(me).set({'seen': FieldValue.serverTimestamp()}, SetOptions(merge: true));
    } catch (_) {
      // sem internet: tenta de novo no próximo ciclo
    }
  }

  @override
  void dispose() {
    _beat?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final users = {for (final d in _users) d.id: d.data()};
    final online = <String>[];
    var requests = 0;
    for (final d in _links) {
      final f = d.data();
      final u = users[_other(f, _me!)];
      if (f['status'] == 'accepted' && _online(u)) online.add('${u!['name'] ?? '?'}');
      if (f['status'] == 'pending' && f['from'] != _me) requests++;
    }
    return widget.builder(
      requests > 0 ? '$requests pedido(s) de amizade' : '${online.length} online',
      online.take(3).toList(),
      () {
        final me = _me;
        if (me == null) return;
        Navigator.push(context, MaterialPageRoute(builder: (_) => FriendsScreen(me: me)));
      },
    );
  }
}

class FriendsScreen extends StatefulWidget {
  final String me;
  const FriendsScreen({super.key, required this.me});
  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  late final _links = _mine(widget.me);
  final _users = _db.collection('users').limit(200).snapshots();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Amigos'), backgroundColor: kBg),
        body: Stack(fit: StackFit.expand, children: [
          const LunarWallpaper(dim: .45),
          StreamBuilder(
            stream: _users,
            builder: (context, us) => StreamBuilder(
              stream: _links,
              builder: (context, ls) {
                if (ls.hasError) return const Center(child: Text('Não foi possível carregar.'));
                if (!ls.hasData) return const Center(child: CircularProgressIndicator());
                final users = {for (final d in us.data?.docs ?? <_Doc>[]) d.id: d.data()};
                if (ls.data!.docs.isEmpty) {
                  return const Center(child: Text('Abra o perfil de alguém na Comunidade e toque em Adicionar amigo.'));
                }
                return ListView(padding: const EdgeInsets.all(16), children: [
                  for (final d in ls.data!.docs) _tile(d, users[_other(d.data(), widget.me)]),
                ]);
              },
            ),
          ),
        ]),
      );

  Widget _tile(_Doc d, Map<String, dynamic>? u) {
    final f = d.data();
    final name = '${u?['name'] ?? 'Jogador'}';
    final accepted = f['status'] == 'accepted';
    final incoming = !accepted && f['from'] != widget.me;
    return Card(
      color: kCard.withAlpha(230),
      child: ListTile(
        leading: Icon(Icons.circle, size: 14, color: _online(u) ? kOnline : kInkSoft),
        title: Text(name),
        subtitle: Text(accepted ? 'Toque para conversar' : incoming ? 'Quer ser seu amigo' : 'Pedido enviado'),
        onTap: accepted
            ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => PrivateChat(id: d.id, me: widget.me, name: name)))
            : null,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (incoming)
            IconButton(tooltip: 'Aceitar', icon: const Icon(Icons.check_rounded), onPressed: () => d.reference.update({'status': 'accepted'})),
          IconButton(tooltip: 'Remover', icon: const Icon(Icons.person_remove_rounded), onPressed: () => d.reference.delete()),
        ]),
      ),
    );
  }
}

class PrivateChat extends StatefulWidget {
  final String id, me, name;
  const PrivateChat({super.key, required this.id, required this.me, required this.name});
  @override
  State<PrivateChat> createState() => _PrivateChatState();
}

class _PrivateChatState extends State<PrivateChat> {
  final _text = TextEditingController();
  late final _col = _db.collection('friendships').doc(widget.id).collection('msgs');
  late final _stream = _col.orderBy('at', descending: true).limit(100).snapshots();

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    _text.clear();
    try {
      await _col.add({'from': widget.me, 'text': t, 'at': FieldValue.serverTimestamp()});
    } catch (_) {
      if (!mounted) return;
      _text.text = t;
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
        appBar: AppBar(title: Text(widget.name), backgroundColor: kCard),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: StreamBuilder(
                stream: _stream,
                builder: (context, snap) {
                  final docs = snap.data?.docs ?? <_Doc>[];
                  return ListView(reverse: true, padding: const EdgeInsets.all(12), children: [
                    for (final d in docs)
                      Align(
                        alignment: d.data()['from'] == widget.me ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 420),
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                              color: d.data()['from'] == widget.me ? kAccent : kCard, borderRadius: BorderRadius.circular(16)),
                          child: Text('${d.data()['text']}'),
                        ),
                      ),
                  ]);
                },
              ),
            ),
            TextField(
              controller: _text,
              maxLength: 1000,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(
                hintText: 'Mensagem',
                counterText: '',
                contentPadding: const EdgeInsets.all(14),
                suffixIcon: IconButton(icon: const Icon(Icons.send_rounded, color: kAccent), onPressed: _send),
              ),
            ),
          ]),
        ),
      );
}

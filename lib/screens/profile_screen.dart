import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../ui/art.dart';
import '../ui/avatar.dart';
import '../ui/motion.dart';
import '../ui/widgets.dart';
import 'details.dart';

String formatPlayTime(int seconds) {
  if (seconds < 60) return '0 min';
  final h = seconds ~/ 3600, m = (seconds % 3600) ~/ 60;
  return h == 0 ? '$m min' : '$h h $m min';
}

/// Perfil do jogador. Tudo fica salvo neste aparelho.
class ProfileScreen extends StatelessWidget {
  final AppState state;
  const ProfileScreen({super.key, required this.state});

  @override
  Widget build(BuildContext context) => LunarPage(
        title: 'Perfil',
        child: ListenableBuilder(
          listenable: state,
          builder: (context, _) => LayoutBuilder(
            builder: (context, box) => box.maxWidth < 620
                ? ListView(padding: const EdgeInsets.all(16), children: [_card(context), ..._sections(context)])
                : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(
                      width: 270,
                      child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 4, 8, 16), child: _card(context)),
                    ),
                    Expanded(
                      child: ListView(padding: const EdgeInsets.fromLTRB(8, 4, 16, 16), children: _sections(context)),
                    ),
                  ]),
          ),
        ),
      );

  static const _soft = TextStyle(color: kInkSoft, fontSize: 12);

  Widget _card(BuildContext context) {
    final s = state;
    final level = 1 + s.totalPlaySeconds ~/ 18000; // um nível a cada 5 horas
    return Appear(
      child: LunarPanel(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Tap(
            radius: 50,
            autofocus: true,
            onTap: () => _photoMenu(context),
            child: LunarAvatar(state: s, size: 92),
          ),
          const SizedBox(height: 10),
          Text(s.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: kInk, fontSize: 20, fontWeight: FontWeight.w800)),
          Text(kStatusNames[s.status], style: TextStyle(color: kStatusColors[s.status], fontSize: 12)),
          const SizedBox(height: 8),
          Text(s.bio.isEmpty ? 'Sem bio ainda.' : s.bio, textAlign: TextAlign.center, style: _soft),
          const SizedBox(height: 12),
          Text('Nível $level', style: const TextStyle(color: kInk, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: (s.totalPlaySeconds % 18000) / 18000,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
            color: kAccent,
            backgroundColor: const Color(0xff2b2f40),
          ),
          const SizedBox(height: 14),
          LunarButton(
            label: 'Editar perfil',
            icon: Icons.edit_rounded,
            primary: true,
            onTap: () => showLunarDialog<void>(context: context, builder: (_) => _EditProfile(state: s)),
          ),
          const SizedBox(height: 8),
          LunarButton(label: 'Trocar foto', icon: Icons.photo_camera_outlined, onTap: () => _photoMenu(context)),
          const SizedBox(height: 10),
          Text(
              [
                if (s.userName.isNotEmpty) 'Conta NVIDIA: ${s.userName}',
                'Perfil criado em ${_date(s.profileSince)}',
              ].join('\n'),
              textAlign: TextAlign.center,
              style: _soft),
        ]),
      ),
    );
  }

  static String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _pickPhoto(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final file = await ImagePicker()
          .pickImage(source: ImageSource.gallery, maxWidth: 384, maxHeight: 384, imageQuality: 85);
      if (file == null) return;
      state.setPhoto(await file.readAsBytes());
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Não foi possível abrir a foto.')));
    }
  }

  void _photoMenu(BuildContext context) {
    const names = ['Azul', 'Roxo', 'Rosa', 'Laranja', 'Verde', 'Cinza'];
    showLunarMenu(context, 'Foto do perfil', [
      (Icons.photo_library_outlined, 'Escolher da galeria', () => _pickPhoto(context)),
      for (var i = 0; i < names.length; i++)
        (Icons.circle, 'Avatar ${names[i].toLowerCase()} com inicial', () => state.setAvatarColor(i)),
    ]);
  }

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 0, 8),
        child: Text(t, style: const TextStyle(color: kInk, fontSize: 15, fontWeight: FontWeight.w800)),
      );

  Widget _stat(IconData icon, String value, String label) => LunarPanel(
        padding: const EdgeInsets.all(12),
        child: SizedBox(
          width: 108,
          child: Column(children: [
            Icon(icon, color: kAccent, size: 20),
            const SizedBox(height: 6),
            Text(value, maxLines: 1, style: const TextStyle(color: kInk, fontSize: 15, fontWeight: FontWeight.w800)),
            Text(label, style: _soft),
          ]),
        ),
      );

  Widget _games(BuildContext context, List<CloudItem> games, String empty) => games.isEmpty
      ? Padding(padding: const EdgeInsets.only(left: 4), child: Text(empty, style: _soft))
      : SizedBox(
          height: 128,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: games.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final g = games[i];
              final time = state.playSecondsOf(g);
              return SizedBox(
                width: 96,
                child: Column(children: [
                  Tap(
                    onTap: () => showDetails(context, state, g),
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: cardBox(14),
                      child: ClipRRect(borderRadius: BorderRadius.circular(13), child: SquareArt(g)),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(g.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kInk, fontSize: 11)),
                  if (time >= 60) Text(formatPlayTime(time), style: const TextStyle(color: kInkSoft, fontSize: 10)),
                ]),
              );
            },
          ),
        );

  List<Widget> _sections(BuildContext context) {
    final s = state;
    final recent = s.recentGames;
    final favs = s.favorites;
    final achievements = <(IconData, String, String, bool)>[
      (Icons.rocket_launch_outlined, 'Decolagem', 'Jogue pela primeira vez', s.sessions >= 1),
      (Icons.explore_outlined, 'Explorador', 'Abra 5 jogos diferentes', s.played.length >= 5),
      (Icons.favorite_border, 'Colecionador', 'Favorite 5 jogos', s.favs.length >= 5),
      (Icons.repeat_rounded, 'Frequente', 'Faça 20 sessões', s.sessions >= 20),
      (Icons.nightlight_outlined, 'Maratonista', 'Jogue 10 horas', s.totalPlaySeconds >= 36000),
    ];
    return [
      Appear(
        delay: 80,
        child: Wrap(spacing: 10, runSpacing: 10, children: [
          _stat(Icons.schedule_rounded, formatPlayTime(s.totalPlaySeconds), 'Tempo jogado'),
          _stat(Icons.play_circle_outline_rounded, '${s.sessions}', 'Sessões'),
          _stat(Icons.sports_esports_outlined, '${s.played.length}', 'Jogos abertos'),
          _stat(Icons.favorite_border, '${s.favs.length}', 'Favoritos'),
        ]),
      ),
      _title('Jogados recentemente'),
      Appear(delay: 140, child: _games(context, recent, 'Os jogos que você abrir aparecem aqui.')),
      _title('Favoritos'),
      Appear(delay: 200, child: _games(context, favs, 'Favorite um jogo para ele aparecer aqui.')),
      _title('Conquistas (${achievements.where((a) => a.$4).length} de ${achievements.length})'),
      Appear(
        delay: 260,
        child: Wrap(spacing: 10, runSpacing: 10, children: [
          for (final a in achievements)
            Opacity(
              opacity: a.$4 ? 1 : 0.4,
              child: LunarPanel(
                padding: const EdgeInsets.all(12),
                child: SizedBox(
                  width: 190,
                  child: Row(children: [
                    Icon(a.$4 ? a.$1 : Icons.lock_outline_rounded, color: a.$4 ? kAccent : kInkSoft, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(a.$2, style: const TextStyle(color: kInk, fontSize: 13, fontWeight: FontWeight.w700)),
                        Text(a.$3, style: _soft),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    ];
  }
}

class _EditProfile extends StatefulWidget {
  final AppState state;
  const _EditProfile({required this.state});
  @override
  State<_EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends State<_EditProfile> {
  late final _name = TextEditingController(text: widget.state.displayName);
  late final _bio = TextEditingController(text: widget.state.bio);
  late int _status = widget.state.status;

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  Widget _field(TextEditingController c, String label, int max) => TextField(
        controller: c,
        maxLength: max,
        cursorColor: kAccent,
        style: const TextStyle(color: kInk, fontSize: 14),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: kInkSoft),
          enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: kRim)),
        ),
      );

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: const BorderSide(color: kRim)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _field(_name, 'Nome de exibição', 20),
              _field(_bio, 'Bio', 80),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (var i = 0; i < kStatusNames.length; i++)
                  LunarButton(label: kStatusNames[i], primary: _status == i, onTap: () => setState(() => _status = i)),
              ]),
              const SizedBox(height: 14),
              LunarButton(
                label: 'Salvar',
                icon: Icons.check_rounded,
                primary: true,
                onTap: () {
                  widget.state.saveProfile(_name.text, _bio.text, _status);
                  Navigator.of(context).pop();
                },
              ),
            ]),
          ),
        ),
      );
}

import 'package:flutter/material.dart';
import '../models.dart';
import '../state.dart';
import '../widgets/common.dart';
import '../widgets/pad_nav.dart';
import 'details.dart';

/// Tela inicial na horizontal. Todas as medidas vêm da imagem de referência (1672 x 941 px)
/// e são escaladas pela altura real da tela (k = altura / 941). Ocupa a tela toda: a barra do
/// topo (Shell) é desenhada por cima.
class HomeTab extends StatefulWidget {
  final AppState state;
  const HomeTab({super.key, required this.state});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  final _scroll = ScrollController();
  int? _focus;

  AppState get _s => widget.state;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  int _focusIndex(List<CloudItem> row) {
    if (row.isEmpty) return 0;
    var i = _focus;
    if (i == null) {
      final h = _s.highlight.id;
      i = row.indexWhere((g) => g.id == h);
      if (i < 0) i = 0;
    }
    return i.clamp(0, row.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final mq = MediaQuery.of(context);
    final k = mq.size.height / 941.0;
    double d(double px) => px * k;
    final padL = mq.padding.left;
    final padR = mq.padding.right;
    final width = mq.size.width;

    final row = s.homeRow;
    final fi = _focusIndex(row);
    final item = s.highlight;
    final free = item.title.toLowerCase().contains('fortnite');
    final desc = free ? 'Jogue de graça e viva grandes batalhas.' : item.summary;

    final cardW = d(652);

    return Stack(clipBehavior: Clip.none, children: [ // foco pelo controle: PadFocus em cada item
        // título "ROODLE GAMING"
        Positioned(
          left: padL + d(56),
          top: d(190),
          width: d(372),
          height: d(123),
          child: IgnorePointer(
            child: Image.asset(
              'assets/img/title.png',
              fit: BoxFit.fill,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => Text('ROODLE GAMING',
                  style: TextStyle(
                      color: kInk, fontSize: d(70), fontWeight: FontWeight.w900, fontStyle: FontStyle.italic)),
            ),
          ),
        ),
        // subtítulo
        Positioned(
          left: padL + d(61),
          top: d(333),
          child: Text('Seu jogo, nossas nuvens.',
              style: TextStyle(color: kInk, fontSize: ft(23, k))),
        ),
        // Jogar agora
        Positioned(
          left: padL + d(56),
          top: d(386),
          width: d(339),
          height: d(64),
          child: PadFocus(
            radius: d(32),
            autofocus: row.isEmpty,
            onActivate: () => openCloud(context, s, s.quickPlay),
            child: GestureDetector(
            onTap: () => openCloud(context, s, s.quickPlay),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: d(30)),
              decoration: BoxDecoration(
                color: const Color(0xcc141b66),
                borderRadius: BorderRadius.circular(d(32)),
                border: Border.all(color: kGold.withAlpha(210), width: 1.4),
                boxShadow: [BoxShadow(color: kGold.withAlpha(60), blurRadius: 18), const BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 6))],
              ),
              child: Row(children: [
                Icon(Icons.play_arrow_rounded, color: Colors.white, size: ic(38, k)),
                SizedBox(width: d(16)),
                Expanded(
                  child: Text('Jogar agora · Nuvem',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white, fontSize: ft(22, k), fontWeight: FontWeight.w500)),
                ),
                Icon(Icons.chevron_right_rounded, color: const Color(0xff9eaada), size: ic(30, k)),
              ]),
            ),
          )),
        ),
        // Destaque da Semana
        Positioned(
          right: padR + d(42),
          top: d(168),
          width: cardW,
          height: d(294),
          child: PadFocus(
            radius: d(28),
            onActivate: () => openCloud(context, s, item),
            child: _featureCard(context, k, item, desc, free),
          ),
        ),
        // título da linha
        Positioned(
          left: padL + d(58),
          right: padR + d(52),
          top: d(497),
          height: d(46),
          child: Row(children: [
            Icon(Icons.star_rounded, color: kStar, size: ic(34, k)),
            SizedBox(width: d(14)),
            Text(s.homeRowTitle,
                style: TextStyle(color: kInk, fontSize: ft(27, k), fontWeight: FontWeight.w800)),
            const Spacer(),
            PadFocus(
              radius: 12,
              onActivate: () => s.favorites.isNotEmpty ? s.showAllFavorites() : s.setTab(2),
              child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => s.favorites.isNotEmpty ? s.showAllFavorites() : s.setTab(2),
              child: Row(children: [
                Text('Ver mais', style: TextStyle(color: const Color(0xff7485ca), fontSize: ft(19, k))),
                SizedBox(width: d(10)),
                Icon(Icons.chevron_right_rounded, color: const Color(0xff7485ca), size: ic(26, k)),
              ]),
            )),
          ]),
        ),
        // linha de jogos
        Positioned(
          left: 0,
          right: 0,
          top: d(543),
          height: d(246),
          child: row.isEmpty
              ? Padding(
                  padding: EdgeInsets.only(left: padL + d(58)),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      s.catalogLoading && s.all.isEmpty
                          ? 'Carregando jogos…'
                          : 'Nenhum favorito ainda. Na Loja, segure um jogo para favoritar.',
                      style: TextStyle(color: kInkSoft, fontSize: ft(20, k)),
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  padding: EdgeInsets.only(left: padL + d(55), right: d(40)),
                  itemCount: row.length,
                  itemBuilder: (_, i) {
                    final on = i == fi;
                    return Padding(
                      padding: EdgeInsets.only(right: d(22)),
                      child: SizedBox(
                        width: d(203) + (on ? d(12) : 0),
                        child: Center(
                          child: SizedBox(
                            height: d(235) + (on ? d(8) : 0),
                            child: PadFocus(
                              ring: false,
                              radius: d(18),
                              autofocus: i == fi && _focus == null,
                              onActivate: () => openCloud(context, s, row[i]), // A: jogar
                              onY: () => s.toggleFav(row[i]), // Y: favoritar
                              onFocusChange: (f) {
                                if (f && _focus != i) setState(() => _focus = i);
                              },
                              child: PosterCard(
                                pad: false,
                                item: row[i],
                                k: k,
                                focused: on,
                                showPlay: i == 0,
                                onTap: () {
                                  setState(() => _focus = i);
                                  showDetails(context, s, row[i]);
                                },
                                onLongPress: () => s.toggleFav(row[i]),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        // dicas do controle
        Positioned(
          left: padL + d(52),
          top: d(835),
          child: Row(children: [
            HintPill(
                glyph: 'A',
                label: 'JOGAR',
                k: k,
                onTap: () {
                  if (row.isNotEmpty) openCloud(context, s, row[fi]);
                }),
            SizedBox(width: d(24)),
            HintPill(glyph: 'X', label: 'BUSCAR', k: k, onTap: () => s.setTab(2)),
            SizedBox(width: d(21)),
            HintPill(glyph: 'B', label: 'VOLTAR', k: k, onTap: () => setState(() => _focus = null)),
            SizedBox(width: d(20)),
            HintPill(
                glyph: 'Y',
                label: 'OPÇÕES',
                k: k,
                onTap: () {
                  if (row.isNotEmpty) s.toggleFav(row[fi]);
                }),
          ]),
        ),
    ]);
  }

  Widget _featureCard(BuildContext context, double k, CloudItem item, String desc, bool free) {
    double d(double px) => px * k;
    final s = _s;
    return GestureDetector(
      onTap: () => showDetails(context, s, item),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xd90b1142),
          borderRadius: BorderRadius.circular(d(28)),
          border: Border.all(color: kRim, width: 1),
          boxShadow: [
            const BoxShadow(color: Color(0x88000000), blurRadius: 24, offset: Offset(0, 10)),
            BoxShadow(color: kGold.withAlpha(34), blurRadius: d(26), offset: Offset(0, d(6))),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(d(28)),
          child: Stack(children: [
            // cabeçalho
            Positioned(
              left: d(27),
              top: d(15),
              child: Row(children: [
                Container(
                  width: d(6) < 2.5 ? 2.5 : d(6),
                  height: d(28),
                  decoration: BoxDecoration(color: const Color(0xff4fd2ff), borderRadius: BorderRadius.circular(3)),
                ),
                SizedBox(width: d(18)),
                Text('Destaque da Semana',
                    style: TextStyle(color: Colors.white, fontSize: ft(24, k), fontWeight: FontWeight.w800)),
              ]),
            ),
            // arte
            Positioned(
              left: d(20),
              top: d(58),
              width: d(364),
              height: d(218),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(d(14)),
                child: Cover(item, radius: 0, wide: true, alignment: const Alignment(0, -0.2)),
              ),
            ),
            // coluna da direita
            Positioned(
              left: d(408),
              top: d(62),
              child: Container(
                height: d(37),
                padding: EdgeInsets.symmetric(horizontal: d(16)),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: const Color(0xff2a2a9c), borderRadius: BorderRadius.circular(d(14))),
                child: Text(free ? 'Gratuito' : 'GeForce NOW',
                    style: TextStyle(color: const Color(0xffdfe3ff), fontSize: ft(19, k), fontWeight: FontWeight.w600)),
              ),
            ),
            Positioned(
              left: d(408),
              top: d(108),
              right: d(14),
              child: Text(item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white, fontSize: ft(32, k), fontWeight: FontWeight.w800)),
            ),
            Positioned(
              left: d(408),
              top: d(160),
              width: d(144),
              height: d(48),
              child: GestureDetector(
                onTap: () => openCloud(context, s, item),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xff141a55),
                    borderRadius: BorderRadius.circular(d(24)),
                    border: Border.all(color: kRim, width: 1),
                  ),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.play_arrow_rounded, color: Colors.white, size: ic(28, k)),
                    SizedBox(width: d(10)),
                    Text('Jogar', style: TextStyle(color: Colors.white, fontSize: ft(21, k), fontWeight: FontWeight.w500)),
                  ]),
                ),
              ),
            ),
            Positioned(
              left: d(408),
              top: d(232),
              right: d(14),
              child: Text(desc,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: const Color(0xff8392d0), fontSize: ft(20, k), height: 1.25)),
            ),
            // linha azul na borda de baixo
            Positioned(
              left: d(60),
              right: d(60),
              bottom: 0,
              height: 1.5,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [Color(0x004fd2ff), Color(0xcc4fd2ff), Color(0x004fd2ff)]),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state.dart';
import '../widgets/common.dart';
import '../widgets/pad_nav.dart';
import 'details.dart';

/// Biblioteca (seus jogos: favoritos e os que você já abriu) e Loja (catálogo todo, com pesquisa).
class LibraryTab extends StatefulWidget {
  final AppState state;
  final bool store;
  const LibraryTab({super.key, required this.state, this.store = false});
  @override
  State<LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends State<LibraryTab> {
  late final TextEditingController _ctl = TextEditingController(text: widget.state.query);
  final FocusNode _searchNode = FocusNode(skipTraversal: true); // só entra com o A

  @override
  void dispose() {
    _ctl.dispose();
    _searchNode.dispose();
    super.dispose();
  }

  Widget _chip(String t, bool on, VoidCallback f, double k, {bool autofocus = false}) {
    final a = accentOf(context);
    return PadFocus(
      radius: 40,
      autofocus: autofocus,
      onActivate: f,
      child: GestureDetector(
      onTap: f,
      child: Container(
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: 22 * k + 8),
        height: 52 * k + 14,
        decoration: BoxDecoration(
          gradient: on ? accentGradient(a) : const LinearGradient(colors: [Color(0xcc121a4e), Color(0x990f1641)]),
          borderRadius: BorderRadius.circular(40),
          border: Border.all(color: on ? kGoldLight.withAlpha(160) : const Color(0xff1a2670)),
        ),
        child: Text(t,
            style: TextStyle(color: on ? kOnGold : kInk, fontWeight: FontWeight.w800, fontSize: ft(19, k))),
      ),
    ));
  }

  Widget _search(AppState s, double k) {
    final a = accentOf(context);
    if (_ctl.text != s.query) {
      _ctl.value = TextEditingValue(text: s.query, selection: TextSelection.collapsed(offset: s.query.length));
    }
    final box = Container(
      height: 52 * k + 14,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: const Color(0xcc0f1640),
        borderRadius: BorderRadius.circular(40),
        border: Border.all(color: const Color(0xff1a2670)),
      ),
      child: Row(children: [
        const Icon(Icons.search, color: kInkSoft, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Focus(
            canRequestFocus: false,
            onKeyEvent: (n, e) {
              // B sai do campo de pesquisa
              if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.gameButtonB) {
                _searchNode.unfocus();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: TextField(
            focusNode: _searchNode,
            controller: _ctl,
            onChanged: s.setQuery,
            cursorColor: a,
            style: TextStyle(color: kInk, fontSize: ft(20, k)),
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: 'Pesquisar jogos...',
              hintStyle: TextStyle(color: kInkSoft, fontSize: ft(20, k)),
              isCollapsed: true,
            ),
          )),
        ),
        if (s.query.isNotEmpty)
          GestureDetector(
            onTap: () => s.setQuery(''),
            child: const Icon(Icons.close, color: kInk, size: 18),
          ),
      ]),
    );
    return PadFocus(
      radius: 40,
      autofocus: true,
      onActivate: () => _searchNode.requestFocus(), // A abre o teclado
      child: box,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final a = accentOf(context);
    final mq = MediaQuery.of(context);
    final k = mq.size.height / 941.0;
    double d(double px) => px * k;
    final list = widget.store ? s.store : s.library;
    final hPad = d(55);

    final header = Padding(
      padding: EdgeInsets.fromLTRB(mq.padding.left + hPad, d(6), mq.padding.right + hPad, d(6)),
      child: Row(children: [
        if (widget.store)
          Expanded(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: d(700)), child: _search(s, k)))
        else ...[
          for (var i = 0; i < kChips.length; i++) ...[
            _chip(kChips[i], s.chip == i, () => s.setChip(i), k, autofocus: s.chip == i),
            const SizedBox(width: 10),
          ],
          const Spacer(),
        ],
        if (widget.store) ...[
          const SizedBox(width: 12),
          _chip('Gratuitos', !s.storeAll, () => s.setStoreAll(false), k),
          const SizedBox(width: 8),
          _chip('Todos', s.storeAll, () => s.setStoreAll(true), k),
          const SizedBox(width: 16),
        ],
        Text('${list.length} jogos',
            style: TextStyle(color: kInkSoft, fontSize: ft(18, k), fontWeight: FontWeight.w600)),
        if (widget.store ? (s.storeAll ? s.catalogAllLoading : s.freeLoading) : s.catalogLoading) ...[
          const SizedBox(width: 12),
          SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: a)),
        ],
      ]),
    );

    final Widget body;
    if (list.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
              widget.store
                  ? ((s.storeAll ? s.catalogAllLoading : s.freeLoading)
                      ? (s.storeAll ? 'Carregando o catálogo…' : 'Carregando os jogos gratuitos…')
                      : (s.query.trim().isEmpty
                          ? 'Não consegui carregar a lista de jogos do GeForce NOW.'
                          : 'Nada encontrado.'))
                  : (s.chip == 1
                      ? 'Nenhum favorito ainda. Segure um cartão na Loja para favoritar.'
                      : 'Sua biblioteca está vazia. Os jogos que você abrir e os favoritos aparecem aqui.'),
              textAlign: TextAlign.center,
              style: TextStyle(color: kInkSoft, fontSize: ft(22, k)),
            ),
            if (widget.store && !(s.storeAll ? s.catalogAllLoading : s.freeLoading) && s.query.trim().isEmpty) ...[
              const SizedBox(height: 16),
              NeonButton(
                  label: 'Tentar de novo',
                  icon: Icons.refresh,
                  onTap: () => s.storeAll ? s.refreshAllGames(force: true) : s.refreshFree(force: true)),
            ],
          ]),
        ),
      );
    } else {
      final grid = GridView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        cacheExtent: d(700), // mantém a linha de baixo/cima pronta para o foco do controle
        padding: EdgeInsets.fromLTRB(mq.padding.left + hPad, d(10), mq.padding.right + hPad, d(40)),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: d(300),
          mainAxisSpacing: d(24),
          crossAxisSpacing: d(24),
          childAspectRatio: 203 / 235,
        ),
        itemCount: list.length,
        itemBuilder: (_, i) => PosterCard(
          item: list[i],
          k: k,
          fav: s.isFav(list[i]),
          onTap: () => showDetails(context, s, list[i]),
          onLongPress: () => s.toggleFav(list[i]),
        ),
      );
      body = widget.store
          ? RefreshIndicator(
              color: a,
              onRefresh: () => s.storeAll ? s.refreshAllGames(force: true) : s.refreshFree(force: true),
              child: grid)
          : grid;
    }

    return Column(children: [header, Expanded(child: body)]);
  }
}

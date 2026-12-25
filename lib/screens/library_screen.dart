import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../ui/cover.dart';
import '../ui/motion.dart';
import '../ui/widgets.dart';
import 'details.dart';

/// Biblioteca (favoritos e jogos já abertos) e Lunar Store (catálogo, com busca).
class LibraryScreen extends StatefulWidget {
  final AppState state;
  final bool store;
  final bool search; // abre já no campo de busca
  const LibraryScreen({super.key, required this.state, this.store = false, this.search = false});
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  late final TextEditingController _ctl = TextEditingController(text: widget.state.query);
  final FocusNode _field = FocusNode(skipTraversal: true);

  @override
  void initState() {
    super.initState();
    if (widget.search) WidgetsBinding.instance.addPostFrameCallback((_) => _field.requestFocus());
  }

  @override
  void dispose() {
    _ctl.dispose();
    _field.dispose();
    super.dispose();
  }

  Widget _searchBox(AppState s) => Tap(
        radius: 24,
        onTap: () => _field.requestFocus(),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: cardBox(24),
          child: Row(children: [
            const Icon(Icons.search_rounded, color: kInkSoft, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: (n, e) {
                  if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.gameButtonB) {
                    _field.unfocus();
                    return KeyEventResult.handled;
                  }
                  return KeyEventResult.ignored;
                },
                child: TextField(
                  focusNode: _field,
                  controller: _ctl,
                  onChanged: s.setQuery,
                  cursorColor: kAccent,
                  style: const TextStyle(color: kInk, fontSize: 15),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isCollapsed: true,
                    hintText: 'Pesquisar jogos...',
                    hintStyle: TextStyle(color: kInkSoft),
                  ),
                ),
              ),
            ),
          ]),
        ),
      );

  Widget _game(AppState s, CloudItem g, bool first) => Tap(
        autofocus: first && !widget.search,
        onTap: () => showDetails(context, s, g),
        onLongPress: () => s.toggleFav(g),
        child: Container(
          decoration: cardBox(14),
          child: Stack(fit: StackFit.expand, children: [
            Cover(g, radius: 13),
            if (s.isFav(g))
              const Positioned(top: 8, right: 8, child: Icon(Icons.favorite, color: kAccent, size: 18)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final s = widget.state;
        final list = widget.store ? s.store : s.library;
        final loading =
            widget.store ? (s.storeAll ? s.catalogAllLoading : s.freeLoading) : s.catalogLoading;
        final chips = widget.store
            ? [
                LunarButton(label: 'Gratuitos', primary: !s.storeAll, onTap: () => s.setStoreAll(false)),
                LunarButton(label: 'Todos', primary: s.storeAll, onTap: () => s.setStoreAll(true)),
              ]
            : [
                for (var i = 0; i < kChips.length; i++)
                  LunarButton(label: kChips[i], primary: s.chip == i, onTap: () => s.setChip(i)),
                LunarButton(label: 'Atualizar', icon: Icons.refresh_rounded, onTap: () => s.refreshCatalog(force: true)),
              ];
        return LunarPage(
          title: widget.store ? 'Lunar Store' : 'Biblioteca',
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(children: [
                if (widget.store) Expanded(child: _searchBox(s)),
                for (final c in chips) Padding(padding: const EdgeInsets.only(left: 8), child: c),
                if (!widget.store) const Spacer(),
                const SizedBox(width: 14),
                Text('${list.length} jogos', style: const TextStyle(color: kInkSoft)),
                if (loading)
                  const Padding(
                    padding: EdgeInsets.only(left: 10),
                    child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
              ]),
            ),
            Expanded(
              child: list.isEmpty
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(
                          loading
                              ? 'Carregando…'
                              : widget.store
                                  ? 'Nada encontrado.'
                                  : (s.libraryError ?? 'Nenhum jogo nas contas conectadas.'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: kInkSoft),
                        ),
                        const SizedBox(height: 14),
                        if (!loading)
                          LunarButton(
                            label: 'Atualizar',
                            icon: Icons.refresh_rounded,
                            onTap: () => widget.store && s.storeAll
                                ? s.refreshAllGames(force: true)
                                : s.refreshCatalog(force: true),
                          ),
                      ]),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 140,
                        mainAxisSpacing: 14,
                        crossAxisSpacing: 14,
                        childAspectRatio: 2 / 3,
                      ),
                      itemCount: list.length,
                      itemBuilder: (_, i) =>
                          Appear(delay: i < 18 ? i * 30 : 0, child: _game(s, list[i], i == 0)),
                    ),
            ),
          ]),
        );
      },
    );
  }
}

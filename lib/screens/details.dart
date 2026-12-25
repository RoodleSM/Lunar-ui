import 'package:flutter/material.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../ui/cover.dart';
import '../ui/motion.dart';
import '../ui/widgets.dart';
import 'gfn_player.dart';

void openCloud(BuildContext context, AppState s, CloudItem g) {
  if (g.appId == '0') {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('O catálogo ainda está carregando. Tente em instantes.')));
    return;
  }
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => GfnPlayer(item: g, state: s)))
      .then((_) => s.checkSession()); // se o login caiu ao abrir o jogo, vai para a tela de entrada
}

void showDetails(BuildContext context, AppState s, CloudItem g) {
  showLunarDialog<void>(
    context: context,
    builder: (ctx) => ListenableBuilder(
      listenable: s,
      builder: (ctx, _) {
        const a = kAccent;
        final fav = s.isFav(g);
        final owned = g.isApp || s.isOwned(g); // sem o jogo: o botão vira "Adquirir"
        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: SingleChildScrollView(
              child: LunarPanel(
            radius: 22,
            padding: const EdgeInsets.all(18),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 100, height: 150, child: Cover(g, radius: 16)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(g.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: kInk, fontSize: 21, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      _chip(g.kind, a, true),
                      _chip(g.platform, a, false),
                      if (s.isFree(g)) _chip('Gratuito', a, false),
                    ]),
                    const SizedBox(height: 12),
                    Text(g.summary, style: const TextStyle(color: kInkSoft, fontSize: 14, height: 1.3)),
                    if (!owned) ...[
                      const SizedBox(height: 10),
                      Text(
                          'Este jogo não está na sua biblioteca. Ao tocar em Adquirir, abrimos a sessão do GeForce NOW '
                          'com a Steam aberta na página do jogo, para você comprar por lá.',
                          style: TextStyle(color: a, fontSize: 13, height: 1.3)),
                    ],
                  ]),
                ),
              ]),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(
                  flex: 3,
                  child: LunarButton(
                    label: g.isApp ? 'Abrir' : (owned ? 'Jogar' : 'Adquirir'),
                    icon: owned ? Icons.play_arrow_rounded : Icons.shopping_cart_outlined,
                    primary: true,
                    autofocus: true,
                    onTap: () {
                      Navigator.of(ctx).pop();
                      openCloud(context, s, g);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: LunarButton(
                    label: fav ? 'Remover' : 'Favoritar',
                    icon: fav ? Icons.favorite : Icons.favorite_border,
                    onTap: () => s.toggleFav(g),
                  ),
                ),
              ]),
            ]),
            ),
            ),
          ),
        );
      },
    ),
  );
}

Widget _chip(String t, Color a, bool filled) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: filled ? a : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: a, width: 1.2),
      ),
      child: Text(t,
          style: TextStyle(
              color: kInk,
              fontWeight: FontWeight.w700,
              fontSize: 12)),
    );

import 'package:flutter/material.dart';
import '../build_info.dart';
import '../data/notices.dart';
import '../gfn/gfn.dart';
import '../theme.dart';
import '../ui/motion.dart';
import '../ui/widgets.dart';

class NoticesScreen extends StatelessWidget {
  const NoticesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final n = Notices.instance;
    return LunarPage(
      title: 'Notificações',
      child: ListenableBuilder(
        listenable: n,
        builder: (context, _) {
          final items = n.items;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 20), children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              LunarButton(
                  label: n.checking ? 'Verificando…' : 'Verificar agora',
                  icon: Icons.refresh_rounded,
                  autofocus: true,
                  onTap: n.refresh),
              LunarButton(label: 'Marcar como lidas', icon: Icons.done_all_rounded, onTap: () => n.markRead(items)),
              LunarButton(
                  label: 'Atualizações: ${n.showUpdates ? 'sim' : 'não'}',
                  primary: n.showUpdates,
                  onTap: () => n.setShow(updates: !n.showUpdates)),
              LunarButton(
                  label: 'Avisos: ${n.showCustom ? 'sim' : 'não'}',
                  primary: n.showCustom,
                  onTap: () => n.setShow(custom: !n.showCustom)),
            ]),
            const SizedBox(height: 14),
            if (items.isEmpty) const Text('Nada por aqui.', style: TextStyle(color: kInkSoft)),
            for (var i = 0; i < items.length; i++) _item(n, items[i], i),
            const SizedBox(height: 14),
            Text(kBuild == 0 ? 'Versão de teste' : 'Versão $kBuild · atualização ${n.patchNumber ?? 0}',
                style: const TextStyle(color: kInkSoft, fontSize: 11)),
          ]);
        },
      ),
    );
  }

  Widget _item(Notices n, Notice item, int i) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Appear(
          delay: i < 10 ? i * 50 : 0,
          child: Tap(
            radius: 16,
            onTap: () {
              n.markRead([item]);
              if (item.url.startsWith('https://')) Gfn.openUrl(item.url).catchError((_) => false);
            },
            child: LunarPanel(
              radius: 16,
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Icon(item.update ? Icons.system_update_rounded : Icons.campaign_outlined,
                    color: item.update ? kAccent : kInk, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(item.title, style: const TextStyle(color: kInk, fontSize: 14, fontWeight: FontWeight.w700)),
                    if (item.message.isNotEmpty)
                      Text(item.message, style: const TextStyle(color: kInkSoft, fontSize: 12)),
                  ]),
                ),
                if (!n.isRead(item))
                  Container(width: 10, height: 10, decoration: const BoxDecoration(color: kAccent, shape: BoxShape.circle)),
              ]),
            ),
          ),
        ),
      );
}

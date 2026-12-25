import 'dart:async';
import 'package:flutter/material.dart';
import '../data/notices.dart';
import '../theme.dart';
import 'widgets.dart';

/// Card que aparece por alguns segundos no canto superior direito quando chega uma notificação nova.
/// Não pega o foco (teclado/controle continuam na tela) e não aparece durante o jogo.
class NoticeToast extends StatefulWidget {
  final VoidCallback onOpen;
  const NoticeToast({super.key, required this.onOpen});

  @override
  State<NoticeToast> createState() => _NoticeToastState();
}

class _NoticeToastState extends State<NoticeToast> {
  final _n = Notices.instance;
  Notice? _current;
  bool _visible = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _n.addListener(_next);
    WidgetsBinding.instance.addPostFrameCallback((_) => _next());
  }

  @override
  void dispose() {
    _n.removeListener(_next);
    _timer?.cancel();
    super.dispose();
  }

  void _next() {
    if (!mounted || _timer != null) return;
    final item = _n.takePopup();
    if (item == null) return;
    setState(() {
      _current = item;
      _visible = true;
    });
    _timer = Timer(const Duration(seconds: 6), _hide);
  }

  void _hide() {
    _timer?.cancel();
    if (!mounted) return;
    setState(() => _visible = false);
    // espera a animação de saída antes de mostrar o próximo
    _timer = Timer(const Duration(milliseconds: 400), () {
      _timer = null;
      _next();
    });
  }

  @override
  Widget build(BuildContext context) {
    final item = _current;
    if (item == null) return const SizedBox.shrink();
    return SafeArea(
      child: Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: IgnorePointer(
            ignoring: !_visible,
            child: AnimatedSlide(
              offset: _visible ? Offset.zero : const Offset(1.2, 0),
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              child: AnimatedOpacity(
                opacity: _visible ? 1 : 0,
                duration: const Duration(milliseconds: 300),
                child: GestureDetector(
                  onTap: () {
                    _n.markRead([item]);
                    _hide();
                    widget.onOpen();
                  },
                  child: Material(
                    type: MaterialType.transparency,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: LunarPanel(
                        radius: 16,
                        padding: const EdgeInsets.all(14),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(item.update ? Icons.system_update_rounded : Icons.notifications_rounded,
                              color: kAccent, size: 24),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: kInk, fontSize: 14, fontWeight: FontWeight.w700)),
                                if (item.message.isNotEmpty)
                                  Text(item.message,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: kInkSoft, fontSize: 12)),
                              ],
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

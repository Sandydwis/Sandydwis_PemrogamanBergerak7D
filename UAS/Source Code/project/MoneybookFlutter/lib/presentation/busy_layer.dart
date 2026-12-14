import '../l10n/language.dart';

import 'package:flutter/material.dart';

import 'palette.dart';

class BusyLayer extends StatelessWidget {
  const BusyLayer({
    super.key,
    required this.busy,
    required this.child,
    this.label = 'Memproses…',
  });

  final bool busy;
  final Widget child;
  final String label;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ExcludeSemantics(excluding: busy, child: child),
      if (busy)
        const Positioned.fill(
          child: ModalBarrier(dismissible: false, color: Colors.transparent),
        ),
      IgnorePointer(
        child: AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          child: busy
              ? ColoredBox(
                  key: const ValueKey('loading-overlay'),
                  color: const Color(0x22FFFFFF),
                  child: Center(
                    child: Semantics(
                      liveRegion: true,
                      label: tr(label),
                      child: Material(
                        color: white,
                        shape: RoundedRectangleBorder(
                          side: const BorderSide(color: line),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Padding(
                          padding: EdgeInsets.all(16),
                          child: SizedBox.square(
                            dimension: 28,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              : const SizedBox.expand(key: ValueKey('loading-idle')),
        ),
      ),
    ],
  );
}

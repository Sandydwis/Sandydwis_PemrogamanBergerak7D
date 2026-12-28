import '../l10n/language.dart';

import 'package:flutter/material.dart';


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
              : const Duration(milliseconds: 245),
          reverseDuration: const Duration(milliseconds: 95),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation.drive(CurveTween(curve: const Interval(.5, 1))),
            child: child,
          ),
          child: busy
              ? ColoredBox(
                  key: const ValueKey('loading-overlay'),
                  color: const Color(0x22FFFFFF),
                  child: Center(
                    child: Semantics(
                      liveRegion: true,
                      label: tr(label),
                      child: const SizedBox.square(
                        dimension: 24,
                        child: CircularProgressIndicator(strokeWidth: 2.25),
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

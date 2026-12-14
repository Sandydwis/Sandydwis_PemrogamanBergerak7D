import 'package:flutter/material.dart';

Widget moneyPageTransition(
  Widget child,
  Animation<double> animation, {
  double offset = 0.025,
}) => FadeTransition(
  opacity: animation,
  child: SlideTransition(
    position: Tween<Offset>(begin: Offset(offset, 0), end: Offset.zero)
        .animate(animation),
    child: child,
  ),
);

class MoneyPageTransitions extends PageTransitionsBuilder {
  const MoneyPageTransitions();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 220);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 170);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return moneyPageTransition(child, animation.drive(
      CurveTween(curve: Curves.easeOutCubic),
    ));
  }
}

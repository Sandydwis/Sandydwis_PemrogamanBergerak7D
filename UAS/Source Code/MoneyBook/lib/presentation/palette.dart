import 'package:flutter/material.dart';

import 'motion.dart';

const ink = Color(0xFF251F17);
const ochre = Color(0xFF80530B);
const muted = Color(0xFF695E4A);
const paper = Color(0xFFFBF8F0);
const cream = Color(0xFFF9EED2);
const line = Color(0xFFE9E1D0);
const gold = Color(0xFFE9B747);
const brown = Color(0xFF37270F);
const expenseInk = Color(0xFFA33C30);
const blush = Color(0xFFF9EDE7);
const white = Colors.white;

OutlineInputBorder fieldBorder([Color color = line]) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(12),
  borderSide: BorderSide(color: color),
);

ThemeData moneyBookTheme() => ThemeData(
  useMaterial3: true,
  pageTransitionsTheme: const PageTransitionsTheme(builders: {
    TargetPlatform.android: MoneyPageTransitions(),
  }),
  colorScheme: ColorScheme.fromSeed(
    seedColor: ochre,
    primary: ochre,
    onPrimary: white,
    surface: white,
    onSurface: ink,
    error: expenseInk,
    outline: line,
  ),
  scaffoldBackgroundColor: white,
  cardTheme: CardThemeData(
    elevation: 0,
    color: white,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
    ),
  ),
  visualDensity: VisualDensity.standard,
  dividerColor: line,
  dividerTheme: const DividerThemeData(color: Color(0xFFF0EBE2), thickness: .5),
  appBarTheme: const AppBarTheme(
    backgroundColor: white,
    foregroundColor: ink,
    surfaceTintColor: Colors.transparent,
    scrolledUnderElevation: 0,
    centerTitle: false,
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: const Color(0xFFFAF8F3),
    isDense: true,
    border: fieldBorder(Colors.transparent),
    enabledBorder: fieldBorder(Colors.transparent),
    focusedBorder: fieldBorder(ochre),
    errorBorder: fieldBorder(expenseInk),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    hintStyle: const TextStyle(color: muted),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size(48, 49),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(
        fontWeight: FontWeight.w700,
      ),
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(48, 46),
      side: const BorderSide(color: line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      textStyle: const TextStyle(
        fontWeight: FontWeight.w700,
      ),
    ),
  ),
  dialogTheme: const DialogThemeData(
    backgroundColor: white,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(20)),
    ),
  ),
  chipTheme: ChipThemeData(
    backgroundColor: white,
    selectedColor: cream,
    side: BorderSide.none,
    shape: const StadiumBorder(),
    padding: const EdgeInsets.symmetric(horizontal: 4),
    showCheckmark: false,
    labelStyle: const TextStyle(
      fontSize: 11,
      color: ink,
      fontWeight: FontWeight.w700,
    ),
  ),
  snackBarTheme: const SnackBarThemeData(
    backgroundColor: brown,
    contentTextStyle: TextStyle(color: white),
    behavior: SnackBarBehavior.floating,
  ),
  textTheme: const TextTheme(
    headlineMedium: TextStyle(
      fontWeight: FontWeight.w800,
      color: ink,
      fontSize: 30,
    ),
    titleLarge: TextStyle(
      fontWeight: FontWeight.w800,
      color: ink,
      fontSize: 18,
    ),
    bodyMedium: TextStyle(color: ink, fontSize: 14, height: 1.35),
  ),
);

class MoneyIconTile extends StatelessWidget {
  const MoneyIconTile(
    this.icon, {
    super.key,
    this.size = 40,
    this.fill = cream,
    this.color = ochre,
  });

  final IconData icon;
  final double size;
  final Color fill;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (icon == Icons.account_balance_wallet_outlined && size == 33) {
      return MoneyBrandMark(size: size);
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(size * .25),
      ),
      child: Icon(icon, color: color, size: size * .54),
    );
  }
}


class MoneyBrandMark extends StatelessWidget {
  const MoneyBrandMark({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/branding/moneybook_logo.png',
    width: size,
    height: size,
    fit: BoxFit.contain,
    excludeFromSemantics: true,
  );
}

class MoneyBrandLockup extends StatelessWidget {
  const MoneyBrandLockup({super.key});

  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      MoneyBrandMark(size: 42),
      SizedBox(width: 10),
      Text('MoneyBook', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
    ],
  );
}

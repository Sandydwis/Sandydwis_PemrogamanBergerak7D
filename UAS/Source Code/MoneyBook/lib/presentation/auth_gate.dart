import 'package:flutter/material.dart';

import '../data/auth_service.dart';
import '../l10n/language.dart';
import 'login_page.dart';
import 'motion.dart';
import 'register_page.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.auth,
    this.onAuthenticated,
    this.onGuest,
    this.message,
  });
  final AuthService auth;
  final VoidCallback? onAuthenticated, onGuest;
  final String? message;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _showRegister = false;
  String? _notice;

  void _finish() {
    final callback = widget.onAuthenticated;
    if (callback != null) {
      callback();
    } else {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero : const Duration(milliseconds: 205),
    switchInCurve: Curves.easeOutCubic,
    transitionBuilder: (child, animation) => moneyPageTransition(child, animation),
    child: _showRegister
      ? RegisterPage(
          key: const ValueKey('register'),
          auth: widget.auth,
          onVerificationSent: () => setState(() {
            _showRegister = false;
            _notice = 'Buka tautan verifikasi di email, lalu masuk ke MoneyBook.';
          }),
          onLoginTap: () => setState(() => _showRegister = false),
        )
      : LoginPage(
          key: const ValueKey('login'),
          auth: widget.auth,
          onAuthenticated: _finish,
          onGuest: widget.onGuest,
          message: _notice == null ? widget.message : tr(_notice!),
          onRegisterTap: () => setState(() => _showRegister = true),
        ),
  );
}

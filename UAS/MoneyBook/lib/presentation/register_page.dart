import 'dart:convert';

import '../l10n/language.dart';

import 'package:flutter/material.dart';

import '../data/auth_service.dart';
import 'palette.dart';
import 'busy_layer.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({
    super.key,
    required this.auth,
    required this.onVerificationSent,
    required this.onAuthenticated,
    required this.onLoginTap,
  });

  final AuthService auth;
  final ValueChanged<String> onVerificationSent;
  final VoidCallback onAuthenticated;
  final VoidCallback onLoginTap;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();

  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();

  bool _obscurePassword = true;
  bool _loading = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate() || _loading) return;

    setState(() => _loading = true);

    try {
      final message = await widget.auth.register(
        name: _name.text,
        email: _email.text,
        password: _password.text,
        passwordConfirmation: _confirmation.text,
      );

      if (!mounted) return;
      widget.onVerificationSent(message);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            localizedError(error.toString().replaceFirst('Exception: ', '')),
          ),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _googleLogin() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final signedIn = await widget.auth.loginWithGoogle();
      if (mounted && signedIn) widget.onAuthenticated();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(localizedError(error.toString().replaceFirst('Exception: ', ''))),
        ));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    required IconData icon,
    TextInputType? type,
    bool secret = false,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: muted,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          enabled: !_loading,
          keyboardType: type,
          obscureText: secret && _obscurePassword,
          autocorrect: !secret,
          enableSuggestions: !secret,
          textInputAction: TextInputAction.next,
          validator: validator,
          decoration: InputDecoration(
            prefixIcon: Icon(icon, size: 17),
            suffixIcon: !secret
                ? null
                : IconButton(
                    tooltip: _obscurePassword
                        ? tr("Tampilkan kata sandi")
                        : tr("Sembunyikan kata sandi"),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 17,
                    ),
                  ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_loading,
    child: Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: tr("Kembali"),
          onPressed: _loading ? null : widget.onLoginTap,
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: BusyLayer(
        busy: _loading,
        label: tr("Membuat akun"),
        child: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
                    children: [
                      const MoneyBrandLockup(),
                      const SizedBox(height: 22),
                      Text(tr("Buat akun"), style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 26),
                      _field(
                        tr("Nama"),
                        _name,
                        icon: Icons.person_rounded,
                        validator: (value) =>
                            value == null ||
                                value.trim().isEmpty ||
                                value.trim().length > 100
                            ? tr("Isi nama hingga 100 karakter.")
                            : null,
                      ),
                      _field(
                        tr("Email"),
                        _email,
                        icon: Icons.mail_rounded,
                        type: TextInputType.emailAddress,
                        validator: (value) =>
                            RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                .hasMatch((value ?? '').trim())
                            ? null
                            : tr("Masukkan email yang valid."),
                      ),
                      _field(
                        tr("Kata sandi"),
                        _password,
                        icon: Icons.lock_rounded,
                        secret: true,
                        validator: (value) {
                          final password = value ?? '';
                          if (password.length < 8) {
                            return tr("Gunakan minimal 8 karakter.");
                          }
                          if (utf8.encode(password).length > 72) {
                            return tr("Kata sandi terlalu panjang.");
                          }
                          return null;
                        },
                      ),
                      _field(
                        tr("Ulangi kata sandi"),
                        _confirmation,
                        icon: Icons.lock_rounded,
                        secret: true,
                        validator: (value) => value != _password.text
                            ? tr("Kata sandi belum sama.")
                            : null,
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: _loading ? null : _register,
                        child: Text(_loading ? tr("Memproses…") : tr("Daftar")),
                      ),
                      if (AuthService.supportsGoogleLogin) ...[
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _loading ? null : _googleLogin,
                          icon: const Icon(Icons.account_circle_outlined),
                          label: Text(tr('Daftar dengan Google')),
                        ),
                      ],
                      const SizedBox(height: 14),
                      OutlinedButton(
                        onPressed: _loading ? null : widget.onLoginTap,
                        child: Text(tr("Sudah punya akun? Masuk")),
                      ),
                    ],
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

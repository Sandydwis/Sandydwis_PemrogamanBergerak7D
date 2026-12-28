import '../l10n/language.dart';

import 'package:flutter/material.dart';

import '../data/auth_service.dart';
import 'palette.dart';
import 'busy_layer.dart';
import 'password_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    required this.auth,
    required this.onAuthenticated,
    required this.onRegisterTap,
    this.onGuest,
    this.message,
  });

  final AuthService auth;
  final VoidCallback onAuthenticated;
  final VoidCallback onRegisterTap;
  final VoidCallback? onGuest;
  final String? message;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _obscurePassword = true;
  bool _loading = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate() || _loading) return;

    setState(() => _loading = true);

    try {
      await widget.auth.login(email: _email.text, password: _password.text);

      if (!mounted) return;
      widget.onAuthenticated();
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              localizedError(error.toString().replaceFirst('Exception: ', '')),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resendVerification() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final message = await widget.auth.resendVerification(
        _email.text,
        _password.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(localizedError(message))));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              localizedError(error.toString().replaceFirst('Exception: ', '')),
            ),
          ),
        );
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
        actions: [
          IconButton(
            tooltip: tr('Bahasa'),
            onPressed: _loading ? null : () => Language.choose(context),
            icon: const Icon(Icons.language_rounded),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: BusyLayer(
        busy: _loading,
        label: tr("Sedang masuk"),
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
                      if (widget.message != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            widget.message!,
                            style: const TextStyle(color: ochre),
                          ),
                        ),
                      const SizedBox(height: 26),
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
                        validator: (value) => (value?.length ?? 0) < 1
                            ? tr("Kata sandi wajib diisi.")
                            : null,
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _loading
                              ? null
                              : () => Navigator.of(context).push<void>(
                                  MaterialPageRoute(
                                    builder: (_) => PasswordPage(
                                      auth: widget.auth,
                                      email: _email.text.trim(),
                                    ),
                                  ),
                                ),
                          child: Text(tr("Lupa kata sandi?")),
                        ),
                      ),
                      FilledButton(
                        onPressed: _loading ? null : _login,
                        child: Text(_loading ? tr("Memproses…") : tr("Masuk")),
                      ),
                      if (AuthService.supportsGoogleLogin) ...[
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _loading ? null : _googleLogin,
                          icon: const Icon(Icons.account_circle_outlined),
                          label: Text(tr('Masuk dengan Google')),
                        ),
                      ],
                      TextButton(
                        onPressed: _loading ? null : _resendVerification,
                        child: Text(tr("Kirim ulang verifikasi email")),
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton(
                        onPressed: _loading ? null : widget.onRegisterTap,
                        child: Text(tr("Belum punya akun? Daftar")),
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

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
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: CircleAvatar(
                          radius: 26,
                          backgroundColor: cream,
                          child: Icon(
                            Icons.account_balance_wallet_outlined,
                            color: ochre,
                            size: 25,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        'MoneyBook',
                        style: TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        tr("Gunakan email untuk mengakses akun MoneyBook."),
                        style: TextStyle(color: muted),
                      ),
                      if (widget.message != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            widget.message!,
                            style: const TextStyle(color: ochre),
                          ),
                        ),
                      const SizedBox(height: 26),
                      if (widget.auth.recentEmails.isNotEmpty)
                        PopupMenuButton<String>(
                          tooltip: tr("Pilih akun terakhir"),
                          onSelected: (email) {
                            _email.text = email;
                            _password.clear();
                          },
                          itemBuilder: (_) => [
                            for (final email in widget.auth.recentEmails)
                              PopupMenuItem(value: email, child: Text(email)),
                          ],
                          child: Padding(
                            padding: EdgeInsets.only(bottom: 15),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.switch_account_outlined,
                                  color: ochre,
                                  size: 21,
                                ),
                                SizedBox(width: 8),
                                Text(tr("Pilih akun terakhir")),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                        ),
                      _field(
                        tr("Email"),
                        _email,
                        icon: Icons.email_outlined,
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
                        icon: Icons.lock_outline,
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
                      const SizedBox(height: 14),
                      OutlinedButton(
                        onPressed: _loading ? null : widget.onRegisterTap,
                        child: Text(tr("Belum punya akun? Daftar")),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: paper,
                          foregroundColor: ink,
                        ),
                        onPressed: _loading
                            ? null
                            : (widget.onGuest ?? () => Navigator.pop(context)),
                        child: Text(tr("Lanjut tanpa akun")),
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

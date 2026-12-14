import '../l10n/language.dart';

import 'package:flutter/material.dart';

import '../data/auth_service.dart';
import 'busy_layer.dart';
import 'palette.dart';

class PasswordPage extends StatefulWidget {
  const PasswordPage({
    super.key,
    required this.auth,
    this.change = false,
    this.email,
  });

  final AuthService auth;
  final bool change;
  final String? email;

  @override
  State<PasswordPage> createState() => _PasswordPageState();
}

class _PasswordPageState extends State<PasswordPage> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirmation = TextEditingController();
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _current.dispose();
    _new.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.change) {
        await widget.auth.changePassword(
          _current.text,
          _new.text,
          _confirmation.text,
        );
        if (mounted) Navigator.of(context).pop(true);
      } else {
        await widget.auth.requestPasswordReset(
          _email.text,
          language: Language.current.value.code,
        );
        if (mounted) setState(() => _sent = true);
      }
    } catch (error) {
      if (mounted) {
        if (widget.change && !widget.auth.isLoggedIn) {
          Navigator.of(context).pop();
        } else {
          final text = error.toString();
          setState(
            () => _error = text.startsWith('Exception: ')
                ? localizedError(text.substring('Exception: '.length))
                : tr("Server belum dapat dihubungi. Coba lagi."),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _secret(
    String label,
    TextEditingController controller,
    String? Function(String?) validator,
    String hint,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: controller,
      obscureText: true,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: [hint],
      maxLength: 72,
      decoration: InputDecoration(labelText: label, counterText: ''),
      validator: validator,
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(),
      body: BusyLayer(
        busy: _busy,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: MoneyIconTile(
                      widget.change
                          ? Icons.lock_reset_rounded
                          : Icons.mark_email_unread_outlined,
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (_sent) ...[
                    Text(
                      tr("Periksa emailmu"),
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      tr(
                        "Jika alamat email terdaftar, tautan untuk membuat kata sandi baru akan dikirim.",
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(tr("Kembali ke halaman masuk")),
                    ),
                  ] else ...[
                    if (widget.change) ...[
                      _secret(
                        tr("Kata sandi saat ini"),
                        _current,
                        (value) => value?.isNotEmpty == true
                            ? null
                            : tr("Isi kata sandi saat ini."),
                        AutofillHints.password,
                      ),
                      _secret(
                        tr("Kata sandi baru"),
                        _new,
                        (value) => (value?.length ?? 0) >= 8
                            ? null
                            : tr("Gunakan minimal 8 karakter."),
                        AutofillHints.newPassword,
                      ),
                      _secret(
                        tr("Ulangi kata sandi baru"),
                        _confirmation,
                        (value) => value == _new.text
                            ? null
                            : tr("Kata sandi belum cocok."),
                        AutofillHints.newPassword,
                      ),
                      Text(
                        tr(
                          "Setelah menyimpan, masuk kembali dengan kata sandi baru.",
                        ),
                        style: TextStyle(color: muted),
                      ),
                    ] else ...[
                      Text(
                        tr("Masukkan email akun untuk menerima tautan reset."),
                        style: TextStyle(color: muted),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        decoration: InputDecoration(labelText: tr("Email")),
                        validator: (value) =>
                            RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                .hasMatch(value?.trim() ?? '')
                            ? null
                            : tr("Masukkan email yang valid."),
                      ),
                    ],
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: expenseInk),
                        ),
                      ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: Text(
                        widget.change
                            ? tr("Simpan kata sandi")
                            : tr("Kirim tautan reset"),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

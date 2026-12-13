import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/strings.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';

// Both flows use a numeric code sent by email instead of a link, so they work
// inside the app without a website or deep links.

/// Field for the emailed code (Supabase sends 6–10 digits depending on settings).
class _CodeField extends StatelessWidget {
  final TextEditingController controller;
  const _CodeField(this.controller);

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        style: const TextStyle(fontSize: 24, letterSpacing: 8, fontWeight: FontWeight.w700),
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
        decoration: InputDecoration(labelText: context.tr('code'), counterText: ''),
        validator: (v) => (v == null || v.length < 6) ? context.tr('invalidCode') : null,
      );
}

Widget _header(BuildContext context, IconData icon, String title, String body) => Column(children: [
      Icon(icon, size: 64, color: AppColors.primary),
      const SizedBox(height: 12),
      Text(title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(body, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 24),
    ]);

String _authError(BuildContext context, Object e) =>
    e is AuthException ? e.message : context.tr('error');

// ---------------------------------------------------------------------------

/// After sign-up (when "Confirm email" is on): enter the code from the email.
/// Pops `true` when the account is confirmed and the user is logged in.
class VerifyEmailScreen extends StatefulWidget {
  final String email;
  const VerifyEmailScreen({super.key, required this.email});
  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await db.auth.verifyOTP(type: OtpType.signup, email: widget.email, token: _code.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, _authError(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    try {
      await db.auth.resend(type: OtpType.signup, email: widget.email);
      if (mounted) showSnack(context, context.tr('codeSent'));
    } catch (e) {
      if (mounted) showSnack(context, _authError(context, e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(24), children: [
            _header(context, Icons.mark_email_read_outlined, context.tr('verifyEmailTitle'),
                context.tr('verifyEmailBody', args: {'email': widget.email})),
            _CodeField(_code),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _verify,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : Text(context.tr('verify')),
            ),
            TextButton(onPressed: _busy ? null : _resend, child: Text(context.tr('resendCode'))),
          ]),
        ),
      );
}

// ---------------------------------------------------------------------------

/// Forgot password: email → code + new password.
/// Pops `true` when the password is changed (the user is then logged in).
class ForgotPasswordScreen extends StatefulWidget {
  final String? initialEmail;
  const ForgotPasswordScreen({super.key, this.initialEmail});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail ?? '');
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await db.auth.resetPasswordForEmail(_email.text.trim());
      if (!mounted) return;
      setState(() => _codeSent = true);
      showSnack(context, context.tr('codeSent'));
    } catch (e) {
      if (mounted) showSnack(context, _authError(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await db.auth.verifyOTP(type: OtpType.recovery, email: _email.text.trim(), token: _code.text.trim());
      await db.auth.updateUser(UserAttributes(password: _password.text));
      if (!mounted) return;
      showSnack(context, context.tr('passwordChanged'));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, _authError(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(24), children: [
            _header(
              context,
              Icons.lock_reset,
              context.tr('resetPassword'),
              context.tr(_codeSent ? 'enterCodeAndPassword' : 'resetPasswordBody', args: {'email': _email.text.trim()}),
            ),
            TextFormField(
              controller: _email,
              enabled: !_codeSent,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: context.tr('email'), prefixIcon: const Icon(Icons.mail_outline)),
              validator: (v) => (v == null || !v.contains('@')) ? context.tr('invalidEmail') : null,
            ),
            if (_codeSent) ...[
              const SizedBox(height: 12),
              _CodeField(_code),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                obscureText: _obscure,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: context.tr('newPassword'),
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                validator: (v) => (v == null || v.length < 6) ? context.tr('shortPassword') : null,
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : (_codeSent ? _reset : _sendCode),
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : Text(context.tr(_codeSent ? 'saveNewPassword' : 'sendCode')),
            ),
            if (_codeSent)
              TextButton(onPressed: _busy ? null : _sendCode, child: Text(context.tr('resendCode'))),
          ]),
        ),
      );
}

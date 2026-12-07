import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_state.dart';
import '../config.dart';
import '../errors.dart';
import '../l10n/strings.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';
import 'otp_screens.dart';

class AuthScreen extends StatefulWidget {
  /// Opens on "create account" instead of "log in".
  final bool startWithSignup;
  const AuthScreen({super.key, this.startWithSignup = false});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  late bool _signup = widget.startWithSignup;
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _authSub?.cancel();
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      if (_signup) {
        final res = await db.auth.signUp(
          email: _email.text.trim(),
          password: _password.text,
          // Name is optional: use the start of the email until they set one.
          data: {
            'full_name': _name.text.trim().isNotEmpty ? _name.text.trim() : _email.text.trim().split('@').first,
          },
        );
        if (res.session == null) {
          // "Confirm email" is on: ask for the code that was emailed.
          if (!mounted) return;
          final ok = await Navigator.of(context).push<bool>(
            MaterialPageRoute(builder: (_) => VerifyEmailScreen(email: _email.text.trim())),
          );
          if (ok == true && mounted) Navigator.pop(context, true);
          return;
        }
      } else {
        await db.auth.signInWithPassword(email: _email.text.trim(), password: _password.text);
      }
      if (mounted) Navigator.pop(context, true);
    } on AuthException catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (e) {
      if (mounted) showSnack(context, context.tr('error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    setState(() => _busy = true);
    try {
      if (kIsWeb) {
        // Website: Google's page opens, then comes back here already logged in.
        await db.auth.signInWithOAuth(OAuthProvider.google, redirectTo: Uri.base.origin);
        return;
      }
      final google = GoogleSignIn(serverClientId: AppConfig.googleWebClientId, scopes: const ['email', 'profile']);
      GoogleSignInAccount? account;
      try {
        account = await google.signIn();
      } on PlatformException catch (e, st) {
        // The phone's Google sign-in refused (e.g. code 10: this build's signing key isn't registered).
        // Fall back to Google's page in the browser, which comes back to the app logged in.
        ErrorReports.report('google sign-in (native, using browser instead): $e', st);
        await _googleInBrowser();
        return;
      }
      if (account == null) return; // user cancelled
      final auth = await account.authentication;
      if (auth.idToken == null) throw 'No ID token';
      await db.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: auth.idToken!,
        accessToken: auth.accessToken,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e, st) {
      ErrorReports.report('google sign-in: $e', st);
      if (mounted) showSnack(context, context.tr('googleFailed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Google's own page in the browser; it returns to com.qetaatak://login-callback and the
  /// auth listener below closes this screen once the session arrives.
  Future<void> _googleInBrowser() async {
    _authSub ??= db.auth.onAuthStateChange.listen((e) {
      if (e.event == AuthChangeEvent.signedIn && mounted) Navigator.pop(context, true);
    });
    await db.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: 'com.qetaatak://login-callback',
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
  }

  StreamSubscription<AuthState>? _authSub;

  @override
  Widget build(BuildContext context) {
    final app = AppState.of(context);
    return Scaffold(
      appBar: AppBar(
        actions: [
          TextButton.icon(
            onPressed: app.toggle,
            icon: const Icon(Icons.language),
            label: Text(context.isAr ? 'English' : 'العربية'),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            children: [
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.asset('assets/brand/logo.png', width: 76, height: 76,
                      errorBuilder: (_, __, ___) =>
                          const Icon(Icons.settings_suggest_rounded, size: 72, color: AppColors.primary)),
                ),
              ),
              const SizedBox(height: 8),
              Text(context.tr(_signup ? 'signupTitle' : 'appName'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
              Text(context.tr(_signup ? 'signupSub' : 'loginToContinue'),
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700)),
              const SizedBox(height: 16),
              // The quickest way in: one tap with the phone's Google account (Android).
              if (AppConfig.googleWebClientId.isNotEmpty) ...[
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  onPressed: _busy ? null : _google,
                  icon: const Icon(Icons.g_mobiledata, size: 34),
                  label: Text(context.tr('continueGoogle'), style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  const Expanded(child: Divider()),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(context.tr('orEmail'))),
                  const Expanded(child: Divider()),
                ]),
                const SizedBox(height: 12),
              ],
              if (_signup) ...[
                const _Benefits(),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _name,
                  decoration: InputDecoration(
                    labelText: context.tr('nameOptional'),
                    prefixIcon: const Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: context.tr('email'), prefixIcon: const Icon(Icons.mail_outline)),
                validator: (v) => (v == null || !v.contains('@')) ? context.tr('invalidEmail') : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                obscureText: _obscure,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: context.tr('password'),
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                validator: (v) => (v == null || v.length < 6) ? context.tr('shortPassword') : null,
                onFieldSubmitted: (_) => _submit(),
              ),
              if (!_signup)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
                              builder: (_) => ForgotPasswordScreen(initialEmail: _email.text.trim()),
                            ));
                            if (ok == true && context.mounted) Navigator.pop(context, true);
                          },
                    child: Text(context.tr('forgotPassword')),
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : Text(context.tr(_signup ? 'signup' : 'login')),
              ),
              TextButton(
                onPressed: _busy ? null : () => setState(() => _signup = !_signup),
                child: Text(context.tr(_signup ? 'haveAccount' : 'noAccount')),
              ),
              if (_signup)
                Text(context.tr('signupSteps'),
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Why create an account (shown on the sign-up form).
class _Benefits extends StatelessWidget {
  const _Benefits();

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.chat_bubble_outline, 'benefitChat'),
      (Icons.add_circle_outline, 'benefitPost'),
      (Icons.notifications_active_outlined, 'benefitAlerts'),
      (Icons.travel_explore, 'benefitSearch'),
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(children: [
        for (final (icon, key) in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Icon(icon, size: 20, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(child: Text(context.tr(key), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
            ]),
          ),
      ]),
    );
  }
}

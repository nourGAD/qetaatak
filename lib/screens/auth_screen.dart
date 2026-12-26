import '../web_page_frame.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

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
  bool _agreed = false; // terms + privacy (Egypt's data protection law 151/2020)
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
    if (_signup && !_agreed) {
      showSnack(context, context.tr('mustAgree'));
      return;
    }
    setState(() => _busy = true);
    try {
      if (_signup) {
        final res = await db.auth.signUp(
          email: _email.text.trim(),
          password: _password.text,
          // Name is optional: use the start of the email until they set one.
          data: {
            'full_name': _name.text.trim().isNotEmpty ? _name.text.trim() : _email.text.trim().split('@').first,
            'terms_accepted_at': DateTime.now().toUtc().toIso8601String(),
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

  static bool get _isIos => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Sign in with Apple (iPhone): Apple's sheet → ID token → Supabase.
  Future<void> _apple() async {
    setState(() => _busy = true);
    try {
      final rnd = Random.secure();
      final raw = List.generate(32, (_) => '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'[rnd.nextInt(62)]).join();
      final cred = await SignInWithApple.getAppleIDCredential(
        scopes: const [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
        nonce: sha256.convert(utf8.encode(raw)).toString(),
      );
      final token = cred.identityToken;
      if (token == null) throw 'No Apple ID token';
      await db.auth.signInWithIdToken(provider: OAuthProvider.apple, idToken: token, nonce: raw);
      // Apple sends the name only the first time.
      final name = [cred.givenName, cred.familyName].whereType<String>().join(' ').trim();
      if (name.isNotEmpty) {
        try {
          await db.auth.updateUser(UserAttributes(data: {'full_name': name}));
        } catch (_) {}
      }
      if (mounted) Navigator.pop(context, true);
    } on SignInWithAppleAuthorizationException catch (e, st) {
      if (e.code != AuthorizationErrorCode.canceled) {
        ErrorReports.report('apple sign-in: $e', st);
        if (mounted) showSnack(context, context.tr('appleFailed'));
      }
    } catch (e, st) {
      ErrorReports.report('apple sign-in: $e', st);
      if (mounted) showSnack(context, context.tr('appleFailed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    setState(() => _busy = true);
    try {
      if (_isIos) {
        // No iPhone Google client set up: Google's page in the browser, back to the app logged in.
        await _googleInBrowser();
        return;
      }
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
            padding: EdgeInsets.fromLTRB(
              (((kIsWeb ? MediaQuery.sizeOf(context).width.clamp(0.0, 620.0) : MediaQuery.sizeOf(context).width) - 440) / 2).clamp(24.0, double.infinity).toDouble(),
              8,
              (((kIsWeb ? MediaQuery.sizeOf(context).width.clamp(0.0, 620.0) : MediaQuery.sizeOf(context).width) - 440) / 2).clamp(24.0, double.infinity).toDouble(),
              24,
            ),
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
                  textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 16),
              // iPhone: one tap with the Apple ID (Apple requires it next to any Google login).
              if (_isIos) ...[
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _busy ? null : _apple,
                  icon: const Icon(Icons.apple, size: 26),
                  label: Text(context.tr('continueApple'), style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(height: 10),
              ],
              // The quickest way in: one tap with the phone's Google account (Android, web; iPhone via Google's page).
              if (AppConfig.googleWebClientId.isNotEmpty) ...[
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  onPressed: _busy ? null : _google,
                  icon: const Icon(Icons.g_mobiledata, size: 34),
                  label: Text(context.tr('continueGoogle'), style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(height: 4),
                const _TermsLine(prefixKey: 'googleAgree'),
                const SizedBox(height: 8),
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
                validator: (v) => (v == null || v.length < (_signup ? 8 : 6)) ? context.tr('shortPassword') : null,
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
              if (_signup)
                CheckboxListTile(
                  value: _agreed,
                  onChanged: (v) => setState(() => _agreed = v ?? false),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const _TermsLine(prefixKey: 'iAgree', start: true),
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
                    textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
            ],
          ),
        ),
      ),
    ).webFrame(maxWidth: 620);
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


/// "I agree to the Terms and the Privacy policy" with both opening on the website.
class _TermsLine extends StatelessWidget {
  final String prefixKey;
  final bool start;
  const _TermsLine({required this.prefixKey, this.start = false});

  @override
  Widget build(BuildContext context) {
    Widget link(String key, String page) => InkWell(
          onTap: () => launchUrl(Uri.parse('https://qetaatak.com/$page'), mode: LaunchMode.externalApplication),
          child: Text(context.tr(key),
              style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w700,
                  decoration: TextDecoration.underline)),
        );
    return Wrap(
      alignment: start ? WrapAlignment.start : WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        Text(context.tr(prefixKey), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        link('terms', 'terms.html'),
        Text(context.tr('and'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        link('privacyPolicy', 'privacy.html'),
      ],
    );
  }
}

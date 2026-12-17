import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import 'admin_screen.dart';

/// admin.qetaatak.com (and /admin): its own sign-in with email and password,
/// then the admin dashboard. Any account that is not an admin is signed out again.
class AdminGate extends StatefulWidget {
  const AdminGate({super.key});

  @override
  State<AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends State<AdminGate> {
  StreamSubscription<AuthState>? _sub;
  Future<Profile?>? _profile;

  @override
  void initState() {
    super.initState();
    _check();
    _sub = db.auth.onAuthStateChange.listen((_) { if (mounted) setState(_check); });
  }

  void _check() => _profile = db.auth.currentSession == null ? null : Repo.myProfile();

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_profile == null) return const _AdminLogin();
    return FutureBuilder<Profile?>(
      future: _profile,
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (s.data?.isAdmin == true) return const AdminScreen(standalone: true);
        return _AdminLogin(error: context.tr('adminNotAdmin'), signOutFirst: true);
      },
    );
  }
}

class _AdminLogin extends StatefulWidget {
  final String? error;
  final bool signOutFirst;
  const _AdminLogin({this.error, this.signOutFirst = false});

  @override
  State<_AdminLogin> createState() => _AdminLoginState();
}

class _AdminLoginState extends State<_AdminLogin> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false, _hide = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.error;
    if (widget.signOutFirst) db.auth.signOut();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) return;
    setState(() { _busy = true; _error = null; });
    try {
      await db.auth.signInWithPassword(email: _email.text.trim(), password: _password.text);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message.toLowerCase().contains('confirm')
          ? context.tr('adminConfirmEmail') : context.tr('adminWrongLogin'));
    } catch (_) {
      if (mounted) setState(() => _error = context.tr('error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = context.tr('adminTypeEmailFirst'));
      return;
    }
    try {
      await db.auth.resetPasswordForEmail(email, redirectTo: Uri.base.origin);
      if (mounted) setState(() => _error = context.tr('adminResetSent'));
    } catch (_) {
      if (mounted) setState(() => _error = context.tr('error'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: const Color(0xFF13213A),
      body: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Card(child: Padding(padding: const EdgeInsets.all(24), child: AutofillGroup(child: Column(
          mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ClipRRect(borderRadius: BorderRadius.circular(16),
              child: Image.asset('assets/brand/logo.png', height: 64, errorBuilder: (_, __, ___) => const Icon(Icons.admin_panel_settings, size: 56))),
            const SizedBox(height: 12),
            Text(context.tr('adminLoginTitle'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(context.tr('adminLoginSub'), textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 20),
            TextField(controller: _email, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email],
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: context.tr('email'), prefixIcon: const Icon(Icons.alternate_email))),
            const SizedBox(height: 12),
            TextField(controller: _password, obscureText: _hide, autofillHints: const [AutofillHints.password],
              textDirection: TextDirection.ltr, onSubmitted: (_) => _signIn(),
              decoration: InputDecoration(labelText: context.tr('password'), prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => _hide = !_hide)))),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600))),
            const SizedBox(height: 18),
            FilledButton(onPressed: _busy ? null : _signIn,
              child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                           : Text(context.tr('adminLoginButton'))),
            TextButton(onPressed: _busy ? null : _reset, child: Text(context.tr('forgotPassword'))),
          ],
        )))),
      ))),
    );
  }
}

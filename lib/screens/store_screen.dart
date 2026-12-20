import '../web_page_frame.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../config.dart';
import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';
import 'contact_screen.dart';
import 'package:url_launcher/url_launcher.dart';

/// Store packages: request a subscription, or edit the store's name and bio when active.
class StoreScreen extends StatefulWidget {
  final Profile profile;
  const StoreScreen({super.key, required this.profile});
  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  late final _name = TextEditingController(text: widget.profile.storeName ?? widget.profile.name ?? '');
  late final _bio = TextEditingController(text: widget.profile.storeBio ?? '');
  late final _slug = TextEditingController(text: widget.profile.storeSlug ?? '');
  int _months = AppConfig.storePrices.keys.first;
  bool _busy = false;
  bool _pending = false;
  late Future<Map<String, dynamic>> _metrics = Repo.myStoreMetrics();

  @override
  void initState() {
    super.initState();
    Repo.pendingStoreRequest().then((s) {
      if (mounted && s != null) setState(() => _pending = true);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _request() async {
    if (_name.text.trim().length < 2) {
      showSnack(context, context.tr('storeNameRequired'));
      return;
    }
    // A few easy questions first; the answers go with the request and to the coordinator on WhatsApp.
    final answers = await showModalBottomSheet<Map<String, String>>(
      context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => _StoreQuestions(storeName: _name.text.trim(), months: _months));
    if (answers == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await Repo.requestStore(_name.text, _months, phone: answers['phone'], answers: answers);
      if (!mounted) return;
      setState(() => _pending = true);
      showSnack(context, context.tr('storeRequested'));
      final msg = [
        context.tr('storeWaIntro'),
        '${context.tr('storeName')}: ${_name.text.trim()}',
        '${context.tr('storeQPhone')}: ${answers['phone']}',
        '${context.tr('storeQType')}: ${answers['type']}',
        '${context.tr('storeQSells')}: ${answers['sells']}',
        '${context.tr('storeQCity')}: ${answers['city']}',
        '${context.tr('storeQCount')}: ${answers['count']}',
        if ((answers['link'] ?? '').isNotEmpty) '${context.tr('storeQLink')}: ${answers['link']}',
        '${context.tr('storeQMonths')}: $_months',
      ].join('\n');
      await launchUrl(Uri.https('wa.me', '/${Contacts.developer}', {'text': msg}), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveInfo() async {
    setState(() => _busy = true);
    try {
      await Repo.updateStoreInfo(_name.text, _bio.text);
      if (_slug.text.trim() != (widget.profile.storeSlug ?? '')) await Repo.setStoreSlug(_slug.text);
      if (mounted) showSnack(context, context.tr('saved'));
    } catch (e) {
      final m = '$e';
      if (mounted) {
        showSnack(context, context.tr(m.contains('taken') ? 'slugTaken' : m.contains('bad_slug') ? 'slugBad' : 'error'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final active = p.isStore;
    final until = p.storeUntil == null ? null : westernDigits(DateFormat.yMMMd(context.isAr ? 'ar' : 'en').format(p.storeUntil!.toLocal()));

    return Scaffold(
      appBar: AppBar(title: Text(context.tr(active ? 'myStore' : 'becomeStore'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF2B8A3E).withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.storefront, color: Color(0xFF2B8A3E)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(context.tr(active ? 'storeActive' : 'storeWhy'),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
            ]),
            const SizedBox(height: 10),
            if (active && until != null)
              Text(context.tr('storeUntil', args: {'d': until}))
            else
              for (final k in ['storeBenefit1', 'storeBenefit2', 'storeBenefit3', 'storeBenefit4'])
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.check_circle, size: 18, color: Color(0xFF2B8A3E)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(context.tr(k, args: {'n': '${AppConfig.freeListingLimit}'}),
                          style: const TextStyle(height: 1.4)),
                    ),
                  ]),
                ),
          ]),
        ),
        if (active) ...[
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: Text(context.tr('storePerformance'), style: Theme.of(context).textTheme.titleMedium)),
            IconButton(tooltip: context.tr('refresh'), icon: const Icon(Icons.refresh),
              onPressed: () => setState(() => _metrics = Repo.myStoreMetrics())),
          ]),
          Text(context.tr('storePerformanceHint'), style: Theme.of(context).textTheme.bodySmall),
          FutureBuilder<Map<String, dynamic>>(
            future: _metrics,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) return const LinearProgressIndicator();
              if (snapshot.hasError) return Text(context.tr('error'));
              final m = snapshot.data ?? {};
              return Card(child: Column(children: [
                for (final (key, label, icon) in [
                  ('views', 'storeViews', Icons.visibility_outlined),
                  ('active', 'storeActiveListings', Icons.inventory_2_outlined),
                  ('sold', 'storeSoldListings', Icons.check_circle_outline),
                  ('pending', 'storePendingListings', Icons.pending_actions),
                  ('featured', 'storeFeaturedListings', Icons.star_outline),
                ])
                  ListTile(dense: true, leading: Icon(icon), title: Text(context.tr(label)),
                    trailing: Text(formatNumber((m[key] as num?) ?? 0),
                      style: Theme.of(context).textTheme.titleMedium)),
              ]));
            },
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          maxLength: 60,
          decoration: InputDecoration(labelText: context.tr('storeName')),
        ),
        if (active) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _bio,
            maxLines: 4,
            maxLength: 300,
            decoration: InputDecoration(labelText: context.tr('storeBio'), alignLabelWithHint: true),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _slug,
            maxLength: 30,
            decoration: InputDecoration(
              labelText: context.tr('storeAddress'),
              prefixText: 'qetaatak.com/store/',
              helperText: context.tr('storeAddressHint'),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(onPressed: _busy ? null : _saveInfo, child: Text(context.tr('saveChanges'))),
          const SizedBox(height: 24),
        ],
        Text(context.tr(active ? 'renewStore' : 'choosePackage'), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        for (final e in AppConfig.storePrices.entries)
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: _months == e.key ? AppColors.primary : Colors.transparent, width: 2),
            ),
            child: ListTile(
              onTap: () => setState(() => _months = e.key),
              leading: Icon(_months == e.key ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: AppColors.primary),
              title: Text(context.tr('storeMonths', args: {'n': '${e.key}'}),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              trailing: Text(formatPrice(context, e.value),
                  style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary)),
            ),
          ),
        const SizedBox(height: 8),
        Text(context.tr('storePayNote'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5)),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy || _pending ? null : _request,
          icon: Icon(_pending ? Icons.hourglass_top : Icons.send),
          label: Text(context.tr(_pending ? 'storePending' : 'sendRequest')),
        ),
      ]),
    ).webFrame(maxWidth: 1160);
  }
}

/// The questions asked before a store request; returns the answers (or null if closed).
class _StoreQuestions extends StatefulWidget {
  final String storeName;
  final int months;
  const _StoreQuestions({required this.storeName, required this.months});
  @override
  State<_StoreQuestions> createState() => _StoreQuestionsState();
}

class _StoreQuestionsState extends State<_StoreQuestions> {
  final _phone = TextEditingController(), _sells = TextEditingController(),
      _city = TextEditingController(), _link = TextEditingController();
  String? _type, _count;
  String? _error;

  @override
  void dispose() {
    for (final c in [_phone, _sells, _city, _link]) {
      c.dispose();
    }
    super.dispose();
  }

  void _send() {
    final digits = westernDigits(_phone.text).replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.replaceAll('+', '').length < 10) return setState(() => _error = context.tr('storeQPhoneBad'));
    if (_type == null || _sells.text.trim().length < 2 || _city.text.trim().length < 2 || _count == null) {
      return setState(() => _error = context.tr('storeQFillAll'));
    }
    Navigator.pop(context, {
      'phone': digits, 'type': context.tr(_type!), 'sells': _sells.text.trim(),
      'city': _city.text.trim(), 'count': context.tr(_count!), 'link': _link.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget chips(List<String> keys, String? value, ValueChanged<String> pick) => Wrap(spacing: 8, runSpacing: 6, children: [
      for (final k in keys) ChoiceChip(label: Text(context.tr(k)), selected: value == k, onSelected: (_) => setState(() => pick(k))),
    ]);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.tr('storeQTitle'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        Text(context.tr('storeQSub'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        TextField(controller: _phone, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: context.tr('storeQPhone'), hintText: '01xxxxxxxxx', prefixIcon: const Icon(Icons.phone))),
        const SizedBox(height: 12),
        Text(context.tr('storeQType'), style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        chips(['storeTypeShop', 'storeTypeCompany', 'storeTypeOnline', 'storeTypeService', 'storeTypeOther'], _type, (k) => _type = k),
        const SizedBox(height: 12),
        TextField(controller: _sells, decoration: InputDecoration(labelText: context.tr('storeQSells'), hintText: context.tr('storeQSellsHint'))),
        const SizedBox(height: 12),
        TextField(controller: _city, decoration: InputDecoration(labelText: context.tr('storeQCity'))),
        const SizedBox(height: 12),
        Text(context.tr('storeQCount'), style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        chips(['storeCountFew', 'storeCountSome', 'storeCountMany'], _count, (k) => _count = k),
        const SizedBox(height: 12),
        TextField(controller: _link, keyboardType: TextInputType.url, textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: context.tr('storeQLink'), hintText: 'facebook.com/…')),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 10),
          child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600))),
        const SizedBox(height: 14),
        FilledButton.icon(onPressed: _send, icon: const Icon(Icons.send), label: Text(context.tr('storeQSend'))),
        const SizedBox(height: 6),
        Text(context.tr('storeQWaNote'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
      ])),
    );
  }
}

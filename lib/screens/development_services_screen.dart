import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../widgets.dart';
import 'contact_screen.dart';

const _portfolio = 'https://nourgad.github.io/';
const _navy = Color(0xFF172638);

class DevelopmentServicesBanner extends StatelessWidget {
  const DevelopmentServicesBanner({super.key});

  @override
  Widget build(BuildContext context) => Card(
    color: _navy,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DevelopmentServicesScreen())),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          const Icon(Icons.devices, color: Color(0xFFFFB477), size: 42),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr('devServicesTitle'), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(context.tr('devServicesBody'), style: const TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 8),
            Text(context.tr('devServicesCta'), style: const TextStyle(color: Color(0xFFFFB477), fontWeight: FontWeight.w700)),
          ])),
          const Icon(Icons.chevron_right, color: Colors.white),
        ]),
      ),
    ),
  );
}

class DevelopmentServicesScreen extends StatelessWidget {
  const DevelopmentServicesScreen({super.key});

  Future<void> _open(BuildContext context, Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (context.mounted) showSnack(context, context.tr('externalLinkFailed'));
  }

  @override
  Widget build(BuildContext context) {
    final work = [
      ('qetaatak-1.webp', 'appName'),
      ('qetaatak-2.webp', 'appName'),
      ('qetaatak-3.webp', 'appName'),
      ('cv-template.webp', 'devServicesCv'),
      ('mop-ran.webp', 'devServicesMop'),
      ('rbs-quick.webp', 'devServicesRbs'),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('devServicesCta'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(context.tr('devServicesTitle'), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        Text(context.tr('devServicesBody')),
        const SizedBox(height: 18),
        for (final (name, number) in [('devServicesDeveloper', Contacts.developer), ('devServicesCoord', Contacts.support)])
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr(name), style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(Contacts.pretty(number), textDirection: TextDirection.ltr),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: () => _open(context, Uri.https('wa.me', '/$number', {'text': context.tr('devServicesMessage')})),
                  icon: const Icon(Icons.chat_outlined),
                  label: Text(context.tr('devServicesWhatsApp')),
                ),
              ]),
            )),
          ),
        Text(context.tr('devServicesWork'), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        for (final (image, label) in work)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(child: Column(children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Image.asset('assets/brand/portfolio/$image', height: 220, fit: BoxFit.contain, semanticLabel: context.tr(label)),
              ),
              Padding(padding: const EdgeInsets.all(8), child: Text(context.tr(label))),
            ])),
          ),
        OutlinedButton.icon(
          onPressed: () => _open(context, Uri.parse(_portfolio)),
          icon: const Icon(Icons.language),
          label: Text(context.tr('devServicesPortfolio')),
        ),
      ]),
    );
  }
}

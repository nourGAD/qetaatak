import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n/strings.dart';
import 'repo.dart';
import 'screens/jobs_screen.dart';

/// Our apps on both stores. On a phone the right store opens; on the web the qetaatak.com smart link
/// (iPhone → App Store, Android → Google Play, computer → both buttons).
class OurApp {
  final String key, nameKey, subKey, ios, android;
  final IconData icon;
  final Color color;
  const OurApp(this.key, this.nameKey, this.subKey, this.ios, this.android, this.icon, this.color);

  static const qetaatak = OurApp('get', 'appName', 'inviteText', 'https://apps.apple.com/app/id6852179241',
      'https://play.google.com/store/apps/details?id=com.Qetaatak', Icons.storefront, Color(0xFFE8590C));
  static const cvMatch = OurApp('cv', 'ourAppCv', 'ourAppCvSub', 'https://apps.apple.com/app/id6852426111',
      'https://play.google.com/store/apps/details?id=app.cvmatch.resume', Icons.description_outlined, Color(0xFF1971C2));
  static const sahtein = OurApp('sahtein', 'ourAppSahtein', 'ourAppSahteinSub', 'https://apps.apple.com/app/id6852425774',
      'https://play.google.com/store/apps/details?id=com.nourgad.sahtein', Icons.fitness_center, Color(0xFF2B8A3E));
  static const pdf = OurApp('pdf', 'ourAppPdf', 'ourAppPdfSub', 'https://apps.apple.com/app/id6852426206',
      'https://play.google.com/store/apps/details?id=pdf.toolkit', Icons.picture_as_pdf_outlined, Color(0xFFC92A2A));

  static const others = [cvMatch, sahtein, pdf];

  /// The link to share: works for anyone, on any phone.
  String get smartLink => 'https://qetaatak.com/$key';

  String get storeLink {
    if (kIsWeb) return smartLink;
    return defaultTargetPlatform == TargetPlatform.iOS ? ios : android;
  }

  Future<void> open() async {
    Repo.trackSearch('ourapp:$key', null);
    await launchUrl(Uri.parse(storeLink), mode: LaunchMode.externalApplication);
  }

  /// Opens this job in CV Match (tailored CV + cover letter). If CV Match isn't installed,
  /// its store page opens instead.
  static Future<void> tailorCv({required String title, String? company, String? url, String? description, int? listingId}) async {
    Repo.trackSearch('ourapp:cv-job', null);
    final link = Uri(scheme: 'cvmatch', host: 'open-job', queryParameters: {
      'title': title,
      if (company != null && company.isNotEmpty) 'company': company,
      if (url != null && url.isNotEmpty) 'url': url,
      if (description != null && description.isNotEmpty)
        'desc': description.length > 3000 ? description.substring(0, 3000) : description,
      'from': 'qetaatak',
      // A hiring ad on Qetaatak: CV Match can send the CV straight to the ad owner
      if (listingId != null) 'lid': '$listingId',
    });
    var opened = false;
    if (!kIsWeb) {
      try {
        opened = await launchUrl(link, mode: LaunchMode.externalApplication);
      } catch (_) {
        opened = false;
      }
    }
    if (!opened) await launchUrl(Uri.parse(cvMatch.storeLink), mode: LaunchMode.externalApplication);
  }
}

/// Small «جهّز CV للوظيفة دي» button used on job cards.
class TailorCvButton extends StatelessWidget {
  final String title;
  final String? company, url, description;
  final int? listingId;
  const TailorCvButton({super.key, required this.title, this.company, this.url, this.description, this.listingId});

  @override
  Widget build(BuildContext context) => TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFF1971C2),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          visualDensity: VisualDensity.compact,
        ),
        onPressed: () => OurApp.tailorCv(title: title, company: company, url: url, description: description, listingId: listingId),
        icon: const Icon(Icons.description_outlined, size: 18),
        label: Text(context.tr(listingId != null ? 'applyCvMatch' : 'cvForJob'), style: const TextStyle(fontWeight: FontWeight.w800)),
      );
}

/// «تطبيقاتنا»: CV Match, Sahtein and PDF Toolkit, each opening its store page.
class OurAppsSection extends StatelessWidget {
  const OurAppsSection({super.key});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 4),
          child: Text(context.tr('ourApps'), style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        for (final a in OurApp.others)
          ListTile(
            leading: CircleAvatar(backgroundColor: a.color.withValues(alpha: 0.12), child: Icon(a.icon, color: a.color)),
            title: Text(context.tr(a.nameKey)),
            subtitle: Text(context.tr(a.subKey)),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: a.open,
          ),
      ]);
}

/// Jobs: «اعمل CV احترافي» with CV Match.
class CvMatchBanner extends StatelessWidget {
  const CvMatchBanner({super.key});

  @override
  Widget build(BuildContext context) {
    const c = Color(0xFF1971C2);
    return Card(
      color: c.withValues(alpha: 0.08),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: c.withValues(alpha: 0.25))),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: OurApp.cvMatch.open,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            const CircleAvatar(radius: 22, backgroundColor: c, child: Icon(Icons.description_outlined, color: Colors.white)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr('cvBannerTitle'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 2),
                Text(context.tr('cvBannerSub'), style: const TextStyle(fontSize: 12.5)),
              ]),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: c, minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 14)),
              onPressed: OurApp.cvMatch.open,
              child: Text(context.tr('cvBannerBtn')),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Home: «وظايف جديدة كل يوم» — opens the jobs page, with the CV Match shortcut next to it.
class JobsHomeCard extends StatelessWidget {
  const JobsHomeCard({super.key});

  @override
  Widget build(BuildContext context) {
    const c = Color(0xFF1971C2);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Card(
        elevation: 0,
        color: c.withValues(alpha: 0.07),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: c.withValues(alpha: 0.22))),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const JobsScreen())),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const CircleAvatar(radius: 22, backgroundColor: c, child: Icon(Icons.work_outline, color: Colors.white)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(context.tr('jobsHomeTitle'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 2),
                    Text(context.tr('jobsHomeSub'), style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant)),
                  ]),
                ),
                const Icon(Icons.chevron_left),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: c, minimumSize: const Size(0, 40)),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const JobsScreen())),
                    icon: const Icon(Icons.search, size: 18),
                    label: Text(context.tr('jobsHomeBrowse')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: c, minimumSize: const Size(0, 40)),
                    onPressed: OurApp.cvMatch.open,
                    icon: const Icon(Icons.description_outlined, size: 18),
                    label: Text(context.tr('jobsHomeCv')),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

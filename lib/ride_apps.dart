import 'package:flutter/material.dart';

import 'external_links.dart';
import 'l10n/strings.dart';

/// Buttons that open ride apps (Uber with the destination filled in, inDrive, Careem, DiDi, Swvl)
/// and the route on Google Maps. For when there's no shared ride, or someone is in a hurry.
class RideAppsPanel extends StatelessWidget {
  final String? from, to;
  const RideAppsPanel({super.key, this.from, this.to});

  static String _play(String id) => 'https://play.google.com/store/apps/details?id=$id';

  @override
  Widget build(BuildContext context) {
    final dest = (to ?? '').trim();
    final origin = (from ?? '').trim();
    final apps = <(String, Color, String)>[
      (
        'Uber',
        Colors.black,
        dest.isEmpty
            ? 'https://m.uber.com/ul/?action=setPickup&pickup=my_location'
            : Uri.https('m.uber.com', '/ul/', {
                'action': 'setPickup',
                'pickup': 'my_location',
                'dropoff[formatted_address]': '$dest, Egypt',
              }).toString(),
      ),
      ('inDrive', const Color(0xFF7CB342), _play('sinet.startup.inDriver')),
      ('Careem', const Color(0xFF1A9E5B), _play('com.careem.acma')),
      ('DiDi', const Color(0xFFFF7A00), _play('com.didiglobal.passenger')),
      ('Swvl', const Color(0xFFE5332A), _play('io.swvl.customer')),
    ];
    final maps = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      if (origin.isNotEmpty) 'origin': '$origin, Egypt',
      if (dest.isNotEmpty) 'destination': '$dest, Egypt',
      'travelmode': 'driving',
    }).toString();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.local_taxi_outlined, color: Color(0xFFF59F00)),
          const SizedBox(width: 6),
          Expanded(child: Text(context.tr('rideApps'), style: const TextStyle(fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 2),
        Text(context.tr('rideAppsHint'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (name, color, url) in apps)
            ActionChip(
              avatar: CircleAvatar(backgroundColor: color, radius: 9,
                  child: Text(name[0], style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900))),
              label: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
              onPressed: () => openExternalLink(context, url),
            ),
          ActionChip(
            avatar: const Icon(Icons.map_outlined, size: 18, color: Color(0xFF1C7ED6)),
            label: Text(context.tr('routeOnMaps'), style: const TextStyle(fontWeight: FontWeight.w700)),
            onPressed: () => openExternalLink(context, maps),
          ),
        ]),
      ]),
    );
  }
}

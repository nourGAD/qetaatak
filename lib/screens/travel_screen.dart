import '../web_page_frame.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../external_links.dart';
import '../l10n/strings.dart';
import '../page_banners.dart';
import '../repo.dart';
import 'category_screen.dart';

/// Travel: pick from / to / date once, then compare on the booking sites (each opens with the trip filled in
/// where the site allows it). Flights, buses, trains and hotels.
class TravelScreen extends StatefulWidget {
  const TravelScreen({super.key});
  @override
  State<TravelScreen> createState() => _TravelScreenState();
}

/// City, Arabic name, airport code (null = no airport), slug used by bus/train sites.
typedef _City = ({String en, String ar, String? iata, String slug});

const List<_City> _cities = [
  (en: 'Cairo', ar: 'القاهرة', iata: 'CAI', slug: 'cairo'),
  (en: 'Alexandria', ar: 'الإسكندرية', iata: 'HBE', slug: 'alexandria'),
  (en: 'Hurghada', ar: 'الغردقة', iata: 'HRG', slug: 'hurghada'),
  (en: 'Sharm El Sheikh', ar: 'شرم الشيخ', iata: 'SSH', slug: 'sharm-el-sheikh'),
  (en: 'Luxor', ar: 'الأقصر', iata: 'LXR', slug: 'luxor'),
  (en: 'Aswan', ar: 'أسوان', iata: 'ASW', slug: 'aswan'),
  (en: 'Marsa Alam', ar: 'مرسى علم', iata: 'RMF', slug: 'marsa-alam'),
  (en: 'Dahab', ar: 'دهب', iata: null, slug: 'dahab'),
  (en: 'El Alamein', ar: 'العلمين', iata: 'DBB', slug: 'el-alamein'),
  (en: 'Marsa Matrouh', ar: 'مرسى مطروح', iata: 'MUH', slug: 'marsa-matrouh'),
  (en: 'Ain Sokhna', ar: 'العين السخنة', iata: null, slug: 'ain-sokhna'),
  (en: 'Port Said', ar: 'بورسعيد', iata: null, slug: 'port-said'),
  (en: 'Ismailia', ar: 'الإسماعيلية', iata: null, slug: 'ismailia'),
  (en: 'Tanta', ar: 'طنطا', iata: null, slug: 'tanta'),
  (en: 'Mansoura', ar: 'المنصورة', iata: null, slug: 'mansoura'),
  (en: 'Assiut', ar: 'أسيوط', iata: 'ATZ', slug: 'assiut'),
  (en: 'Sohag', ar: 'سوهاج', iata: 'HMB', slug: 'sohag'),
  (en: 'Minya', ar: 'المنيا', iata: null, slug: 'minya'),
  (en: 'Siwa', ar: 'سيوة', iata: null, slug: 'siwa'),
  (en: 'Jeddah', ar: 'جدة', iata: 'JED', slug: 'jeddah'),
  (en: 'Riyadh', ar: 'الرياض', iata: 'RUH', slug: 'riyadh'),
  (en: 'Dubai', ar: 'دبي', iata: 'DXB', slug: 'dubai'),
  (en: 'Kuwait', ar: 'الكويت', iata: 'KWI', slug: 'kuwait'),
  (en: 'Istanbul', ar: 'إسطنبول', iata: 'IST', slug: 'istanbul'),
];

class _TravelScreenState extends State<TravelScreen> {
  _City _from = _cities[0];
  _City _to = _cities[2];
  DateTime _date = DateTime.now().add(const Duration(days: 7));
  int _tab = 0; // 0 flights, 1 buses, 2 trains, 3 hotels

  String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  String _yymmdd(DateTime d) =>
      '${(d.year % 100).toString().padLeft(2, '0')}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

  /// (site name, what it does, link) for the chosen tab.
  List<(String, String, String)> _links() {
    final f = _from, t = _to, day = _iso(_date);
    switch (_tab) {
      case 0:
        if (f.iata == null || t.iata == null) return const [];
        final from = f.iata!, to = t.iata!;
        return [
          ('Google Flights', context.tr('tvCompareAll'),
              Uri.https('www.google.com', '/travel/flights', {'q': 'Flights from $from to $to on $day one way'}).toString()),
          ('Skyscanner', context.tr('tvCompareAll'),
              'https://www.skyscanner.com.eg/transport/flights/${from.toLowerCase()}/${to.toLowerCase()}/${_yymmdd(_date)}/'),
          ('Kayak', context.tr('tvCompareAll'), 'https://www.kayak.com/flights/$from-$to/$day'),
          ('EgyptAir', context.tr('tvAirline'), 'https://www.egyptair.com'),
          ('Air Cairo', context.tr('tvAirline'), 'https://www.aircairo.com'),
          ('Nile Air', context.tr('tvAirline'), 'https://www.nileair.com'),
        ];
      case 1:
        return [
          ('12Go', context.tr('tvCompareBuses'), 'https://12go.asia/en/bus/${f.slug}/${t.slug}'),
          ('Busbud', context.tr('tvCompareBuses'), 'https://www.busbud.com/en/bus-${f.slug}-${t.slug}'),
          ('Go Bus', context.tr('tvBusCompany'), 'https://go-bus.com'),
          ('Blue Bus', context.tr('tvBusCompany'), 'https://bluebus.com.eg'),
          ('Otobeesy', context.tr('tvCompareBuses'), 'https://otobeesy.com'),
          ('Super Jet', context.tr('tvBusCompany'),
              Uri.https('www.google.com', '/search', {'q': 'سوبر جيت حجز ${f.ar} ${t.ar}'}).toString()),
        ];
      case 2:
        return [
          ('12Go', context.tr('tvCompareTrains'), 'https://12go.asia/en/travel/${f.slug}/${t.slug}'),
          (context.tr('tvEnr'), context.tr('tvEnrSub'), 'https://www.enr.gov.eg'),
        ];
      default:
        final next = _iso(_date.add(const Duration(days: 1)));
        return [
          ('Booking.com', context.tr('tvHotels'),
              Uri.https('www.booking.com', '/searchresults.html', {'ss': '${t.en}, Egypt', 'checkin': day, 'checkout': next}).toString()),
          ('Google Hotels', context.tr('tvHotels'),
              Uri.https('www.google.com', '/travel/search', {'q': 'hotels in ${t.en}'}).toString()),
          ('Airbnb', context.tr('tvStays'), 'https://www.airbnb.com/s/${Uri.encodeComponent(t.en)}/homes?checkin=$day&checkout=$next'),
        ];
    }
  }

  void _openSection(String nameEn) {
    final c = Repo.categoryByNameEn(nameEn);
    if (c != null) Navigator.of(context).push(MaterialPageRoute(builder: (_) => CategoryScreen(category: c)));
  }

  Widget _cityPicker(String label, _City value, ValueChanged<_City> onPick) => Expanded(
        child: DropdownButtonFormField<_City>(
          key: ValueKey('$label-${value.en}'),
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(labelText: context.tr(label), isDense: true),
          items: [
            for (final c in _cities)
              DropdownMenuItem(
                value: c,
                child: Text(context.isAr ? c.ar : c.en, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (c) {
            if (c != null) setState(() => onPick(c));
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final tabs = [('tvFlights', Icons.flight), ('tvBuses', Icons.directions_bus), ('tvTrains', Icons.train), ('tvHotelsTab', Icons.hotel)];
    final links = _links();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('travelTitle'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const PageBanners(skip: {'travel'}, padding: EdgeInsets.only(bottom: 12)),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            for (final (i, (key, icon)) in tabs.indexed)
              ButtonSegment(
                value: i,
                label: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 18),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(context.tr(key), maxLines: 1, style: const TextStyle(fontSize: 12))),
                ]),
              ),
          ],
          selected: {_tab},
          onSelectionChanged: (s) => setState(() => _tab = s.first),
        ),
        const SizedBox(height: 16),
        Row(children: [
          if (_tab != 3) ...[
            _cityPicker('tvFrom', _from, (c) => _from = c),
            IconButton(
              tooltip: context.tr('tvSwap'),
              onPressed: () => setState(() {
                final f = _from;
                _from = _to;
                _to = f;
              }),
              icon: const Icon(Icons.swap_horiz),
            ),
          ],
          _cityPicker(_tab == 3 ? 'tvCity' : 'tvTo', _to, (c) => _to = c),
        ]),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () async {
            final now = DateTime.now();
            final d = await showDatePicker(
                context: context, initialDate: _date, firstDate: now, lastDate: now.add(const Duration(days: 365)));
            if (d != null) setState(() => _date = d);
          },
          icon: const Icon(Icons.event),
          label: Text('${context.tr('tvDate')}: ${_iso(_date)}'),
        ),
        const SizedBox(height: 16),
        if (links.isEmpty)
          Text(context.tr('tvNoAirport'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))
        else
          for (final (name, sub, url) in links)
            Card(
              child: ListTile(
                leading: _SiteLogo(name: name, url: url),
                title: Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(sub),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => openExternalLink(context, url),
              ),
            ),
        const SizedBox(height: 8),
        Text(context.tr('tvNote'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: FilledButton.tonalIcon(
              onPressed: () => _openSection('Travel & Tickets'),
              icon: const Icon(Icons.confirmation_number_outlined),
              label: Text(context.tr('tvAdsTickets')),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.tonalIcon(
              onPressed: () => _openSection('Trips & Outings'),
              icon: const Icon(Icons.beach_access_outlined),
              label: Text(context.tr('tvAdsTrips')),
            ),
          ),
        ]),
      ]),
    ).webFrame(maxWidth: 1000);
  }
}

/// The site's own logo (its favicon), with the first letter if it can't load.
class _SiteLogo extends StatelessWidget {
  final String name;
  final String url;
  const _SiteLogo({required this.name, required this.url});

  static const _domains = {
    'Google Flights': 'google.com', 'Skyscanner': 'skyscanner.com', 'Kayak': 'kayak.com', 'EgyptAir': 'egyptair.com',
    'Air Cairo': 'aircairo.com', 'Nile Air': 'nileair.com', '12Go': '12go.asia', 'Busbud': 'busbud.com',
    'Go Bus': 'go-bus.com', 'Blue Bus': 'bluebus.com.eg', 'Otobeesy': 'otobeesy.com', 'Super Jet': 'superjet.com.eg',
    'Booking.com': 'booking.com', 'Google Hotels': 'google.com', 'Airbnb': 'airbnb.com',
  };

  static const _colors = {
    'Google Flights': Color(0xFF1A73E8), 'Skyscanner': Color(0xFF0770E3), 'Kayak': Color(0xFFFF690F),
    'EgyptAir': Color(0xFF0B2D71), 'Air Cairo': Color(0xFFC8102E), 'Nile Air': Color(0xFF00205B),
    '12Go': Color(0xFF0E9F6E), 'Busbud': Color(0xFF00A1E0), 'Go Bus': Color(0xFFF7941D), 'Blue Bus': Color(0xFF1C3F94),
    'Otobeesy': Color(0xFFE8590C), 'Super Jet': Color(0xFFD71920), 'Booking.com': Color(0xFF003580),
    'Google Hotels': Color(0xFF1A73E8), 'Airbnb': Color(0xFFFF5A5F),
  };

  @override
  Widget build(BuildContext context) {
    final domain = _domains[name] ?? Uri.tryParse(url)?.host ?? '';
    final color = _colors[name] ?? const Color(0xFF364FC7);
    final letter = Text(name.isEmpty ? '?' : name.substring(0, 1),
        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: color));
    return Container(
      width: 44,
      height: 44,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black12),
      ),
      // Website: Google's favicon service blocks cross-site loading, so the letter is shown there.
      child: domain.isEmpty || kIsWeb
          ? Center(child: letter)
          : Image.network(
              'https://www.google.com/s2/favicons?domain=$domain&sz=64',
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Center(child: letter),
            ),
    );
  }
}

/// Home row: two big tiles, outings & trips and travel.
class TripsTravelRow extends StatelessWidget {
  const TripsTravelRow({super.key, this.webCompact = false});
  final bool webCompact;

  @override
  Widget build(BuildContext context) {
    Widget tile(String title, String sub, IconData icon, List<Color> colors, VoidCallback onTap) => Expanded(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Container(
                height: 72,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: colors),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(children: [
                  Icon(icon, color: Colors.white, size: 26),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(context.tr(title),
                              maxLines: 1,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15, height: 1.3)),
                        ),
                        Text(context.tr(sub),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, fontSize: 11, height: 1.3)),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ),
        );
    void openCat(String nameEn) {
      final c = Repo.categoryByNameEn(nameEn);
      if (c != null) Navigator.of(context).push(MaterialPageRoute(builder: (_) => CategoryScreen(category: c)));
    }

    final tiles = [
      tile('helpTile', 'helpTileSub', Icons.handyman, const [Color(0xFF1971C2), Color(0xFF74C0FC)], () => openCat('Help Nearby')),
      tile('petTile', 'petTileSub', Icons.pets, const [Color(0xFFE8590C), Color(0xFFFFA94D)], () => openCat('Pet Care')),
      tile('tripsTile', 'tripsTileSub', Icons.beach_access, const [Color(0xFF0B7285), Color(0xFF22B8CF)], () => openCat('Trips & Outings')),
      tile('travelTile', 'travelTileSub', Icons.flight_takeoff, const [Color(0xFF364FC7), Color(0xFF748FFC)],
        () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TravelScreen()))),
    ];
    Widget row(List<Widget> items) => Row(children: [
      for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(width: 8), items[i]],
    ]);
    return Padding(
      padding: webCompact ? EdgeInsets.zero : const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: LayoutBuilder(builder: (_, constraints) => webCompact && constraints.maxWidth >= 850
        ? row(tiles)
        : Column(children: [row(tiles.take(2).toList()), const SizedBox(height: 8), row(tiles.skip(2).toList())])),
    );
  }
}

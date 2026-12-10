import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'l10n/strings.dart';
import 'models.dart';
import 'repo.dart';
import 'widgets.dart';

/// Extra listing details for real estate and cars (stored in listings.attrs).
class Details {
  Details._();

  static bool isRealEstate(int? categoryId) => Repo.pathOf(categoryId).any((c) => c.nameEn == 'Real Estate');

  /// Land and burial plots have no rooms / floors.
  static bool isLand(int? categoryId) => Repo.pathOf(categoryId).any((c) => c.icon == 'land' || c.icon == 'plot');

  static bool isEducation(int? categoryId) => Repo.pathOf(categoryId).any((c) => c.nameEn == 'Education & Courses');
  static bool isGroup(int? categoryId) => Repo.category(categoryId)?.nameEn == 'Study Groups';
  static bool isTeacherWanted(int? categoryId) => Repo.category(categoryId)?.nameEn == 'Teacher Wanted';

  static const levels = ['lv_kg', 'lv_primary', 'lv_prep', 'lv_secondary', 'lv_azhar', 'lv_vocational', 'lv_university', 'lv_adults'];
  static const modes = ['md_online', 'md_center', 'md_home'];
  static const subjects = [
    'عربي', 'إنجليزي', 'فرنساوي', 'ألماني', 'رياضيات', 'فيزياء', 'كيمياء', 'أحياء', 'دراسات', 'تاريخ', 'جغرافيا',
    'فلسفة', 'برمجة', 'جرافيك', 'IELTS', 'قرآن', 'موسيقى', 'رسم',
  ];

  static bool isFashion(int? categoryId) => Repo.pathOf(categoryId).any((c) => c.nameEn == 'Fashion');

  static const brands = [
    'Zara', 'H&M', 'LC Waikiki', 'DeFacto', 'Mango', 'Bershka', 'Pull&Bear', 'Massimo Dutti',
    'Nike', 'Adidas', 'Puma', 'Skechers', 'Tommy Hilfiger', 'Calvin Klein', 'Lacoste', 'Ralph Lauren',
    'Gucci', 'Louis Vuitton', 'Town Team', 'Ravin', 'Concrete', 'Dice', 'Activ', 'American Eagle',
  ];

  static bool isJob(int? categoryId) => Repo.pathOf(categoryId).any((c) => c.nameEn == 'Jobs');

  static const jobTypes = ['full_time', 'part_time', 'remote', 'freelance', 'internship'];
  static const experiences = ['exp_0', 'exp_1_3', 'exp_3_5', 'exp_5'];

  static bool isCar(int? categoryId) => Repo.pathOf(categoryId)
      .any((c) => const {'Cars for Sale', 'Cars for Rent', 'Motorcycles', 'Trucks & Trailers'}.contains(c.nameEn));

  /// Sale or rent, guessed from the category name when it says so.
  static String? purposeOf(int? categoryId) {
    final names = Repo.pathOf(categoryId).map((c) => c.nameEn.toLowerCase()).join(' ');
    if (names.contains('for rent')) return 'rent';
    if (names.contains('for sale')) return 'sale';
    return null;
  }

  static const transmissions = ['automatic', 'manual'];
  static const fuels = ['petrol', 'diesel', 'natural_gas', 'hybrid', 'electric'];

  /// Rows shown on the listing page: (icon, label, value).
  static List<(IconData, String, String)> rows(BuildContext context, Listing l) {
    final a = l.attrs;
    final out = <(IconData, String, String)>[];
    void add(IconData i, String key, Object? v, [String? unit]) {
      if (v == null || '$v'.isEmpty) return;
      out.add((i, context.tr(key), unit == null ? '$v' : '$v ${context.tr(unit)}'));
    }

    if (a['subject'] != null) add(Icons.menu_book_outlined, 'subject', a['subject']);
    if (a['level'] != null) add(Icons.school_outlined, 'level', context.tr('${a['level']}'));
    if (a['mode'] != null) add(Icons.place_outlined, 'mode', context.tr('${a['mode']}'));
    if (a['seats'] != null) add(Icons.groups_outlined, 'seats', a['seats']);
    if (a['schedule'] != null) add(Icons.event_outlined, 'schedule', a['schedule']);
    if (a['brand'] != null) add(Icons.verified_outlined, 'brand', a['brand']);
    if (a['size'] != null) add(Icons.straighten, 'size', a['size']);
    if (a['company'] != null) add(Icons.business_outlined, 'company', a['company']);
    if (a['job_type'] != null) add(Icons.schedule, 'jobType', context.tr('jt_${a['job_type']}'));
    if (a['experience'] != null) add(Icons.workspace_premium_outlined, 'experience', context.tr('${a['experience']}'));
    if (a['purpose'] != null) add(Icons.sell_outlined, 'purpose', context.tr('purpose_${a['purpose']}'));
    add(Icons.square_foot, 'areaM2', a['area_m2'], 'm2');
    add(Icons.bed_outlined, 'rooms', a['rooms']);
    add(Icons.bathtub_outlined, 'bathrooms', a['bathrooms']);
    add(Icons.stairs_outlined, 'floor', a['floor']);
    if (a['furnished'] != null) add(Icons.chair_outlined, 'furnished', context.tr(a['furnished'] == true ? 'yes' : 'no'));
    if (a['km'] != null) add(Icons.speed, 'km', formatNumber(a['km'] as num), 'kmUnit');
    if (a['transmission'] != null) add(Icons.settings_outlined, 'transmission', context.tr('tr_${a['transmission']}'));
    if (a['fuel'] != null) add(Icons.local_gas_station_outlined, 'fuel', context.tr('fuel_${a['fuel']}'));
    return out;
  }
}

String formatNumber(num n) {
  final s = n.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// Form fields for real estate / car details. Edits [attrs] in place.
class DetailFields extends StatefulWidget {
  final int? categoryId;
  final Map<String, dynamic> attrs;
  const DetailFields({super.key, required this.categoryId, required this.attrs});
  @override
  State<DetailFields> createState() => _DetailFieldsState();
}

class _DetailFieldsState extends State<DetailFields> {
  Map<String, dynamic> get a => widget.attrs;

  Widget _num(String key, String label, {String? suffix}) => TextFormField(
        initialValue: a[key]?.toString() ?? '',
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)],
        decoration: InputDecoration(labelText: context.tr(label), suffixText: suffix == null ? null : context.tr(suffix)),
        onChanged: (v) {
          final n = int.tryParse(v.trim());
          if (n == null) {
            a.remove(key);
          } else {
            a[key] = n;
          }
        },
      );

  Widget _choice(String key, String label, List<String> values, String prefix) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr(label), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final v in values)
              Pill(
                label: context.tr('$prefix$v'),
                selected: a[key] == v,
                onTap: () => setState(() {
                  if (a[key] == v) {
                    a.remove(key);
                  } else {
                    a[key] = v;
                  }
                }),
              ),
          ]),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final cat = widget.categoryId;
    final realEstate = Details.isRealEstate(cat);
    final car = Details.isCar(cat);
    final job = Details.isJob(cat);
    final fashion = Details.isFashion(cat);
    final edu = Details.isEducation(cat);
    if (!realEstate && !car && !job && !fashion && !edu) return const SizedBox.shrink();
    final land = Details.isLand(cat);
    const gap = SizedBox(height: 12, width: 12);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.tr('details'), style: const TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      if (edu) ...[
        Autocomplete<String>(
          initialValue: TextEditingValue(text: a['subject']?.toString() ?? ''),
          optionsBuilder: (v) => v.text.trim().isEmpty
              ? Details.subjects
              : Details.subjects.where((b) => b.contains(v.text.trim())),
          onSelected: (b) => a['subject'] = b,
          fieldViewBuilder: (context, ctrl, focus, onSubmit) => TextFormField(
            controller: ctrl,
            focusNode: focus,
            maxLength: 40,
            decoration: InputDecoration(labelText: context.tr('subject'), hintText: 'رياضيات، إنجليزي، برمجة...', counterText: ''),
            onChanged: (v) {
              if (v.trim().isEmpty) {
                a.remove('subject');
              } else {
                a['subject'] = v.trim();
              }
            },
          ),
        ),
        gap,
        _choice('level', 'level', Details.levels, ''),
        gap,
        _choice('mode', 'mode', Details.modes, ''),
        gap,
        if (Details.isGroup(cat)) ...[_num('seats', 'seats'), gap],
        TextFormField(
          initialValue: a['schedule']?.toString() ?? '',
          maxLength: 80,
          decoration: InputDecoration(labelText: context.tr('schedule'), hintText: context.tr('scheduleHint'), counterText: ''),
          onChanged: (v) {
            if (v.trim().isEmpty) {
              a.remove('schedule');
            } else {
              a['schedule'] = v.trim();
            }
          },
        ),
        gap,
      ],
      if (fashion) ...[
        Autocomplete<String>(
          initialValue: TextEditingValue(text: a['brand']?.toString() ?? ''),
          optionsBuilder: (v) => v.text.trim().isEmpty
              ? Details.brands
              : Details.brands.where((b) => b.toLowerCase().contains(v.text.trim().toLowerCase())),
          onSelected: (b) => a['brand'] = b,
          fieldViewBuilder: (context, ctrl, focus, onSubmit) => TextFormField(
            controller: ctrl,
            focusNode: focus,
            maxLength: 40,
            decoration: InputDecoration(labelText: context.tr('brand'), hintText: 'Zara, Nike, LC Waikiki...', counterText: ''),
            onChanged: (v) {
              if (v.trim().isEmpty) {
                a.remove('brand');
              } else {
                a['brand'] = v.trim();
              }
            },
          ),
        ),
        gap,
        TextFormField(
          initialValue: a['size']?.toString() ?? '',
          maxLength: 20,
          decoration: InputDecoration(labelText: context.tr('size'), hintText: 'S, M, L, XL, 42...', counterText: ''),
          onChanged: (v) {
            if (v.trim().isEmpty) {
              a.remove('size');
            } else {
              a['size'] = v.trim();
            }
          },
        ),
        gap,
      ],
      if (job) ...[
        TextFormField(
          initialValue: a['company']?.toString() ?? '',
          maxLength: 60,
          decoration: InputDecoration(labelText: context.tr('company'), counterText: ''),
          onChanged: (v) {
            if (v.trim().isEmpty) {
              a.remove('company');
            } else {
              a['company'] = v.trim();
            }
          },
        ),
        gap,
        _choice('job_type', 'jobType', Details.jobTypes, 'jt_'),
        gap,
        _choice('experience', 'experience', Details.experiences, ''),
      ],
      if (realEstate) ...[
        if (Details.purposeOf(cat) == null) ...[_choice('purpose', 'purpose', const ['sale', 'rent'], 'purpose_'), gap],
        _num('area_m2', 'areaM2', suffix: 'm2'),
        if (!land) ...[
          gap,
          Row(children: [
            Expanded(child: _num('rooms', 'rooms')),
            gap,
            Expanded(child: _num('bathrooms', 'bathrooms')),
            gap,
            Expanded(child: _num('floor', 'floor')),
          ]),
          gap,
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.tr('furnished')),
            value: a['furnished'] == true,
            onChanged: (v) => setState(() => a['furnished'] = v),
          ),
        ],
      ],
      if (car) ...[
        _num('km', 'km', suffix: 'kmUnit'),
        gap,
        _choice('transmission', 'transmission', Details.transmissions, 'tr_'),
        gap,
        _choice('fuel', 'fuel', Details.fuels, 'fuel_'),
      ],
      const SizedBox(height: 20),
    ]);
  }
}

/// Filter fields for real estate / car details inside the filter sheet.
class DetailFilters extends StatefulWidget {
  final ListingFilter f;
  const DetailFilters({super.key, required this.f});
  @override
  State<DetailFilters> createState() => _DetailFiltersState();
}

class _DetailFiltersState extends State<DetailFilters> {
  ListingFilter get f => widget.f;

  Widget _num(String label, int? value, void Function(int?) set, {String? suffix}) => TextFormField(
        initialValue: value?.toString() ?? '',
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(labelText: context.tr(label), suffixText: suffix == null ? null : context.tr(suffix)),
        onChanged: (v) => set(int.tryParse(v.trim())),
      );

  Widget _pills(List<String> values, String prefix, String? selected, void Function(String?) set) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final v in values)
            Pill(
              label: context.tr('$prefix$v'),
              selected: selected == v,
              onTap: () => setState(() => set(selected == v ? null : v)),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final cat = f.categoryId;
    final realEstate = Details.isRealEstate(cat);
    final car = Details.isCar(cat);
    final fashion = Details.isFashion(cat);
    if (!realEstate && !car && !fashion) return const SizedBox.shrink();
    const gap = SizedBox(height: 12, width: 12);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 12),
      if (fashion) ...[
        Text(context.tr('brand'), style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final b in Details.brands.take(16))
            Pill(label: b, selected: f.brand == b, onTap: () => setState(() => f.brand = f.brand == b ? null : b)),
        ]),
      ],
      if (realEstate) ...[
        if (Details.purposeOf(cat) == null) ...[
          _pills(const ['sale', 'rent'], 'purpose_', f.purpose, (v) => f.purpose = v),
          gap,
        ],
        Row(children: [
          Expanded(child: _num('areaMin', f.minAreaM2, (v) => f.minAreaM2 = v, suffix: 'm2')),
          gap,
          Expanded(child: _num('areaMax', f.maxAreaM2, (v) => f.maxAreaM2 = v, suffix: 'm2')),
        ]),
        if (!Details.isLand(cat)) ...[gap, _num('minRooms', f.minRooms, (v) => f.minRooms = v)],
      ],
      if (car) ...[
        _num('maxKm', f.maxKm, (v) => f.maxKm = v, suffix: 'kmUnit'),
        gap,
        _pills(Details.transmissions, 'tr_', f.transmission, (v) => f.transmission = v),
        gap,
        _pills(Details.fuels, 'fuel_', f.fuel, (v) => f.fuel = v),
      ],
    ]);
  }
}

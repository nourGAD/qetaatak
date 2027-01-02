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

  /// Rides: going somewhere with free seats, or asking for a lift (stored in attrs too).
  static bool isRide(int? categoryId) => Repo.pathOf(categoryId).any((c) => c.nameEn == 'Rides & Carpool');
  static bool isRideRequest(int? categoryId) => Repo.category(categoryId)?.nameEn == 'Need a Ride';
  static const repeats = ['once', 'daily', 'weekdays', 'weekly', 'monthly'];
  static const weekDays = ['sat', 'sun', 'mon', 'tue', 'wed', 'thu', 'fri'];

  /// Which words the ad form and page use: a ride, a job, a lesson, a service, or a normal sale (null).
  /// Pet Care and Help Nearby: people in your area offering or asking for help.
  static bool isLocalHelp(int? categoryId) =>
      Repo.pathOf(categoryId).any((c) => c.nameEn == 'Pet Care' || c.nameEn == 'Help Nearby');
  static bool isPetCare(int? categoryId) => Repo.pathOf(categoryId).any((c) => c.nameEn == 'Pet Care');
  static const petTypes = ['cat', 'dog', 'bird', 'fish', 'other'];
  static const helpWhens = ['urgent', 'date', 'regular', 'flexible'];
  static const helpPlaces = ['mine', 'yours', 'outside'];
  static bool isHelpRequest(int? categoryId) =>
      const {'Need a Pet Sitter', 'Ask for Help'}.contains(Repo.category(categoryId)?.nameEn);

  /// Tickets, coupons, vouchers, travel tickets.
  static bool isTickets(int? categoryId) =>
      Repo.pathOf(categoryId).any((c) => c.nameEn == 'Tickets & Coupons' || c.nameEn == 'Travel & Tickets');

  /// The top section, as a short key ("Mobiles & Electronics" → "mobiles_electronics").
  static String? rootSlug(int? categoryId) {
    final p = Repo.pathOf(categoryId);
    if (p.isEmpty) return null;
    return p.first.nameEn.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
  }

  /// Sections where "new / used" makes no sense.
  static const _noCondition = {
    'homemade_food', 'fruits_vegetables', 'meat_dairy_eggs', 'tenders', 'trips_outings', 'travel_tickets',
    'tickets_coupons', 'offers_deals', 'agriculture_livestock', 'services', 'jobs', 'education_courses',
    'rides_carpool', 'pet_care', 'help_nearby', 'real_estate', 'software_apps', 'clinics_pharmacies',
  };
  static bool hidesCondition(int? categoryId) => _noCondition.contains(rootSlug(categoryId)) || isTraining(categoryId);

  /// Coaches and gyms advertising their training / subscriptions (Sports & Fitness › Sports Training).
  static bool isTraining(int? categoryId) => Repo.pathOf(categoryId).any((c) => c.nameEn == 'Sports Training');

  static String? kindOf(int? categoryId) {
    if (isTickets(categoryId)) return 'tickets';
    if (isRide(categoryId)) return 'ride';
    if (isPetCare(categoryId)) return 'pets';
    if (isLocalHelp(categoryId)) return 'help';
    if (isJob(categoryId)) return 'job';
    if (isEducation(categoryId)) return 'lesson';
    if (isTraining(categoryId)) return 'training';
    if (Repo.pathOf(categoryId).any((c) => c.nameEn == 'Services')) return 'service';
    return null;
  }

  static bool isFashion(int? categoryId) => Repo.pathOf(categoryId).any((c) => c.nameEn == 'Fashion');

  static const brands = [
    'Zara', 'H&M', 'LC Waikiki', 'DeFacto', 'Mango', 'Bershka', 'Pull&Bear', 'Massimo Dutti',
    'Nike', 'Adidas', 'Puma', 'Skechers', 'Tommy Hilfiger', 'Calvin Klein', 'Lacoste', 'Ralph Lauren',
    'Gucci', 'Louis Vuitton', 'Town Team', 'Ravin', 'Concrete', 'Dice', 'Activ', 'American Eagle',
  ];

  static bool isJob(int? categoryId) => Repo.pathOf(categoryId).any((c) => c.nameEn == 'Jobs');

  static const jobTypes = ['full_time', 'part_time', 'remote', 'freelance', 'internship'];
  static const experiences = ['exp_0', 'exp_1_3', 'exp_3_5', 'exp_5'];

  /// Ads that can carry a short video: cars, real estate and mobile phones.
  static bool allowsVideo(int? categoryId) =>
      isCar(categoryId) || isRealEstate(categoryId) || isTraining(categoryId) || Repo.pathOf(categoryId).any((c) => c.nameEn == 'Mobile Phones');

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

    if (a['from'] != null || a['to'] != null) {
      add(Icons.route_outlined, 'rideRoute',
          context.tr('rideFromTo', args: {'from': '${a['from'] ?? '؟'}', 'to': '${a['to'] ?? '؟'}'}));
      if (a['ride_date'] != null) add(Icons.event_outlined, 'rideDate', a['ride_date']);
      if (a['repeat'] != null) {
        final days = (a['days'] as List?)?.map((d) => context.tr('day_$d')).join('، ');
        add(Icons.repeat, 'rideRepeat', '${context.tr('rp_${a['repeat']}')}${days == null || days.isEmpty ? '' : ' ($days)'}');
      }
      add(Icons.schedule, 'departTime', a['depart_time']);
      if (a['returns'] == true) {
        add(Icons.u_turn_left, 'returnTrip', a['return_time'] ?? context.tr('yes'));
      } else if (a['returns'] == false) {
        add(Icons.u_turn_left, 'returnTrip', context.tr('oneWay'));
      }
      add(Icons.event_seat_outlined, 'freeSeats', a['ride_seats']);
      if (a['women_only'] == true) add(Icons.woman_outlined, 'womenOnly', context.tr('yes'));
      add(Icons.directions_car_outlined, 'rideCar', a['car']);
    }
    add(Icons.confirmation_number_outlined, 'tkEvent', a['tk_event']);
    add(Icons.event_outlined, 'tkDate', a['tk_date']);
    add(Icons.format_list_numbered, 'tkQty', a['tk_qty']);
    if (a['tk_orig'] != null) add(Icons.sell_outlined, 'tkOrig', '${a['tk_orig']} ${context.tr('currency')}');
    if (a['tk_form'] != null) add(Icons.qr_code_2, 'tkForm', context.tr('tkf_${a['tk_form']}'));
    if (a['pet_type'] != null) {
      add(Icons.pets, 'petType', '${context.tr('pt_${a['pet_type']}')}${a['pet_count'] == null ? '' : ' × ${a['pet_count']}'}');
    }
    add(Icons.build_outlined, 'helpItem', a['help_item']);
    if (a['help_when'] != null) add(Icons.schedule, 'helpWhen', context.tr('hw_${a['help_when']}'));
    if (a['help_date'] != null) {
      add(Icons.event_outlined, a['help_until'] != null ? 'helpFromTo' : 'helpDate',
          a['help_until'] != null ? '${a['help_date']} ← ${a['help_until']}' : a['help_date']);
    }
    add(Icons.access_time, 'helpTime', a['help_time']);
    if (a['help_place'] != null) add(Icons.place_outlined, 'helpPlace', context.tr('hpl_${a['help_place']}'));
    add(Icons.map_outlined, 'helpAreas', a['help_areas']);
    add(Icons.workspace_premium_outlined, 'helpExp', a['help_exp']);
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

  Widget _text(String key, String label, {String? hint, bool required = false, int max = 60}) => TextFormField(
        initialValue: a[key]?.toString() ?? '',
        maxLength: max,
        decoration: InputDecoration(labelText: context.tr(label), hintText: hint, counterText: ''),
        validator: required ? (v) => (v == null || v.trim().length < 2) ? context.tr('required') : null : null,
        onChanged: (v) {
          if (v.trim().isEmpty) {
            a.remove(key);
          } else {
            a[key] = v.trim();
          }
        },
      );

  Widget _timeField(String key, String label) => PickerField(
        label: context.tr(label),
        value: a[key]?.toString(),
        onTap: () async {
          final parts = (a[key]?.toString() ?? '08:00').split(':');
          final t = await showTimePicker(
            context: context,
            initialTime: TimeOfDay(hour: int.tryParse(parts[0]) ?? 8, minute: int.tryParse(parts.last) ?? 0),
          );
          if (t != null) {
            setState(() => a[key] = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
          }
        },
        onClear: () => setState(() => a.remove(key)),
      );

  Widget _dateField(String key, String label) => PickerField(
        label: context.tr(label),
        value: a[key]?.toString(),
        onTap: () async {
          final now = DateTime.now();
          final d = await showDatePicker(
              context: context, firstDate: now, lastDate: now.add(const Duration(days: 365)), initialDate: now);
          if (d != null) {
            setState(() => a[key] = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
          }
        },
        onClear: () => setState(() => a.remove(key)),
      );

  /// Tickets / coupons / vouchers: what for, when (or valid until), how many, original price, paper or e-ticket.
  List<Widget> _ticketFields(Widget gap) => [
        _text('tk_event', 'tkEvent', hint: context.tr('tkEventHint')),
        gap,
        _dateField('tk_date', 'tkDate'),
        gap,
        _num('tk_qty', 'tkQty'),
        gap,
        _num('tk_orig', 'tkOrig'),
        gap,
        _choice('tk_form', 'tkForm', const ['paper', 'digital', 'code'], 'tkf_'),
        gap,
      ];

  /// Pet care and help nearby: what, when, where — for both an offer and a request.
  List<Widget> _helpFields(int? cat, Widget gap) {
    final pets = Details.isPetCare(cat);
    final request = Details.isHelpRequest(cat);
    final when = a['help_when'] as String?;
    return [
      if (pets) ...[
        _choice('pet_type', request ? 'petType' : 'petTypesYouTake', Details.petTypes, 'pt_'),
        gap,
        if (request) ...[_num('pet_count', 'petCount'), gap],
      ] else ...[
        _text('help_item', 'helpItem', hint: context.tr('helpItemHint')),
        gap,
      ],
      if (request) ...[
        _choice('help_when', 'helpWhen', Details.helpWhens, 'hw_'),
        gap,
        if (when == 'date' || pets) ...[
          _dateField('help_date', pets ? 'helpFrom' : 'helpDate'),
          gap,
          if (pets) ...[_dateField('help_until', 'helpUntil'), gap],
        ],
        _timeField('help_time', 'helpTime'),
        gap,
      ],
      _choice('help_place', 'helpPlace', Details.helpPlaces, 'hpl_'),
      gap,
      if (!request) ...[
        _text('help_areas', 'helpAreas', hint: context.tr('helpAreasHint'), max: 80),
        gap,
        _text('help_exp', 'helpExp', hint: context.tr(pets ? 'helpExpHintPets' : 'helpExpHint'), max: 80),
        gap,
      ],
    ];
  }

  List<Widget> _rideFields(int? cat, Widget gap) {
    final repeat = a['repeat'] as String? ?? 'once';
    a['repeat'] = repeat;
    final days = ((a['days'] as List?) ?? const []).cast<String>().toList();
    return [
      Text(context.tr(Details.isRideRequest(cat) ? 'rideNeedHint' : 'rideOfferHint'),
          style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      gap,
      _text('from', 'rideFrom', hint: 'مثلاً: مدينة نصر، محطة رمسيس', required: true),
      gap,
      _text('to', 'rideTo', hint: 'مثلاً: التجمع الخامس، الإسكندرية', required: true),
      gap,
      _choice('repeat', 'rideRepeat', Details.repeats, 'rp_'),
      gap,
      if (repeat == 'once')
        PickerField(
          label: context.tr('rideDate'),
          value: a['ride_date']?.toString(),
          onTap: () async {
            final now = DateTime.now();
            final d = await showDatePicker(
                context: context, firstDate: now, lastDate: now.add(const Duration(days: 365)), initialDate: now);
            if (d != null) {
              setState(() => a['ride_date'] = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
            }
          },
          onClear: () => setState(() => a.remove('ride_date')),
        ),
      if (repeat == 'weekly')
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final d in Details.weekDays)
            FilterChip(
              label: Text(context.tr('day_$d')),
              selected: days.contains(d),
              onSelected: (on) => setState(() {
                if (on) {
                  days.add(d);
                } else {
                  days.remove(d);
                }
                if (days.isEmpty) {
                  a.remove('days');
                } else {
                  a['days'] = days;
                }
              }),
            ),
        ]),
      gap,
      _timeField('depart_time', 'departTime'),
      gap,
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(context.tr('returnTrip')),
        value: a['returns'] == true,
        onChanged: (v) => setState(() {
          a['returns'] = v;
          if (!v) a.remove('return_time');
        }),
      ),
      if (a['returns'] == true) ...[_timeField('return_time', 'returnTime'), gap],
      _num('ride_seats', Details.isRideRequest(cat) ? 'peopleCount' : 'freeSeats'),
      gap,
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(context.tr('womenOnly')),
        subtitle: Text(context.tr('womenOnlyHint'), style: const TextStyle(fontSize: 12)),
        value: a['women_only'] == true,
        onChanged: (v) => setState(() {
          if (v) {
            a['women_only'] = true;
          } else {
            a.remove('women_only');
          }
        }),
      ),
      if (!Details.isRideRequest(cat)) ...[gap, _text('car', 'rideCar', hint: 'مثلاً: هيونداي النترا فضي، فيه تكييف')],
      gap,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final cat = widget.categoryId;
    final realEstate = Details.isRealEstate(cat);
    final car = Details.isCar(cat);
    final job = Details.isJob(cat);
    final fashion = Details.isFashion(cat);
    final edu = Details.isEducation(cat);
    final ride = Details.isRide(cat);
    final help = Details.isLocalHelp(cat);
    final tickets = Details.isTickets(cat);
    if (!realEstate && !car && !job && !fashion && !edu && !ride && !help && !tickets) return const SizedBox.shrink();
    final land = Details.isLand(cat);
    const gap = SizedBox(height: 12, width: 12);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.tr('details'), style: const TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      if (ride) ..._rideFields(cat, gap),
      if (help) ..._helpFields(cat, gap),
      if (tickets) ..._ticketFields(gap),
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

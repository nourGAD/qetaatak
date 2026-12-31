import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'category_widgets.dart';
import 'details.dart';
import 'l10n/strings.dart';
import 'repo.dart';
import 'models.dart';
import 'theme.dart';

/// Listing price; 0 means "price on request" (e.g. a job's salary by agreement).
String listingPrice(BuildContext context, num price) =>
    price <= 0 ? context.tr('priceOnRequest') : formatPrice(context, price);

/// Dates and times with the same digits as prices and counts (٦ → 6).
String westernDigits(String s) =>
    s.replaceAllMapped(RegExp('[٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) - 0x0660}');

/// Western digits in both languages: the Arabic-Indic separator got cut off ("15... ج.م") on some phones.
String formatNumber(num price) => NumberFormat.decimalPattern('en').format(price);

String formatPrice(BuildContext context, num price) =>
    '${formatNumber(price)}\u00A0${context.tr('currency')}';

/// A price that shrinks to fit instead of being cut: the number big, the currency small beside it.
class PriceText extends StatelessWidget {
  final num price;
  final double size;
  final Color color;

  /// Store prices abroad: '$', '€', 'SAR'... (Egyptian pounds when empty or 'EGP').
  final String? currency;
  const PriceText(this.price, {super.key, this.size = 15, this.color = AppColors.primary, this.currency});

  @override
  Widget build(BuildContext context) {
    if (price <= 0) {
      return Text(context.tr('priceOnRequest'),
          maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: size * .85, color: color));
    }
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: formatNumber(price), style: TextStyle(fontWeight: FontWeight.w900, fontSize: size)),
          TextSpan(
              text: ' ${currency == null || currency!.isEmpty || currency == 'EGP' ? context.tr('currency') : currency}',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: size * .65)),
        ]),
        maxLines: 1,
        style: TextStyle(color: color),
      ),
    );
  }
}

class NetImage extends StatelessWidget {
  final String? url;
  final BoxFit fit;
  final Widget? fallback;
  const NetImage(this.url, {super.key, this.fit = BoxFit.cover, this.fallback});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(Icons.image_outlined, color: Theme.of(context).colorScheme.onSurfaceVariant, size: 30),
    );
    final missing = fallback ?? placeholder;
    final value = url?.trim() ?? '';
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) return missing;
    if (kIsWeb) {
      // Prefer decoded Flutter images, but allow a browser image for stores without CORS.
      // Never hide the browser image while waiting for a Flutter frame: HTML images may
      // not deliver that frame callback, leaving an otherwise valid picture invisible.
      // Other sites' pictures load as a browser <img> (allowed by the page's security policy,
      // which only lets the app fetch from its own servers).
      final own = uri.host.endsWith('.supabase.co') || uri.host.endsWith('qetaatak.com') || uri.host.endsWith('web.app');
      return IgnorePointer(child: Image.network(value, fit: fit,
        webHtmlElementStrategy: own ? WebHtmlElementStrategy.fallback : WebHtmlElementStrategy.prefer,
        errorBuilder: (_, __, ___) => missing,
      ));
    }
    return CachedNetworkImage(
      imageUrl: value,
      fit: fit,
      placeholder: (_, __) => placeholder,
      errorWidget: (_, __, ___) => missing,
    );
  }
}

/// Match a generic visual to the item, never use another seller's product photo.
IconData productIllustrationIcon(String title, {Category? category}) {
  final t = title.toLowerCase();
  final rules = <(RegExp, IconData)>[
    (RegExp(r'روبوت|robot|arduino|اردوينو'), Icons.precision_manufacturing_outlined),
    (RegExp(r'مراكب|مركب[\s\b]|^مركب$|قارب|قوارب|يخت|boat|yacht|watercraft'), Icons.directions_boat_outlined),
    (RegExp(r'موبايل|موبيل|هاتف|ايفون|آيفون|سامسونج|iphone|smartphone|mobile phone|galaxy'), Icons.smartphone),
    (RegExp(r'لابتوب|لاب توب|كمبيوتر|laptop|macbook|computer'), Icons.laptop_mac),
    (RegExp(r'شاشه|شاشة|تلفزيون|تليفزيون|monitor|television|\btv\b'), Icons.tv),
    (RegExp(r'تلاجة|ثلاجة|ثلاجه|fridge|refrigerator'), Icons.kitchen_outlined),
    (RegExp(r'غسالة|غساله|washing machine|washer'), Icons.local_laundry_service_outlined),
    (RegExp(r'كنبة|كنبه|انتريه|صوفا|sofa|couch'), Icons.weekend_outlined),
    (RegExp(r'موتوسيكل|موتوسيكلات|motorcycle|scooter'), Icons.two_wheeler),
    (RegExp(r'سيارة|سياره|عربية|عربيه|\bcar\b|\bcars\b'), Icons.directions_car_outlined),
    (RegExp(r'حذاء|كوتشي|جزمة|shoes|sneakers'), Icons.ice_skating_outlined),
    (RegExp(r'ملابس|تيشيرت|بنطلون|فستان|shirt|dress|jeans'), Icons.checkroom),
    (RegExp(r'كتاب|كتب|book'), Icons.menu_book_outlined),
    (RegExp(r'شقة|شقه|فيلا|apartment|villa'), Icons.apartment),
  ];
  for (final (pattern, icon) in rules) {
    if (pattern.hasMatch(t)) return icon;
  }
  return category == null ? Icons.inventory_2_outlined : categoryIcon(category);
}

class ProductPhoto extends StatelessWidget {
  final String? url;
  final String title;
  final int? categoryId;
  final BoxFit fit;
  const ProductPhoto(this.url, {super.key, required this.title, this.categoryId, this.fit = BoxFit.cover});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon = productIllustrationIcon(title, category: Repo.category(categoryId));
    return NetImage(url, fit: fit, fallback: DecoratedBox(
      decoration: BoxDecoration(gradient: LinearGradient(
        begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [scheme.surfaceContainerHighest, scheme.primaryContainer],
      )),
      child: Center(child: Padding(
        padding: const EdgeInsets.all(5),
        child: FittedBox(fit: BoxFit.scaleDown, child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: scheme.onPrimaryContainer, size: 65),
          const SizedBox(height: 8),
          Text(context.tr('illustrativeProductImage'), style: TextStyle(
            color: scheme.onPrimaryContainer, fontWeight: FontWeight.w600, fontSize: 12)),
        ])),
      )),
    ));
  }
}

class ConditionBadge extends StatelessWidget {
  final String condition;
  const ConditionBadge(this.condition, {super.key});

  @override
  Widget build(BuildContext context) {
    final isNew = condition == 'new';
    final c = isNew ? AppColors.fresh : AppColors.used;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
      child: Text(context.tr(isNew ? 'new' : 'used'),
          style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}

/// Grid card used across home, search, favorites.
class ListingCard extends StatelessWidget {
  final Listing listing;
  final VoidCallback onTap;
  const ListingCard({super.key, required this.listing, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l = listing;
    final car = [context.pick(l.makeAr, l.makeEn), l.modelName ?? ''].where((s) => s.isNotEmpty).join(' ');
    // Rides (route in attrs): no "new/used", and a route picture when there's no photo.
    final ride = l.attrs['from'] != null || l.attrs['to'] != null;
    final help = Details.isLocalHelp(l.categoryId); // pet care / help nearby
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The photo takes whatever height is left, so the text never overflows on small phones.
            Expanded(
              child: Stack(fit: StackFit.expand, children: [
                if (ride && l.cover == null)
                  _RidePicture(listing: l)
                else if (help && l.cover == null)
                  _HelpPicture(listing: l)
                else
                  ProductPhoto(l.cover, title: l.title, categoryId: l.categoryId),
                if (l.isFeatured && !l.isSold)
                  PositionedDirectional(
                    top: 8,
                    start: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: const Color(0xFFF59F00), borderRadius: BorderRadius.circular(8)),
                      child: Text('⭐ ${context.tr('featured')}',
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ),
                if (l.discount != null && !l.isSold)
                  PositionedDirectional(
                    top: 8,
                    end: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(8)),
                      child: Text('-${l.discount}%',
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ),
                if (l.isReserved)
                  PositionedDirectional(
                    bottom: 0,
                    start: 0,
                    end: 0,
                    child: Container(
                      color: const Color(0xDDE67700),
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Text(context.tr('st_reserved'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                    ),
                  ),
                if (l.status == 'archived')
                  Container(
                    color: Colors.black38,
                    alignment: Alignment.center,
                    child: Text(context.tr('st_archived'),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                  ),
                if (l.isSold)
                  Container(
                    color: Colors.black45,
                    alignment: Alignment.center,
                    child: Text(context.tr('sold'),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PriceText(l.price),
                  if (l.discount != null)
                    Text(formatPrice(context, l.oldPrice!),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant, decoration: TextDecoration.lineThrough)),
                  Text(l.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (car.isNotEmpty)
                    Text(car, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 4),
                  Row(children: [
                    if (!ride && !help && !Details.hidesCondition(l.categoryId)) ...[ConditionBadge(l.condition), const SizedBox(width: 6)],
                    if (l.attrs['auction'] == true) ...[
                      const Icon(Icons.gavel_rounded, size: 14, color: Colors.red),
                      const SizedBox(width: 4),
                    ],
                    if (l.sellerPhoneVerified) ...[
                      Tooltip(
                        message: context.tr('phoneVerified'),
                        child: const Icon(Icons.verified_user, size: 14, color: Color(0xFF087F5B)),
                      ),
                      const SizedBox(width: 4),
                    ],
                    if (ride && l.attrs['depart_time'] != null) ...[
                      const Icon(Icons.schedule, size: 13, color: Color(0xFF2B8A3E)),
                      const SizedBox(width: 2),
                      Text('${l.attrs['depart_time']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                          [governorateName(context, l.governorate), l.area ?? '']
                              .where((s) => s.isNotEmpty)
                              .join(' · '),
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    ),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const listingGridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: 260,
  mainAxisSpacing: 12,
  crossAxisSpacing: 12,
  childAspectRatio: 0.66, // room for price + old price + title + place without overflow on phones
);

/// A few grey cards while a list loads, instead of a spinner.
class LoadingSkeleton extends StatelessWidget {
  final int count;
  const LoadingSkeleton({super.key, this.count = 6});
  @override
  Widget build(BuildContext context) => GridView.extent(
        maxCrossAxisExtent: 220,
        childAspectRatio: 0.66,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        padding: const EdgeInsets.all(12),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: List.generate(count, (_) => const SkeletonCard()),
      );
}

/// Grey placeholder shaped like a listing card, shown while ads load (feels faster than a spinner).
class SkeletonCard extends StatefulWidget {
  const SkeletonCard({super.key});
  @override
  State<SkeletonCard> createState() => _SkeletonCardState();
}

class _SkeletonCardState extends State<SkeletonCard> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.45, end: 1.0).animate(_c),
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AspectRatio(aspectRatio: 1.15, child: Container(color: Theme.of(context).colorScheme.outlineVariant)),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _bar(70, 14),
                const SizedBox(height: 8),
                _bar(double.infinity, 11),
                const SizedBox(height: 6),
                _bar(90, 10),
              ]),
            ),
          ]),
        ),
      );

  Widget _bar(double w, double h) => Container(
        width: w,
        height: h,
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.outlineVariant, borderRadius: BorderRadius.circular(6)),
      );
}

/// A ride without a photo: green card with from → to.
class _RidePicture extends StatelessWidget {
  final Listing listing;
  const _RidePicture({required this.listing});
  @override
  Widget build(BuildContext context) {
    final a = listing.attrs;
    Widget place(IconData i, Object? v) => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, color: Colors.white, size: 16),
          const SizedBox(width: 4),
          Flexible(
            child: Text('${v ?? '—'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
          ),
        ]);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFF2B8A3E), Color(0xFF69DB7C)],
              begin: Alignment.topLeft, end: Alignment.bottomRight)),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        place(Icons.trip_origin, a['from']),
        const Padding(
          padding: EdgeInsetsDirectional.only(start: 6),
          child: Icon(Icons.more_vert, color: Colors.white70, size: 16),
        ),
        place(Icons.location_on, a['to']),
      ]),
    );
  }
}

/// Pet care / help nearby ad with no photo: the section's icon and name on a soft colour.
class _HelpPicture extends StatelessWidget {
  final Listing listing;
  const _HelpPicture({required this.listing});
  @override
  Widget build(BuildContext context) {
    final c = Repo.category(listing.categoryId);
    final pets = Repo.pathOf(listing.categoryId).any((x) => x.nameEn == 'Pet Care');
    final request = Details.isHelpRequest(listing.categoryId);
    final colors = pets
        ? const [Color(0xFFE8590C), Color(0xFFFFA94D)]
        : const [Color(0xFF1971C2), Color(0xFF74C0FC)];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight)),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(c == null ? Icons.volunteer_activism : categoryIcon(c), color: Colors.white, size: 36),
        const SizedBox(height: 6),
        Text(context.tr(request ? 'helpWanted' : 'helpOffered'),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
        if (c != null)
          Text(context.pick(c.nameAr, c.nameEn),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ]),
    );
  }
}

/// "رقم متأكد": the seller confirmed their phone on WhatsApp.
class PhoneVerifiedBadge extends StatelessWidget {
  const PhoneVerifiedBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(color: (Theme.of(context).brightness == Brightness.dark ? Theme.of(context).colorScheme.surfaceContainer : const Color(0xFFE6FCF5)), borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.verified_user, size: 13, color: Color(0xFF087F5B)),
          const SizedBox(width: 3),
          Text(context.tr('phoneVerified'),
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF087F5B))),
        ]),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;
  const EmptyState({super.key, required this.icon, required this.text, this.action});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = Padding(
      padding: EdgeInsets.all(kIsWeb ? 24 : 32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (kIsWeb)
          Container(width: 76, height: 76, decoration: BoxDecoration(
            color: scheme.primaryContainer, borderRadius: BorderRadius.circular(22)),
            child: Icon(icon, size: 38, color: scheme.primary))
        else Icon(icon, size: 56, color: Colors.grey.shade400),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
        if (action != null) ...[
          const SizedBox(height: 16),
          if (kIsWeb) ConstrainedBox(constraints: const BoxConstraints(maxWidth: 320), child: action!) else action!,
        ],
      ]),
    );
    return Center(child: kIsWeb
      ? Padding(padding: const EdgeInsets.all(16), child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: DecoratedBox(
            decoration: BoxDecoration(color: scheme.surfaceContainer, borderRadius: BorderRadius.circular(20),
              border: Border.all(color: scheme.outlineVariant)),
            child: content,
          ),
        ))
      : content);
  }
}

void showSnack(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(msg)));

/// Generic searchable picker sheet: returns the chosen value or null.
Future<T?> pickFromList<T>(
  BuildContext context, {
  required String title,
  required List<T> items,
  required String Function(T) label,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      var filter = '';
      return StatefulBuilder(builder: (ctx, setS) {
        final shown = items.where((e) => label(e).toLowerCase().contains(filter.toLowerCase())).toList();
        return SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.75,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(title, style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            ),
            if (items.length > 8)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: TextField(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), isDense: true),
                  onChanged: (v) => setS(() => filter = v),
                ),
              ),
            Expanded(
              child: ListView.builder(
                itemCount: shown.length,
                itemBuilder: (_, i) => ListTile(
                  title: Text(label(shown[i])),
                  onTap: () => Navigator.pop(ctx, shown[i]),
                ),
              ),
            ),
          ]),
        );
      });
    },
  );
}

/// A tappable field that opens [pickFromList].
class PickerField extends StatelessWidget {
  final String label;
  final String? value;
  final VoidCallback? onTap;
  final VoidCallback? onClear;
  const PickerField({super.key, required this.label, this.value, this.onTap, this.onClear});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          isEmpty: value == null,
          decoration: InputDecoration(
            labelText: label,
            enabled: onTap != null,
            suffixIcon: value != null && onClear != null
                ? IconButton(icon: const Icon(Icons.close, size: 18), onPressed: onClear)
                : const Icon(Icons.keyboard_arrow_down),
          ),
          child: Text(value ?? ''),
        ),
      );
}

/// Small rounded filter pill. (Material chips clipped Arabic labels with the Cairo font.)
class Pill extends StatelessWidget {
  final String label;
  final bool selected;
  final IconData? icon;
  final VoidCallback? onTap;
  const Pill({super.key, required this.label, this.selected = false, this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final body = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: selected ? primary.withValues(alpha: 0.12) : Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: selected ? primary : Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (selected) ...[Icon(Icons.check, size: 16, color: primary), const SizedBox(width: 4)],
        if (icon != null) ...[Icon(icon, size: 16, color: Theme.of(context).colorScheme.onSurfaceVariant), const SizedBox(width: 4)],
        Text(label,
            style: TextStyle(fontWeight: FontWeight.w600, color: selected ? primary : Theme.of(context).colorScheme.onSurfaceVariant)),
      ]),
    );
    if (onTap == null) return Center(child: body);
    return Center(child: InkWell(borderRadius: BorderRadius.circular(20), onTap: onTap, child: body));
  }
}


/// The message box of a chat: a soft rounded pill that grows with the text.
class ChatInput extends StatelessWidget {
  final TextEditingController controller;
  final int maxLines;
  final int? maxLength;
  final ValueChanged<String>? onSubmitted;
  const ChatInput({super.key, required this.controller, this.maxLines = 5, this.maxLength, this.onSubmitted});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pill = OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none);
    return TextField(
      controller: controller,
      minLines: 1,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: TextInputType.multiline,
      textInputAction: onSubmitted == null ? TextInputAction.newline : TextInputAction.send,
      onSubmitted: onSubmitted,
      style: const TextStyle(fontSize: 15, height: 1.35),
      decoration: InputDecoration(
        hintText: context.tr('typeMessage'),
        counterText: '',
        isDense: true,
        filled: true,
        fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.6),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        border: pill,
        enabledBorder: pill,
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: cs.primary, width: 1.2)),
      ),
    );
  }
}


/// Message text where links (https://…, www.…, qetaatak.com/…) can be tapped and the text selected.
class LinkText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final Color? linkColor;
  final bool selectable;
  const LinkText(this.text, {super.key, this.style, this.linkColor, this.selectable = true});

  static final _url = RegExp(r'((https?://|www\.)[^\s<>"]+|\b[a-z0-9-]+\.(com|net|org|eg|sa|ae|io|app|me|co)(/[^\s<>"]*)?)', caseSensitive: false);

  @override
  State<LinkText> createState() => _LinkTextState();
}

class _LinkTextState extends State<LinkText> {
  final _taps = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final t in _taps) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _open(String raw) async {
    var link = raw.replaceAll(RegExp(r'[.,;:!?)\]»"]+$'), '');
    if (!link.toLowerCase().startsWith('http')) link = 'https://$link';
    final uri = Uri.tryParse(link);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
    final text = widget.text;
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in LinkText._url.allMatches(text)) {
      if (m.start > last) spans.add(TextSpan(text: text.substring(last, m.start)));
      final raw = m.group(0)!;
      final tap = TapGestureRecognizer()..onTap = () => _open(raw);
      _taps.add(tap);
      spans.add(TextSpan(
        text: raw,
        recognizer: tap,
        style: TextStyle(
          color: widget.linkColor ?? Theme.of(context).colorScheme.primary,
          decoration: TextDecoration.underline,
          decorationColor: widget.linkColor ?? Theme.of(context).colorScheme.primary,
        ),
      ));
      last = m.end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
    final span = TextSpan(style: widget.style, children: spans);
    return widget.selectable ? SelectableText.rich(span) : Text.rich(span);
  }
}

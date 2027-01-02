import '../web_page_frame.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../category_widgets.dart';
import '../invites.dart';
import '../config.dart';
import '../details.dart';
import '../models.dart';
import '../l10n/strings.dart';
import '../rate.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';
import 'bulk_upload_screen.dart';
import '../post_help.dart';
import '../video_length.dart';
import 'shell.dart';

/// Create a new listing, or edit an existing one when [listingId] is given.
class EditListingScreen extends StatefulWidget {
  final int? listingId;

  /// Pre-selected category when posting from a category page.
  final int? initialCategoryId;

  /// Posting from a section with sub-sections: the form speaks that section's language
  /// and the category list opens inside it.
  final int? sectionId;
  const EditListingScreen({super.key, this.listingId, this.initialCategoryId, this.sectionId});
  @override
  State<EditListingScreen> createState() => _EditListingScreenState();
}

class _EditListingScreenState extends State<EditListingScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _price = TextEditingController();
  final _oldPrice = TextEditingController();
  final _yearFrom = TextEditingController();
  final _yearTo = TextEditingController();
  final _area = TextEditingController();
  final _phone = TextEditingController();
  String _savedPhone = '';
  Map<String, dynamic> _attrs = {};
  int? _categoryId, _makeId, _modelId;

  /// Category guessed from the title/description while no category is chosen yet.
  Category? _guess;
  String _condition = 'used';
  String _status = 'active';
  bool _negotiable = false;
  bool _hidePhone = false;
  // Short video (cars, real estate, phones): new bytes, or the saved link.
  Uint8List? _video;
  String _videoExt = 'mp4';
  String? _videoUrl;
  bool _videoBusy = false;
  static const _maxVideoSeconds = 15;
  // Auction: the price is the starting bid.
  bool _auction = false, _auctionLocked = false;
  int _auctionDays = 3;
  final _auctionStep = TextEditingController(text: '50');
  String? _governorate;

  /// Photos in display order: a String is an uploaded photo (URL), Uint8List a new one.
  final _photos = <Object>[];
  bool _loading = true, _saving = false;
  bool _aiBusy = false;
  int? _aiLow, _aiHigh; // AI price guess
  ({int count, num low, num mid, num high})? _hint; // prices of similar listings
  Timer? _hintTimer;

  bool get _isEdit => widget.listingId != null;

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _price, _desc]) {
      c.addListener(() => setState(() {})); // progress bar
    }
    _title.addListener(_scheduleHint);
    _title.addListener(_updateGuess);
    _init();
  }

  Future<void> _init() async {
    try {
      await Repo.loadLookups();
      // The seller's number (needed for WhatsApp / call from the ad).
      final me = await Repo.myProfile();
      _savedPhone = me?.phone?.trim() ?? '';
      _phone.text = _savedPhone;
      if (_isEdit) {
        final l = await Repo.fetchListing(widget.listingId!);
        _title.text = l.title;
        _desc.text = l.description ?? '';
        _price.text = _num(l.price);
        _oldPrice.text = l.oldPrice == null ? '' : _num(l.oldPrice!);
        _negotiable = l.negotiable;
        _hidePhone = l.hidePhone;
        _videoUrl = l.videoUrl;
        _status = l.status == 'removed' ? 'active' : l.status;
        _yearFrom.text = l.yearFrom?.toString() ?? '';
        _yearTo.text = l.yearTo?.toString() ?? '';
        _categoryId = l.categoryId;
        _makeId = l.makeId;
        _modelId = l.modelId;
        _condition = l.condition;
        _governorate = l.governorate;
        _area.text = l.area ?? '';
        _attrs = Map.of(l.attrs);
        _auction = l.attrs['auction'] == true;
        _auctionLocked = _auction; // an auction already running can't be changed
        if (l.attrs['step'] != null) _auctionStep.text = '${l.attrs['step']}';
        _photos.addAll(l.images);
      } else {
        final p = await Repo.myProfile();
        _governorate = p?.city;
        _categoryId = widget.initialCategoryId;
        if (_categoryId == null && widget.sectionId != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _pickCategory());
        }
      }
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
    if (mounted) setState(() => _loading = false);
  }

  static String _num(num n) => n == n.roundToDouble() ? n.round().toString() : n.toString();

  /// A phone number typed in the price box by mistake (01158663833, 0551234567, +20…, +966…).
  /// Links, web addresses or other marketplaces/apps in an ad are not allowed (same rule as the server).
  static final _outside = RegExp(
      r'https?://|www\.|\b[a-z0-9-]{2,}\.(com|net|org|info|biz|io|co|me|app|ly|link|store|shop|online|site|xyz|eg|sa|ae|tv|page|top|club)\b'
      r'|wa\.me|t\.me/|bit\.ly|linktr\.ee|chat\.whatsapp'
      r'|\b(olx|dubizzle|opensooq|haraj|cezma|hatla2ee|contactcars|aqarmap|propertyfinder)\b'
      r'|دوبيزل|اوليكس|أوليكس|السوق المفتوح|سيزما|كيزما',
      caseSensitive: false);
  static bool hasOutsideLink(String v) => _outside.hasMatch(v);

  static bool looksLikePhone(String v) {
    final d = v.replaceAll(RegExp(r'[^0-9]'), '');
    return RegExp(r'^(0?1[0125]\d{8}|201[0125]\d{8}|0?5\d{8}|9665\d{8})$').hasMatch(d);
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    for (final c in [_title, _desc, _price, _oldPrice, _yearFrom, _yearTo, _area, _phone, _auctionStep]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    final picker = ImagePicker();
    // Resize + compress on the phone → small uploads, stays inside the free tier.
    const w = 1280.0, q = 75;
    final remaining = AppConfig.maxImages - _photos.length;
    if (remaining <= 0) return;
    List<XFile> files;
    if (source == ImageSource.camera) {
      final f = await picker.pickImage(source: source, maxWidth: w, maxHeight: w, imageQuality: q);
      files = f == null ? [] : [f];
    } else {
      files = await picker.pickMultiImage(maxWidth: w, maxHeight: w, imageQuality: q);
    }
    final bytes = await Future.wait(files.take(remaining).map((f) => f.readAsBytes()));
    if (!mounted) return;
    setState(() => _photos.addAll(bytes));
  }

  void _choosePhotoSource() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text(context.tr('camera')),
            onTap: () {
              Navigator.pop(ctx);
              _pick(ImageSource.camera);
            },
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(context.tr('gallery')),
            onTap: () {
              Navigator.pop(ctx);
              _pick(ImageSource.gallery);
            },
          ),
        ]),
      ),
    );
  }

  /// How complete the listing is (photos, title, category, price, place, description).
  /// Words for this kind of section (ride, job, lesson, service) or null for a sale.
  Future<void> _pickCategory() async {
    final c = await pickCategory(context,
        leafOnly: true,
        start: Repo.category(_categoryId == null ? widget.sectionId : Repo.category(_categoryId)?.parentId));
    if (c != null && mounted) {
      setState(() { _categoryId = c.id; _guess = null; });
      _scheduleHint();
    }
  }

  /// Text in this section's words: "<key>_<kind>", then "<key>_r_<top section>", then "<key>".
  String _t(String key, String? kind, {Map<String, String>? args}) {
    if (kind != null && hasString('${key}_$kind')) return context.tr('${key}_$kind', args: args);
    final root = Details.rootSlug(_categoryId ?? widget.sectionId);
    if (root != null && hasString('${key}_r_$root')) return context.tr('${key}_r_$root', args: args);
    return context.tr(key, args: args);
  }

  String? get _kind => Details.kindOf(_categoryId ?? widget.sectionId);

  double get _progress {
    var done = 0;
    if (_photos.isNotEmpty || Details.isRide(_categoryId) || Details.isLocalHelp(_categoryId) || Details.isTickets(_categoryId) || Details.isJob(_categoryId) || Details.isEducation(_categoryId)) done++;
    if (_title.text.trim().length >= 3) done++;
    if (_categoryId != null) done++;
    if (_price.text.trim().isNotEmpty) done++;
    if (_governorate != null) done++;
    if (_desc.text.trim().length >= 20) done++;
    return done / 6;
  }

  void _updateGuess() {
    final g = _categoryId != null ? null : guessCategory(_title.text, _desc.text);
    if (g?.id != _guess?.id && mounted) setState(() => _guess = g);
  }

  void _scheduleHint() {
    _hintTimer?.cancel();
    _hintTimer = Timer(const Duration(milliseconds: 800), () async {
      final cat = _categoryId;
      if (cat == null) return;
      final h = await Repo.priceHint(cat, _title.text);
      if (mounted) setState(() => _hint = h);
    });
  }

  /// AI: suggests title, category, condition, description and a price range from the first new photo.
  Future<void> _pickVideo(ImageSource source) async {
    final f = await ImagePicker().pickVideo(source: source, maxDuration: const Duration(seconds: _maxVideoSeconds));
    if (f == null) return;
    setState(() => _videoBusy = true);
    try {
      final secs = await videoSeconds(f.path);
      if (secs != null && secs > _maxVideoSeconds + 1) {
        if (mounted) showSnack(context, context.tr('videoTooLong'));
        return;
      }
      final bytes = await f.readAsBytes();
      if (bytes.length > 30 * 1024 * 1024) {
        if (mounted) showSnack(context, context.tr('adVideoTooBig'));
        return;
      }
      final name = f.name.toLowerCase();
      _videoExt = name.endsWith('.mov') ? 'mov' : name.endsWith('.webm') ? 'webm' : name.endsWith('.3gp') ? '3gp' : 'mp4';
      if (mounted) setState(() => _video = bytes);
    } finally {
      if (mounted) setState(() => _videoBusy = false);
    }
  }

  Future<void> _chooseVideo() async {
    final src = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.videocam_outlined), title: Text(ctx.tr('videoRecord')), onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          ListTile(leading: const Icon(Icons.video_library_outlined), title: Text(ctx.tr('videoGallery')), onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        ]),
      ),
    );
    if (src != null) await _pickVideo(src);
  }

  Widget _videoBox() {
    final has = _video != null || _videoUrl != null;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: Row(children: [
        Icon(has ? Icons.check_circle : Icons.movie_creation_outlined, color: has ? const Color(0xFF2B8A3E) : AppColors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr(has ? 'videoAdded' : 'videoAdd'), style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(context.tr('videoAddSub'), style: const TextStyle(fontSize: 12)),
          ]),
        ),
        if (_videoBusy)
          const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
        else if (has)
          IconButton(
            tooltip: context.tr('delete'),
            onPressed: () => setState(() {
              _video = null;
              _videoUrl = null;
            }),
            icon: const Icon(Icons.delete_outline, color: Colors.red),
          )
        else
          FilledButton.tonal(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
            onPressed: _chooseVideo,
            child: Text(context.tr('videoChoose')),
          ),
      ]),
    );
  }

  bool _importing = false;

  /// "Move your ad here": from a link (OLX/dubizzle, OpenSooq, Haraj…) or a screenshot.
  Widget _importCard() => Card(
        elevation: 0,
        color: const Color(0xFF7048E8).withValues(alpha: 0.07),
        margin: const EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: const Color(0xFF7048E8).withValues(alpha: 0.25)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Icon(Icons.move_down, color: Color(0xFF7048E8)),
              const SizedBox(width: 8),
              Expanded(child: Text(context.tr('importTitle'), style: const TextStyle(fontWeight: FontWeight.w800))),
            ]),
            const SizedBox(height: 4),
            Text(context.tr('importSub'), style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 10),
            if (_importing)
              Row(children: [
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 10),
                Expanded(child: Text(context.tr('importWorking'))),
              ])
            else
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF7048E8), minimumSize: const Size(0, 42)),
                    onPressed: _importLink,
                    icon: const Icon(Icons.link, size: 18),
                    label: Text(context.tr('importLink')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF7048E8), minimumSize: const Size(0, 42)),
                    onPressed: _importShot,
                    icon: const Icon(Icons.screenshot_outlined, size: 18),
                    label: Text(context.tr('importShot')),
                  ),
                ),
              ]),
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BulkUploadScreen())),
                icon: const Icon(Icons.table_view_outlined, size: 18),
                label: Text(context.tr('bulkEntry')),
              ),
            ),
          ]),
        ),
      );

  Future<void> _importLink() async {
    final clip = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
    if (!mounted) return;
    final ctrl = TextEditingController(text: clip.startsWith('http') ? clip : '');
    final link = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('importLink')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(ctx.tr('importLinkHint'), style: const TextStyle(fontSize: 12.5)),
          const SizedBox(height: 10),
          TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: TextInputType.url,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(hintText: 'https://…', prefixIcon: Icon(Icons.link)),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(ctx.tr('importGo')),
          ),
        ],
      ),
    );
    if (link == null || link.isEmpty) return;
    final m = RegExp(r'https?://\S+').firstMatch(link);
    if (m == null) {
      if (mounted) showSnack(context, context.tr('importBadLink'));
      return;
    }
    await _runImport({'url': m.group(0)!});
  }

  Future<void> _importShot() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    if (f == null) return;
    await _runImport({'image': base64Encode(await f.readAsBytes())});
  }

  Future<void> _runImport(Map<String, dynamic> body) async {
    setState(() => _importing = true);
    try {
      final r = await Repo.importListing(body);
      if (!mounted) return;
      setState(() {
        final t = '${r['title'] ?? ''}'.trim();
        if (t.isNotEmpty) _title.text = t.length > 120 ? t.substring(0, 120).trim() : t;
        final d = '${r['description'] ?? ''}'.replaceAll(RegExp(r'https?://\S+|www\.\S+'), '').trim();
        if (d.isNotEmpty) _desc.text = d;
        final price = r['price'];
        if (price is num && price > 0 && !looksLikePhone('${price.round()}')) _price.text = '${price.round()}';
        for (final u in ((r['images'] as List?) ?? const []).cast<String>()) {
          if (_photos.length >= AppConfig.maxImages) break;
          if (!_photos.contains(u)) _photos.add(u);
        }
      });
      // Pick the section from the imported text when none is chosen yet (the seller can change it).
      final aiCat = Repo.category((r['category_id'] as num?)?.toInt());
      final guessed = _categoryId != null ? null
          : (aiCat != null && Repo.childrenOf(aiCat.id).isEmpty ? aiCat : guessCategory(_title.text, _desc.text));
      if (guessed != null) setState(() { _categoryId = guessed.id; _guess = null; });
      _scheduleHint();
      showSnack(context, guessed == null
          ? context.tr('importDone')
          : context.tr('catGuessed', args: {'name': categoryPathLabel(context, guessed.id)}));
    } catch (e) {
      if (!mounted) return;
      final code = '$e';
      showSnack(context, context.tr(switch (code) {
        'limit' => 'importLimit',
        'page_blocked' => 'importBlocked',
        'not_an_ad' => 'importNotAd',
        'bad_link' => 'importBadLink',
        'login' => 'loginRequired',
        _ => 'importFailed',
      }));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _ai() async {
    final photo = _photos.whereType<Uint8List>().firstOrNull;
    if (photo == null) return;
    setState(() => _aiBusy = true);
    try {
      final s = await Repo.aiSuggest(photo, context.isAr ? 'ar' : 'en');
      if (!mounted) return;
      final accept = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('aiReviewTitle')),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(ctx.tr('aiReviewHint')),
          const SizedBox(height: 12),
          Text(s.title, style: Theme.of(ctx).textTheme.titleMedium),
          if (s.description.isNotEmpty) Text(s.description),
          if (s.priceLow != null && s.priceHigh != null)
            Text(ctx.tr('aiPrice', args: {'low': formatPrice(ctx, s.priceLow!), 'high': formatPrice(ctx, s.priceHigh!)})),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('aiApplySuggestion'))),
        ],
      ));
      if (!mounted || accept != true) return;
      setState(() {
        if (s.title.isNotEmpty && _title.text.trim().isEmpty) _title.text = s.title.length > 120 ? s.title.substring(0, 120).trim() : s.title;
        if (s.description.isNotEmpty && _desc.text.trim().isEmpty) _desc.text = s.description;
        if (s.categoryId != null && _categoryId == null) _categoryId = s.categoryId;
        _categoryId ??= guessCategory(_title.text, _desc.text)?.id;
        if (_categoryId != null) _guess = null;
        if (!_isEdit) _condition = s.condition;
        _aiLow = s.priceLow;
        _aiHigh = s.priceHigh;
        if (_price.text.trim().isEmpty && s.priceLow != null && s.priceHigh != null) {
          _price.text = '${((s.priceLow! + s.priceHigh!) / 2).round()}';
        }
      });
      _scheduleHint();
      showSnack(context, context.tr('aiDone'));
    } catch (e) {
      if (!mounted) return;
      final code = '$e';
      showSnack(context, context.tr(switch (code) {
        'not_configured' => 'aiNotReady',
        'limit' => 'aiLimit',
        'no_item' => 'aiNoItem',
        _ => 'aiFailed',
      }));
    } finally {
      if (mounted) setState(() => _aiBusy = false);
    }
  }

  Future<void> _save() async {
    if (_title.text.trim().length > 120) _title.text = _title.text.trim().substring(0, 120).trim();
    if (!_form.currentState!.validate()) {
      showSnack(context, context.tr('fixFields'));
      return;
    }
    // The database accepts titles of 3–120 letters: trim long ones (e.g. written by the photo AI),
    // and take a short one from the description or the category name.
    var t = _title.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (t.length > 120) t = t.substring(0, 120).trim();
    if (t.length < 3 && _desc.text.trim().length >= 3) {
      final d = _desc.text.trim().replaceAll(RegExp(r'\s+'), ' ');
      t = d.length > 60 ? d.substring(0, 60).trim() : d;
    }
    if (t.length < 3 && _categoryId != null && !Details.isRide(_categoryId)) {
      t = '${categoryPathLabel(context, _categoryId)} $t'.trim();
      if (t.length > 120) t = t.substring(0, 120).trim();
    }
    _title.text = t;
    if (Details.isRide(_categoryId) && _title.text.trim().length < 3) {
      _title.text = context.tr(Details.isRideRequest(_categoryId) ? 'rideNeedTitle' : 'rideOfferTitle',
          args: {'from': '${_attrs['from'] ?? ''}', 'to': '${_attrs['to'] ?? ''}'});
    }
    // Rides, jobs and lessons don't need a photo.
    if (_photos.isEmpty && !Details.isJob(_categoryId) && !Details.isEducation(_categoryId) && !Details.isRide(_categoryId) && !Details.isLocalHelp(_categoryId) && !Details.isTickets(_categoryId)) {
      showSnack(context, _t('needPhoto', _kind));
      return;
    }
    if (_categoryId == null) {
      showSnack(context, context.tr('needCategory'));
      return;
    }
    if (!Repo.isVehicle(_categoryId)) {
      // Car fields only apply to the vehicles branch.
      _makeId = _modelId = null;
      _yearFrom.clear();
      _yearTo.clear();
    }
    // Keep only the details that apply to the chosen category.
    final attrs = <String, dynamic>{};
    if (Details.isRealEstate(_categoryId)) {
      final keep = Details.isLand(_categoryId)
          ? const ['purpose', 'area_m2']
          : const ['purpose', 'area_m2', 'rooms', 'bathrooms', 'floor', 'furnished'];
      for (final k in keep) {
        if (_attrs[k] != null) attrs[k] = _attrs[k];
      }
      final p = Details.purposeOf(_categoryId);
      if (p != null) attrs['purpose'] = p;
    } else if (Details.isCar(_categoryId)) {
      for (final k in const ['km', 'transmission', 'fuel']) {
        if (_attrs[k] != null) attrs[k] = _attrs[k];
      }
    } else if (Details.isEducation(_categoryId)) {
      for (final k in const ['subject', 'level', 'mode', 'seats', 'schedule']) {
        if (_attrs[k] != null) attrs[k] = _attrs[k];
      }
      _condition = 'new';
    } else if (Details.isFashion(_categoryId)) {
      for (final k in const ['brand', 'size']) {
        if (_attrs[k] != null) attrs[k] = _attrs[k];
      }
    } else if (Details.isJob(_categoryId)) {
      for (final k in const ['company', 'job_type', 'experience']) {
        if (_attrs[k] != null) attrs[k] = _attrs[k];
      }
      _condition = 'new';
    }

    if (_auction) {
      attrs['auction'] = true;
      attrs['step'] = (num.tryParse(_auctionStep.text.trim()) ?? 50).clamp(1, 1000000000);
      attrs['auction_end'] = _auctionLocked && _attrs['auction_end'] != null
          ? _attrs['auction_end']
          : DateTime.now().toUtc().add(Duration(days: _auctionDays)).toIso8601String();
    }
    var yFrom = int.tryParse(_yearFrom.text.trim());
    var yTo = int.tryParse(_yearTo.text.trim());
    if (yFrom != null && yTo == null) yTo = yFrom;
    if (yTo != null && yFrom == null) yFrom = yTo;
    if (yFrom != null && yTo != null && yFrom > yTo) {
      final tmp = yFrom;
      yFrom = yTo;
      yTo = tmp;
    }
    final price = num.parse(_price.text.trim());
    final old = num.tryParse(_oldPrice.text.trim());

    setState(() => _saving = true);
    try {
      final phone = _phone.text.trim();
      if (phone != _savedPhone) {
        await Repo.setMyPhone(phone);
        _savedPhone = phone;
      }
      String? videoUrl = _videoUrl;
      if (_video != null) videoUrl = await Repo.uploadListingVideo(_video!, _videoExt);
      if (!Details.allowsVideo(_categoryId)) videoUrl = null;
      final id = await Repo.saveListing(
        id: widget.listingId,
        data: {
          'title': _title.text.trim(),
          'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(),
          'category_id': _categoryId,
          'make_id': _makeId,
          'model_id': _modelId,
          'year_from': yFrom,
          'year_to': yTo,
          'condition': _condition,
          'price': price,
          'old_price': (old != null && old > price) ? old : null,
          'negotiable': _negotiable,
          'hide_phone': _hidePhone,
          'video_url': videoUrl,
          'governorate': _governorate,
          'area': _area.text.trim().isEmpty ? null : _area.text.trim(),
          'attrs': attrs,
          if (_isEdit) 'status': _status,
        },
        photos: _photos,
      );
      if (widget.listingId == null) {
        NativeBridge.fbEvent('PostListing', {'category_id': _categoryId, 'kind': Details.kindOf(_categoryId) ?? 'sell'});
      }
      if (!mounted) return;
      if (!_isEdit && Repo.lastSavePending) {
        Repo.lastSavePending = false;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            icon: const Icon(Icons.hourglass_top_rounded, size: 40),
            title: Text(context.tr('pendingTitle')),
            content: Text(context.tr('pendingBody')),
            actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('ok')))],
          ),
        );
        if (!mounted) return;
      } else {
        showSnack(context, context.tr(_isEdit ? 'saved' : 'published'));
      }
      Navigator.pop(context, id);
      if (!_isEdit) {
        Future.delayed(const Duration(seconds: 2), () {
          final shell = Shell.current;
          if (shell != null && shell.mounted) RateApp.afterSuccess(shell.context);
        });
      }
    } catch (e) {
      if (!mounted) return;
      final key = Repo.errorKey(e);
      showSnack(context, key == 'error' ? '${context.tr('error')}: $e' : context.tr(key, args: {'n': '${AppConfig.freeListingLimit}'}));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? context.tr('required') : null;

  @override
  Widget build(BuildContext context) {
    final vehicle = Repo.isVehicle(_categoryId);
    final make = Repo.makes.where((m) => m.id == _makeId).firstOrNull;
    final model = Repo.modelsOf(_makeId).where((m) => m.id == _modelId).firstOrNull;
    final digits = [FilteringTextInputFormatter.digitsOnly];
    final price = num.tryParse(_price.text.trim());
    final old = num.tryParse(_oldPrice.text.trim());
    final discount = (price != null && old != null && old > price && old > 0) ? ((old - price) * 100 / old).round() : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(_t(_isEdit ? 'editListing' : 'addListing', _kind)),
        bottom: _loading
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(4),
                child: LinearProgressIndicator(
                  value: _progress,
                  minHeight: 4,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                ),
              ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                children: [
                  if (!_isEdit) _Tips(kind: _kind, root: Details.rootSlug(_categoryId ?? widget.sectionId)),

                  // ---- Move an ad from another site (new ads only) ----
                  if (!_isEdit) const PostHelpCard(),
                  if (!_isEdit) _importCard(),
                  // ---- 1. Photos ----
                  _Section(
                    step: 1,
                    title: _t('photos', _kind),
                    hint: _t('photosHint', _kind, args: {'n': '${AppConfig.maxImages}'}),
                    child: SizedBox(
                      height: 104,
                      child: Row(children: [
                        if (_photos.length < AppConfig.maxImages)
                          InkWell(
                            onTap: _choosePhotoSource,
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              width: 96,
                              height: 96,
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
                              ),
                              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                const Icon(Icons.add_a_photo_outlined, color: AppColors.primary),
                                const SizedBox(height: 4),
                                Text('${_photos.length}/${AppConfig.maxImages}', style: const TextStyle(fontSize: 12)),
                              ]),
                            ),
                          ),
                        Expanded(
                          child: ReorderableListView.builder(
                            scrollDirection: Axis.horizontal,
                            buildDefaultDragHandles: false,
                            itemCount: _photos.length,
                            onReorder: (a, b) => setState(() {
                              if (b > a) b--;
                              _photos.insert(b, _photos.removeAt(a));
                            }),
                            itemBuilder: (_, i) {
                              final p = _photos[i];
                              return ReorderableDelayedDragStartListener(
                                key: ValueKey(p),
                                index: i,
                                child: _Thumb(
                                  first: i == 0,
                                  onRemove: () => setState(() => _photos.removeAt(i)),
                                  onMakeCover: i == 0 ? null : () => setState(() => _photos.insert(0, _photos.removeAt(i))),
                                  child: p is String ? NetImage(p) : Image.memory(p as Uint8List, fit: BoxFit.cover),
                                ),
                              );
                            },
                          ),
                        ),
                      ]),
                    ),
                  ),
                  if (_photos.any((p) => p is Uint8List))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: FilledButton.tonalIcon(
                        onPressed: _aiBusy ? null : _ai,
                        icon: _aiBusy
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.auto_awesome),
                        label: Text(context.tr(_aiBusy ? 'aiWorking' : 'aiFill')),
                      ),
                    ),

                  // ---- 2. What are you selling ----
                  _Section(
                    step: 2,
                    title: _t('whatSelling', _kind),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      PickerField(
                        label: context.tr('category'),
                        value: _categoryId == null ? null : categoryPathLabel(context, _categoryId),
                        onTap: _pickCategory,
                      ),
                      if (_categoryId == null && _guess != null)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: ActionChip(
                              avatar: Icon(categoryIcon(_guess!), size: 18, color: AppColors.primary),
                              label: Text(context.tr('catSuggest', args: {'name': categoryPathLabel(context, _guess!.id)})),
                              onPressed: () => setState(() { _categoryId = _guess!.id; _guess = null; }),
                            ),
                          ),
                        ),
                      if (Details.allowsVideo(_categoryId)) _videoBox(),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _title,
                        maxLength: 120,
                        decoration: InputDecoration(
                          labelText: _t('itemName', _kind),
                          hintText: _t('titleHint', _kind),
                        ),
                        // Rides get a title from their route when left empty.
                        validator: (v) => (!Details.isRide(_categoryId) && (v == null || v.trim().length < 3))
                            ? context.tr('required')
                            : hasOutsideLink(v ?? '') ? context.tr('adLinks') : null,
                      ),
                      if (!Details.isJob(_categoryId) && !Details.isEducation(_categoryId) && !Details.isRide(_categoryId) && !Details.isLocalHelp(_categoryId) && !Details.hidesCondition(_categoryId ?? widget.sectionId)) ...[
                        Text(context.tr('condition'), style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        SegmentedButton<String>(
                          segments: [
                            ButtonSegment(value: 'new', label: Text(context.tr('new')), icon: const Icon(Icons.new_releases_outlined)),
                            ButtonSegment(value: 'used', label: Text(context.tr('used')), icon: const Icon(Icons.recycling)),
                          ],
                          selected: {_condition},
                          onSelectionChanged: (s) => setState(() => _condition = s.first),
                        ),
                      ],
                    ]),
                  ),

                  // ---- 3. Price ----
                  _Section(
                    step: 3,
                    title: _t('price', _kind),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      TextFormField(
                        controller: _price,
                        keyboardType: TextInputType.number,
                        inputFormatters: digits,
                        decoration: InputDecoration(
                          labelText: context.tr(Details.isJob(_categoryId)
                              ? 'salary'
                              : Details.isRide(_categoryId)
                                  ? 'fuelShare'
                              : Details.isLocalHelp(_categoryId)
                                  ? (Details.isHelpRequest(_categoryId) ? 'budget' : 'helpFee')
                              : Details.isEducation(_categoryId)
                                  ? (Details.isTeacherWanted(_categoryId) ? 'budget' : 'lessonPrice')
                                  : 'price'),
                          helperText: context.tr(Details.isJob(_categoryId)
                              ? 'salaryHint'
                              : Details.isRide(_categoryId)
                                  ? 'fuelShareHint'
                                  : 'priceZeroHint'),
                          suffixText: context.tr('currency'),
                        ),
                        validator: (v) => _required(v) ?? (looksLikePhone(v ?? '') ? context.tr('pricePhone') : null),
                      ),
                      if (_hint != null || _aiLow != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: (Theme.of(context).brightness == Brightness.dark ? Theme.of(context).colorScheme.surfaceContainer : const Color(0xFFE7F5FF)), borderRadius: BorderRadius.circular(12)),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            if (_hint != null)
                              Text(
                                '📊 ${context.tr('priceHint', args: {
                                      'n': '${_hint!.count}',
                                      'low': formatPrice(context, _hint!.low),
                                      'high': formatPrice(context, _hint!.high),
                                    })}',
                                style: const TextStyle(fontSize: 13, height: 1.5),
                              ),
                            if (_aiLow != null && _aiHigh != null)
                              Text(
                                '✨ ${context.tr('aiPrice', args: {'low': formatPrice(context, _aiLow!), 'high': formatPrice(context, _aiHigh!)})}',
                                style: const TextStyle(fontSize: 13, height: 1.5),
                              ),
                            if (_hint != null)
                              TextButton(
                                onPressed: () => setState(() => _price.text = '${_hint!.mid.round()}'),
                                child: Text(context.tr('useMidPrice', args: {'p': formatPrice(context, _hint!.mid)})),
                              ),
                          ]),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _oldPrice,
                        keyboardType: TextInputType.number,
                        inputFormatters: digits,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: '${context.tr('oldPrice')} (${context.tr('optional')})',
                          helperText: discount == null ? context.tr('oldPriceHint') : context.tr('discountN', args: {'n': '$discount'}),
                          suffixText: context.tr('currency'),
                        ),
                        validator: (v) {
                          final o = num.tryParse((v ?? '').trim());
                          return (o != null && price != null && o <= price) ? context.tr('oldPriceHigher') : null;
                        },
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(context.tr('negotiable')),
                        value: _negotiable,
                        onChanged: (v) => setState(() => _negotiable = v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        secondary: const Icon(Icons.phone_disabled_outlined),
                        title: Text(context.tr('hidePhone')),
                        subtitle: Text(context.tr('hidePhoneHint')),
                        value: _hidePhone,
                        onChanged: (v) => setState(() => _hidePhone = v),
                      ),
                      if (!Details.isJob(_categoryId) && !Details.isEducation(_categoryId) && !Details.isRide(_categoryId) && !Details.isLocalHelp(_categoryId)) ...[
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: const Icon(Icons.gavel_rounded),
                          title: Text(context.tr('auctionSell')),
                          subtitle: Text(context.tr('auctionSellHint')),
                          value: _auction,
                          onChanged: _auctionLocked ? null : (v) => setState(() => _auction = v),
                        ),
                        if (_auction) ...[
                          Text(context.tr('auctionDuration'), style: const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          Wrap(spacing: 8, children: [
                            for (final d in const [1, 3, 7])
                              ChoiceChip(
                                label: Text(context.tr('auctionDays', args: {'n': '$d'})),
                                selected: _auctionDays == d,
                                onSelected: _auctionLocked ? null : (_) => setState(() => _auctionDays = d),
                              ),
                          ]),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: _auctionStep,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: context.tr('auctionStep'),
                              helperText: context.tr('auctionStepHint'),
                              suffixText: context.tr('currency'),
                            ),
                          ),
                        ],
                      ],
                    ]),
                  ),

                  // ---- 4. Details (car, real estate) ----
                  if (vehicle || Details.isRealEstate(_categoryId) || Details.isCar(_categoryId) || Details.isJob(_categoryId) || Details.isFashion(_categoryId) || Details.isEducation(_categoryId) || Details.isRide(_categoryId) || Details.isLocalHelp(_categoryId) || Details.isTickets(_categoryId))
                    _Section(
                      step: 4,
                      title: _t('details', _kind),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (vehicle) ...[
                          Text(context.tr('fits'), style: const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          PickerField(
                            label: context.tr('make'),
                            value: make == null ? null : context.pick(make.nameAr, make.nameEn),
                            onTap: () async {
                              final m = await pickFromList(context,
                                  title: context.tr('make'), items: Repo.makes, label: (m) => context.pick(m.nameAr, m.nameEn));
                              if (m != null) {
                                setState(() {
                                  _makeId = m.id;
                                  _modelId = null;
                                });
                              }
                            },
                            onClear: () => setState(() {
                              _makeId = null;
                              _modelId = null;
                            }),
                          ),
                          const SizedBox(height: 12),
                          PickerField(
                            label: context.tr('model'),
                            value: model?.name,
                            onTap: _makeId == null
                                ? null
                                : () async {
                                    final m = await pickFromList(context,
                                        title: context.tr('model'), items: Repo.modelsOf(_makeId), label: (m) => m.name);
                                    if (m != null) setState(() => _modelId = m.id);
                                  },
                            onClear: () => setState(() => _modelId = null),
                          ),
                          const SizedBox(height: 12),
                          Row(children: [
                            Expanded(
                              child: TextFormField(
                                controller: _yearFrom,
                                keyboardType: TextInputType.number,
                                inputFormatters: [...digits, LengthLimitingTextInputFormatter(4)],
                                decoration: InputDecoration(labelText: context.tr('yearFrom'), hintText: '2015'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                controller: _yearTo,
                                keyboardType: TextInputType.number,
                                inputFormatters: [...digits, LengthLimitingTextInputFormatter(4)],
                                decoration: InputDecoration(labelText: context.tr('yearTo'), hintText: '2020'),
                              ),
                            ),
                          ]),
                          const SizedBox(height: 16),
                        ],
                        DetailFields(key: ValueKey(_categoryId), categoryId: _categoryId, attrs: _attrs),
                      ]),
                    ),

                  // ---- 5. Place + description ----
                  _Section(
                    step: 5,
                    title: _t('placeAndDescription', _kind),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      PickerField(
                        label: context.tr('governorate'),
                        value: _governorate == null ? null : governorateName(context, _governorate),
                        onTap: () async {
                          final g = await pickFromList(context,
                              title: context.tr('governorate'), items: governorates, label: (g) => context.pick(g.$2, g.$3));
                          if (g != null) setState(() => _governorate = g.$1);
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        maxLength: 16,
                        decoration: InputDecoration(
                          labelText: context.tr('phone'),
                          hintText: '01xxxxxxxxx',
                          helperText: context.tr('phoneForAd'),
                          helperMaxLines: 2,
                          prefixIcon: const Icon(Icons.phone_android),
                          counterText: '',
                        ),
                        validator: (v) => validPhone(v) ? null : context.tr('phoneRequired'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _area,
                        maxLength: 60,
                        decoration: InputDecoration(
                          labelText: '${context.tr('areaDistrict')} (${context.tr('optional')})',
                          hintText: context.tr('areaHint'),
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _desc,
                        maxLines: 6,
                        maxLength: 3000,
                        validator: (v) => hasOutsideLink(v ?? '') ? context.tr('adLinks') : null,
                        decoration: InputDecoration(
                          labelText: '${context.tr('description')} (${context.tr('optional')})',
                          hintText: _t('descHint', _kind),
                          alignLabelWithHint: true,
                        ),
                      ),
                    ]),
                  ),

                  // ---- Status (editing only; not while the ad waits for review) ----
                  if (_isEdit && _status != 'pending')
                    _Section(
                      step: 6,
                      title: context.tr('listingStatus'),
                      child: SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(value: 'active', label: Text(context.tr('st_available'))),
                          ButtonSegment(value: 'reserved', label: Text(context.tr('st_reserved'))),
                          ButtonSegment(value: 'sold', label: Text(context.tr('sold'))),
                        ],
                        selected: {_status},
                        onSelectionChanged: (s) => setState(() => _status = s.first),
                      ),
                    ),

                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? Row(mainAxisSize: MainAxisSize.min, children: [
                            const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
                            const SizedBox(width: 12),
                            Text(context.tr('uploading')),
                          ])
                        : Text(_t(_isEdit ? 'saveChanges' : 'publish', _kind)),
                  ),
                ],
              ),
            ),
    ).webFrame(maxWidth: 830);
  }
}

class _Section extends StatelessWidget {
  final int step;
  final String title;
  final String? hint;
  final Widget child;
  const _Section({required this.step, required this.title, this.hint, required this.child});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            CircleAvatar(
              radius: 12,
              backgroundColor: AppColors.primary,
              child: Text('$step', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
          ]),
          if (hint != null) ...[
            const SizedBox(height: 4),
            Text(hint!, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
          const SizedBox(height: 12),
          child,
        ]),
      );
}

class _Tips extends StatelessWidget {
  final String? kind;
  final String? root;
  const _Tips({this.kind, this.root});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: (Theme.of(context).brightness == Brightness.dark ? Theme.of(context).colorScheme.surfaceContainer : const Color(0xFFFFF4E6)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFFFD8A8)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.tips_and_updates_outlined, color: Color(0xFFE67700)),
          const SizedBox(width: 8),
          Expanded(child: Text(
              kind == null && root != null && hasString('sellTips_r_$root') ? context.tr('sellTips_r_$root') : context.trKind('sellTips', kind), style: const TextStyle(fontSize: 13, height: 1.6))),
        ]),
      );
}

class _Thumb extends StatelessWidget {
  final Widget child;
  final bool first;
  final VoidCallback onRemove;
  final VoidCallback? onMakeCover;
  const _Thumb({required this.child, required this.first, required this.onRemove, this.onMakeCover});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 96,
            height: 96,
            child: Stack(fit: StackFit.expand, children: [
              GestureDetector(onTap: onMakeCover, child: child),
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: first
                    ? Container(
                        color: AppColors.primary.withValues(alpha: 0.9),
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(context.tr('cover'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                      )
                    : const SizedBox.shrink(),
              ),
              PositionedDirectional(
                top: 4,
                end: 4,
                child: InkWell(
                  onTap: onRemove,
                  child: const CircleAvatar(
                      radius: 12, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 14, color: Colors.white)),
                ),
              ),
            ]),
          ),
        ),
      );
}


/// Egyptian mobile (01xxxxxxxxx, +20…) or an international number starting with +.
bool validPhone(String? v) {
  final p = (v ?? '').replaceAll(RegExp(r'[\s\-()]'), '');
  if (RegExp(r'^(\+?20|0020)?0?1[0125]\d{8}$').hasMatch(p)) return true;
  return RegExp(r'^(\+|00)[1-9]\d{7,14}$').hasMatch(p);
}

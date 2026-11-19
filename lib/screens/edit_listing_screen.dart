import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../category_widgets.dart';
import '../config.dart';
import '../details.dart';
import '../l10n/strings.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';

/// Create a new listing, or edit an existing one when [listingId] is given.
class EditListingScreen extends StatefulWidget {
  final int? listingId;

  /// Pre-selected category when posting from a category page.
  final int? initialCategoryId;
  const EditListingScreen({super.key, this.listingId, this.initialCategoryId});
  @override
  State<EditListingScreen> createState() => _EditListingScreenState();
}

class _EditListingScreenState extends State<EditListingScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _price = TextEditingController();
  final _yearFrom = TextEditingController();
  final _yearTo = TextEditingController();
  final _area = TextEditingController();
  Map<String, dynamic> _attrs = {};
  int? _categoryId, _makeId, _modelId;
  String _condition = 'used';
  String? _governorate;

  final _kept = <String>[]; // existing photo URLs (edit mode)
  final _new = <Uint8List>[]; // newly picked photos
  bool _loading = true, _saving = false;

  bool get _isEdit => widget.listingId != null;
  int get _photoCount => _kept.length + _new.length;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      await Repo.loadLookups();
      if (_isEdit) {
        final l = await Repo.fetchListing(widget.listingId!);
        _title.text = l.title;
        _desc.text = l.description ?? '';
        _price.text = l.price.toString();
        _yearFrom.text = l.yearFrom?.toString() ?? '';
        _yearTo.text = l.yearTo?.toString() ?? '';
        _categoryId = l.categoryId;
        _makeId = l.makeId;
        _modelId = l.modelId;
        _condition = l.condition;
        _governorate = l.governorate;
        _area.text = l.area ?? '';
        _attrs = Map.of(l.attrs);
        _kept.addAll(l.images);
      } else {
        final p = await Repo.myProfile();
        _governorate = p?.city;
        _categoryId = widget.initialCategoryId;
      }
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in [_title, _desc, _price, _yearFrom, _yearTo, _area]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    final picker = ImagePicker();
    // Resize + compress on the phone → small uploads, stays inside the free tier.
    const w = 1280.0, q = 75;
    final remaining = AppConfig.maxImages - _photoCount;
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
    setState(() => _new.addAll(bytes));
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

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_photoCount == 0) {
      showSnack(context, context.tr('needPhoto'));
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

    setState(() => _saving = true);
    try {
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
          'price': num.parse(_price.text.trim()),
          'governorate': _governorate,
          'area': _area.text.trim().isEmpty ? null : _area.text.trim(),
          'attrs': attrs,
        },
        keptImages: _kept,
        newImages: _new,
      );
      if (!mounted) return;
      showSnack(context, context.tr(_isEdit ? 'saved' : 'published'));
      Navigator.pop(context, id);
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

    return Scaffold(
      appBar: AppBar(title: Text(context.tr(_isEdit ? 'editListing' : 'addListing'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // ---- Photos ----
                  Text(context.tr('photos'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 96,
                    child: ListView(scrollDirection: Axis.horizontal, children: [
                      if (_photoCount < AppConfig.maxImages)
                        InkWell(
                          onTap: _choosePhotoSource,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: 96,
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
                            ),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              const Icon(Icons.add_a_photo_outlined, color: AppColors.primary),
                              const SizedBox(height: 4),
                              Text('$_photoCount/${AppConfig.maxImages}', style: const TextStyle(fontSize: 12)),
                            ]),
                          ),
                        ),
                      for (var i = 0; i < _kept.length; i++)
                        _Thumb(
                          child: NetImage(_kept[i]),
                          first: i == 0,
                          onRemove: () => setState(() => _kept.removeAt(i)),
                        ),
                      for (var i = 0; i < _new.length; i++)
                        _Thumb(
                          child: Image.memory(_new[i], fit: BoxFit.cover),
                          first: _kept.isEmpty && i == 0,
                          onRemove: () => setState(() => _new.removeAt(i)),
                        ),
                    ]),
                  ),
                  if (_photoCount == 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(context.tr('addPhotos'), style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                    ),
                  const SizedBox(height: 20),

                  // ---- Details ----
                  TextFormField(
                    controller: _title,
                    maxLength: 120,
                    decoration: InputDecoration(labelText: context.tr('itemName'), counterText: ''),
                    validator: (v) => (v == null || v.trim().length < 3) ? context.tr('required') : null,
                  ),
                  const SizedBox(height: 12),
                  PickerField(
                    label: context.tr('category'),
                    value: _categoryId == null ? null : categoryPathLabel(context, _categoryId),
                    onTap: () async {
                      final c = await pickCategory(context, leafOnly: true);
                      if (c != null) setState(() => _categoryId = c.id);
                    },
                  ),
                  const SizedBox(height: 12),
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
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _price,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    decoration: InputDecoration(labelText: context.tr('price'), suffixText: context.tr('currency')),
                    validator: _required,
                  ),
                  const SizedBox(height: 20),

                  // ---- Car (only for the vehicles branch) ----
                  if (vehicle) ...[
                  Text(context.tr('fits'), style: const TextStyle(fontWeight: FontWeight.w800)),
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
                  const SizedBox(height: 20),
                  ],

                  // ---- Real estate / car details ----
                  DetailFields(key: ValueKey(_categoryId), categoryId: _categoryId, attrs: _attrs),

                  // ---- Location + description ----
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
                    maxLines: 5,
                    decoration: InputDecoration(
                      labelText: '${context.tr('description')} (${context.tr('optional')})',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? Row(mainAxisSize: MainAxisSize.min, children: [
                            const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
                            const SizedBox(width: 12),
                            Text(context.tr('uploading')),
                          ])
                        : Text(context.tr(_isEdit ? 'saveChanges' : 'publish')),
                  ),
                ],
              ),
            ),
    );
  }
}

class _Thumb extends StatelessWidget {
  final Widget child;
  final bool first;
  final VoidCallback onRemove;
  const _Thumb({required this.child, required this.first, required this.onRemove});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 96,
            child: Stack(fit: StackFit.expand, children: [
              child,
              if (first)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    color: Colors.black54,
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: const Icon(Icons.star, size: 14, color: Colors.amber),
                  ),
                ),
              PositionedDirectional(
                top: 4,
                end: 4,
                child: InkWell(
                  onTap: onRemove,
                  child: const CircleAvatar(radius: 12, backgroundColor: Colors.black54,
                      child: Icon(Icons.close, size: 14, color: Colors.white)),
                ),
              ),
            ]),
          ),
        ),
      );
}

import 'dart:async';

import '../../core/l10n/locale_controller.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/format.dart';
import '../../core/models/models.dart';
import '../../core/router/tab_activity.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_segmented.dart';
import '../../core/widgets/upcx_widgets.dart';
import 'listing_repository.dart';
import 'publish_draft.dart';
import 'publish_photos.dart';

const _types = ['product', 'service', 'tutoring'];

/// Picks up to [limit] photos and returns their local paths.
typedef PickPhotos = Future<List<String>> Function(int limit);

/// Opens an existing listing in the publish form (M-07c).
class EditListingScreen extends StatefulWidget {
  const EditListingScreen({
    super.key,
    required this.id,
    this.republish = false,
  });

  final String id;
  final bool republish;

  @override
  State<EditListingScreen> createState() => _EditListingScreenState();
}

class _EditListingScreenState extends State<EditListingScreen> {
  late final Future<Listing> _listing;

  @override
  void initState() {
    super.initState();
    _listing = ListingRepository(context.read<UpcxApi>()).fetch(widget.id);
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/mis-avisos');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: IconButton(
        tooltip: translate('Volver'),
        onPressed: _back,
        icon: const Icon(Icons.arrow_back),
      ),
      title: UiText(widget.republish ? 'Volver a publicar' : 'Editar aviso'),
    ),
    body: SafeArea(
      child: FutureBuilder<Listing>(
        future: _listing,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: StateMessage(
                icon: Icons.search_off,
                title: 'No pudimos abrir el aviso',
                message: userMessage(snapshot.error!),
                actionLabel: 'Volver',
                onAction: _back,
              ),
            );
          }
          final listing = snapshot.data;
          if (listing == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!widget.republish &&
              (listing.isReserved || listing.isSold || listing.isWithdrawn)) {
            return Center(
              child: StateMessage(
                icon: Icons.lock_outline,
                title: 'Este aviso no se puede editar',
                message: 'Tiene un acuerdo en curso o ya no está publicado.',
                actionLabel: 'Volver',
                onAction: _back,
              ),
            );
          }
          return widget.republish
              ? PublishScreen(copyFrom: listing)
              : PublishScreen(editing: listing);
        },
      ),
    ),
  );
}

/// The publish flow: details, photos, preview and confirmation. Without
/// [editing] it creates a listing; with it, it updates that listing.
class PublishScreen extends StatefulWidget {
  const PublishScreen({
    super.key,
    this.editing,
    this.copyFrom,
    this.pickPhotos,
  });

  final Listing? editing;
  final Listing? copyFrom;
  final PickPhotos? pickPhotos;

  @override
  State<PublishScreen> createState() => _PublishScreenState();
}

class _PublishScreenState extends State<PublishScreen> {
  late final ListingRepository _repo;
  late Future<Meta> _meta;
  late PublishDraft _draft;
  final _picker = ImagePicker();
  final _title = TextEditingController();
  final _price = TextEditingController();
  final _description = TextEditingController();
  int _step = 0;
  Map<String, String> _errors = const {};
  String? _photoError;
  String? _saveError;
  bool _saving = false;
  String? _savedId;
  TabActivity? _tabs;

  bool get _editing => widget.editing != null;

  /// Editing and publishing again happen under an app bar of their own.
  bool get _underAppBar => _editing || widget.copyFrom != null;

  @override
  void initState() {
    super.initState();
    _repo = ListingRepository(context.read<UpcxApi>());
    _meta = _repo.meta();
    _load(
      widget.editing == null && widget.copyFrom == null
          ? PublishDraft()
          : PublishDraft.fromListing((widget.editing ?? widget.copyFrom)!),
    );
    _tabs = context.read<TabActivity?>();
    _tabs?.addListener(_onTabVisit);
  }

  void _onTabVisit() {
    if (_tabs?.index == 2 && _savedId != null && !_underAppBar) {
      _reset();
    }
  }

  @override
  void dispose() {
    _tabs?.removeListener(_onTabVisit);
    _title.dispose();
    _price.dispose();
    _description.dispose();
    super.dispose();
  }

  void _load(PublishDraft draft) {
    _draft = draft;
    _title.text = draft.title;
    _price.text = draft.price;
    _description.text = draft.description;
  }

  void _syncText() {
    _draft
      ..title = _title.text
      ..price = _price.text
      ..description = _description.text;
  }

  void _goToPhotos() {
    _syncText();
    final errors = _draft.validateDetails();
    setState(() {
      _errors = errors;
      if (errors.isEmpty) {
        _step = 1;
      }
    });
  }

  void _goToPreview() {
    final errors = _draft.validatePhotos();
    setState(() {
      _photoError = errors['photos'];
      if (errors.isEmpty) {
        _step = 2;
      }
    });
  }

  void _chooseType(int index) {
    setState(() {
      _draft.type = _types[index];
      if (!_draft.isProduct) {
        _draft.condition = null;
      }
    });
  }

  Future<void> _addPhotos() async {
    final remaining = maxPhotos - _draft.photos.length;
    if (remaining <= 0) {
      return;
    }
    final paths = await (widget.pickPhotos ?? _fromGallery)(remaining);
    if (!mounted || paths.isEmpty) {
      return;
    }
    setState(() {
      for (final path in paths.take(remaining)) {
        _draft.photos.add(PhotoSlot.local(path));
      }
      _photoError = null;
    });
    for (final photo in _draft.photos.where((photo) => photo.path != null)) {
      unawaited(_uploadSelected(photo));
    }
  }

  Future<void> _uploadSelected(PhotoSlot photo) async {
    final task = _repo.uploadPhoto(photo);
    if (mounted) setState(() {});
    try {
      await task;
    } catch (_) {
      /* The tile offers retry and Publish retries. */
    }
    if (mounted) setState(() {});
  }

  Future<List<String>> _fromGallery(int limit) async {
    final files = await _picker.pickMultiImage(limit: limit);
    return [for (final file in files) file.path];
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final id = await _repo.save(_draft, listingId: widget.editing?.id);
      if (mounted) {
        setState(() {
          _savedId = id;
          _step = 3;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saveError = userMessage(e));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _reset() {
    setState(() {
      _load(PublishDraft());
      _errors = const {};
      _photoError = null;
      _saveError = null;
      _savedId = null;
      _step = 0;
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        upcxGutter,
        _underAppBar ? 4 : 12,
        upcxGutter,
        24,
      ),
      children: [
        ..._header(),
        switch (_step) {
          0 => FutureBuilder<Meta>(
            future: _meta,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return StateMessage(
                  icon: Icons.cloud_off_outlined,
                  title: 'No pudimos cargar el formulario',
                  message: userMessage(snapshot.error!),
                  actionLabel: 'Reintentar',
                  onAction: () => setState(() {
                    _meta = _repo.meta();
                  }),
                );
              }
              final meta = snapshot.data;
              if (meta == null) {
                return const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              return _detailsForm(meta);
            },
          ),
          1 => _photosForm(),
          2 => _preview(),
          _ => _done(),
        },
      ],
    ),
  );

  List<Widget> _header() {
    if (_step == 3) {
      return const [];
    }
    final title = switch (_step) {
      0 => 'Publicar aviso',
      1 => 'Fotos del aviso',
      _ => 'Vista previa',
    };
    final subtitle = switch (_step) {
      0 =>
        _editing
            ? 'Revisa los datos antes de guardar los cambios.'
            : widget.copyFrom != null
            ? 'Revisa los datos antes de publicarlo de nuevo.'
            : 'Comparte lo que ya no necesitas',
      1 => 'Agrega hasta $maxPhotos fotos y elige la portada.',
      _ => 'Así lo verán los estudiantes en el catálogo.',
    };
    return [
      // The app bar already names the first step.
      if (!_underAppBar || _step > 0) ...[
        UiText(title, style: displayStyle()),
        const SizedBox(height: 4),
      ],
      UiText(subtitle, style: const TextStyle(color: upcxMuted, fontSize: 13)),
      if (_step < 2) ...[
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 16,
          runSpacing: 4,
          children: [
            UiText(
              'Paso ${_step + 1} de 2',
              style: const TextStyle(
                color: upcxGranate,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            UiText(
              _step == 0 ? 'Datos del aviso' : 'Fotos',
              style: const TextStyle(color: upcxMuted, fontSize: 13),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _ProgressBar(filled: true)),
            const SizedBox(width: 8),
            Expanded(child: _ProgressBar(filled: _step >= 1)),
          ],
        ),
      ],
      const SizedBox(height: 16),
    ];
  }

  Widget _detailsForm(Meta meta) {
    final product = _draft.isProduct;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Label('¿Qué quieres publicar?'),
        UpcxSegmented(
          labels: const ['Producto', 'Servicio', 'Tutoría'],
          icons: const [
            Icons.shopping_bag_outlined,
            Icons.auto_awesome_outlined,
            Icons.menu_book_outlined,
          ],
          selected: _types.indexOf(_draft.type),
          onChanged: _chooseType,
        ),
        const SizedBox(height: 12),
        const _Label('Título del aviso'),
        TextField(
          controller: _title,
          maxLength: 100,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          decoration: localizedInputDecoration(
            context,
            hintText: 'Ej. Libro de cálculo',
            counterText: '',
            errorText: _errors['title'],
          ),
        ),
        const SizedBox(height: 12),
        const _Label('Precio'),
        TextField(
          controller: _price,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: localizedInputDecoration(
            context,
            prefixIcon: const CurrencyPrefix(),
            hintText: '0.00',
            errorText: _errors['price'],
          ),
        ),
        const SizedBox(height: 12),
        const _Label('Categoría'),
        DropdownButtonFormField<String>(
          borderRadius: BorderRadius.circular(upcxRadiusControl),
          style: upcxFieldText,
          initialValue: _draft.category,
          isExpanded: true,
          hint: const UiText('Elige una categoría'),
          decoration: localizedInputDecoration(
            context,
            contentPadding: upcxDropdownPadding,
            errorText: _errors['category'],
          ),
          items: [
            for (final item in meta.categories)
              DropdownMenuItem(value: item, child: UiText(meta.label(item))),
          ],
          onChanged: (value) => setState(() => _draft.category = value),
        ),
        if (product) ...[
          const SizedBox(height: 12),
          const _Label('Condición'),
          DropdownButtonFormField<String>(
            borderRadius: BorderRadius.circular(upcxRadiusControl),
            style: upcxFieldText,
            initialValue: _draft.condition,
            isExpanded: true,
            hint: const UiText('Elige la condición'),
            decoration: localizedInputDecoration(
              context,
              contentPadding: upcxDropdownPadding,
              errorText: _errors['condition'],
            ),
            items: [
              for (final item in meta.conditions)
                DropdownMenuItem(value: item, child: UiText(meta.label(item))),
            ],
            onChanged: (value) => setState(() => _draft.condition = value),
          ),
        ],
        const SizedBox(height: 12),
        const _Label('Campus de entrega'),
        DropdownButtonFormField<String>(
          borderRadius: BorderRadius.circular(upcxRadiusControl),
          style: upcxFieldText,
          initialValue: _draft.campus,
          isExpanded: true,
          hint: const UiText('Elige un campus'),
          decoration: localizedInputDecoration(
            context,
            contentPadding: upcxDropdownPadding,
            prefixIcon: const Icon(Icons.place_outlined, color: upcxMuted),
            errorText: _errors['campus'],
          ),
          items: [
            for (final item in meta.campuses)
              DropdownMenuItem(value: item, child: UiText(meta.label(item))),
          ],
          onChanged: (value) => setState(() => _draft.campus = value),
        ),
        const SizedBox(height: 12),
        const _Label('Descripción'),
        TextField(
          controller: _description,
          minLines: 3,
          maxLines: 6,
          maxLength: 2000,
          textCapitalization: TextCapitalization.sentences,
          decoration: localizedInputDecoration(
            context,
            hintText: 'Estado, qué incluye y cómo coordinar',
            counterText: '',
            errorText: _errors['description'],
          ),
        ),
        if (!product)
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const UiText('Oferta continua'),
            subtitle: const UiText(
              'Disponible varias veces, por ejemplo tutorías semanales.',
            ),
            value: _draft.continuous,
            onChanged: (value) => setState(() => _draft.continuous = value),
          ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _goToPhotos,
          icon: const Icon(Icons.arrow_forward),
          label: const UiText('Continuar'),
        ),
      ],
    );
  }

  Widget _photosForm() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      PublishPhotos(
        photos: _draft.photos,
        api: context.read<UpcxApi>(),
        onAdd: _addPhotos,
        onRemove: (index) => setState(() => _draft.photos.removeAt(index)),
        onMakeCover: (index) => setState(() {
          final photo = _draft.photos.removeAt(index);
          _draft.photos.insert(0, photo);
        }),
        error: _photoError,
        isUploading: _repo.isUploading,
        isUploaded: _repo.isUploaded,
        uploadError: (photo) => _repo.uploadErrors[photo],
        onRetry: (photo) => unawaited(_uploadSelected(photo)),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => setState(() => _step = 0),
              child: const UiText('Volver'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              onPressed: _goToPreview,
              child: const UiText('Previsualizar'),
            ),
          ),
        ],
      ),
    ],
  );

  Widget _preview() {
    final api = context.read<UpcxApi>();
    final first = _draft.photos.isEmpty ? null : _draft.photos.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(upcxRadiusCard),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(upcxRadiusControl),
                child: AspectRatio(
                  aspectRatio: 3 / 2,
                  child: ColoredBox(
                    color: upcxSand,
                    child: first == null
                        ? null
                        : first.imageId != null
                        ? ListingPhoto(
                            url: api.image(first.imageId!),
                            fit: BoxFit.contain,
                          )
                        : Image.file(File(first.path!), fit: BoxFit.contain),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _Pill(listingTypeLabel(_draft.type)),
                  if (_draft.campus != null) _Pill(_draft.campus!),
                  if (_draft.category != null) _Pill(_draft.category!),
                  if (_draft.isProduct && _draft.condition != null)
                    _Pill(_draft.condition!),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _title.text.trim(),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              UiText(
                formatPrice(_draft.parsedPrice ?? 0),
                style: displayStyle(size: 20, color: upcxGranate),
              ),
              const SizedBox(height: 12),
              Text(
                _draft.description.trim(),
                style: const TextStyle(height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_saveError != null) ...[
          UiText(
            _saveError!,
            style: const TextStyle(color: upcxGranateDeep, height: 1.4),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _saving ? null : () => setState(() => _step = 0),
                child: const UiText('Editar datos'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: UiText(
                  _saving
                      ? 'Guardando...'
                      : _editing
                      ? 'Guardar cambios'
                      : 'Publicar aviso',
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _done() {
    final id = _savedId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        const Center(
          child: CircleAvatar(
            radius: 32,
            backgroundColor: upcxTealSoft,
            child: Icon(Icons.check, color: upcxTeal, size: 32),
          ),
        ),
        const SizedBox(height: 16),
        UiText(
          _editing ? 'Cambios guardados' : '¡Aviso publicado!',
          textAlign: TextAlign.center,
          style: displayStyle(),
        ),
        const SizedBox(height: 8),
        UiText(
          _editing
              ? 'Los cambios ya se ven en el catálogo.'
              : 'Ya está visible en el catálogo para los estudiantes UPC.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: upcxMuted, height: 1.4),
        ),
        const SizedBox(height: 24),
        if (id != null)
          FilledButton(
            onPressed: () => context.push('/aviso/$id'),
            child: const UiText('Ver aviso'),
          ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => context.push('/mis-avisos'),
          child: const UiText('Mis avisos'),
        ),
        if (!_underAppBar)
          TextButton(
            onPressed: _reset,
            child: const UiText('Publicar otro aviso'),
          ),
      ],
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.filled});

  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
    height: 4,
    decoration: BoxDecoration(
      color: filled ? upcxGranate : upcxLine,
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: UiText(
      text,
      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: upcxSand,
      borderRadius: BorderRadius.circular(upcxRadiusBadge),
    ),
    child: UiText(
      text,
      style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12),
    ),
  );
}

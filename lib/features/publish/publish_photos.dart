import '../../core/l10n/locale_controller.dart';

import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/api/upcx_api.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_widgets.dart';
import 'publish_draft.dart';

/// Up to five photos; the first one is the cover shown in the catalog.
class PublishPhotos extends StatelessWidget {
  const PublishPhotos({
    super.key,
    required this.photos,
    required this.api,
    required this.onAdd,
    required this.onRemove,
    required this.onMakeCover,
    this.error,
    this.isUploading,
    this.isUploaded,
    this.uploadError,
    this.onRetry,
  });

  final List<PhotoSlot> photos;
  final UpcxApi api;
  final VoidCallback onAdd;
  final void Function(int index) onRemove;
  final void Function(int index) onMakeCover;
  final String? error;
  final bool Function(PhotoSlot)? isUploading;
  final bool Function(PhotoSlot)? isUploaded;
  final String? Function(PhotoSlot)? uploadError;
  final void Function(PhotoSlot)? onRetry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      LayoutBuilder(
        builder: (context, constraints) {
          final size = (constraints.maxWidth - 20) / 3;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (var i = 0; i < photos.length; i++)
                SizedBox.square(
                  dimension: size,
                  child: _PhotoTile(
                    slot: photos[i],
                    api: api,
                    cover: i == 0,
                    uploading: isUploading?.call(photos[i]) ?? false,
                    uploaded: isUploaded?.call(photos[i]) ?? false,
                    error: uploadError?.call(photos[i]),
                    onRetry: () => onRetry?.call(photos[i]),
                    onRemove: () => onRemove(i),
                    onMakeCover: i == 0 ? null : () => onMakeCover(i),
                  ),
                ),
              if (photos.length < maxPhotos)
                SizedBox.square(
                  dimension: size,
                  child: _AddTile(onTap: onAdd),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: 8),
      UiText(
        'La primera foto es la portada. Puedes subir hasta $maxPhotos.',
        style: const TextStyle(color: upcxMuted, fontSize: 13),
      ),
      if (error != null) ...[
        const SizedBox(height: 8),
        UiText(
          error!,
          style: const TextStyle(color: upcxGranateDeep, height: 1.4),
        ),
      ],
    ],
  );
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    required this.slot,
    required this.api,
    required this.cover,
    required this.onRemove,
    required this.onMakeCover,
    required this.uploading,
    required this.uploaded,
    required this.error,
    required this.onRetry,
  });

  final PhotoSlot slot;
  final UpcxApi api;
  final bool cover;
  final VoidCallback onRemove;
  final VoidCallback? onMakeCover;
  final bool uploading;
  final bool uploaded;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final image = slot.imageId != null
        ? ListingPhoto(url: api.image(slot.imageId!, thumb: true))
        : Image.file(File(slot.path!), fit: BoxFit.cover);
    return ClipRRect(
      borderRadius: BorderRadius.circular(upcxRadiusControl),
      child: Stack(
        fit: StackFit.expand,
        children: [
          image,
          if (uploading)
            Center(
              child: SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  semanticsLabel: translate('Subiendo foto'),
                ),
              ),
            ),
          if (uploaded)
            Positioned(
              top: 5,
              left: 5,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Icon(
                    Icons.cloud_done,
                    size: 18,
                    color: upcxTeal,
                    semanticLabel: translate('Foto subida'),
                  ),
                ),
              ),
            ),
          if (error != null)
            Center(
              child: IconButton(
                tooltip: '${translate('Reintentar')}: ${translate(error!)}',
                onPressed: onRetry,
                style: IconButton.styleFrom(backgroundColor: Colors.white),
                icon: const Icon(Icons.refresh, color: upcxGranate),
              ),
            ),
          Positioned(
            top: 0,
            right: 0,
            child: IconButton(
              tooltip: translate('Quitar foto'),
              onPressed: onRemove,
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                fixedSize: const Size.square(30),
                minimumSize: const Size.square(30),
                padding: EdgeInsets.zero,
                iconSize: 16,
              ),
              icon: const Icon(Icons.close),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: cover
                ? const _Band(label: 'Portada', color: upcxGranate)
                : InkWell(
                    onTap: onMakeCover,
                    child: const _Band(label: 'Hacer portada', color: upcxInk),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Band extends StatelessWidget {
  const _Band({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 4),
    alignment: Alignment.center,
    color: color.withValues(alpha: 0.88),
    child: UiText(
      label,
      textAlign: TextAlign.center,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: upcxRose,
    borderRadius: BorderRadius.circular(upcxRadiusControl),
    child: InkWell(
      borderRadius: BorderRadius.circular(upcxRadiusControl),
      onTap: onTap,
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.add_a_photo_outlined, color: upcxGranate, size: 24),
          SizedBox(height: 4),
          UiText(
            'Agregar',
            style: TextStyle(
              color: upcxGranate,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    ),
  );
}

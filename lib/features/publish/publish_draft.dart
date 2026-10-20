import '../../core/models/models.dart';

const maxPhotos = 5;
const _titleMax = 100;
const _descriptionMax = 2000;
const _priceMax = 99999999.99;

/// A photo of the listing: already on the server, or a local file to upload.
class PhotoSlot {
  const PhotoSlot.remote(String id) : imageId = id, path = null;

  const PhotoSlot.local(String filePath) : imageId = null, path = filePath;

  final String? imageId;
  final String? path;
}

/// The publish form. Holds what the student typed until it is sent.
class PublishDraft {
  PublishDraft({
    this.type = 'product',
    this.title = '',
    this.price = '',
    this.category,
    this.condition,
    this.campus,
    this.description = '',
    this.continuous = false,
    List<PhotoSlot>? photos,
  }) : photos = photos ?? [];

  factory PublishDraft.fromListing(Listing listing) => PublishDraft(
    type: listing.type,
    title: listing.title,
    price: listing.price.toStringAsFixed(2),
    category: listing.category,
    condition: listing.condition,
    campus: listing.campus,
    description: listing.description,
    continuous: listing.continuous,
    photos: [for (final id in listing.imageIds) PhotoSlot.remote(id)],
  );

  String type;
  String title;
  String price;
  String? category;
  String? condition;
  String? campus;
  String description;
  bool continuous;
  final List<PhotoSlot> photos;

  bool get isProduct => type == 'product';

  /// The price as typed (commas accepted), or null when it is not a number.
  double? get parsedPrice {
    final value = double.tryParse(price.trim().replaceAll(',', '.'));
    return value == null || !value.isFinite ? null : value;
  }

  /// Field errors of the first step, keyed by field name.
  Map<String, String> validateDetails() {
    final errors = <String, String>{};
    final name = title.trim();
    if (name.isEmpty) {
      errors['title'] = 'Escribe un título para tu aviso.';
    } else if (name.length > _titleMax) {
      errors['title'] = 'El título no puede superar $_titleMax caracteres.';
    }
    final value = parsedPrice;
    if (value == null) {
      errors['price'] = 'Ingresa un precio en soles, por ejemplo 40.00.';
    } else if (value < 0 || value > _priceMax) {
      errors['price'] = 'El precio debe estar entre S/ 0 y S/ 99,999,999.99.';
    }
    if (category == null) {
      errors['category'] = 'Elige una categoría.';
    }
    if (isProduct && condition == null) {
      errors['condition'] = 'Elige la condición del producto.';
    }
    if (campus == null) {
      errors['campus'] = 'Elige el campus donde se entrega.';
    }
    final text = description.trim();
    if (text.isEmpty) {
      errors['description'] = 'Describe lo que ofreces.';
    } else if (text.length > _descriptionMax) {
      errors['description'] =
          'La descripción no puede superar $_descriptionMax caracteres.';
    }
    return errors;
  }

  /// Photo errors of the second step: between one and five photos.
  Map<String, String> validatePhotos() {
    if (photos.isEmpty) {
      return {'photos': 'Agrega al menos una foto para publicar.'};
    }
    if (photos.length > maxPhotos) {
      return {'photos': 'Puedes subir hasta $maxPhotos fotos.'};
    }
    return const {};
  }

  /// Body for POST and PUT /listings. [imageIds] go in display order.
  Map<String, dynamic> toJson(List<String> imageIds) => {
    'title': title.trim(),
    'description': description.trim(),
    'price': parsedPrice,
    'campus': campus,
    'category': category,
    'condition': isProduct ? condition : null,
    'type': type,
    'continuous': !isProduct && continuous,
    'imageIds': imageIds,
  };
}

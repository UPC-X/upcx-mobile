import 'package:flutter_test/flutter_test.dart';
import 'package:upcx_mobile/core/models/models.dart';
import 'package:upcx_mobile/features/publish/publish_draft.dart';

import '../../support/fixtures.dart';

PublishDraft complete({String type = 'product'}) => PublishDraft(
  type: type,
  title: 'Libro de cálculo',
  price: '40,50',
  category: 'Libros',
  condition: 'Usado',
  campus: 'Monterrico',
  description: 'Edición 2024, sin subrayados.',
  photos: [const PhotoSlot.local('foto-1.jpg')],
);

void main() {
  test('a complete product passes the details step', () {
    expect(complete().validateDetails(), isEmpty);
  });

  test('a comma decimal is read as the price', () {
    expect(complete().parsedPrice, 40.5);
  });

  test('an empty form reports each required field', () {
    final errors = PublishDraft().validateDetails();

    expect(
      errors.keys,
      containsAll(['title', 'price', 'category', 'condition', 'campus']),
    );
    expect(errors['description'], isNotNull);
  });

  test('prices must be numbers from zero up', () {
    for (final price in ['abc', '-1', '']) {
      final draft = complete()..price = price;
      expect(
        draft.validateDetails().containsKey('price'),
        isTrue,
        reason: price,
      );
    }
    final free = complete()..price = '0';
    expect(free.validateDetails().containsKey('price'), isFalse);
  });

  test('a service needs no condition and a product always does', () {
    final service = complete(type: 'service')..condition = null;
    expect(service.validateDetails().containsKey('condition'), isFalse);

    final product = complete()..condition = null;
    expect(product.validateDetails()['condition'], isNotNull);
  });

  test('the title is limited to 100 characters', () {
    final draft = complete()..title = 'x' * 101;
    expect(draft.validateDetails()['title'], contains('100'));
  });

  test('a listing needs between one and five photos', () {
    expect(PublishDraft().validatePhotos()['photos'], isNotNull);
    expect(
      PublishDraft(
        photos: [for (var i = 0; i < 6; i++) PhotoSlot.remote('p$i')],
      ).validatePhotos()['photos'],
      isNotNull,
    );
    expect(
      PublishDraft(
        photos: [for (var i = 0; i < 5; i++) PhotoSlot.remote('p$i')],
      ).validatePhotos(),
      isEmpty,
    );
  });

  test('the body sends condition only for products', () {
    final product = complete().toJson(['a', 'b']);
    expect(product['condition'], 'Usado');
    expect(product['continuous'], isFalse);
    expect(product['imageIds'], ['a', 'b']);
    expect(product['price'], 40.5);

    final tutoring = complete(type: 'tutoring');
    tutoring.continuous = true;
    final body = tutoring.toJson(['a']);
    expect(body['condition'], isNull);
    expect(body['continuous'], isTrue);
    expect(body['type'], 'tutoring');
  });

  test('editing keeps the photos of the listing in their order', () {
    final listing = Listing.fromJson({
      ...listingJson('a'),
      'image_ids': ['cover', 'segunda'],
    });
    final draft = PublishDraft.fromListing(listing);

    expect(draft.photos.map((photo) => photo.imageId), ['cover', 'segunda']);
    expect(draft.toJson(['cover', 'segunda'])['imageIds'], [
      'cover',
      'segunda',
    ]);
  });
}

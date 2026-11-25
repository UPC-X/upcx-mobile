import 'package:flutter_test/flutter_test.dart';
import 'package:upcx_mobile/core/models/models.dart';

import '../support/fixtures.dart';

void main() {
  test('Listing reads the ListingWithSeller shape', () {
    final json = listingJson('l1')
      ..['type'] = 'service'
      ..['condition'] = null
      ..['seller_rating'] = 4.75
      ..['seller_review_count'] = 12
      ..['seller_sales_count'] = 20
      ..['status'] = 'reserved';
    json['is_favorite'] = true;

    final listing = Listing.fromJson(json);

    expect(listing.price, 10.0);
    expect(listing.condition, isNull);
    expect(listing.typeLabel, 'Servicio');
    expect(listing.isReserved, isTrue);
    expect(listing.isAvailable, isFalse);
    expect(listing.isFavorite, isTrue);
    expect(listing.sellerRating, 4.75);
    expect(listing.sellerReviewCount, 12);
    expect(listing.sellerSalesCount, 20);
    expect(listing.createdAt.toUtc(), DateTime.utc(2026, 10, 19, 10));
  });

  test('Listing defaults the optional fields that may be absent', () {
    final json = listingJson('l2')
      ..remove('type')
      ..remove('continuous')
      ..remove('seller_name');

    final listing = Listing.fromJson(json);

    expect(listing.type, 'product');
    expect(listing.continuous, isFalse);
    expect(listing.sellerName, '');
    expect(listing.sellerRating, 0);
    expect(listing.sellerReviewCount, 0);
    expect(listing.sellerSalesCount, 0);
    expect(listing.underReview, isNull);
  });

  test('Listing keeps the review flag only when the payload includes it', () {
    final hidden = Listing.fromJson(listingJson('l3'));
    final flagged = Listing.fromJson(
      listingJson('l4')..['under_review'] = true,
    );

    expect(hidden.underReview, isNull);
    expect(flagged.underReview, isTrue);
  });

  test('Profile keeps academic fields nullable', () {
    final profile = Profile.fromJson({
      ...profileJson,
      'campus': null,
      'career': null,
      'cycle': null,
    });

    expect(profile.campus, isNull);
    expect(profile.language, 'es');
    expect(profile.email, 'ana@upc.edu.pe');
  });

  test('PublicProfile handles a student without reviews', () {
    final profile = PublicProfile.fromJson(<String, dynamic>{
      'id': 'user-2',
      'name': 'Luis Quispe',
      'campus': null,
      'career': null,
      'cycle': null,
      'rating': 0,
      'review_count': 0,
      'sales_count': 2,
      'active_listings_count': 135,
      'reviews': <Map<String, dynamic>>[],
    });

    expect(profile.rating, 0);
    expect(profile.reviews, isEmpty);
    expect(profile.salesCount, 2);
    expect(profile.activeListingsCount, 135);
    expect(profile.noShowDeclarations, 0);
  });

  test('PublicProfile counts the no-shows others reported and reviews '
      'without a comment', () {
    final profile = PublicProfile.fromJson(<String, dynamic>{
      'id': 'user-2',
      'name': 'Luis Quispe',
      'rating': 4,
      'review_count': 1,
      'sales_count': 1,
      'no_show_declarations': 2,
      'reviews': [
        {'rating': 4, 'comment': null, 'reviewer_name': 'Ana Quispe'},
      ],
    });

    expect(profile.noShowDeclarations, 2);
    expect(profile.reviews.single.comment, isEmpty);
  });

  test('Meta maps suggested meeting points by campus', () {
    final meta = Meta.fromJson(metaJson);

    expect(meta.campuses, contains('Villa'));
    expect(meta.suggestedMeetingPoints['Monterrico'], ['Biblioteca']);
    expect(listingTypeLabel('tutoring'), 'Tutoría');
  });
}

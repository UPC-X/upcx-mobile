String listingTypeLabel(String type) => switch (type) {
  'service' => 'Servicio',
  'tutoring' => 'Tutoría',
  _ => 'Producto',
};

class Listing {
  const Listing({
    required this.id,
    required this.sellerId,
    required this.sellerName,
    required this.title,
    required this.description,
    required this.price,
    required this.campus,
    required this.category,
    required this.condition,
    required this.type,
    required this.continuous,
    required this.imageId,
    required this.imageIds,
    required this.status,
    required this.createdAt,
    this.isFavorite = false,
    this.sellerRating = 0,
    this.sellerReviewCount = 0,
    this.sellerSalesCount = 0,
    this.underReview,
  });

  factory Listing.fromJson(Map<String, dynamic> json) => Listing(
    id: json['id'] as String,
    sellerId: json['seller_id'] as String,
    sellerName: json['seller_name'] as String? ?? '',
    sellerRating: (json['seller_rating'] as num?)?.toDouble() ?? 0,
    sellerReviewCount: (json['seller_review_count'] as num?)?.toInt() ?? 0,
    sellerSalesCount: (json['seller_sales_count'] as num?)?.toInt() ?? 0,
    title: json['title'] as String,
    description: json['description'] as String? ?? '',
    price: (json['price'] as num).toDouble(),
    campus: json['campus'] as String,
    category: json['category'] as String,
    condition: json['condition'] as String?,
    type: json['type'] as String? ?? 'product',
    continuous: json['continuous'] as bool? ?? false,
    imageId: json['image_id'] as String,
    imageIds: [
      for (final id in (json['image_ids'] as List?) ?? [json['image_id']])
        id as String,
    ],
    status: json['status'] as String,
    createdAt: DateTime.parse(json['created_at'] as String),
    isFavorite: json['is_favorite'] as bool? ?? false,
    underReview: json['under_review'] as bool?,
  );

  final String id;
  final String sellerId;
  final String sellerName;

  /// What the seller's closed trades say: zero until the first review or sale.
  final double sellerRating;
  final int sellerReviewCount;
  final int sellerSalesCount;
  final String title;
  final String description;
  final double price;
  final String campus;
  final String category;
  final String? condition;
  final String type;
  final bool continuous;
  final String imageId;

  /// Photos in display order; the first one is the cover.
  final List<String> imageIds;
  final String status;
  final DateTime createdAt;
  final bool isFavorite;

  /// Present only for the listing owner. Others never receive this flag.
  final bool? underReview;

  bool get isAvailable => status == 'available';
  bool get isReserved => status == 'reserved';
  bool get isSold => status == 'sold';
  bool get isPaused => status == 'paused';
  bool get isWithdrawn => status == 'withdrawn';
  String get typeLabel => listingTypeLabel(type);
}

/// Options for the catalog filters and the publish form (GET /meta).
class Meta {
  const Meta({
    required this.campuses,
    required this.categories,
    required this.conditions,
    required this.types,
    required this.suggestedMeetingPoints,
    this.labels = const {},
    this.meetingPointLabels = const {},
  });

  factory Meta.fromJson(Map<String, dynamic> json) {
    final points =
        json['suggested_meeting_points'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    return Meta(
      campuses: _strings(json['campuses']),
      categories: _strings(json['categories']),
      conditions: _strings(json['conditions']),
      types: _strings(json['types']),
      labels: {
        for (final group in ['campuses', 'categories', 'conditions', 'types'])
          for (final option in json['${group}_options'] as List? ?? [])
            option['value'] as String: option['label'] as String,
      },
      meetingPointLabels: {
        for (final options
            in (json['suggested_meeting_point_options'] as Map? ?? {}).values)
          for (final option in options as List)
            option['value'] as String: option['label'] as String,
      },
      suggestedMeetingPoints: {
        for (final entry in points.entries) entry.key: _strings(entry.value),
      },
    );
  }

  final List<String> campuses;
  final List<String> categories;
  final List<String> conditions;
  final List<String> types;
  final Map<String, List<String>> suggestedMeetingPoints;
  final Map<String, String> labels;
  final Map<String, String> meetingPointLabels;
  String label(String value) => labels[value] ?? value;

  static List<String> _strings(Object? value) {
    final list = value as List? ?? const [];
    return [for (final item in list) item as String];
  }
}

/// The version of the terms of use this build shows. It mirrors
/// CurrentTerms.VERSION of the API, which refuses any other.
const currentTermsVersion = '2026-11';

class Profile {
  const Profile({
    required this.id,
    required this.email,
    required this.name,
    this.campus,
    this.career,
    this.cycle,
    this.paymentPhone,
    this.language = 'es',
    this.termsAccepted = true,
  });

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
    id: json['id'] as String,
    email: json['email'] as String,
    name: json['name'] as String,
    campus: json['campus'] as String?,
    career: json['career'] as String?,
    cycle: json['cycle'] as String?,
    paymentPhone: json['payment_phone'] as String?,
    language: json['language'] as String? ?? 'es',
    // An API without the terms gate does not send this, nor require it.
    termsAccepted: json['terms_accepted'] as bool? ?? true,
  );

  final String id;
  final String email;
  final String name;
  final String? campus;
  final String? career;
  final String? cycle;
  final String? paymentPhone;
  final String language;

  /// False while the current terms of use await this student's acceptance.
  final bool termsAccepted;

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'name': name,
    'campus': campus,
    'career': career,
    'cycle': cycle,
    'payment_phone': paymentPhone,
    'language': language,
    'terms_accepted': termsAccepted,
    'terms_version': currentTermsVersion,
  };

  Profile withTermsAccepted(bool accepted) => Profile(
    id: id,
    email: email,
    name: name,
    campus: campus,
    career: career,
    cycle: cycle,
    paymentPhone: paymentPhone,
    language: language,
    termsAccepted: accepted,
  );
}

class PublicReview {
  const PublicReview({
    required this.rating,
    required this.comment,
    required this.reviewerName,
  });

  factory PublicReview.fromJson(Map<String, dynamic> json) => PublicReview(
    rating: json['rating'] as int,
    comment: json['comment'] as String? ?? '',
    reviewerName: json['reviewer_name'] as String? ?? '',
  );

  final int rating;
  final String comment;
  final String reviewerName;
}

class PublicProfile {
  const PublicProfile({
    required this.id,
    required this.name,
    required this.rating,
    required this.reviewCount,
    required this.salesCount,
    required this.noShowDeclarations,
    required this.reviews,
    this.activeListingsCount = 0,
    this.completedDealsCount = 0,
    this.ratingBreakdown = const {},
    this.campus,
    this.career,
    this.cycle,
    this.blockedByMe = false,
  });

  factory PublicProfile.fromJson(Map<String, dynamic> json) => PublicProfile(
    id: json['id'] as String,
    name: json['name'] as String,
    campus: json['campus'] as String?,
    career: json['career'] as String?,
    cycle: json['cycle'] as String?,
    rating: (json['rating'] as num).toDouble(),
    reviewCount: json['review_count'] as int,
    salesCount: json['sales_count'] as int? ?? 0,
    noShowDeclarations: json['no_show_declarations'] as int? ?? 0,
    blockedByMe: json['blocked_by_me'] as bool? ?? false,
    activeListingsCount: json['active_listings_count'] as int? ?? 0,
    completedDealsCount: json['completed_deals_count'] as int? ?? 0,
    ratingBreakdown: {
      for (final entry in (json['rating_breakdown'] as Map? ?? {}).entries)
        entry.key.toString(): (entry.value as num).toInt(),
    },
    reviews: [
      for (final review in json['reviews'] as List)
        PublicReview.fromJson(Map<String, dynamic>.from(review as Map)),
    ],
  );

  final String id;
  final String name;
  final String? campus;
  final String? career;
  final String? cycle;
  final double rating;
  final int reviewCount;
  final int salesCount;
  final int activeListingsCount;
  final int completedDealsCount;
  final Map<String, int> ratingBreakdown;
  int get positiveReviews =>
      (ratingBreakdown['4'] ?? 0) + (ratingBreakdown['5'] ?? 0);

  /// No-shows that counterparts reported about this student.
  final int noShowDeclarations;
  final List<PublicReview> reviews;
  final bool blockedByMe;
}

/// A row of the people this student blocked.
class BlockedStudent {
  const BlockedStudent({
    required this.id,
    required this.name,
    required this.since,
  });

  factory BlockedStudent.fromJson(Map<String, dynamic> json) => BlockedStudent(
    id: json['student_id'] as String,
    name: json['name'] as String,
    since: DateTime.parse(json['created_at'] as String).toLocal(),
  );

  final String id;
  final String name;
  final DateTime since;
}

DateTime _instant(Object? value) => DateTime.parse(value as String).toLocal();

/// One message in a conversation thread.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.content,
    required this.createdAt,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    id: json['id'] as String,
    senderId: json['sender_id'] as String,
    content: json['content'] as String,
    createdAt: _instant(json['created_at']),
  );

  final String id;
  final String senderId;
  final String content;
  final DateTime createdAt;
}

/// The agreed or proposed encounter for a conversation (DealRecord).
class Deal {
  const Deal({
    required this.id,
    required this.price,
    required this.campus,
    required this.meetingPoint,
    required this.meetingAt,
    required this.buyerAccepted,
    required this.sellerAccepted,
    required this.buyerConfirmed,
    required this.sellerConfirmed,
    required this.status,
    this.proposerId,
  });

  factory Deal.fromJson(Map<String, dynamic> json) => Deal(
    id: json['id'] as String,
    price: (json['price'] as num).toDouble(),
    campus: json['campus'] as String,
    meetingPoint: json['meeting_point'] as String,
    meetingAt: _instant(json['meeting_at']),
    buyerAccepted: json['buyer_accepted'] as bool,
    sellerAccepted: json['seller_accepted'] as bool,
    buyerConfirmed: json['buyer_confirmed'] as bool,
    sellerConfirmed: json['seller_confirmed'] as bool,
    status: json['status'] as String,
    proposerId: json['proposer_id'] as String?,
  );

  final String id;
  final double price;
  final String campus;
  final String meetingPoint;
  final DateTime meetingAt;
  final bool buyerAccepted;
  final bool sellerAccepted;
  final bool buyerConfirmed;
  final bool sellerConfirmed;
  final String status;
  final String? proposerId;

  bool get isProposed => status == 'proposed';
  bool get isAgreed => status == 'agreed';
  bool get isCompleted => status == 'completed';
  bool get isCancelled => status == 'cancelled';
  bool get isOpen => isProposed || isAgreed;

  bool acceptedBy({required bool buyer}) =>
      buyer ? buyerAccepted : sellerAccepted;

  /// Whether [buyer] still has to accept the terms on the table. A revision
  /// keeps [proposerId] as the original author, so the party that made the last
  /// change is the one whose acceptance is already set.
  bool awaitsAcceptanceFrom({required bool buyer}) =>
      isProposed && !acceptedBy(buyer: buyer);

  bool confirmedBy({required bool buyer}) =>
      buyer ? buyerConfirmed : sellerConfirmed;
}

/// A review left after a completed encounter.
class DealReview {
  const DealReview({
    required this.id,
    required this.reviewerId,
    required this.rating,
    required this.comment,
  });

  factory DealReview.fromJson(Map<String, dynamic> json) => DealReview(
    id: json['id'] as String,
    reviewerId: json['reviewer_id'] as String,
    rating: json['rating'] as int,
    comment: json['comment'] as String? ?? '',
  );

  final String id;
  final String reviewerId;
  final int rating;
  final String comment;
}

/// A row of the inbox (ConversationSummary).
class ConversationSummary {
  const ConversationSummary({
    required this.id,
    required this.listingId,
    required this.buyerId,
    required this.title,
    required this.sellerName,
    required this.buyerName,
    required this.lastActivityAt,
    required this.unreadCount,
    this.lastMessage,
    this.lastMessageAt,
  });

  factory ConversationSummary.fromJson(Map<String, dynamic> json) =>
      ConversationSummary(
        id: json['id'] as String,
        listingId: json['listing_id'] as String,
        buyerId: json['buyer_id'] as String,
        title: json['title'] as String,
        sellerName: json['seller_name'] as String,
        buyerName: json['buyer_name'] as String,
        lastActivityAt: _instant(json['last_activity_at']),
        unreadCount: json['unread_count'] as int? ?? 0,
        lastMessage: json['last_message'] as String?,
        lastMessageAt: json['last_message_at'] == null
            ? null
            : _instant(json['last_message_at']),
      );

  final String id;
  final String listingId;
  final String buyerId;
  final String title;
  final String sellerName;
  final String buyerName;
  final DateTime lastActivityAt;
  final int unreadCount;
  final String? lastMessage;
  final DateTime? lastMessageAt;

  bool isBuyer(String myId) => myId == buyerId;

  String counterpartName(String myId) => isBuyer(myId) ? sellerName : buyerName;
}

/// A full conversation: the listing terms, messages, the deal and reviews.
class ConversationDetail {
  const ConversationDetail({
    required this.id,
    required this.listingId,
    required this.buyerId,
    required this.sellerId,
    required this.title,
    required this.campus,
    required this.price,
    required this.listingStatus,
    required this.sellerName,
    required this.buyerName,
    required this.messages,
    required this.reviews,
    this.deal,
  });

  factory ConversationDetail.fromJson(Map<String, dynamic> json) =>
      ConversationDetail(
        id: json['id'] as String,
        listingId: json['listing_id'] as String,
        buyerId: json['buyer_id'] as String,
        sellerId: json['seller_id'] as String,
        title: json['title'] as String,
        campus: json['campus'] as String,
        price: (json['price'] as num).toDouble(),
        listingStatus: json['listing_status'] as String,
        sellerName: json['seller_name'] as String,
        buyerName: json['buyer_name'] as String,
        messages: [
          for (final item in json['messages'] as List)
            ChatMessage.fromJson(Map<String, dynamic>.from(item as Map)),
        ],
        reviews: [
          for (final item in json['reviews'] as List)
            DealReview.fromJson(Map<String, dynamic>.from(item as Map)),
        ],
        deal: json['deal'] == null
            ? null
            : Deal.fromJson(Map<String, dynamic>.from(json['deal'] as Map)),
      );

  final String id;
  final String listingId;
  final String buyerId;
  final String sellerId;
  final String title;
  final String campus;
  final double price;
  final String listingStatus;
  final String sellerName;
  final String buyerName;
  final List<ChatMessage> messages;
  final List<DealReview> reviews;
  final Deal? deal;

  bool isBuyer(String myId) => myId == buyerId;

  String counterpartName(String myId) => isBuyer(myId) ? sellerName : buyerName;

  bool hasReviewBy(String myId) =>
      reviews.any((review) => review.reviewerId == myId);
}

/// A payment proof attached to a deal (PaymentEvidence).
class PaymentEvidence {
  const PaymentEvidence({
    required this.id,
    required this.authorId,
    required this.imageUrl,
    required this.createdAt,
  });

  factory PaymentEvidence.fromJson(Map<String, dynamic> json) =>
      PaymentEvidence(
        id: json['id'] as String,
        authorId: json['author_id'] as String,
        imageUrl: json['image_url'] as String,
        createdAt: _instant(json['created_at']),
      );

  final String id;
  final String authorId;
  final String imageUrl;
  final DateTime createdAt;
}

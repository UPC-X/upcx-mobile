import 'dart:math' as math;

/// Mirrors upcx.deals.max-unsuccessful: cancelled or no-show deals after which
/// a conversation takes no more proposals.
const maxUnsuccessfulDeals = 3;

/// Mirrors upcx.deals.no-show-wait: how long after the meeting time a
/// participant waits before reporting that the other did not show up.
const noShowWait = Duration(minutes: 15);

DateTime _instant(Object? value) => DateTime.parse(value as String).toLocal();

List<T> _rows<T>(Object? value, T Function(Map<String, dynamic> json) parse) =>
    [
      for (final item in value as List? ?? const [])
        parse(Map<String, dynamic>.from(item as Map)),
    ];

/// One message in a conversation thread.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.content,
    required this.createdAt,
    this.clientId,
    this.imageId,
    this.replyToId,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    id: json['id'] as String,
    senderId: json['sender_id'] as String,
    content: json['content'] as String,
    createdAt: _instant(json['created_at']),
    clientId: json['client_id'] as String?,
    imageId: json['image_id'] as String?,
    replyToId: json['reply_to_id'] as String?,
  );

  final String id;
  final String senderId;
  final String content;
  final DateTime createdAt;
  final String? clientId;

  /// Set when the message carries a private photo of the conversation.
  final String? imageId;

  /// The earlier message of the conversation this one answers.
  final String? replyToId;

  bool get hasPhoto => imageId != null;
  bool get isPending => id.startsWith('pending:');
}

/// A step of a deal (DealEvent): proposed, revised, accepted, confirmed,
/// cancelled, no_show_reported or expired. A cancellation may carry its
/// reason; expired has no actor because UPC-X takes it.
class DealEvent {
  const DealEvent({
    required this.id,
    required this.actorId,
    required this.type,
    required this.createdAt,
    this.reason,
  });

  factory DealEvent.fromJson(Map<String, dynamic> json) => DealEvent(
    id: json['id'] as String,
    actorId: json['actor_id'] as String?,
    type: json['type'] as String,
    reason: json['reason'] as String?,
    createdAt: _instant(json['created_at']),
  );

  final String id;
  final String? actorId;
  final String type;
  final String? reason;
  final DateTime createdAt;
}

/// A coordinated encounter of a conversation (DealRecord). The thread keeps
/// every deal; the newest one is the current deal.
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
    required this.revision,
    required this.holdsReservation,
    required this.events,
    required this.reviews,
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
    revision: json['revision'] as int? ?? 1,
    holdsReservation: json['holds_reservation'] as bool? ?? false,
    events: _rows(json['events'], DealEvent.fromJson),
    reviews: _rows(json['reviews'], DealReview.fromJson),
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

  /// Grows with each reschedule. Accepting sends it, so a screen that still
  /// shows older terms cannot accept the new ones.
  final int revision;

  /// Whether this deal reserved its single-item listing.
  final bool holdsReservation;
  final List<DealEvent> events;
  final List<DealReview> reviews;

  bool get isProposed => status == 'proposed';
  bool get isAgreed => status == 'agreed';
  bool get isCompleted => status == 'completed';
  bool get isCancelled => status == 'cancelled';
  bool get isNoShow => status == 'no_show';
  bool get isOpen => isProposed || isAgreed;

  /// Closed without a delivery: cancelled or reported as a no-show.
  bool get isUnsuccessful => isCancelled || isNoShow;

  bool get anyConfirmed => buyerConfirmed || sellerConfirmed;

  bool acceptedBy({required bool buyer}) =>
      buyer ? buyerAccepted : sellerAccepted;

  /// Whether [buyer] still has to accept the terms on the table. A revision
  /// keeps [proposerId] as the original author, so the party that made the last
  /// change is the one whose acceptance is already set.
  bool awaitsAcceptanceFrom({required bool buyer}) =>
      isProposed && !acceptedBy(buyer: buyer);

  bool confirmedBy({required bool buyer}) =>
      buyer ? buyerConfirmed : sellerConfirmed;

  /// From when a participant may report that the other did not show up, or
  /// null while the deal does not allow it: only an agreed meeting that nobody
  /// confirmed.
  DateTime? get noShowFrom =>
      isAgreed && !anyConfirmed ? meetingAt.add(noShowWait) : null;

  bool canReportNoShow(DateTime now) {
    final from = noShowFrom;
    return from != null && !now.isBefore(from);
  }

  /// The latest step of [type], such as the cancellation with its reason.
  DealEvent? lastEvent(String type) {
    for (final event in events.reversed) {
      if (event.type == type) {
        return event;
      }
    }
    return null;
  }

  bool reviewedBy(String studentId) =>
      reviews.any((review) => review.reviewerId == studentId);
}

/// A review left after a completed deal; the comment is optional.
class DealReview {
  const DealReview({
    required this.id,
    required this.dealId,
    required this.reviewerId,
    required this.rating,
    required this.comment,
  });

  factory DealReview.fromJson(Map<String, dynamic> json) => DealReview(
    id: json['id'] as String,
    dealId: json['deal_id'] as String? ?? '',
    reviewerId: json['reviewer_id'] as String,
    rating: json['rating'] as int,
    comment: json['comment'] as String? ?? '',
  );

  final String id;
  final String dealId;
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
    this.lastMessageHasPhoto = false,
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
        lastMessageHasPhoto: json['last_message_has_photo'] as bool? ?? false,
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
  final bool lastMessageHasPhoto;
  final DateTime? lastMessageAt;

  bool isBuyer(String myId) => myId == buyerId;

  String counterpartName(String myId) => isBuyer(myId) ? sellerName : buyerName;
}

/// A full conversation: the listing terms, messages, the deals and reviews.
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
    required this.continuous,
    required this.sellerName,
    required this.buyerName,
    required this.messages,
    required this.reviews,
    required this.dealHistory,
    this.deal,
    this.contactClosed = false,
    this.blockedByMe = false,
    this.listingPhotoId,
  });

  factory ConversationDetail.fromJson(Map<String, dynamic> json) =>
      ConversationDetail(
        id: json['id'] as String,
        listingId: json['listing_id'] as String,
        listingPhotoId: json['listing_photo_id'] as String?,
        buyerId: json['buyer_id'] as String,
        sellerId: json['seller_id'] as String,
        title: json['title'] as String,
        campus: json['campus'] as String,
        price: (json['price'] as num).toDouble(),
        listingStatus: json['listing_status'] as String,
        continuous: json['continuous'] as bool? ?? false,
        sellerName: json['seller_name'] as String,
        buyerName: json['buyer_name'] as String,
        messages: _rows(json['messages'], ChatMessage.fromJson),
        reviews: _rows(json['reviews'], DealReview.fromJson),
        deal: json['deal'] == null
            ? null
            : Deal.fromJson(Map<String, dynamic>.from(json['deal'] as Map)),
        dealHistory: _rows(json['deal_history'], Deal.fromJson),
        contactClosed: json['contact_closed'] as bool? ?? false,
        blockedByMe: json['blocked_by_me'] as bool? ?? false,
      );

  final String id;
  final String listingId;
  final String? listingPhotoId;
  final String buyerId;
  final String sellerId;
  final String title;
  final String campus;
  final double price;
  final String listingStatus;

  /// A continuous offer is never reserved nor sold: each deal closes one
  /// purchase, and the same buyer may coordinate another afterwards.
  final bool continuous;
  final String sellerName;
  final String buyerName;
  final List<ChatMessage> messages;

  /// Reviews of the current deal.
  final List<DealReview> reviews;

  /// The current deal: the newest of [dealHistory].
  final Deal? deal;

  /// Every deal of the thread, newest first.
  final List<Deal> dealHistory;

  /// The participants can no longer write or agree: a block between them or a
  /// deleted account. The history stays visible and an open deal can still be
  /// cancelled, confirmed or closed. It does not reveal who blocked whom.
  final bool contactClosed;

  /// Whether this student is the one who blocked the other.
  final bool blockedByMe;

  ConversationDetail withMessages(List<ChatMessage> value) =>
      ConversationDetail(
        id: id,
        listingId: listingId,
        listingPhotoId: listingPhotoId,
        buyerId: buyerId,
        sellerId: sellerId,
        title: title,
        campus: campus,
        price: price,
        listingStatus: listingStatus,
        continuous: continuous,
        sellerName: sellerName,
        buyerName: buyerName,
        messages: value,
        reviews: reviews,
        dealHistory: dealHistory,
        deal: deal,
        contactClosed: contactClosed,
        blockedByMe: blockedByMe,
      );

  bool isBuyer(String myId) => myId == buyerId;

  String counterpartName(String myId) => isBuyer(myId) ? sellerName : buyerName;

  bool hasReviewBy(String myId) =>
      reviews.any((review) => review.reviewerId == myId);

  /// The deal [id] names, or the current one when there is no such deal.
  Deal? dealById(String? id) {
    for (final item in dealHistory) {
      if (item.id == id) {
        return item;
      }
    }
    return deal;
  }

  /// The deals before the current one, newest first.
  List<Deal> get previousDeals => [
    for (final item in dealHistory)
      if (item.id != deal?.id) item,
  ];

  /// Proposals left before the thread reaches the limit of deals that were
  /// cancelled or did not happen.
  int get attemptsLeft => math.max(
    0,
    maxUnsuccessfulDeals -
        dealHistory.where((item) => item.isUnsuccessful).length,
  );

  /// A new coordination opens once the previous one closed, while the listing
  /// is available and attempts remain.
  bool get canPropose =>
      !contactClosed &&
      !(deal?.isOpen ?? false) &&
      attemptsLeft > 0 &&
      listingStatus == 'available';

  /// New terms are accepted while the deal is open, before anyone confirms
  /// the delivery, and while the listing is still free for it.
  bool get canReschedule {
    final current = deal;
    return !contactClosed &&
        current != null &&
        current.isOpen &&
        !current.anyConfirmed &&
        (listingStatus == 'available' || current.holdsReservation);
  }

  /// Whether [myId] can still accept the terms on the table at [now]: the
  /// meeting is ahead and the listing is free.
  bool canAccept(String myId, DateTime now) {
    final current = deal;
    return !contactClosed &&
        current != null &&
        current.awaitsAcceptanceFrom(buyer: isBuyer(myId)) &&
        current.meetingAt.isAfter(now) &&
        listingStatus == 'available';
  }

  /// Receipts go to the current deal while it is agreed and committed to the
  /// listing: reserved for it, or a continuous offer.
  bool get takesEvidence {
    final current = deal;
    return current != null &&
        current.isAgreed &&
        (continuous || current.holdsReservation);
  }
}

/// A payment receipt shared in a deal (PaymentEvidence). UPC-X verifies
/// nothing: the details are what the author declared, and the status is the
/// other participant's answer.
class PaymentEvidence {
  const PaymentEvidence({
    required this.id,
    required this.dealId,
    required this.authorId,
    required this.imageUrl,
    required this.createdAt,
    required this.status,
    this.method,
    this.amount,
    this.reference,
    this.reviewedAt,
    this.note,
    this.replacesId,
    this.replacedBy,
  });

  factory PaymentEvidence.fromJson(Map<String, dynamic> json) =>
      PaymentEvidence(
        id: json['id'] as String,
        dealId: json['deal_id'] as String? ?? '',
        authorId: json['author_id'] as String,
        imageUrl: json['image_url'] as String,
        createdAt: _instant(json['created_at']),
        status: json['status'] as String? ?? 'sent',
        method: json['method'] as String?,
        amount: (json['amount'] as num?)?.toDouble(),
        reference: json['reference'] as String?,
        reviewedAt: json['reviewed_at'] == null
            ? null
            : _instant(json['reviewed_at']),
        note: json['note'] as String?,
        replacesId: json['replaces_id'] as String?,
        replacedBy: json['replaced_by'] as String?,
      );

  final String id;
  final String dealId;
  final String authorId;
  final String imageUrl;
  final DateTime createdAt;

  /// sent, received or disputed.
  final String status;

  /// yape, plin or other, when the author declared it.
  final String? method;
  final double? amount;

  /// The last 1 to 4 characters of the transfer number.
  final String? reference;
  final DateTime? reviewedAt;

  /// What did not match, when the other participant disputed the receipt.
  final String? note;

  /// The own receipt this one corrects.
  final String? replacesId;

  /// The newer receipt that corrected this one.
  final String? replacedBy;

  bool get isSent => status == 'sent';
  bool get isReceived => status == 'received';
  bool get isDisputed => status == 'disputed';

  PaymentEvidence replacedWith(String id) => PaymentEvidence(
    id: this.id,
    dealId: dealId,
    authorId: authorId,
    imageUrl: imageUrl,
    createdAt: createdAt,
    status: status,
    method: method,
    amount: amount,
    reference: reference,
    reviewedAt: reviewedAt,
    note: note,
    replacesId: replacesId,
    replacedBy: id,
  );
}

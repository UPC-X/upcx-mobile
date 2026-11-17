/// A ConversationSummary row as returned by GET /conversations.
Map<String, dynamic> summaryJson(
  String id, {
  int unread = 0,
  String title = 'Libro de cálculo',
}) => {
  'id': id,
  'listing_id': 'list-$id',
  'buyer_id': 'buyer-1',
  'created_at': '2026-10-19T10:00:00Z',
  'last_activity_at': '2026-10-19T10:05:00Z',
  'title': title,
  'seller_name': 'Diego Mendoza',
  'buyer_name': 'Camila Rojas',
  'last_message': 'Hola, ¿sigue disponible?',
  'last_message_at': '2026-10-19T10:05:00Z',
  'unread_count': unread,
};

/// A MessageRecord.
Map<String, dynamic> messageJson(
  String id, {
  String sender = 'seller-1',
  String content = 'Hola',
}) => {
  'id': id,
  'conversation_id': 'conv-1',
  'sender_id': sender,
  'content': content,
  'created_at': '2026-10-19T10:00:00Z',
};

/// A DealEvent.
Map<String, dynamic> eventJson(
  String type, {
  String actor = 'buyer-1',
  String? reason,
  String dealId = 'deal-1',
}) => {
  'id': 'event-$type',
  'deal_id': dealId,
  'actor_id': actor,
  'type': type,
  'reason': reason,
  'created_at': '2026-10-20T09:00:00Z',
};

/// A ReviewRecord; the comment is optional.
Map<String, dynamic> reviewJson({
  String reviewer = 'buyer-1',
  int rating = 5,
  String? comment = 'Todo bien',
  String dealId = 'deal-1',
}) => {
  'id': 'review-$reviewer-$dealId',
  'deal_id': dealId,
  'reviewer_id': reviewer,
  'rating': rating,
  'comment': comment,
  'created_at': '2026-10-21T16:00:00Z',
};

/// A DealRecord. The buyer proposed it unless [proposer] says otherwise.
Map<String, dynamic> dealJson({
  String id = 'deal-1',
  String status = 'agreed',
  String proposer = 'buyer-1',
  String meetingAt = '2026-10-21T15:30:00Z',
  int revision = 1,
  bool? holdsReservation,
  bool buyerConfirmed = false,
  bool sellerConfirmed = true,
  List<Map<String, dynamic>> events = const [],
  List<Map<String, dynamic>> reviews = const [],
}) => {
  'id': id,
  'conversation_id': 'conv-1',
  'price': 40,
  'campus': 'Monterrico',
  'meeting_point': 'Biblioteca',
  'meeting_at': meetingAt,
  'buyer_accepted': true,
  'seller_accepted': status != 'proposed',
  'buyer_confirmed': buyerConfirmed,
  'seller_confirmed': sellerConfirmed,
  'status': status,
  'proposer_id': proposer,
  'revision': revision,
  'created_at': '2026-10-20T09:00:00Z',
  'updated_at': '2026-10-20T09:00:00Z',
  'holds_reservation': holdsReservation ?? status == 'agreed',
  'events': events,
  'reviews': reviews,
};

/// A ConversationDetail as returned by GET /conversations/{id}. The history
/// holds the current deal unless [history] says otherwise.
Map<String, dynamic> conversationJson({
  List<Map<String, dynamic>> messages = const [],
  Map<String, dynamic>? deal,
  List<Map<String, dynamic>> reviews = const [],
  List<Map<String, dynamic>>? history,
  String listingStatus = 'available',
  bool continuous = false,
}) => {
  'id': 'conv-1',
  'listing_id': 'list-1',
  'buyer_id': 'buyer-1',
  'seller_id': 'seller-1',
  'created_at': '2026-10-19T10:00:00Z',
  'last_activity_at': '2026-10-19T10:05:00Z',
  'title': 'Libro de cálculo',
  'campus': 'Monterrico',
  'price': 40,
  'listing_status': listingStatus,
  'continuous': continuous,
  'seller_name': 'Diego Mendoza',
  'buyer_name': 'Camila Rojas',
  'messages': messages,
  'deal': deal,
  'deal_history': history ?? [?deal],
  'reviews': reviews,
};

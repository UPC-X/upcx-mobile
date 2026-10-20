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

/// A DealRecord. The buyer proposed it unless [proposer] says otherwise.
Map<String, dynamic> dealJson({
  String status = 'agreed',
  String proposer = 'buyer-1',
}) => {
  'id': 'deal-1',
  'conversation_id': 'conv-1',
  'price': 40,
  'campus': 'Monterrico',
  'meeting_point': 'Biblioteca',
  'meeting_at': '2026-10-21T15:30:00Z',
  'buyer_accepted': true,
  'seller_accepted': status != 'proposed',
  'buyer_confirmed': false,
  'seller_confirmed': true,
  'status': status,
  'proposer_id': proposer,
};

/// A ConversationDetail as returned by GET /conversations/{id}.
Map<String, dynamic> conversationJson({
  List<Map<String, dynamic>> messages = const [],
  Map<String, dynamic>? deal,
  List<Map<String, dynamic>> reviews = const [],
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
  'listing_status': 'available',
  'seller_name': 'Diego Mendoza',
  'buyer_name': 'Camila Rojas',
  'messages': messages,
  'deal': deal,
  'reviews': reviews,
};

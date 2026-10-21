class ActivitySummary {
  const ActivitySummary({
    this.unreadNotifications = 0,
    this.unreadConversations = 0,
    this.unreadMessages = 0,
  });

  factory ActivitySummary.fromJson(Map<String, dynamic> json) =>
      ActivitySummary(
        unreadNotifications: json['unread_notifications'] as int,
        unreadConversations: json['unread_conversations'] as int,
        unreadMessages: json['unread_messages'] as int,
      );

  final int unreadNotifications;
  final int unreadConversations;
  final int unreadMessages;
}

class ActivityNotification {
  const ActivityNotification({
    required this.id,
    required this.kind,
    required this.createdAt,
    this.dealId,
    this.conversationId,
    this.actorName,
    this.listingTitle,
    this.readAt,
  });

  factory ActivityNotification.fromJson(Map<String, dynamic> json) =>
      ActivityNotification(
        id: json['id'] as String,
        kind: json['kind'] as String,
        createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
        dealId: json['deal_id'] as String?,
        conversationId: json['conversation_id'] as String?,
        actorName: json['actor_name'] as String?,
        listingTitle: json['listing_title'] as String?,
        readAt: json['read_at'] == null
            ? null
            : DateTime.parse(json['read_at'] as String).toLocal(),
      );

  final String id;
  final String kind;
  final String? dealId;
  final String? conversationId;
  final String? actorName;
  final String? listingTitle;
  final DateTime createdAt;
  final DateTime? readAt;

  bool get isUnread => readAt == null;

  ActivityNotification read(DateTime at) => ActivityNotification(
    id: id,
    kind: kind,
    createdAt: createdAt,
    dealId: dealId,
    conversationId: conversationId,
    actorName: actorName,
    listingTitle: listingTitle,
    readAt: readAt ?? at,
  );

  String get title => switch (kind) {
    'deal_proposed' => 'Nueva propuesta de encuentro',
    'deal_revised' => 'El encuentro cambió',
    'deal_agreed' => 'Encuentro acordado',
    'deal_cancelled' => 'Encuentro cancelado',
    'deal_no_show' => 'Inasistencia declarada',
    'payment_evidence_sent' => 'Nuevo comprobante',
    'payment_evidence_received' => 'Pago declarado recibido',
    'payment_evidence_disputed' => 'Comprobante con discrepancia',
    'deal_completed' => 'Entrega completada',
    'review_received' => 'Recibiste una reseña',
    'deal_expired' => 'El encuentro venció',
    _ => 'Nueva actividad',
  };

  /// Each event keeps its original deal, including cancelled and older ones.
  String? get destination {
    final conversation = conversationId;
    if (conversation == null) {
      return null;
    }
    final deal = dealId;
    if (deal == null) {
      return '/chats/$conversation';
    }
    final screen = kind.startsWith('payment_evidence_')
        ? 'comprobante'
        : 'cierre';
    return '/chats/$conversation/$screen?acuerdo=${Uri.encodeComponent(deal)}';
  }
}

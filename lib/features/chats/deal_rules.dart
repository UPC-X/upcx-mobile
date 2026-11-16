import '../../core/format.dart';
import '../../core/models/chat_models.dart';

final _money = RegExp(r'^\d{1,8}([.,]\d{1,2})?$');
final _reference = RegExp(r'^[A-Za-z0-9]{1,4}$');

const priceError =
    'Ingresa un precio entre S/ 0.00 y S/ 99,999,999.99 con hasta dos decimales.';
const closedDealText =
    'Este trato ya no se puede aceptar ni cambiar. Aún se puede cancelar desde su detalle.';
const reasonLimit = 300;

/// What students write over and over while closing a trade.
const quickReplies = [
  '¿Sigue disponible?',
  '¿Dónde nos vemos?',
  '¿Aceptas Yape?',
  'Voy en camino',
  'Ya llegué',
  'Trato hecho',
  'Gracias',
];
const noteLimit = 300;
const commentLimit = 1000;

/// Payment methods a payer may declare on a receipt.
const paymentMethods = {'yape': 'Yape', 'plin': 'Plin', 'other': 'Otro medio'};

/// A price from S/ 0.00, a free item, to S/ 99,999,999.99 with up to two
/// decimals and a dot or a comma; null when [text] is not one.
double? parseDealPrice(String text) {
  final value = text.trim();
  return _money.hasMatch(value)
      ? double.parse(value.replaceAll(',', '.'))
      : null;
}

/// The declared amount of a receipt is optional, but greater than 0.
String? amountError(String text) {
  if (text.trim().isEmpty) {
    return null;
  }
  final amount = parseDealPrice(text);
  return amount == null || amount <= 0
      ? 'Ingresa un importe mayor que 0 con hasta dos decimales.'
      : null;
}

String? referenceError(String text) {
  final value = text.trim();
  return value.isEmpty || _reference.hasMatch(value)
      ? null
      : 'La referencia tiene de 1 a 4 letras o dígitos.';
}

/// Multipart fields of a receipt: only what the payer declared, plus the own
/// receipt it corrects.
Map<String, String> evidenceFields({
  String? method,
  String amount = '',
  String reference = '',
  String? replacesId,
}) => {
  'method': ?method,
  if (amount.trim().isNotEmpty) 'amount': amount.trim().replaceAll(',', '.'),
  if (reference.trim().isNotEmpty) 'reference': reference.trim(),
  'replacesId': ?replacesId,
};

/// "Yape · S/ 22.50 · Ref. 7788", or null when nothing was declared.
String? declaredDetails(PaymentEvidence receipt) {
  final parts = [
    if (receipt.method != null)
      paymentMethods[receipt.method] ?? receipt.method!,
    if (receipt.amount != null) formatPrice(receipt.amount!),
    if (receipt.reference != null) 'Ref. ${receipt.reference}',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

String evidenceStatusLabel(String status) => switch (status) {
  'received' => 'Recepción confirmada',
  'disputed' => 'Con discrepancia',
  _ => 'Pendiente de respuesta',
};

String dealStatusTitle(String status) => switch (status) {
  'proposed' => 'Pendiente de aceptar',
  'agreed' => 'Encuentro acordado',
  'completed' => 'Entrega completada',
  'no_show' => 'Inasistencia declarada',
  _ => 'Acuerdo cancelado',
};

/// How a closed deal ended, for the history of the thread.
String dealOutcome(Deal deal) => switch (deal.status) {
  'completed' => 'Completado',
  'no_show' => 'No se concretó',
  'cancelled' when deal.lastEvent('expired') != null =>
    'Venció sin confirmaciones',
  'cancelled' => 'Cancelado',
  _ => 'En curso',
};

/// Why UPC-X cancelled [deal] on its own, or null when a participant closed it.
String? expiryText(Deal deal) => deal.lastEvent('expired') == null
    ? null
    : 'UPC-X canceló este encuentro porque nadie confirmó la entrega en los '
          'siete días posteriores a la fecha acordada.';

/// What the participants can do once the current deal closed, or null after a
/// single item was delivered.
String? nextStepText(ConversationDetail detail) {
  final deal = detail.deal;
  if (deal == null || deal.isOpen || (deal.isCompleted && !detail.continuous)) {
    return null;
  }
  if (detail.contactClosed) {
    return 'Esta conversación ya no admite propuestas.';
  }
  final left = detail.attemptsLeft;
  if (left == 0) {
    return 'Esta conversación alcanzó el límite de encuentros que no se '
        'concretaron y ya no admite propuestas.';
  }
  if (!detail.canPropose) {
    return 'El aviso no está disponible para proponer otro encuentro.';
  }
  if (deal.isCompleted) {
    return 'Esta oferta es continua: pueden coordinar otra compra en esta '
        'conversación.';
  }
  return left == 1
      ? 'Pueden proponer otro encuentro. Queda 1 intento antes de que la '
            'conversación deje de admitir propuestas.'
      : 'Pueden proponer otro encuentro. Quedan $left intentos antes de que '
            'la conversación deje de admitir propuestas.';
}

/// "Cancelado por ti", with the name [nameOf] gives each participant.
String dealEventLabel(DealEvent event, String Function(String id) nameOf) {
  final name = event.actorId == null ? 'UPC-X' : nameOf(event.actorId!);
  return switch (event.type) {
    'proposed' => 'Propuesto por $name',
    'revised' => 'Reprogramado por $name',
    'accepted' => 'Aceptado por $name',
    'confirmed' => 'Entrega confirmada por $name',
    'cancelled' => 'Cancelado por $name',
    'no_show_reported' => 'Inasistencia declarada por $name',
    'expired' => 'Cancelado automáticamente por vencimiento',
    _ => '${event.type} · $name',
  };
}

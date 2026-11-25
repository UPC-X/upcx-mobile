import '../../core/l10n/locale_controller.dart';

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/models/chat_models.dart';
import '../../core/theme/upcx_theme.dart';
import 'voice_notes.dart';
import '../../core/widgets/upcx_widgets.dart';

/// "Hoy", "Ayer" or the date; used as the day separator of a thread.
String dayTitle(DateTime value, {DateTime? now}) {
  final reference = (now ?? DateTime.now()).toLocal();
  final local = value.toLocal();
  final days = DateTime(
    reference.year,
    reference.month,
    reference.day,
  ).difference(DateTime(local.year, local.month, local.day)).inDays;
  if (days == 0) return currentLanguage == 'en' ? 'Today' : 'Hoy';
  if (days == 1) return currentLanguage == 'en' ? 'Yesterday' : 'Ayer';
  return formatShortDate(local, now: reference);
}

/// "Biblioteca · 18 oct, 14:30 · S/ 40.00", or only what the deal names: a
/// trade closed on its price alone reads "S/ 40.00".
String dealSummary(Deal deal) => [
  ?deal.meetingPoint,
  if (deal.meetingAt case final at?)
    '${formatShortDate(at)}, ${formatClock(at)}',
  formatPrice(deal.price),
].join(' · ');

/// A row of the deal history. A trade without a meeting time is dated by its
/// agreement, so two purchases at the same price still read apart.
String dealHistorySummary(Deal deal) => [
  if (deal.meetingAt == null)
    if (deal.date case final at?) formatShortDate(at),
  dealSummary(deal),
].join(' · ');

class DayDivider extends StatelessWidget {
  const DayDivider({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Center(
      child: UiText(
        label,
        style: const TextStyle(
          color: upcxMuted,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.mine,
    this.onReport,
    this.onReply,
    this.quoted,
    this.quotedAuthor,
    this.photoUrl,
    this.photoHeaders,
    this.onOpenPhoto,
    this.voiceUrl,
  });

  final ChatMessage message;
  final bool mine;

  /// Reports a received message; absent on the student's own messages.
  final VoidCallback? onReport;

  /// Answers this message; absent while it is still being sent.
  final VoidCallback? onReply;

  /// The message this one answers, when it is among the loaded ones.
  final ChatMessage? quoted;
  final String? quotedAuthor;

  /// The private photo of the message, read with the session of the student.
  final String? photoUrl;
  final Map<String, String>? photoHeaders;
  final VoidCallback? onOpenPhoto;

  /// Where the private audio of a voice note is read, with [photoHeaders].
  final String? voiceUrl;

  @override
  Widget build(BuildContext context) {
    const round = Radius.circular(upcxRadiusCard);
    const square = Radius.circular(4);
    // Sent messages take the accent colour on the right; received ones stay
    // neutral on the left.
    final ink = mine ? Colors.white : upcxInk;
    final bubble = ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.76,
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
        decoration: BoxDecoration(
          color: mine ? upcxGranate : Colors.white,
          border: mine ? null : Border.all(color: upcxLine),
          borderRadius: BorderRadius.only(
            topLeft: round,
            topRight: round,
            bottomLeft: mine ? round : square,
            bottomRight: mine ? square : round,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.replyToId != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: QuotedMessage(
                  author: quotedAuthor,
                  message: quoted,
                  onDark: mine,
                ),
              ),
            if (message.hasVoice)
              VoiceNotePlayer(
                messageId: message.id,
                url: voiceUrl,
                headers: photoHeaders ?? const {},
                length: message.voiceDuration,
                onDark: mine,
              ),
            if (photoUrl != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: GestureDetector(
                  onTap: onOpenPhoto,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(upcxRadiusControl),
                    child: AspectRatio(
                      aspectRatio: 4 / 3,
                      child: Image.network(
                        photoUrl!,
                        headers: photoHeaders,
                        fit: BoxFit.cover,
                        semanticLabel: translate('Foto'),
                        loadingBuilder: (context, child, progress) =>
                            progress == null
                            ? child
                            : const ColoredBox(color: upcxSand),
                        errorBuilder: (context, error, stack) =>
                            const ColoredBox(
                              color: upcxSand,
                              child: Center(
                                child: Icon(
                                  Icons.broken_image_outlined,
                                  color: upcxMuted,
                                ),
                              ),
                            ),
                      ),
                    ),
                  ),
                ),
              ),
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 8,
              children: [
                if (message.content.isNotEmpty)
                  Text(
                    message.content,
                    style: TextStyle(height: 1.4, color: ink),
                  ),
                UiText(
                  message.isPending
                      ? 'Enviando…'
                      : formatClock(message.createdAt),
                  style: TextStyle(
                    color: mine
                        ? Colors.white.withValues(alpha: 0.82)
                        : upcxMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    // Holding a message opens what can be done with it; nothing hangs next
    // to every bubble.
    final actions = onReply != null || onReport != null;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: actions
          ? Semantics(
              onLongPressHint: translate('Opciones del mensaje'),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onLongPress: () => _options(context),
                child: bubble,
              ),
            )
          : bubble,
    );
  }

  void _options(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onReply != null)
              ListTile(
                leading: const Icon(Icons.reply),
                title: const UiText('Responder'),
                onTap: () {
                  Navigator.of(sheet).pop();
                  onReply!();
                },
              ),
            if (onReport != null)
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: const UiText('Reportar este mensaje'),
                onTap: () {
                  Navigator.of(sheet).pop();
                  onReport!();
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// The answered message, inside a bubble or over the composer.
class QuotedMessage extends StatelessWidget {
  const QuotedMessage({
    super.key,
    required this.author,
    required this.message,
    this.onDark = false,
  });

  final String? author;

  /// Null when the answered message is older than the loaded ones.
  final ChatMessage? message;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final ink = onDark ? Colors.white : upcxInk;
    final quoted = message;
    final words = quoted == null
        ? translate('Mensaje anterior')
        : quoted.content.isNotEmpty
        ? quoted.content
        : quoted.hasVoice
        ? translate('Nota de voz')
        : translate('Foto');
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      decoration: BoxDecoration(
        color: onDark ? Colors.white.withValues(alpha: 0.16) : upcxCream,
        borderRadius: BorderRadius.circular(8),
        border: Border(
          left: BorderSide(
            color: onDark ? Colors.white : upcxGranate,
            width: 3,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (author != null)
            Text(
              author!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: onDark ? Colors.white : upcxGranate,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (quoted != null && quoted.hasPhoto)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Icon(
                    Icons.photo_camera_outlined,
                    size: 14,
                    color: ink.withValues(alpha: 0.8),
                  ),
                ),
              Flexible(
                child: Text(
                  words,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: ink.withValues(alpha: 0.86),
                    fontSize: 13,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A tinted card for the agreement or the closure state of a thread.
class InfoPanel extends StatelessWidget {
  const InfoPanel({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.tone = upcxTeal,
    this.background = upcxTealSoft,
    this.children = const [],
  });

  final IconData icon;
  final String title;
  final String body;
  final Color tone;
  final Color background;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(upcxRadiusCard),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: tone, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: UiText(
                title,
                style: TextStyle(
                  color: tone,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        UiText(body, style: const TextStyle(color: upcxInk)),
        if (children.isNotEmpty) ...[const SizedBox(height: 12), ...children],
      ],
    ),
  );
}

/// Listing summary at the top of a thread. Tapping opens the listing.
class ListingHeader extends StatelessWidget {
  const ListingHeader({
    super.key,
    required this.title,
    required this.price,
    required this.campus,
    required this.onTap,
    this.imageUrl,
  });

  final String title;
  final double price;
  final String campus;
  final VoidCallback onTap;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(upcxRadiusCard),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(upcxRadiusControl),
              child: SizedBox(
                width: 56,
                height: 56,
                child: imageUrl == null
                    ? const ColoredBox(
                        color: upcxSand,
                        child: Icon(Icons.sell_outlined, color: upcxMuted),
                      )
                    : ListingPhoto(url: imageUrl!),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  UiText(formatPrice(price), style: displayStyle(size: 16)),
                  UiText(
                    campus,
                    style: const TextStyle(color: upcxMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: upcxMuted),
          ],
        ),
      ),
    ),
  );
}

/// The safety line shown under the listing header.
class CampusNotice extends StatelessWidget {
  const CampusNotice({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(Icons.verified_user_outlined, size: 14, color: upcxMuted),
        ),
        SizedBox(width: 6),
        Expanded(
          child: UiText(
            'Pacta siempre en zonas concurridas de la sede y paga al recibir el producto. UPC-X no verifica pagos.',
            style: TextStyle(color: upcxMuted, fontSize: 12),
          ),
        ),
      ],
    ),
  );
}

/// A confirmation with an optional text, such as the reason of a cancellation.
/// Pops the trimmed text when confirmed, or null when dismissed.
class TextPromptDialog extends StatefulWidget {
  const TextPromptDialog({
    super.key,
    required this.title,
    required this.message,
    required this.label,
    required this.helper,
    required this.maxLength,
    required this.confirmLabel,
    this.cancelLabel = 'Volver',
  });

  final String title;
  final String message;
  final String label;
  final String helper;
  final int maxLength;
  final String confirmLabel;
  final String cancelLabel;

  @override
  State<TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<TextPromptDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: UiText(widget.title),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiText(widget.message),
          const SizedBox(height: 16),
          TextField(
            controller: _text,
            maxLines: 3,
            maxLength: widget.maxLength,
            textCapitalization: TextCapitalization.sentences,
            decoration: localizedInputDecoration(
              context,
              labelText: widget.label,
              helperText: widget.helper,
              helperMaxLines: 2,
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: UiText(widget.cancelLabel),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_text.text.trim()),
        child: UiText(widget.confirmLabel),
      ),
    ],
  );
}

import 'dart:async';

import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/api/upcx_api.dart';
import '../../core/models/chat_models.dart';

/// One conversation: messages, the agreement, reviews and payment proofs.
class ConversationController extends ChangeNotifier {
  ConversationController({
    required this.api,
    required this.conversationId,
    required this.myId,
    this.onMarkedRead,
  });

  final UpcxApi api;
  final String conversationId;
  final String myId;
  final Future<void> Function()? onMarkedRead;
  ConversationDetail? detail;
  List<PaymentEvidence> evidences = const [];
  bool loading = false;
  bool sending = false;
  bool acting = false;
  String? error;
  String? _markedRead;
  Future<void>? _fetching;
  bool _disposed = false;
  int _evidenceRevision = 0;
  String? _etag;
  int _unchangedPolls = 0;
  ChatMessage? _optimistic;
  Duration get pollInterval => Duration(
    seconds: _unchangedPolls < 3
        ? 5
        : _unchangedPolls < 8
        ? 15
        : 30,
  );

  String get _base => '/conversations/$conversationId';

  bool get isBuyer => detail?.isBuyer(myId) ?? false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      await _fetch();
    } catch (e) {
      error = userMessage(e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Polling refresh. Skipped while a send or an action is running, and a
  /// failed attempt keeps the last snapshot on screen.
  Future<void> refresh() async {
    if (sending || acting) {
      return;
    }
    try {
      await _fetch();
    } catch (_) {
      // The next poll tries again.
    }
    notifyListeners();
  }

  Future<void> _fetch() => _fetching ??= _performFetch().whenComplete(() {
    _fetching = null;
  });

  Future<void> _performFetch() async {
    final previous = detail;
    final response = await api.send(
      _base,
      query: {if (previous != null) 'include_messages': 'false'},
      extraHeaders: {
        if (previous != null && _etag != null) 'If-None-Match': _etag!,
      },
    );
    if (response.status == 304) {
      _unchangedPolls++;
      return;
    }
    _unchangedPolls = 0;
    var next = ConversationDetail.fromJson(
      Map<String, dynamic>.from(response.data as Map),
    );
    if (previous != null) {
      final messages = [
        ...previous.messages.where(
          (message) => !message.id.startsWith('pending:'),
        ),
      ];
      String? after = messages.isEmpty ? null : messages.last.id;
      while (true) {
        final page = await api.send(
          '$_base/messages',
          query: {'after': ?after, 'limit': '100'},
        );
        final rows = [
          for (final item in page.data as List)
            ChatMessage.fromJson(Map<String, dynamic>.from(item as Map)),
        ];
        messages.addAll(rows);
        if (rows.length < 100) break;
        after = rows.last.id;
      }
      next = next.withMessages(_mergeMessages(messages));
    }
    if (_optimistic != null &&
        !next.messages.any(
          (message) => message.clientId == _optimistic!.clientId,
        )) {
      next = next.withMessages([...next.messages, _optimistic!]);
    }
    detail = next;
    // Only now: with the new messages still unread, an earlier validator would
    // answer 304 and hide them until the next change in the conversation.
    _etag = response.header('ETag');
    error = null;
    notifyListeners();
    unawaited(_markReadIfNeeded());
  }

  /// Waits for the reading in flight; its failure says nothing about this write.
  Future<void> _readingSettled() async {
    try {
      await _fetching;
    } catch (_) {
      // The write still goes out.
    }
  }

  /// Marks the thread read once per incoming message the viewer has seen.
  Future<void> _markReadIfNeeded() async {
    final messages = detail?.messages ?? const <ChatMessage>[];
    if (messages.isEmpty) {
      return;
    }
    final incoming = messages.where((message) => message.senderId != myId);
    if (incoming.isEmpty || incoming.last.id == _markedRead) {
      return;
    }
    final last = incoming.last;
    _markedRead = last.id;
    try {
      await api.call('$_base/read', method: 'POST');
      await onMarkedRead?.call();
    } catch (_) {
      _markedRead = null;
    }
  }

  String? _pendingText;
  String? _pendingClientId;

  /// The message the next one answers, shown over the composer.
  ChatMessage? replyingTo;

  void replyTo(ChatMessage? message) {
    replyingTo = message == null || message.isPending ? null : message;
    notifyListeners();
  }

  String? _pendingPhoto;
  String? _pendingPhotoId;

  /// Sends the photo at [filePath]. Returns an error message, or null once
  /// the server stored it; a retry of the same file keeps a single message.
  Future<String?> sendPhoto(String filePath) async {
    if (sending) return null;
    sending = true;
    if (_pendingPhoto != filePath || _pendingPhotoId == null) {
      _pendingPhoto = filePath;
      _pendingPhotoId = _uuid();
    }
    notifyListeners();
    try {
      await _readingSettled();
      final data = await api.uploadFile(
        '$_base/photos',
        filePath,
        fields: {'clientId': _pendingPhotoId!, 'replyTo': ?replyingTo?.id},
      );
      final message = ChatMessage.fromJson(data);
      detail = detail?.withMessages(
        _mergeMessages([...detail!.messages, message]),
      );
      _etag = null;
      _unchangedPolls = 0;
      _pendingPhoto = null;
      _pendingPhotoId = null;
      replyingTo = null;
      return null;
    } catch (e) {
      if (e is ApiException && e.code == 'contact.closed') {
        await _reloadAfter(e);
      }
      return userMessage(e);
    } finally {
      sending = false;
      notifyListeners();
    }
  }

  /// Returns an error message, or null once the server stored the message.
  /// A retry sends the same clientId. The server can recognize a stored
  /// message even when its first response never reached the phone.
  Future<String?> send(String text) async {
    if (sending) return null;
    sending = true;
    if (_pendingText != text || _pendingClientId == null) {
      _pendingText = text;
      _pendingClientId = _uuid();
    }
    if (detail?.messages.any(
          (message) =>
              message.clientId == _pendingClientId &&
              !message.id.startsWith('pending:'),
        ) ==
        true) {
      // Polling already confirmed an earlier request whose response was lost.
      _pendingText = null;
      _pendingClientId = null;
      sending = false;
      notifyListeners();
      return null;
    }
    _optimistic = ChatMessage(
      id: 'pending:$_pendingClientId',
      senderId: myId,
      content: text,
      createdAt: DateTime.now(),
      clientId: _pendingClientId,
      replyToId: replyingTo?.id,
    );
    detail = detail?.withMessages([
      ...detail!.messages.where(
        (message) => !message.id.startsWith('pending:'),
      ),
      _optimistic!,
    ]);
    notifyListeners();
    try {
      await _readingSettled();
      final data = await api.call(
        '$_base/messages?return=message',
        method: 'POST',
        body: {
          'content': text,
          'clientId': _pendingClientId,
          'replyTo': ?replyingTo?.id,
        },
      );
      _optimistic = null;
      detail = detail?.withMessages(
        detail!.messages
            .where((message) => !message.id.startsWith('pending:'))
            .toList(),
      );
      if ((data as Map).containsKey('sender_id')) {
        final message = ChatMessage.fromJson(Map<String, dynamic>.from(data));
        detail = detail?.withMessages(
          _mergeMessages([...detail!.messages, message]),
        );
      } else {
        _acceptDetail(data);
      } // Compatible with the deployed API.
      _etag = null;
      _unchangedPolls = 0;
      _pendingText = null;
      _pendingClientId = null;
      replyingTo = null;
      return null;
    } catch (e) {
      _optimistic = null;
      detail = detail?.withMessages(
        detail!.messages
            .where((message) => !message.id.startsWith('pending:'))
            .toList(),
      );
      if (e is ApiException && e.code == 'contact.closed') {
        await _reloadAfter(e);
      }
      return userMessage(e);
    } finally {
      sending = false;
      notifyListeners();
    }
  }

  static String _uuid() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  static List<ChatMessage> _mergeMessages(Iterable<ChatMessage> messages) {
    final rows = {for (final message in messages) message.id: message}.values
        .toList();
    rows.sort((a, b) {
      final byTime = a.createdAt.compareTo(b.createdAt);
      return byTime == 0 ? a.id.compareTo(b.id) : byTime;
    });
    return rows;
  }

  void _acceptDetail(Map data) {
    final next = ConversationDetail.fromJson(Map<String, dynamic>.from(data));
    detail = next.withMessages(
      _mergeMessages([...?detail?.messages, ...next.messages]),
    );
  }

  /// Runs a deal or review step; returns an error message or null. A refused
  /// step reloads the thread, so the screen shows what changed meanwhile.
  Future<String?> act(
    String path, {
    String method = 'POST',
    Map<String, dynamic>? body,
  }) async {
    acting = true;
    notifyListeners();
    try {
      await _readingSettled();
      final data = await api.call('$_base$path', method: method, body: body);
      _acceptDetail(data as Map);
      return null;
    } catch (e) {
      await _reloadAfter(e);
      return userMessage(e);
    } finally {
      acting = false;
      notifyListeners();
    }
  }

  /// After a refused step the deal may have changed on another device or by
  /// the other participant, and a contact closed meanwhile must show. Other
  /// access errors leave the screen as it is.
  Future<void> _reloadAfter(Object error, {bool withEvidences = false}) async {
    if (error is ApiException &&
        error.code != 'contact.closed' &&
        const [401, 403, 404].contains(error.status)) {
      return;
    }
    try {
      await _fetch();
      if (withEvidences) {
        await loadEvidences();
      }
    } catch (_) {
      // The screen keeps the last snapshot.
    }
  }

  /// The receipts of every deal of the thread, newest first.
  Future<void> loadEvidences() async {
    final revision = ++_evidenceRevision;
    final data = await api.call('$_base/payment-evidences') as List;
    if (_disposed || revision != _evidenceRevision) return;
    evidences = [
      for (final item in data.reversed)
        PaymentEvidence.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
    notifyListeners();
  }

  /// Shares a receipt of the current deal; returns an error message, or null
  /// once it is attached. [fields] carries the declared transfer details and,
  /// to correct an own receipt, its `replacesId`.
  Future<String?> attachEvidence(
    String filePath, {
    Map<String, String> fields = const {},
  }) async {
    final dealId = detail?.deal?.id;
    if (dealId == null) {
      return 'Esta conversación todavía no tiene un acuerdo.';
    }
    acting = true;
    _evidenceRevision++;
    notifyListeners();
    try {
      final data = await api.uploadFile(
        '$_base/payment-evidences',
        filePath,
        fields: {'dealId': dealId, ...fields},
      );
      final receipt = PaymentEvidence.fromJson(data);
      evidences = [
        receipt,
        for (final item in evidences)
          item.id == receipt.replacesId ? item.replacedWith(receipt.id) : item,
      ];
      return null;
    } catch (e) {
      await _reloadAfter(e, withEvidences: true);
      return userMessage(e);
    } finally {
      acting = false;
      notifyListeners();
    }
  }

  /// The other participant declares the payment received, or disputes the
  /// receipt with an optional [note]. Returns an error message or null.
  Future<String?> answerEvidence(
    PaymentEvidence receipt, {
    required bool received,
    String note = '',
  }) async {
    acting = true;
    _evidenceRevision++;
    notifyListeners();
    try {
      final data = await api.call(
        '/payment-evidences/${receipt.id}/${received ? 'received' : 'disputed'}',
        method: 'POST',
        body: received
            ? null
            : {if (note.trim().isNotEmpty) 'note': note.trim()},
      );
      final answered = PaymentEvidence.fromJson(
        Map<String, dynamic>.from(data as Map),
      );
      evidences = [
        for (final item in evidences) item.id == answered.id ? answered : item,
      ];
      return null;
    } catch (e) {
      await _reloadAfter(e, withEvidences: true);
      return userMessage(e);
    } finally {
      acting = false;
      notifyListeners();
    }
  }
}

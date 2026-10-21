import 'package:flutter/foundation.dart';

import '../../core/api/upcx_api.dart';
import '../../core/models/chat_models.dart';

/// One conversation: messages, the agreement, reviews and payment proofs.
class ConversationController extends ChangeNotifier {
  ConversationController({
    required this.api,
    required this.conversationId,
    required this.myId,
  });

  final UpcxApi api;
  final String conversationId;
  final String myId;
  ConversationDetail? detail;
  List<PaymentEvidence> evidences = const [];
  bool loading = false;
  bool sending = false;
  bool acting = false;
  String? error;
  String? _markedRead;

  String get _base => '/conversations/$conversationId';

  bool get isBuyer => detail?.isBuyer(myId) ?? false;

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

  Future<void> _fetch() async {
    final data = await api.call(_base) as Map;
    detail = ConversationDetail.fromJson(Map<String, dynamic>.from(data));
    error = null;
    await _markReadIfNeeded();
  }

  /// Marks the thread read once per incoming message the viewer has seen.
  Future<void> _markReadIfNeeded() async {
    final messages = detail?.messages ?? const <ChatMessage>[];
    if (messages.isEmpty) {
      return;
    }
    final last = messages.last;
    if (last.senderId == myId || last.id == _markedRead) {
      return;
    }
    _markedRead = last.id;
    try {
      await api.call('$_base/read', method: 'POST');
    } catch (_) {
      _markedRead = null;
    }
  }

  /// Text of the last send that failed, and the messages the thread held
  /// before that attempt.
  String? _unsentText;
  Set<String> _idsBeforeAttempt = const {};

  /// Returns an error message, or null once the server stored the message.
  /// The caller keeps the text on error, so retrying does not lose it. A retry
  /// first checks the thread: the server may have stored the message and only
  /// the response was lost, and sending it again would duplicate it.
  Future<String?> send(String text) async {
    sending = true;
    notifyListeners();
    try {
      if (_unsentText != text) {
        _idsBeforeAttempt = {
          for (final message in detail?.messages ?? const <ChatMessage>[])
            message.id,
        };
      } else if (await _storedSinceLastAttempt(text)) {
        _unsentText = null;
        return null;
      }
      final data = await api.call(
        '$_base/messages',
        method: 'POST',
        body: {'content': text},
      );
      detail = ConversationDetail.fromJson(
        Map<String, dynamic>.from(data as Map),
      );
      _unsentText = null;
      return null;
    } catch (e) {
      _unsentText = text;
      return userMessage(e);
    } finally {
      sending = false;
      notifyListeners();
    }
  }

  /// True when the thread now holds the text as a new message from the viewer.
  Future<bool> _storedSinceLastAttempt(String text) async {
    await _fetch();
    return (detail?.messages ?? const <ChatMessage>[]).any(
      (message) =>
          message.senderId == myId &&
          message.content.trim() == text.trim() &&
          !_idsBeforeAttempt.contains(message.id),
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
      final data = await api.call('$_base$path', method: method, body: body);
      detail = ConversationDetail.fromJson(
        Map<String, dynamic>.from(data as Map),
      );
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
  /// the other participant. Access errors leave the screen as it is.
  Future<void> _reloadAfter(Object error, {bool withEvidences = false}) async {
    if (error is ApiException && const [401, 403, 404].contains(error.status)) {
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
    final data = await api.call('$_base/payment-evidences') as List;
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

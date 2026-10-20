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

  /// Returns an error message, or null once the server stored the message.
  /// The caller keeps the text on error, so retrying does not lose it.
  Future<String?> send(String text) async {
    sending = true;
    notifyListeners();
    try {
      final data = await api.call(
        '$_base/messages',
        method: 'POST',
        body: {'content': text},
      );
      detail = ConversationDetail.fromJson(
        Map<String, dynamic>.from(data as Map),
      );
      return null;
    } catch (e) {
      return userMessage(e);
    } finally {
      sending = false;
      notifyListeners();
    }
  }

  /// Runs a deal or review action; returns an error message or null.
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
      return userMessage(e);
    } finally {
      acting = false;
      notifyListeners();
    }
  }

  Future<void> loadEvidences() async {
    final data = await api.call('$_base/payment-evidences') as List;
    evidences = [
      for (final item in data)
        PaymentEvidence.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
    notifyListeners();
  }

  /// Returns an error message, or null when the proof was attached.
  Future<String?> attachEvidence(String filePath) async {
    try {
      final data = await api.uploadFile('$_base/payment-evidences', filePath);
      evidences = [PaymentEvidence.fromJson(data), ...evidences];
      notifyListeners();
      return null;
    } catch (e) {
      return userMessage(e);
    }
  }
}

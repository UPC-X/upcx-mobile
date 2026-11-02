// Executes the same HTTP client used by Android against the running Spring API.
import 'dart:convert';
import 'dart:io';

import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/models/chat_models.dart';
import 'package:upcx_mobile/core/models/models.dart';
import 'package:upcx_mobile/core/models/notification_models.dart';

Future<void> main() async {
  final file = Platform.environment['UPCX_TEST_HANDOFF'];
  if (file == null) {
    throw StateError(
      'Set UPCX_TEST_HANDOFF to the private test-account handoff from API smoke.py.',
    );
  }
  final accounts = jsonDecode(await File(file).readAsString());
  final client = UpcxApi(
    baseUrl: Platform.environment['API_URL'] ?? 'http://127.0.0.1:8080',
  );
  if (!{
    '127.0.0.1',
    'localhost',
    '::1',
  }.contains(Uri.parse(client.baseUrl).host)) {
    client.close();
    throw StateError('This smoke only runs against the local API.');
  }
  try {
    final login = await client.call(
      '/auth/login',
      method: 'POST',
      body: {
        'email': accounts['buyerEmail'],
        'password': accounts['buyerPassword'],
      },
    );
    client.token = login['token'];
    final me = await client.call('/auth/me');
    if (me['email'] != accounts['buyerEmail']) {
      throw StateError('Wrong account');
    }
    // The app must show the version of the terms that the API requires.
    if (me['terms_version'] != currentTermsVersion) {
      throw StateError('The app shows other terms than the API requires');
    }
    if (!Profile.fromJson(Map<String, dynamic>.from(me as Map)).termsAccepted) {
      throw StateError('The account has not accepted the current terms');
    }
    final blocks = await client.send(
      '/me/blocks',
      query: {'limit': '20', 'offset': '0'},
    );
    if (int.tryParse(blocks.header('X-Total-Count') ?? '') == null) {
      throw StateError('Blocks do not provide an exact total');
    }
    for (final row in blocks.data as List) {
      BlockedStudent.fromJson(Map<String, dynamic>.from(row as Map));
    }
    final threads = await client.call('/conversations') as List;
    ConversationDetail? completed;
    for (final t in threads) {
      // Every thread and its receipts must parse with the models of the app.
      final detail = ConversationDetail.fromJson(
        Map<String, dynamic>.from(
          await client.call('/conversations/${t['id']}') as Map,
        ),
      );
      final receipts = await client.call(
        '/conversations/${detail.id}/payment-evidences',
      ) as List;
      for (final receipt in receipts) {
        PaymentEvidence.fromJson(Map<String, dynamic>.from(receipt as Map));
      }
      if (completed == null && (detail.deal?.isCompleted ?? false)) {
        completed = detail;
      }
    }
    if (completed == null) {
      throw StateError(
        'Completed purchase was not visible to the Android client',
      );
    }
    final deal = completed.deal!;
    if (completed.dealHistory.first.id != deal.id ||
        deal.events.where((event) => event.type == 'confirmed').length < 2) {
      throw StateError('The completed deal lacks its history or its steps');
    }
    PublicProfile.fromJson(
      Map<String, dynamic>.from(
        await client.call('/students/${completed.sellerId}') as Map,
      ),
    );
    final summary = ActivitySummary.fromJson(
      Map<String, dynamic>.from(await client.call('/me/summary') as Map),
    );
    if (summary.unreadMessages < summary.unreadConversations) {
      throw StateError('Unread summary is inconsistent');
    }
    final notifications = await client.send(
      '/me/notifications',
      query: {'limit': '20', 'offset': '0'},
    );
    if (int.tryParse(notifications.header('X-Total-Count') ?? '') == null) {
      throw StateError('Notifications do not provide an exact total');
    }
    for (final row in notifications.data as List) {
      ActivityNotification.fromJson(Map<String, dynamic>.from(row as Map));
    }
    final cursor = completed.messages.isEmpty
        ? null
        : completed.messages.last.id;
    const clientId = '00000000-0000-4000-8000-000000000503';
    final body = {
      'content': 'Confirmación desde el cliente Flutter.',
      'clientId': clientId,
    };
    await client.call(
      '/conversations/${completed.id}/messages',
      method: 'POST',
      body: body,
    );
    final updated = await client.call(
      '/conversations/${completed.id}/messages',
      method: 'POST',
      body: body,
    );
    if (!(updated['messages'] as List).any(
      (m) => m['content'] == 'Confirmación desde el cliente Flutter.',
    )) {
      throw StateError('Message missing');
    }
    if ((updated['messages'] as List)
            .where((m) => m['client_id'] == clientId)
            .length !=
        1) {
      throw StateError(
        'Idempotent message retry duplicated or lost its client id',
      );
    }
    final incremental = await client.send(
      '/conversations/${completed.id}/messages',
      query: {'after': ?cursor, 'limit': '100'},
    );
    for (final row in incremental.data as List) {
      ChatMessage.fromJson(Map<String, dynamic>.from(row as Map));
    }
    final metadata = await client.send(
      '/conversations/${completed.id}',
      query: {'include_messages': 'false'},
    );
    if (ConversationDetail.fromJson(
      Map<String, dynamic>.from(metadata.data as Map),
    ).messages.isNotEmpty) {
      throw StateError('Metadata refresh downloaded old messages');
    }
    await client.call('/auth/logout', method: 'POST', body: {});
    try {
      await client.call('/auth/me');
      throw StateError('Logout failed');
    } on ApiException catch (e) {
      if (e.status != 401) {
        rethrow;
      }
    }
    stdout.writeln(
      'PASS: Flutter HTTP client authenticated, parsed threads, receipts, profiles, exact counters and notifications, checked incremental polling and an idempotent message retry, and revoked its session.',
    );
  } finally {
    client.close();
  }
}

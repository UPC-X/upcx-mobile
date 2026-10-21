// Executes the same HTTP client used by Android against the running Spring API.
import 'dart:convert';
import 'dart:io';

import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/models/chat_models.dart';
import 'package:upcx_mobile/core/models/models.dart';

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
    final updated = await client.call(
      '/conversations/${completed.id}/messages',
      method: 'POST',
      body: {'content': 'Confirmación desde el cliente Flutter.'},
    );
    if (!(updated['messages'] as List).any(
      (m) => m['content'] == 'Confirmación desde el cliente Flutter.',
    )) {
      throw StateError('Message missing');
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
      'PASS: Flutter HTTP client authenticated, parsed every thread, receipt and the seller profile with the app models, read the shared completed purchase, sent a message and revoked its session.',
    );
  } finally {
    client.close();
  }
}

import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The app restores the language before the session. Without a plugin behind
/// it, secure storage would never answer under the test clock.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  FlutterSecureStorage.setMockInitialValues({});
  await testMain();
}

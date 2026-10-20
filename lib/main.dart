import 'package:flutter/widgets.dart';

import 'app.dart';
import 'core/api/token_store.dart';
import 'core/api/upcx_api.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(UpcxApp(api: UpcxApi(), tokens: SecureTokenStore()));
}

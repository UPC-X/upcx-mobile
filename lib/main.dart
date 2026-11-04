import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'core/api/token_store.dart';
import 'core/api/upcx_api.dart';
import 'core/cache/json_cache.dart';
import 'core/media/image_preparation.dart';
import 'core/performance_marks.dart';

void main() {
  PerformanceMarks.start();
  WidgetsFlutterBinding.ensureInitialized();
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => PerformanceMarks.mark('first_frame'),
  );
  runApp(
    UpcxApp(
      api: UpcxApi(
        cache: JsonCache(directory: getApplicationCacheDirectory),
        retryReads: true,
        prepareUpload: prepareImage,
      ),
      tokens: SecureTokenStore(),
    ),
  );
}

import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Local profile diagnostics; no student data or network telemetry.
class PerformanceMarks {
  static final _clock = Stopwatch();
  static final _seen = <String>{};

  static void start() {
    if (kProfileMode) _clock.start();
  }

  static void mark(String name) {
    if (!kProfileMode || !_seen.add(name)) return;
    developer.Timeline.instantSync(
      'upcx.$name',
      arguments: {'elapsed_ms': _clock.elapsedMilliseconds},
    );
    developer.log(
      '$name: ${_clock.elapsedMilliseconds} ms',
      name: 'upcx.performance',
    );
    // Profile builds expose aggregate timing to adb logcat without a VM-service attachment.
    debugPrint(
      'UPCX_PERFORMANCE $name elapsed_ms=${_clock.elapsedMilliseconds}',
    );
  }
}

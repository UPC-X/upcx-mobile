import 'package:flutter/widgets.dart';

/// A text field takes its focus back when the route above it closes, and the
/// keyboard reopens over the screen the student returned to. Letting go of the
/// focus as a route opens keeps that from happening anywhere in the app.
class KeyboardObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    final focus = FocusManager.instance.primaryFocus;
    if (previousRoute != null && focus is! FocusScopeNode) {
      focus?.unfocus();
    }
  }
}

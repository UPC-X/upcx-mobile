import 'package:flutter/foundation.dart';

/// A visit includes reselecting the current tab, even if its route stays put.
class TabActivity extends ChangeNotifier {
  int index = 0;

  void visit(int destination) {
    index = destination;
    notifyListeners();
  }
}

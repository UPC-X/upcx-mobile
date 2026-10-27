import '../../core/l10n/locale_controller.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models/models.dart';
import '../../core/session/saved_controller.dart';

/// Saves or unsaves a listing and reports a failure in a snackbar.
Future<void> toggleSaved(BuildContext context, Listing listing) async {
  final saved = context.read<SavedController>();
  final messenger = ScaffoldMessenger.of(context);
  final error = saved.isSaved(listing.id, fallback: listing.isFavorite)
      ? await saved.remove(listing)
      : await saved.save(listing);
  if (error != null) {
    messenger.showSnackBar(SnackBar(content: UiText(error)));
  }
}

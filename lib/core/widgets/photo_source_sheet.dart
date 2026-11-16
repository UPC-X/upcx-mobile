import 'package:flutter/material.dart';

import '../l10n/locale_controller.dart';
import '../theme/upcx_theme.dart';

enum PhotoSource { camera, gallery }

/// Asks whether the photo comes from the camera or the gallery; null when the
/// student closes the sheet without choosing.
Future<PhotoSource?> choosePhotoSource(BuildContext context) =>
    showModalBottomSheet<PhotoSource>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(
                  Icons.photo_camera_outlined,
                  color: upcxGranate,
                ),
                title: const UiText('Tomar una foto'),
                onTap: () => Navigator.of(sheet).pop(PhotoSource.camera),
              ),
              ListTile(
                leading: const Icon(
                  Icons.photo_library_outlined,
                  color: upcxGranate,
                ),
                title: const UiText('Elegir de la galería'),
                onTap: () => Navigator.of(sheet).pop(PhotoSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );

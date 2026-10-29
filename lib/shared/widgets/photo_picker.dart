import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/strings/app_strings.dart';
import '../../core/utils/image_utils.dart';
import 'app_sheet.dart';
import 'icon_tile.dart';

/// Asks 'Take a photo' or 'Choose from gallery', then returns the compressed
/// JPEG, or null if the user cancelled (B1, B3, D1). [large]: a ground's
/// cover, kept bigger and clearer (ImageUtils.pickAndCompress).
Future<Uint8List?> pickPhoto(BuildContext context, {bool large = false}) async {
  final source = await showAppSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const IconTile(icon: Icons.photo_camera_outlined),
              title: const Text(AppStrings.takePhoto),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const IconTile(icon: Icons.photo_library_outlined),
              title: const Text(AppStrings.chooseFromGallery),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    ),
  );
  if (source == null) return null;
  try {
    return await ImageUtils.pickAndCompress(source: source, large: large);
  } on PlatformException {
    // Usually camera or photo access was refused.
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text(AppStrings.photoAccessDenied)));
    }
    return null;
  } catch (e) {
    // It couldn't be read or compressed (e.g. a HEIC photo in a browser that
    // can't open it): say so, rather than nothing happening.
    debugPrint('pickPhoto: $e');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(AppStrings.photoNotUsable)));
    }
    return null;
  }
}

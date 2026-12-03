import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../theme/brand.dart';
import '../utils/dzongkhags.dart';
import '../utils/photo_jpeg_stub.dart' if (dart.library.js_interop) '../utils/photo_jpeg_web.dart';
import 'searchable_dropdown.dart';

/// Choose a dzongkhag.
class DzongkhagField extends StatelessWidget {
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool required;
  final String label;

  /// At the start of the field, as the others on its form have.
  final IconData? icon;

  const DzongkhagField(
      {super.key, required this.value, required this.onChanged, this.required = true, this.label = 'Dzongkhag', this.icon});

  @override
  Widget build(BuildContext context) {
    return SearchableDropdown<String>(
      value: value,
      decoration: InputDecoration(labelText: required ? '$label *' : label, prefixIcon: icon == null ? null : Icon(icon)),
      options: [for (final d in dzongkhags) DropdownOption(d, d)],
      onChanged: onChanged,
      validator: required ? (v) => v == null ? 'Choose the dzongkhag' : null : null,
    );
  }
}

/// Five stars, filled to [rating].
class RatingStars extends StatelessWidget {
  final double rating;
  final double size;

  const RatingStars({super.key, required this.rating, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            rating >= i
                ? Icons.star_rounded
                : rating >= i - 0.5
                    ? Icons.star_half_rounded
                    : Icons.star_outline_rounded,
            size: size,
            color: const Color(0xFFF5A623),
          ),
      ],
    );
  }
}

/// Tap a star to rate 1 to 5.
class RatingPicker extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;

  const RatingPicker({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 1; i <= 5; i++)
          IconButton(
            tooltip: '$i star${i == 1 ? '' : 's'}',
            iconSize: 40,
            onPressed: () => onChanged(i),
            icon: Icon(i <= value ? Icons.star_rounded : Icons.star_outline_rounded, color: const Color(0xFFF5A623)),
          ),
      ],
    );
  }
}

/// A photo from the gallery (or camera), made small enough to upload
/// quickly; null when they cancel. A [cover] (a photo shown big on the public
/// pages, as a service type's) is at most 1200 across and, on the website,
/// never a PNG: the browser keeps a PNG as PNG, many times the JPEG's size.
Future<({Uint8List bytes, String contentType})?> pickPhoto(BuildContext context,
    {bool camera = false, int imageQuality = 80, bool cover = false}) async {
  final most = cover ? 1200 : 1600;
  final file = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    maxWidth: most.toDouble(),
    maxHeight: most.toDouble(),
    imageQuality: imageQuality,
  );
  if (file == null) return null;
  var bytes = await file.readAsBytes();
  if (cover && imageContentType(bytes) == 'image/png') {
    bytes = await PhotoJpeg.from(bytes, maxSide: most, quality: imageQuality / 100) ?? bytes;
  }
  return (bytes: bytes, contentType: imageContentType(bytes));
}

/// What kind of image [bytes] are, from their first bytes.
String imageContentType(Uint8List bytes) {
  if (bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) return 'image/png';
  if (bytes.length > 12 && String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') return 'image/webp';
  return 'image/jpeg';
}

/// A short video from the gallery, of up to [maxBytes]; null when they
/// cancel. Throws a StateError, with what to tell them, when it's too big or
/// not a kind phones and browsers play (MP4, MOV, WebM).
Future<({Uint8List bytes, String contentType})?> pickVideo(BuildContext context, {required int maxBytes}) async {
  final file = await ImagePicker().pickVideo(source: ImageSource.gallery, maxDuration: const Duration(minutes: 1));
  if (file == null) return null;
  final mb = (maxBytes / (1024 * 1024)).round();
  if (await file.length() > maxBytes) throw StateError('That video is too big. Choose one of up to $mb MB.');
  final bytes = await file.readAsBytes();
  final contentType = videoContentType(bytes);
  if (contentType == null) throw StateError('Choose an MP4, MOV or WebM video.');
  return (bytes: bytes, contentType: contentType);
}

/// What kind of video [bytes] are, from their first bytes; null when it's
/// not MP4, MOV or WebM.
String? videoContentType(Uint8List bytes) {
  if (bytes.length > 12 && String.fromCharCodes(bytes.sublist(4, 8)) == 'ftyp') {
    return String.fromCharCodes(bytes.sublist(8, 12)) == 'qt  ' ? 'video/quicktime' : 'video/mp4';
  }
  if (bytes.length > 4 && bytes[0] == 0x1A && bytes[1] == 0x45 && bytes[2] == 0xDF && bytes[3] == 0xA3) return 'video/webm';
  return null;
}

/// Muted helper text under a form section.
class FormHint extends StatelessWidget {
  final String text;

  const FormHint(this.text, {super.key});

  @override
  Widget build(BuildContext context) =>
      Text(text, style: context.text.bodySmall?.copyWith(color: context.brand.muted));
}

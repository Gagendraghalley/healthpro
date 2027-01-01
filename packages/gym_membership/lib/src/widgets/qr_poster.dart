import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

/// What a [QrPosterView]'s poster says around the code.
class QrPosterWords {
  /// Over the name, in capitals: 'SCAN TO JOIN'.
  final String tag;

  /// The third step, after opening the camera and pointing it (two lines).
  final String lastStep;
  final IconData lastStepIcon;

  /// The strip at the foot: a bold start, then the rest.
  final String footerLead;
  final String footer;

  /// The code, for a screen reader.
  final String codeLabel;

  const QrPosterWords({
    required this.tag,
    required this.lastStep,
    required this.lastStepIcon,
    required this.footerLead,
    required this.footer,
    required this.codeLabel,
  });
}

/// The website address of one of the app's pages, for a QR code any phone
/// camera can open: this website's own in a browser.
String websiteLink(String route) {
  final base = Uri.base;
  final origin = base.hasScheme && base.scheme.startsWith('http') ? '${base.origin}${base.path}' : 'https://myhealthpro.pages.dev/';
  return '$origin#$route';
}

/// A page's body around a QR poster to print and put up: the poster, its
/// link to download or copy, and how it works. Joining and reporting a
/// problem each have one.
class QrPosterView extends StatefulWidget {
  final Venue gym;
  final String link;
  final QrPosterWords words;

  /// Ends the downloaded picture's name: 'Peak-Fitness-QR.png'.
  final String fileTag;
  final String shareText;

  /// Shown until the Health Pro team has verified the place.
  final String unverifiedText;
  final List<Widget> howItWorks;

  const QrPosterView({
    super.key,
    required this.gym,
    required this.link,
    required this.words,
    required this.fileTag,
    required this.shareText,
    required this.unverifiedText,
    required this.howItWorks,
  });

  @override
  State<QrPosterView> createState() => _QrPosterViewState();
}

class _QrPosterViewState extends State<QrPosterView> {
  final _poster = GlobalKey();

  Future<Uint8List> _picture() async {
    final boundary = _poster.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 4);
    try {
      return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  Future<void> _download(String gymName) async {
    await runAction(context, () async {
      final name = '${gymName.trim().replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')}-${widget.fileTag}.png';
      await XFile.fromData(await _picture(), mimeType: 'image/png', name: name).saveTo(name);
    }, success: 'Saved: print it and put it up');
  }

  Future<void> _copy(String link) async {
    await Clipboard.setData(ClipboardData(text: link));
    if (mounted) showFeedback(context, 'Link copied');
  }

  @override
  Widget build(BuildContext context) {
    final gym = widget.gym;
    final link = widget.link;
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return ListView(
      padding: pagePadding(context),
      children: [
        ResponsiveColumns(
          flex: (5, 6),
          first: [
            FadeSlideIn(
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      ...brand.cardShadow,
                      BoxShadow(color: brand.pick(const Color(0x12142B52), const Color(0x33000000)), blurRadius: 32, offset: const Offset(0, 10)),
                    ],
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: RepaintBoundary(key: _poster, child: _Poster(words: widget.words, gym: gym, link: link, accent: brand.highlight)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
          second: [
            FadeSlideIn(
              delay: const Duration(milliseconds: 80),
              child: ConsoleCard(
                icon: Icons.ios_share_rounded,
                title: 'Share this code',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(widget.shareText,
                        style: TextStyle(color: ink.body, height: 1.45)),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: ink.tint,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: brand.fieldBorder),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.link_rounded, size: 18, color: brand.muted),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(link,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: ink.body, fontSize: 13.5, fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    LayoutBuilder(builder: (context, constraints) {
                      final download = ButtonShortcut(
                        'D',
                        label: 'Download to print',
                        child: FilledButton.icon(
                          onPressed: () => _download(gym.name),
                          icon: const Icon(Icons.download_rounded),
                          label: ShortcutLabel('Download to print', 'D'),
                        ),
                      );
                      final copy = ButtonShortcut(
                        'L',
                        label: 'Copy link',
                        child: OutlinedButton.icon(
                          onPressed: () => _copy(link),
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          label: ShortcutLabel('Copy link', 'L'),
                        ),
                      );
                      // Side by side when they fit, one above the other, full width, on a phone.
                      if (constraints.maxWidth < 380) {
                        return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [download, const SizedBox(height: 10), copy]);
                      }
                      return Row(children: [download, const SizedBox(width: 10), copy]);
                    }),
                  ],
                ),
              ),
            ),
            if (!gym.isVerified) ...[
              const SizedBox(height: 16),
              FadeSlideIn(
                delay: const Duration(milliseconds: 120),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: brand.warning.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: brand.warning.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.hourglass_top_rounded, size: 20, color: brand.readable(brand.warning)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(widget.unverifiedText,
                            style: TextStyle(color: ink.heading, fontWeight: FontWeight.w600, height: 1.4)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            FadeSlideIn(
              delay: const Duration(milliseconds: 160),
              child: ConsoleCard(
                icon: Icons.tips_and_updates_outlined,
                title: 'How it works',
                child: Column(children: widget.howItWorks),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The poster that's downloaded and printed: always light, whatever the
/// theme, in the gym's [accent] (the colour they picked, orange until then).
class _Poster extends StatelessWidget {
  final QrPosterWords words;
  final Venue gym;
  final String link;
  final Color accent;

  const _Poster({required this.words, required this.gym, required this.link, required this.accent});

  static const _ink = Color(0xFF0B1530);

  @override
  Widget build(BuildContext context) {
    final accentText = Color.lerp(accent, LightColors.ink, 0.34)!;
    final place = gym.place.trim();
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Container(
        width: 360,
        color: Colors.white,
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: LightColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [BrandColors.navy, LightColors.navy],
                ),
              ),
              child: const Center(child: HealthProLogo(height: 50, onDark: true)),
            ),
            Container(height: 4, color: accent),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 22, 28, 0),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
                    child: Text(words.tag,
                        style: TextStyle(
                            color: accentText, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.6, fontFamily: brandFont)),
                  ),
                  const SizedBox(height: 12),
                  Text(gym.name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: _ink, fontSize: 25, height: 1.15, letterSpacing: -0.15, fontWeight: FontWeight.w800, fontFamily: displayFont)),
                  if (place.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.place_outlined, size: 15, color: LightColors.muted),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(place,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: LightColors.muted, fontSize: 13, fontWeight: FontWeight.w600, fontFamily: brandFont)),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 20),
                  CustomPaint(
                    painter: _ScanCorners(accent),
                    child: Padding(padding: const EdgeInsets.all(16), child: _PosterCode(link: link, ink: _ink, label: words.codeLabel)),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (i, (icon, label)) in [
                        (Icons.photo_camera_outlined, 'Open your\ncamera'),
                        (Icons.center_focus_strong_outlined, 'Point it at\nthis code'),
                        (words.lastStepIcon, words.lastStep),
                      ].indexed)
                        Expanded(
                          child: Column(
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), shape: BoxShape.circle),
                                    child: Icon(icon, size: 19, color: accentText),
                                  ),
                                  Positioned(
                                    top: -3,
                                    right: -5,
                                    child: Container(
                                      width: 18,
                                      height: 18,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: accentText,
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.white, width: 2),
                                      ),
                                      child: Text('${i + 1}',
                                          style: const TextStyle(
                                              color: Colors.white, fontSize: 9, height: 1, fontWeight: FontWeight.w800, fontFamily: brandFont)),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(label,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      color: _ink, fontSize: 11.5, height: 1.3, fontWeight: FontWeight.w700, fontFamily: brandFont)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              color: LightColors.background,
              padding: const EdgeInsets.fromLTRB(22, 13, 22, 15),
              child: Row(
                children: [
                  Icon(Icons.qr_code_2_rounded, size: 22, color: accentText),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: '${words.footerLead} ', style: const TextStyle(color: _ink, fontWeight: FontWeight.w800)),
                        TextSpan(text: words.footer),
                      ]),
                      style: const TextStyle(color: LightColors.body, fontSize: 11.5, height: 1.35, fontFamily: brandFont),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The poster's code: M correction so the long link isn't crowded (37 modules, not
/// 49 at H), every module a whole number of pixels so it prints crisp, and the
/// mark on a clear patch of whole modules in the middle, well inside what M
/// recovers. Drawn rounded ([_PosterCodePainter]) so it reads smooth, not scattered.
class _PosterCode extends StatelessWidget {
  final String link;
  final Color ink;
  final String label;

  const _PosterCode({required this.link, required this.ink, required this.label});

  static const _maxSize = 228.0;

  @override
  Widget build(BuildContext context) {
    final code = QrImage(QrCode.fromData(data: link, errorCorrectLevel: QrErrorCorrectLevel.M));
    final modules = code.moduleCount;
    final cell = (_maxSize / modules).floorToDouble();
    // An odd count, so the patch sits exactly on the grid around the middle module.
    final patch = (modules * 0.2).round() | 1;
    return Semantics(
      label: label,
      image: true,
      child: CustomPaint(
        painter: _PosterCodePainter(code, ink: ink, patch: patch),
        child: SizedBox.square(
          dimension: cell * modules,
          child: Center(
            child: SizedBox.square(
              dimension: patch * cell,
              child: Padding(
                padding: EdgeInsets.all(cell * 0.6),
                child: const FittedBox(child: HealthProLogo(height: 40, markOnly: true, onDark: false)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints [code] the way today's apps draw QR codes: modules joined to their
/// neighbours with only the outside corners rounded (a lone module is a dot),
/// standard square eyes, and the middle [patch] left clear for the mark. One
/// path for all modules, so neighbours meet without hairline seams.
class _PosterCodePainter extends CustomPainter {
  final QrImage code;
  final Color ink;
  final int patch;

  const _PosterCodePainter(this.code, {required this.ink, required this.patch});

  @override
  void paint(Canvas canvas, Size size) {
    final n = code.moduleCount;
    final c = size.width / n;
    final from = (n - patch) ~/ 2;
    final to = from + patch;
    bool eye(int r, int k) => (r < 7 && (k < 7 || k >= n - 7)) || (r >= n - 7 && k < 7);
    bool on(int r, int k) =>
        r >= 0 && k >= 0 && r < n && k < n && !eye(r, k) && !(r >= from && r < to && k >= from && k < to) && code.isDark(r, k);
    final round = Radius.circular(c / 2);
    final modules = Path();
    for (var r = 0; r < n; r++) {
      for (var k = 0; k < n; k++) {
        if (!on(r, k)) continue;
        final (up, down, left, right) = (on(r - 1, k), on(r + 1, k), on(r, k - 1), on(r, k + 1));
        modules.addRRect(RRect.fromLTRBAndCorners(k * c, r * c, (k + 1) * c, (r + 1) * c,
            topLeft: up || left ? Radius.zero : round,
            topRight: up || right ? Radius.zero : round,
            bottomLeft: down || left ? Radius.zero : round,
            bottomRight: down || right ? Radius.zero : round));
      }
    }
    final paint = Paint()..color = ink;
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = Colors.white)
      ..drawPath(modules, paint);
    // Square eyes: scanners find the code by them, and rounded ones failed to decode.
    for (final (r, k) in [(0, 0), (0, n - 7), (n - 7, 0)]) {
      final at = Offset(k * c, r * c);
      canvas
        ..drawPath(
            Path()
              ..fillType = PathFillType.evenOdd
              ..addRect(at & Size.square(7 * c))
              ..addRect(at.translate(c, c) & Size.square(5 * c)),
            paint)
        ..drawRect(at.translate(2 * c, 2 * c) & Size.square(3 * c), paint);
    }
  }

  @override
  bool shouldRepaint(_PosterCodePainter old) => old.code != code || old.ink != ink || old.patch != patch;
}

/// A scanner's four corner brackets around the code.
class _ScanCorners extends CustomPainter {
  final Color color;

  const _ScanCorners(this.color);

  static const _arm = 30.0;
  static const _radius = 12.0;
  static const _stroke = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round;
    final corner = Path()
      ..moveTo(0, _arm)
      ..lineTo(0, _radius)
      ..arcToPoint(const Offset(_radius, 0), radius: const Radius.circular(_radius))
      ..lineTo(_arm, 0);
    const inset = _stroke / 2;
    for (final (right, bottom) in const [(false, false), (true, false), (false, true), (true, true)]) {
      canvas
        ..save()
        ..translate(right ? size.width - inset : inset, bottom ? size.height - inset : inset)
        ..scale(right ? -1 : 1, bottom ? -1 : 1)
        ..drawPath(corner, paint)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ScanCorners old) => old.color != color;
}

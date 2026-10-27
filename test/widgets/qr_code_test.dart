import 'dart:ui' as ui;

import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/core/theme/app_theme.dart';
import 'package:sports_services/shared/widgets/qr_code.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const link = 'https://kuzuhelp.com/#/grounds/venue/venue-1';

/// The colour at ([x], [y]) of what [boundary] painted.
Future<Color> pixelAt(WidgetTester tester, GlobalKey boundary, int x, int y) async {
  final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final image = await render.toImage();
    return (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  });
  final i = (y * render.size.width.toInt() + x) * 4;
  return Color.fromARGB(255, bytes!.getUint8(i), bytes.getUint8(i + 1), bytes.getUint8(i + 2));
}

void main() {
  testWidgets('the sheet shows the QR code, what it opens, and the link to type in', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: OpenOnPhoneSheet(
          title: AppStrings.bookOnPhone,
          hint: AppStrings.onPhoneHint('Changli Futsal', bookable: true),
          link: link,
        ),
      ),
    ));

    expect(find.text(AppStrings.bookOnPhone), findsOneWidget);
    expect(find.text(AppStrings.onPhoneHint('Changli Futsal', bookable: true)), findsOneWidget);
    expect(find.text(link), findsOneWidget);
    expect(find.bySemanticsLabel(AppStrings.qrCodeOf(AppStrings.bookOnPhone)), findsOneWidget);
  });

  testWidgets('the link shows the QR code only once tapped', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: OpenOnPhoneButton(
          label: AppStrings.bookOnPhone,
          hint: AppStrings.onPhoneHint('Changli Futsal', bookable: true),
          link: link,
        ),
      ),
    ));
    expect(find.byType(QrCode), findsNothing);

    await tester.tap(find.text(AppStrings.bookOnPhone));
    await tester.pumpAndSettle();
    expect(find.byType(QrCode), findsOneWidget);
    expect(find.text(link), findsOneWidget);
  });

  testWidgets('the code is dark squares on white, with a margin for the camera', (tester) async {
    final boundary = GlobalKey();
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: boundary,
          child: const QrCode(data: link, semanticLabel: 'QR', size: 200),
        ),
      ),
    ));

    // The margin is white; the top-left finder square, just inside it, dark.
    expect((await pixelAt(tester, boundary, 10, 10)).computeLuminance(), greaterThan(0.9));
    expect((await pixelAt(tester, boundary, 22, 22)).computeLuminance(), lessThan(0.1));
  });
}

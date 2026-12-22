import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

void main() {
  Future<Brand> brandUnder(WidgetTester tester, ThemeData theme) async {
    late Brand brand;
    await tester.pumpWidget(MaterialApp(
      theme: theme,
      home: WelcomeTheme(child: Builder(builder: (context) {
        brand = context.brand;
        return const SizedBox();
      })),
    ));
    return brand;
  }

  testWidgets('light: the Welcome page look (cream, blue to press, gold highlights)', (tester) async {
    final brand = await brandUnder(tester, AppTheme.light);
    expect(brand.background, WelcomeColors.cream);
    expect(brand.accent, WelcomeColors.blue);
    expect(brand.highlight, WelcomeColors.gold);
    expect(brand.isLight, isTrue);
    expect(brand.darkness, 0);
  });

  testWidgets('dark: the app keeps its own colours', (tester) async {
    final brand = await brandUnder(tester, AppTheme.dark);
    expect(brand.background, Brand.dark.background);
    expect(brand.accent, AppTheme.dark.extension<Brand>()!.accent);
  });

  test('the grey light page still reads as fully light', () {
    expect(Brand.light.darkness, 0);
    expect(Brand.dark.darkness, 1);
  });

  test('headings in Inter Display, the rest in Inter, in both themes', () {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      final type = theme.textTheme;
      for (final heading in [type.displayLarge, type.headlineSmall, type.titleLarge, theme.appBarTheme.titleTextStyle]) {
        expect(heading?.fontFamily, displayFont);
      }
      for (final text in [type.titleMedium, type.bodyMedium, type.labelLarge]) {
        expect(text?.fontFamily, brandFont);
      }
    }
    expect(WelcomeHeading.style(32).fontFamily, displayFont);
    expect(WelcomeHeading.style(15).fontFamily, brandFont);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

void main() {
  const tabs = [
    NavDestination(label: 'Bank', icon: Icons.account_balance_outlined, route: '/bank'),
    NavDestination(label: 'Cash', icon: Icons.payments_outlined, route: '/cash'),
  ];

  Future<void> show(WidgetTester tester, {bool still = false}) => tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(data: MediaQueryData(disableAnimations: still), child: const Scaffold(body: PageTabs(tabs: tabs, location: '/bank'))),
      ));

  testWidgets('The open tab\'s line glints again and again, resting in between', (tester) async {
    await show(tester);
    await tester.pumpAndSettle();
    for (var i = 0; i < 6; i++) {
      var waited = 0;
      while (!tester.hasRunningAnimations && waited < 5000) {
        await tester.pump(const Duration(milliseconds: 100));
        waited += 100;
      }
      expect(tester.hasRunningAnimations, isTrue, reason: 'glint $i');
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse, reason: 'rest $i');
    }
  });

  testWidgets('It stands still when they ask for less motion', (tester) async {
    await show(tester, still: true);
    await tester.pumpAndSettle();
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.hasRunningAnimations, isFalse);
    }
  });
}

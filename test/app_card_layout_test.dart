import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makkah_tura1/core/app_widgets.dart';

void main() {
  testWidgets('category card lays out and taps in a horizontal list', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(
      height: 46,
      child: ListView(scrollDirection: Axis.horizontal, children: [
        AppCard(key: const Key('category'), expandWidth: false,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          onTap: () => taps++, child: const Text('All')),
      ]),
    ))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final size = tester.getSize(find.byKey(const Key('category')));
    expect(size.width, greaterThan(0));
    expect(size.width, lessThan(300));
    expect(size.height, 46);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('default card keeps the existing full width layout', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(width: 300, child: AppCard(
        key: Key('full'), child: Text('Card'))),
    ))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byKey(const Key('full'))).width, 300);
  });
}

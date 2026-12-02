// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vroo/ui/first_ride_card.dart';

Widget card({
  bool hasName = false,
  bool hasGroup = false,
  bool hasPath = false,
  bool android = true,
  bool backgroundAllowed = false,
  VoidCallback? onAllowBackground,
}) =>
    MaterialApp(
      home: Scaffold(
        body: FirstRideCard(
          hasName: hasName,
          hasGroup: hasGroup,
          hasPath: hasPath,
          android: android,
          backgroundAllowed: backgroundAllowed,
          onAllowBackground: onAllowBackground ?? () {},
        ),
      ),
    );

void main() {
  testWidgets("the checklist lists what's missing, and goes when everything is done", (tester) async {
    await tester.pumpWidget(card());
    expect(find.text('Before your first ride'), findsOneWidget);
    final titles = [
      'Type your name',
      'Start or join a group',
      'Set up a box, or type a relay server',
      'Let Vroo run in the background',
    ];
    final reasons = [
      'Others hear it in the helmet.',
      'Everyone in the group hears each other.',
      'So your voice can reach the others.',
      'So the ride keeps going with the screen off.',
    ];
    for (final t in [...titles, ...reasons]) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    final ys = [for (final t in titles) tester.getTopLeft(find.text(t)).dy];
    expect(ys, [...ys]..sort()); // in that order
    await tester.pumpWidget(card(hasName: true, hasGroup: true, hasPath: true, backgroundAllowed: true));
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('the background item shows only on Android', (tester) async {
    await tester.pumpWidget(card(hasName: true, hasGroup: true, hasPath: true, android: false));
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('Allow asks to run in the background', (tester) async {
    var asked = false;
    await tester.pumpWidget(card(hasName: true, hasGroup: true, hasPath: true, onAllowBackground: () => asked = true));
    await tester.tap(find.text('Allow'));
    expect(asked, isTrue);
  });
}

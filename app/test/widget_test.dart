// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vroo/group/group_store.dart';
import 'package:vroo/main.dart';
import 'package:vroo/ui/ride_screen.dart';
import 'package:vroo_audio/vroo_audio.dart';
import 'package:vroo_net/vroo_net.dart';
import 'package:vroo_protocol/vroo_protocol.dart';

/// Scrolls the home screen until [text] is built and fully on screen, then taps it.
Future<void> scrollToAndTap(WidgetTester tester, String text) async {
  await tester.dragUntilVisible(find.text(text), find.byType(ListView), const Offset(0, -200));
  await tester.ensureVisible(find.text(text));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({})); // the group and box live in secure storage
  testWidgets('home shows the box, group and ride actions, and the licences', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(VrooApp(net: FakeVrooNet(), audio: FakeVrooAudio()));
    await tester.pumpAndSettle();
    for (final label in ['Set up a box', 'Use a box someone set up', 'Start group', 'Join group', 'Start ride']) {
      await tester.dragUntilVisible(find.text(label), find.byType(ListView), const Offset(0, -200)); // in order, down
      expect(find.text(label), findsOneWidget);
    }
    expect(find.byTooltip('Licences'), findsOneWidget);
  });

  testWidgets('the licences page says Vroo is free software with no warranty', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(VrooApp(net: FakeVrooNet(), audio: FakeVrooAudio()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Licences'));
    await tester.pumpAndSettle();
    expect(find.textContaining('free software under the GNU GPL, version 3 or later, with no warranty'), findsOneWidget);
  });

  testWidgets("with no box and no relay server a ride doesn't start, and home says why", (tester) async {
    SharedPreferences.setMockInitialValues(
        {'rider_name': 'Asha', 'group_invite': encodeInvite(Invite(Uint8List(32), 'Sunday ride'))});
    await tester.pumpWidget(VrooApp(net: FakeVrooNet(), audio: FakeVrooAudio()));
    await tester.pumpAndSettle();
    await scrollToAndTap(tester, 'Start ride'); // below the settings on the test's small screen
    expect(find.text('Set up a box, or type a relay server for mobile data, so the group can hear you.'),
        findsOneWidget);
    expect(find.byType(RideScreen), findsNothing);
  });

  testWidgets('leaving a group forgets it, after a confirmation', (tester) async {
    SharedPreferences.setMockInitialValues(
        {'rider_name': 'Asha', 'group_invite': encodeInvite(Invite(Uint8List(32), 'Sunday ride'))});
    await tester.pumpWidget(VrooApp(net: FakeVrooNet(), audio: FakeVrooAudio()));
    await tester.pumpAndSettle();
    expect(find.text('Group Sunday ride'), findsOneWidget);
    await scrollToAndTap(tester, 'Leave group');
    expect(find.text("Leave Sunday ride? You'll need its QR code to join again."), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Group Sunday ride'), findsOneWidget);
    await scrollToAndTap(tester, 'Leave group');
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.text('No group yet.'), findsOneWidget);
    expect(find.text('Leave group'), findsNothing);
    expect(await GroupStore().load(), isNull);
    await scrollToAndTap(tester, 'Start ride');
    expect(find.text('Type your name, and start or join a group first.'), findsOneWidget);
  });

  testWidgets('a fresh phone shows the first-ride checklist', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(VrooApp(net: FakeVrooNet(), audio: FakeVrooAudio()));
    await tester.pumpAndSettle();
    expect(find.text('Before your first ride'), findsOneWidget);
    expect(find.text('Type your name'), findsOneWidget);
    expect(find.text('Let Vroo run in the background'), findsNothing); // not on this test's host, which isn't Android
  });

  testWidgets('a set-up phone never flashes the first-ride checklist', (tester) async {
    SharedPreferences.setMockInitialValues({
      'rider_name': 'Asha',
      'relay_server': 'relay.example.org',
      'group_invite': encodeInvite(Invite(Uint8List(32), 'Sunday ride')),
    });
    await tester.pumpWidget(VrooApp(net: FakeVrooNet(), audio: FakeVrooAudio()));
    expect(find.text('Before your first ride'), findsNothing); // the first frame, before what's saved has loaded
    await tester.pumpAndSettle();
    expect(find.text('Before your first ride'), findsNothing);
  });
}

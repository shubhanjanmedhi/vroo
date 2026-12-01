// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vroo/diag/geo.dart';
import 'package:vroo/net/box_connection.dart';
import 'package:vroo/net/group_link.dart';
import 'package:vroo/net/box_setup.dart';
import 'package:vroo/net/peer.dart';
import 'package:vroo/ride/ride_engine.dart';
import 'package:vroo/ui/ride_screen.dart';
import 'package:vroo_audio/vroo_audio.dart';
import 'package:vroo_protocol/vroo_protocol.dart';

RideView rideView(RideState state,
        {bool running = true,
        bool withBox = true,
        bool diagnostics = false,
        ValueChanged<BoxRadio>? onBoxRadio,
        int pretendTalkers = 0,
        ValueChanged<int>? onPretendTalkers}) =>
    RideView(
      state: state,
      groupName: 'Sunday ride',
      box: withBox ? const SavedBox(boxId: 0xA1B2C3, ssid: 'Vroo-A1B2C3', password: 'abcd-efgh-jkmn-pqrs') : null,
      iOS: false,
      running: running,
      thresholdDb: 12,
      onThreshold: (_) {},
      onStop: () {},
      onShareLog: null,
      onOpenSettings: () {},
      nowMs: 5000,
      diagnostics: diagnostics,
      onBoxRadio: onBoxRadio ?? (_) {},
      pretendTalkers: pretendTalkers,
      onPretendTalkers: onPretendTalkers ?? (_) {},
    );

/// The ride screen's layout for [state]; RideEngine's tests cover how each state comes about.
Widget view(RideState state, {bool diagnostics = false, ValueChanged<BoxRadio>? onBoxRadio}) =>
    MaterialApp(home: rideView(state, diagnostics: diagnostics, onBoxRadio: onBoxRadio));

/// A status from a firmware-2 box hearing [neighbours] (signal in dBm).
BoxStatus meshStatus(List<int> neighbours) => BoxStatus(
    boxId: 0x00A1B2C3, fwVersion: 2, uptimeS: 1, setupMode: false, phones: 1, rxFromPhones: 0, txToPhones: 0,
    dropDup: 3, dropTag: 1,
    mesh: BoxMesh(
        rxFromBoxes: 500, txToBoxes: 120, relayed: 20, dropCap: 2, dropAir: 1, radio: BoxRadio.lr500,
        txPowerQdbm: 80, talkerCap: 4, ttl: 16, stackFreeMin: 1200, heapFreeMin: 90000,
        neighbourCount: neighbours.length, neighbours: [for (final (i, rssi) in neighbours.indexed) BoxNeighbour(i + 1, rssi)]));

/// The ride screen opened from a home screen, as the app does, then the system back (Android) or edge swipe (iOS).
Future<void> openThenGoBack(WidgetTester tester, {required bool running}) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => rideView(const RideState(), running: running))),
        child: const Text('home'),
      ),
    ),
  ));
  await tester.tap(find.text('home'));
  await tester.pumpAndSettle();
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the box line shows its neighbours and best signal', (tester) async {
    await tester.pumpWidget(view(RideState(link: GroupLinkState(boxUp: true, peers: const {}, status: meshStatus([-61, -75])))));
    expect(find.text('Box Vroo-A1B2C3: up · 2 boxes, best -61 dBm'), findsOneWidget);
    expect(find.text('1 phones · drops dup 3 tag 1 · relayed 20 · cap 2 · air 1'), findsOneWidget);
  });

  testWidgets('a box with no neighbours says so', (tester) async {
    await tester.pumpWidget(view(RideState(link: GroupLinkState(boxUp: true, peers: const {}, status: meshStatus([])))));
    expect(find.text('Box Vroo-A1B2C3: up · no other boxes'), findsOneWidget);
  });

  testWidgets('the field test section shows only with diagnostics on', (tester) async {
    final state = RideState(link: GroupLinkState(boxUp: true, peers: const {}, status: meshStatus([-61])));
    await tester.pumpWidget(view(state));
    expect(find.text('Box radio'), findsNothing);
    await tester.pumpWidget(view(state, diagnostics: true));
    await tester.scrollUntilVisible(find.text('Box radio'), 200);
    expect(find.text('Box radio'), findsOneWidget);
  });

  testWidgets('the pretend-talkers control shows with diagnostics on, and + raises it', (tester) async {
    int? picked;
    await tester.pumpWidget(MaterialApp(home: rideView(const RideState(), withBox: false)));
    expect(find.text('Pretend talkers'), findsNothing);
    await tester.pumpWidget(MaterialApp(
        home: rideView(const RideState(),
            withBox: false, diagnostics: true, pretendTalkers: 2, onPretendTalkers: (k) => picked = k)));
    await tester.ensureVisible(find.text('Pretend talkers'));
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add));
    expect(picked, 3);
  });

  testWidgets('the field test controls hide once the ride has stopped', (tester) async {
    await tester.pumpWidget(MaterialApp(home: rideView(const RideState(), running: false, diagnostics: true)));
    expect(find.text('Pretend talkers'), findsNothing);
    expect(find.text('Box radio'), findsNothing);
  });

  testWidgets('tapping Fast picks the 1 Mbps radio', (tester) async {
    BoxRadio? picked;
    await tester.pumpWidget(view(RideState(link: GroupLinkState(boxUp: true, peers: const {}, status: meshStatus([-61]))),
        diagnostics: true, onBoxRadio: (r) => picked = r));
    await tester.ensureVisible(find.text('Fast'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fast'));
    expect(picked, BoxRadio.fast1m);
  });

  testWidgets("a rider's distance shows when both fixes are known", (tester) async {
    final meera = PeerInfo(id: 2, name: 'Meera', lastHeardMs: 4000)
      ..lastPath = RidePath.box
      ..lat = 12.97250
      ..lon = 77.5946;
    await tester.pumpWidget(view(RideState(
        link: GroupLinkState(boxUp: true, peers: {2: meera}), names: const {2: 'Meera'}, fix: const Fix(12.9716, 77.5946, 5))));
    await tester.scrollUntilVisible(find.text('Meera'), 200);
    expect(find.textContaining('· 100 m ·'), findsOneWidget);
    await tester.pumpWidget(view(RideState(link: GroupLinkState(boxUp: true, peers: {2: meera}), names: const {2: 'Meera'})));
    expect(find.textContaining(' m ·'), findsNothing); // this phone has no fix
  });

  testWidgets('the paths line shows box and data', (tester) async {
    await tester.pumpWidget(view(const RideState(link: GroupLinkState(boxUp: true, peers: {}, dataPathOn: true))));
    expect(find.text('Paths: box ✓ · data ✓'), findsOneWidget);
  });

  testWidgets('the bridge line shows while this phone bridges', (tester) async {
    await tester.pumpWidget(
        view(const RideState(link: GroupLinkState(boxUp: true, peers: {}, dataPathOn: true, bridge: true))));
    expect(find.text('This phone links the box riders to the internet'), findsOneWidget);
    await tester.pumpWidget(view(const RideState(link: GroupLinkState(boxUp: true, peers: {}, dataPathOn: true))));
    expect(find.text('This phone links the box riders to the internet'), findsNothing);
  });

  testWidgets("a relay that isn't found says so", (tester) async {
    await tester.pumpWidget(
        view(const RideState(link: GroupLinkState(boxUp: true, peers: {}, internetUp: true, relayNotFound: true))));
    expect(find.text('Relay server not found. Check its name on the home screen.'), findsOneWidget);
  });

  testWidgets("a rider whose clock is off is named while the others are heard", (tester) async {
    final peers = {2: PeerInfo(id: 2, name: 'Meera', lastHeardMs: 4000)};
    await tester.pumpWidget(view(RideState(
        link: GroupLinkState(boxUp: true, peers: peers, clockGaps: const {3: ClockGap('Ravi', 7200000)}))));
    expect(
        find.text("Ravi's phone clock is 2 h off, so the group can't hear them. "
            'Ask Ravi to set the time to automatic.'),
        findsOneWidget);
  });

  testWidgets('with nobody heard and one clock apart, neither phone is blamed', (tester) async {
    await tester.pumpWidget(view(const RideState(
        link: GroupLinkState(boxUp: true, peers: {}, clockGaps: {3: ClockGap('Ravi', -900000)}))));
    expect(
        find.text("Ravi's phone clock and this one are 15 min apart, so you can't hear each other. "
            'Set both to automatic time.'),
        findsOneWidget);
  });

  testWidgets("when every rider's clock is off by the same, it's this phone's clock", (tester) async {
    await tester.pumpWidget(view(const RideState(
        link: GroupLinkState(
            boxUp: true, peers: {}, clockGaps: {2: ClockGap('Meera', 7200000), 3: ClockGap('Ravi', 7230000)}))));
    expect(find.text("This phone's clock is 2 h off, so the group can't hear you. Set the date and time to automatic."),
        findsOneWidget);
    expect(find.textContaining('Meera'), findsNothing);
  });

  testWidgets('Box only says so', (tester) async {
    await tester.pumpWidget(view(const RideState(link: GroupLinkState(boxUp: true, peers: {}), mode: BoxMode.boxOnly)));
    expect(find.text('Paths: box ✓ · data off (Box only)'), findsOneWidget);
  });

  testWidgets('a rider heard over the internet says internet', (tester) async {
    final peers = {2: PeerInfo(id: 2, name: 'Meera', lastHeardMs: 4000)..lastPath = RidePath.internet};
    await tester.pumpWidget(view(RideState(link: GroupLinkState(boxUp: false, peers: peers), names: const {2: 'Meera'})));
    expect(find.textContaining(RegExp(r'^internet · ')), findsOneWidget);
  });

  testWidgets('with no box there is no box line', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: rideView(const RideState(link: GroupLinkState(boxUp: false, peers: {}, dataPathOn: true)), withBox: false)));
    expect(find.textContaining('Box Vroo'), findsNothing);
    expect(find.text('Paths: box ✗ · data ✓'), findsOneWidget);
  });

  testWidgets('an interruption shows the rider as paused', (tester) async {
    await tester.pumpWidget(view(const RideState(interrupted: true)));
    expect(find.text('You: paused'), findsOneWidget);
  });

  testWidgets('an audio problem shows on the screen', (tester) async {
    await tester.pumpWidget(view(const RideState(audioIssue: 'The microphone stopped. Restarting the audio…')));
    expect(find.text('The microphone stopped. Restarting the audio…'), findsOneWidget);
  });

  testWidgets("going back doesn't end a running ride", (tester) async {
    await openThenGoBack(tester, running: true);
    expect(find.byType(RideView), findsOneWidget);
  });

  testWidgets('after Stop, going back leaves the ride screen', (tester) async {
    await openThenGoBack(tester, running: false);
    expect(find.byType(RideView), findsNothing);
  });

  testWidgets('mic denied shows how to fix it', (tester) async {
    await tester.pumpWidget(view(const RideState(problem: RideProblem.micDenied)));
    expect(find.text('Allow the microphone in Settings, then start the ride again.'), findsOneWidget);
    expect(find.text('Open Settings'), findsOneWidget);
  });

  testWidgets('a talking rider shows the mic, and a rider on a call shows the phone', (tester) async {
    final peers = {
      2: PeerInfo(id: 2, name: 'Meera', lastHeardMs: 4000)..talking = true,
      3: PeerInfo(id: 3, name: 'Dev', lastHeardMs: 3000)..onCall = true,
    };
    await tester.pumpWidget(view(RideState(
      link: GroupLinkState(boxUp: true, peers: peers),
      connection: BoxConnectionState.joined,
      names: const {2: 'Meera', 3: 'Dev'},
    )));
    expect(find.text('Meera 🎙'), findsOneWidget);
    expect(find.text('Dev 📞'), findsOneWidget);
    expect(find.text('Sunday ride · 3 riders'), findsOneWidget);
  });

  testWidgets('no headset shows Loudspeaker', (tester) async {
    await tester.pumpWidget(view(const RideState(route: AudioRoute.speaker)));
    expect(find.text('Audio: Loudspeaker'), findsOneWidget);
  });

  testWidgets('the intercom shows with its rate', (tester) async {
    await tester.pumpWidget(view(const RideState(route: AudioRoute.bluetooth, routeName: 'Intercom', routeRate: 16000)));
    expect(find.text('Audio: Bluetooth (16 kHz)'), findsOneWidget);
  });

  testWidgets('the box instruction shows under the box line', (tester) async {
    await tester.pumpWidget(view(const RideState(connection: BoxConnectionState.needsManualJoin)));
    expect(find.textContaining('Open Settings → Wi-Fi, tap Vroo-A1B2C3'), findsOneWidget);
  });

  testWidgets('this rider waiting for a slot says so', (tester) async {
    await tester.pumpWidget(view(const RideState(held: true)));
    expect(find.text('You: waiting for a slot'), findsOneWidget);
  });
}

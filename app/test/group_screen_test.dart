// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vroo/group/group_store.dart';
import 'package:vroo/rider_store.dart';
import 'package:vroo/ui/group_screen.dart';
import 'package:vroo_net/vroo_net.dart';
import 'package:vroo_protocol/vroo_protocol.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({})); // the group and box live in secure storage
  final secret = Uint8List.fromList(List.generate(32, (i) => i));

  test("joining sets the group's relay server, and says so", () async {
    SharedPreferences.setMockInitialValues({'relay_server': 'old.example.org'});
    final relay = await saveJoinedGroup(Invite(secret, 'Sunday ride', relay: 'relay.example.org'));
    expect(relay, 'relay.example.org');
    expect(await RiderStore().relayServer(), 'relay.example.org');
    expect((await GroupStore().load())!.name, 'Sunday ride');
  });

  test("a QR whose relay isn't a server address leaves the rider's setting alone", () async {
    SharedPreferences.setMockInitialValues({'relay_server': 'old.example.org'});
    expect(await saveJoinedGroup(Invite(secret, 'Sunday ride', relay: 'not a server:99999')), isNull);
    expect(await RiderStore().relayServer(), 'old.example.org');
  });

  test("a QR without a relay leaves the rider's setting alone", () async {
    SharedPreferences.setMockInitialValues({'relay_server': 'old.example.org'});
    expect(await saveJoinedGroup(Invite(secret, 'Sunday ride')), isNull);
    expect(await RiderStore().relayServer(), 'old.example.org');
  });

  test("the QR shown carries this phone's relay server, when it's a valid one", () {
    final group = Invite(secret, 'Sunday ride');
    expect(decodeInvite(groupQrText(group, 'relay.example.org:47100'))!.relay, 'relay.example.org:47100');
    expect(decodeInvite(groupQrText(group, ''))!.relay, isNull);
    expect(decodeInvite(groupQrText(group, 'not a server:99999'))!.relay, isNull);
  });

  test('the line after joining names the relay',
      () => expect(joinedRelayNote('relay.example.org'), "Mobile data goes through the group's relay server, relay.example.org."));

  testWidgets('a group shows its QR code', (tester) async {
    SharedPreferences.setMockInitialValues({'relay_server': 'relay.example.org'});
    await tester.pumpWidget(
        MaterialApp(home: GroupScreen(net: FakeVrooNet(), mode: GroupMode.show, group: Invite(secret, 'Sunday ride'))));
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('Group Sunday ride'), findsOneWidget);
  });
}

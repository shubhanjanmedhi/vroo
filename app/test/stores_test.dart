// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vroo/box/box_store.dart';
import 'package:vroo/group/group_store.dart';
import 'package:vroo/net/box_setup.dart';
import 'package:vroo/rider_store.dart';
import 'package:vroo_protocol/vroo_protocol.dart';

void main() {
  final secret = Uint8List.fromList(List.generate(32, (i) => i));

  const box = SavedBox(boxId: 0x00A1B2C3, ssid: 'Vroo-A1B2C3', password: 'abcd-efgh-jkmn-pqrs');
  const secure = FlutterSecureStorage();

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('the group and box live in secure storage, not in shared preferences', () async {
    SharedPreferences.setMockInitialValues({});
    await GroupStore().save(Invite(secret, 'Sunday ride'));
    await BoxStore().save(box);
    expect(decodeInvite((await secure.read(key: 'group_invite'))!)!.name, 'Sunday ride');
    expect(await secure.read(key: 'box'), contains('abcd-efgh-jkmn-pqrs'));
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });
  test('a group and box saved by an older version move to secure storage', () async {
    SharedPreferences.setMockInitialValues({
      'group_invite': encodeInvite(Invite(secret, 'Sunday ride')),
      'box': jsonEncode({'boxId': 0x00A1B2C3, 'ssid': 'Vroo-A1B2C3', 'password': 'abcd-efgh-jkmn-pqrs'}),
    });
    expect((await GroupStore().load())!.name, 'Sunday ride');
    expect((await BoxStore().load())!.password, 'abcd-efgh-jkmn-pqrs');
    expect(await secure.read(key: 'group_invite'), isNotNull);
    expect(await secure.read(key: 'box'), isNotNull);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    expect((await GroupStore().load())!.name, 'Sunday ride'); // and it's still there the next time
  });
  test('clear removes them from both', () async {
    SharedPreferences.setMockInitialValues({'group_invite': encodeInvite(Invite(secret, 'Old ride'))});
    await GroupStore().save(Invite(secret, 'Sunday ride'));
    await GroupStore().clear();
    expect(await GroupStore().load(), isNull);
    expect(await secure.read(key: 'group_invite'), isNull);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });
  test('stores keep the group and the box', () async {
    SharedPreferences.setMockInitialValues({});
    await GroupStore().save(Invite(secret, 'Sunday ride'));
    expect((await GroupStore().load())!.name, 'Sunday ride');
    await BoxStore().save(const SavedBox(boxId: 0x00A1B2C3, ssid: 'Vroo-A1B2C3', password: 'abcd-efgh-jkmn-pqrs'));
    expect((await BoxStore().load())!.ssid, 'Vroo-A1B2C3');
  });
  test('diagnostics stay off until switched on', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await RiderStore().diagnostics(), isFalse);
    await RiderStore().saveDiagnostics(true);
    expect(await RiderStore().diagnostics(), isTrue);
  });
  test('the rider ID is made once and kept', () async {
    SharedPreferences.setMockInitialValues({});
    final id = await RiderStore().id();
    expect(id, inInclusiveRange(0, 0xFFFFFFFF));
    expect(await RiderStore().id(), id);
    await RiderStore().saveName('Ravi');
    expect(await RiderStore().name(), 'Ravi');
  });
}

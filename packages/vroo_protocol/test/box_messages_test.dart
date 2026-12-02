// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:math';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:vroo_protocol/vroo_protocol.dart';

import 'fixtures.dart';
import 'hex.dart';

void main() {
  const pw = 'abcd-efgh-jkmn-pqrs';
  const full = '011007$tagHex' '0b' '13' '616263642d656667682d6a6b6d6e2d70717273';
  const statusHex = '0111' '00a1b2c3' '0001' '00000e10' '00' '02' '00000064' '0000005a' '00000003' '00000001';

  test('box config with every field', () {
    expect(hex(encodeBoxConfig(BoxConfig(groupTag: unhex(tagHex), channel: 11, wifiPassword: pw))), full);
    final c = decodeBoxConfig(unhex(full))!;
    expect([hex(c.groupTag!), c.channel, c.wifiPassword], [tagHex, 11, pw]);
  });
  test('box config with only the tag', () {
    expect(hex(encodeBoxConfig(BoxConfig(groupTag: unhex(tagHex)))), '011001$tagHex');
  });
  test('bad box configs are rejected', () {
    expect(decodeBoxConfig(unhex('011002' '05')), isNull); // channel 5
    expect(decodeBoxConfig(unhex('011004' '03' '616263')), isNull); // password too short
    expect(decodeBoxConfig(unhex('011001' '0e8d')), isNull); // truncated tag
    expect(decodeBoxConfig(unhex('011004' '08' '616263640a666768')), isNull); // control character in password
  });
  test('box status layout', () {
    const s = BoxStatus(boxId: 0x00A1B2C3, fwVersion: 1, uptimeS: 3600, setupMode: false, phones: 2, rxFromPhones: 100, txToPhones: 90, dropDup: 3, dropTag: 1);
    expect(hex(encodeBoxStatus(s)), statusHex);
    expect(decodeBoxStatus(unhex(statusHex)), s);
    expect(decodeBoxStatus(unhex(statusHex).sublist(0, 29)), isNull);
  });
  test('a radio config is the mask then the four fields', () {
    final b = encodeBoxConfig(const BoxConfig(radio: BoxRadio.lr250, txPowerQdbm: 60, talkerCap: 3, ttl: 2));
    expect(b, [1, 0x10, 0x78, 0, 60, 3, 2]);
    final c = decodeBoxConfig(b)!;
    expect([c.radio, c.txPowerQdbm, c.talkerCap, c.ttl, c.groupTag, c.channel], [BoxRadio.lr250, 60, 3, 2, null, null]);
  });
  test('out-of-range radio values are refused', () {
    for (final (bit, value) in [(0x08, 3), (0x10, 7), (0x10, 81), (0x20, 0), (0x20, 9), (0x40, 0), (0x40, 17)]) {
      expect(decodeBoxConfig(Uint8List.fromList([1, 0x10, bit, value])), isNull, reason: 'mask $bit value $value');
    }
  });
  test('a firmware-1 status has no mesh', () => expect(decodeBoxStatus(unhex(statusHex))!.mesh, isNull));
  const mesh = BoxMesh(
      rxFromBoxes: 500, txToBoxes: 120, relayed: 20, dropCap: 2, dropAir: 1, radio: BoxRadio.lr500, txPowerQdbm: 80,
      talkerCap: 4, ttl: 16, stackFreeMin: 1200, heapFreeMin: 90000, neighbourCount: 2,
      neighbours: [BoxNeighbour(0x0D0E0F, -61), BoxNeighbour(0x0A0B0C, -75)]);
  const meshStatus = BoxStatus(
      boxId: 0x00A1B2C3, fwVersion: 2, uptimeS: 3600, setupMode: false, phones: 2, rxFromPhones: 100, txToPhones: 90,
      dropDup: 3, dropTag: 1, mesh: mesh);
  test('a firmware-2 status carries the mesh and its neighbours', () {
    final b = encodeBoxStatus(meshStatus);
    expect(b.length, 72);
    expect(decodeBoxStatus(b), meshStatus);
  });
  test('a status whose neighbour list overruns the bytes keeps the base fields', () {
    final s = decodeBoxStatus(encodeBoxStatus(meshStatus).sublist(0, 71))!;
    expect([s.mesh, s.boxId], [null, 0x00A1B2C3]);
  });
  const beacon = BoxBeacon(
      boxId: 0xA1B2C3, fwVersion: 2, intervalMs: 1100, neighbourCount: 11, listed: [BoxNeighbour(0x0D0E0F, -70)],
      relays: []);
  test('a beacon travels inside the envelope', () {
    final f = encodeBoxBeacon(unhex(tagHex), beacon);
    expect(hex(f.sublist(0, 10)), '${tagHex}0112');
    expect(f[16], 11); // the interval, in tenths of a second
    expect(f.length, 8 + 11 + 5 + 1);
    final d = decodeBoxBeacon(f)!;
    expect([hex(d.groupTag), d.beacon], [tagHex, beacon]);
  });
  const naming = BoxBeacon(
      boxId: 0xA1B2C3, fwVersion: 2, intervalMs: 1000, neighbourCount: 1, listed: [BoxNeighbour(0x0D0E0F, -70)],
      relays: [0x0D0E0F, 0x0A0B0C]);
  test('a beacon carries its relays', () {
    final f = encodeBoxBeacon(unhex(tagHex), naming);
    expect(f.length, 8 + 11 + 5 + 1 + 8);
    expect(decodeBoxBeacon(f)!.beacon, naming);
  });
  test('malformed beacons are refused', () {
    final one = encodeBoxBeacon(unhex(tagHex), beacon);
    final empty = encodeBoxBeacon(unhex(tagHex),
        const BoxBeacon(boxId: 1, fwVersion: 2, intervalMs: 1000, neighbourCount: 0, listed: [], relays: []));
    expect(decodeBoxBeacon(Uint8List.fromList([...empty, ...List.filled(5 * 33, 0)])..[18] = 33), isNull); // 33 listed
    expect(decodeBoxBeacon(Uint8List.fromList(one)..[18] = 3), isNull); // 3 listed, room for 1
    expect(decodeBoxBeacon(Uint8List.fromList([...empty, ...List.filled(4 * 9, 0)])..[19] = 9), isNull); // 9 relays
    final named = encodeBoxBeacon(unhex(tagHex), naming);
    expect(decodeBoxBeacon(named.sublist(0, named.length - 4)), isNull); // 2 relays, room for 1
    expect(decodeBoxBeacon(empty.sublist(0, 18)), isNull);
    expect(decodeBoxBeacon(Uint8List.fromList(one)..[9] = 2), isNull); // a packet's type byte
    expect(decodeBoxBeacon(Uint8List.fromList(one)..[16] = 9), isNull); // an interval under 1 s
    expect(decodeBoxBeacon(Uint8List.fromList(one)..[16] = 101), isNull); // over 10 s
  });
  test('box names and passwords', () {
    expect(boxSsid(0x00A1B2C3), 'Vroo-A1B2C3');
    expect(setupSsid(0x00A1B2C3), 'Vroo-setup-A1B2C3');
    expect(newBoxPassword(Random(1)), matches(RegExp(r'^[a-hjkmnp-z2-9]{4}(-[a-hjkmnp-z2-9]{4}){3}$')));
  });
  test('box passwords are 8 to 63 printable ASCII characters', () {
    expect(isBoxPassword(pw), isTrue);
    expect(isBoxPassword('x' * 63), isTrue);
    expect(isBoxPassword('abcdefg'), isFalse); // 7
    expect(isBoxPassword('x' * 64), isFalse);
    expect(isBoxPassword('abcd\u2019efgh'), isFalse); // autocorrect's curly apostrophe
    expect(isBoxPassword('abcd\nefgh'), isFalse);
  });
}

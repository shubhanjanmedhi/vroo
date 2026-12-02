// SPDX-License-Identifier: GPL-3.0-or-later
//
// Box messages, all plain (unencrypted, architecture §5.2): BOX_CONFIG and BOX_STATUS pass only between a box and its
// own phones, and BOX_BEACON only between boxes, inside the envelope.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'constants.dart';

const _version = 1;
const _statusSize = 30, _meshStatusSize = 62, _beaconSize = 19, _statusListed = 16;

/// A beacon lists at most this many neighbours, and names at most this many relays.
const maxBeaconListed = 32, maxBeaconRelays = 8;
const _passwordChars = 'abcdefghjkmnpqrstuvwxyz23456789';

/// The speed boxes talk to each other at. The wire value is the index.
enum BoxRadio {
  /// Long range at 250 kbps: the furthest reach.
  lr250,

  /// Long range at 500 kbps.
  lr500,

  /// 1 Mbps: the most capacity.
  fast1m,
}

/// Until field tests FT1 and FT2 say otherwise: four talkers at 250 kbps would need nearly the whole channel.
const defaultBoxRadio = BoxRadio.lr500;

/// The radio fields' ranges, in mask-bit order from bit 3: radio, transmit power, talker cap, ttl.
const _radioRanges = [(0, 2), (8, 80), (1, 8), (1, 16)];

/// BOX_CONFIG: the fields a phone sets on its box. Only the fields given change.
class BoxConfig {
  const BoxConfig({
    this.groupTag,
    this.channel,
    this.wifiPassword,
    this.radio,
    this.txPowerQdbm,
    this.talkerCap,
    this.ttl,
  });

  final Uint8List? groupTag;

  /// 1, 6 or 11.
  final int? channel;

  /// The box hotspot's WPA2 password: 8–63 printable ASCII characters.
  final String? wifiPassword;

  final BoxRadio? radio;

  /// The box's transmit power in quarter-dBm: 8–80, which is 2–20 dBm. Unset, the Wi-Fi driver's default.
  final int? txPowerQdbm;

  /// N, the riders whose voice the box carries at once: 1–8.
  final int? talkerCap;

  /// The hops a phone's packet may make: 1–16. The box lowers its phones' packets to it before sending them on.
  final int? ttl;
}

Uint8List encodeBoxConfig(BoxConfig c) {
  final pw = c.wifiPassword == null ? null : ascii.encode(c.wifiPassword!);
  final radio = [c.radio?.index, c.txPowerQdbm, c.talkerCap, c.ttl];
  var mask = (c.groupTag == null ? 0 : 1) | (c.channel == null ? 0 : 2) | (pw == null ? 0 : 4);
  for (final (i, field) in radio.indexed) {
    if (field != null) mask |= 8 << i;
  }
  return Uint8List.fromList([
    _version,
    BoxMsgType.config,
    mask,
    ...?c.groupTag,
    ?c.channel,
    if (pw != null) ...[pw.length, ...pw],
    ...radio.nonNulls,
  ]);
}

/// Null unless [b] is a well-formed BOX_CONFIG whose values the box would accept.
BoxConfig? decodeBoxConfig(Uint8List b) {
  if (b.length < 3 || b[0] != _version || b[1] != BoxMsgType.config) return null;
  final mask = b[2];
  var at = 3;
  Uint8List? tag;
  int? channel;
  String? pw;
  if (mask & 1 != 0) {
    if (b.length < at + groupTagSize) return null;
    tag = b.sublist(at, at + groupTagSize);
    at += groupTagSize;
  }
  if (mask & 2 != 0) {
    if (b.length <= at || !const [1, 6, 11].contains(b[at])) return null;
    channel = b[at++];
  }
  if (mask & 4 != 0) {
    if (b.length <= at) return null;
    final n = b[at++];
    if (n < 8 || n > 63 || b.length < at + n) return null;
    final chars = b.sublist(at, at + n);
    if (chars.any((c) => c < 0x20 || c > 0x7E)) return null;
    pw = String.fromCharCodes(chars);
    at += n;
  }
  final radio = <int?>[null, null, null, null];
  for (final (i, (low, high)) in _radioRanges.indexed) {
    if (mask & (8 << i) == 0) continue;
    if (b.length <= at || b[at] < low || b[at] > high) return null;
    radio[i] = b[at++];
  }
  return BoxConfig(
    groupTag: tag,
    channel: channel,
    wifiPassword: pw,
    radio: radio[0] == null ? null : BoxRadio.values[radio[0]!],
    txPowerQdbm: radio[1],
    talkerCap: radio[2],
    ttl: radio[3],
  );
}

/// Another box that one box hears: its box ID and signal in dBm.
class BoxNeighbour {
  const BoxNeighbour(this.boxId, this.rssi);

  final int boxId, rssi;

  @override
  bool operator ==(Object other) => other is BoxNeighbour && other.boxId == boxId && other.rssi == rssi;

  @override
  int get hashCode => Object.hash(boxId, rssi);

  @override
  String toString() => 'BoxNeighbour($boxId, $rssi)';
}

/// What a firmware-2 box adds to its status: mesh counters, its radio settings, its memory, and its neighbours.
class BoxMesh {
  const BoxMesh({
    required this.rxFromBoxes,
    required this.txToBoxes,
    required this.relayed,
    required this.dropCap,
    required this.dropAir,
    required this.radio,
    required this.txPowerQdbm,
    required this.talkerCap,
    required this.ttl,
    required this.stackFreeMin,
    required this.heapFreeMin,
    required this.neighbourCount,
    required this.neighbours,
  });

  /// Envelopes heard from other boxes, beacons aside; envelopes sent to them (its phones' packets plus relays);
  /// relays among those; voice dropped by the talker cap; and sends the radio refused.
  final int rxFromBoxes, txToBoxes, relayed, dropCap, dropAir;

  final BoxRadio radio;
  final int txPowerQdbm, talkerCap, ttl;

  /// The least free stack of the box's bridge task, and the least free heap, in bytes since it started.
  final int stackFreeMin, heapFreeMin;

  /// Live neighbour boxes.
  final int neighbourCount;

  /// The strongest of them, strongest first: at most 16.
  final List<BoxNeighbour> neighbours;

  (int, int, int, int, int, BoxRadio, int, int, int, int, int, int) get _fields => (rxFromBoxes, txToBoxes, relayed,
      dropCap, dropAir, radio, txPowerQdbm, talkerCap, ttl, stackFreeMin, heapFreeMin, neighbourCount);

  @override
  bool operator ==(Object other) =>
      other is BoxMesh && other._fields == _fields && _sameList(other.neighbours, neighbours);

  @override
  int get hashCode => Object.hash(_fields, Object.hashAll(neighbours));

  @override
  String toString() => 'BoxMesh$_fields$neighbours';
}

/// BOX_STATUS: what a box reports to its phones every second.
class BoxStatus {
  const BoxStatus({
    required this.boxId,
    required this.fwVersion,
    required this.uptimeS,
    required this.setupMode,
    required this.phones,
    required this.rxFromPhones,
    required this.txToPhones,
    required this.dropDup,
    required this.dropTag,
    this.mesh,
  });

  final int boxId, fwVersion, uptimeS;

  /// True while the box runs its open setup hotspot.
  final bool setupMode;

  /// Phones the box heard from in the last 30 s.
  final int phones;

  /// Packet counters: received from and sent to phones, and dropped as duplicates or for a foreign group tag.
  final int rxFromPhones, txToPhones, dropDup, dropTag;

  /// Null from a firmware-1 box, or when the mesh fields are malformed.
  final BoxMesh? mesh;

  (int, int, int, bool, int, int, int, int, int, BoxMesh?) get _fields =>
      (boxId, fwVersion, uptimeS, setupMode, phones, rxFromPhones, txToPhones, dropDup, dropTag, mesh);

  @override
  bool operator ==(Object other) => other is BoxStatus && other._fields == _fields;

  @override
  int get hashCode => _fields.hashCode;

  @override
  String toString() => 'BoxStatus$_fields';
}

/// 30 bytes, or 62 + 5 per listed neighbour with [BoxStatus.mesh].
Uint8List encodeBoxStatus(BoxStatus s) {
  final m = s.mesh;
  final d = ByteData(m == null ? _statusSize : _meshStatusSize + 5 * m.neighbours.length)
    ..setUint8(0, _version)
    ..setUint8(1, BoxMsgType.status)
    ..setUint32(2, s.boxId)
    ..setUint16(6, s.fwVersion)
    ..setUint32(8, s.uptimeS)
    ..setUint8(12, s.setupMode ? 1 : 0)
    ..setUint8(13, s.phones)
    ..setUint32(14, s.rxFromPhones)
    ..setUint32(18, s.txToPhones)
    ..setUint32(22, s.dropDup)
    ..setUint32(26, s.dropTag);
  if (m != null) {
    d
      ..setUint32(30, m.rxFromBoxes)
      ..setUint32(34, m.txToBoxes)
      ..setUint32(38, m.relayed)
      ..setUint32(42, m.dropCap)
      ..setUint32(46, m.dropAir)
      ..setUint8(50, m.radio.index)
      ..setUint8(51, m.txPowerQdbm)
      ..setUint8(52, m.talkerCap)
      ..setUint8(53, m.ttl)
      ..setUint16(54, m.stackFreeMin)
      ..setUint32(56, m.heapFreeMin)
      ..setUint8(60, m.neighbourCount)
      ..setUint8(61, m.neighbours.length);
    _putNeighbours(d, _meshStatusSize, m.neighbours);
  }
  return d.buffer.asUint8List();
}

BoxStatus? decodeBoxStatus(Uint8List b) {
  if (b.length < _statusSize || b[0] != _version || b[1] != BoxMsgType.status) return null;
  final d = ByteData.sublistView(b);
  final fwVersion = d.getUint16(6);
  return BoxStatus(
    boxId: d.getUint32(2),
    fwVersion: fwVersion,
    uptimeS: d.getUint32(8),
    setupMode: b[12] & 1 != 0,
    phones: b[13],
    rxFromPhones: d.getUint32(14),
    txToPhones: d.getUint32(18),
    dropDup: d.getUint32(22),
    dropTag: d.getUint32(26),
    mesh: fwVersion >= 2 ? _decodeMesh(b, d) : null,
  );
}

BoxMesh? _decodeMesh(Uint8List b, ByteData d) {
  if (b.length < _meshStatusSize) return null;
  final k = b[61];
  if (k > _statusListed || b.length < _meshStatusSize + 5 * k || b[50] >= BoxRadio.values.length) return null;
  return BoxMesh(
    rxFromBoxes: d.getUint32(30),
    txToBoxes: d.getUint32(34),
    relayed: d.getUint32(38),
    dropCap: d.getUint32(42),
    dropAir: d.getUint32(46),
    radio: BoxRadio.values[b[50]],
    txPowerQdbm: b[51],
    talkerCap: b[52],
    ttl: b[53],
    stackFreeMin: d.getUint16(54),
    heapFreeMin: d.getUint32(56),
    neighbourCount: b[60],
    neighbours: _neighbours(d, _meshStatusSize, k),
  );
}

/// BOX_BEACON: what a box tells the boxes around it, in the clear, at an interval that grows with its neighbours
/// (architecture §4.8 and §5.4).
class BoxBeacon {
  const BoxBeacon({
    required this.boxId,
    required this.fwVersion,
    required this.intervalMs,
    required this.neighbourCount,
    required this.listed,
    required this.relays,
  });

  final int boxId, fwVersion;

  /// When its next beacon is due: a multiple of 100 ms, from 1000 to 10000.
  final int intervalMs;

  /// Its live neighbours.
  final int neighbourCount;

  /// The strongest of them, strongest first: at most 32.
  final List<BoxNeighbour> listed;

  /// The neighbours it names to relay for it (box IDs): at most 8.
  final List<int> relays;

  (int, int, int, int) get _fields => (boxId, fwVersion, intervalMs, neighbourCount);

  @override
  bool operator ==(Object other) =>
      other is BoxBeacon && other._fields == _fields && _sameList(other.listed, listed) && _sameList(other.relays, relays);

  @override
  int get hashCode => Object.hash(_fields, Object.hashAll(listed), Object.hashAll(relays));

  @override
  String toString() => 'BoxBeacon$_fields$listed relays $relays';
}

/// groupTag ‖ beacon: 20 bytes, plus 5 per listed neighbour and 4 per relay.
Uint8List encodeBoxBeacon(Uint8List groupTag, BoxBeacon b) {
  final relaysAt = _beaconSize + 5 * b.listed.length;
  final d = ByteData(relaysAt + 1 + 4 * b.relays.length)
    ..setUint8(groupTagSize, _version)
    ..setUint8(groupTagSize + 1, BoxMsgType.beacon)
    ..setUint32(groupTagSize + 2, b.boxId)
    ..setUint16(groupTagSize + 6, b.fwVersion)
    ..setUint8(groupTagSize + 8, b.intervalMs ~/ 100)
    ..setUint8(groupTagSize + 9, b.neighbourCount)
    ..setUint8(groupTagSize + 10, b.listed.length);
  _putNeighbours(d, _beaconSize, b.listed);
  d.setUint8(relaysAt, b.relays.length);
  for (final (i, id) in b.relays.indexed) {
    d.setUint32(relaysAt + 1 + 4 * i, id);
  }
  return d.buffer.asUint8List()..setRange(0, groupTagSize, groupTag);
}

/// Null unless [frame] is a well-formed beacon: an interval of 1–10 s, and at most 32 listed and 8 relays, all inside
/// the frame.
({Uint8List groupTag, BoxBeacon beacon})? decodeBoxBeacon(Uint8List frame) {
  if (frame.length < _beaconSize ||
      frame[groupTagSize] != _version ||
      frame[groupTagSize + 1] != BoxMsgType.beacon) {
    return null;
  }
  final tenths = frame[groupTagSize + 8], k = frame[groupTagSize + 10], relaysAt = _beaconSize + 5 * k;
  if (tenths < 10 || tenths > 100 || k > maxBeaconListed || frame.length <= relaysAt) return null;
  final r = frame[relaysAt];
  if (r > maxBeaconRelays || frame.length < relaysAt + 1 + 4 * r) return null;
  final d = ByteData.sublistView(frame);
  return (
    groupTag: frame.sublist(0, groupTagSize),
    beacon: BoxBeacon(
      boxId: d.getUint32(groupTagSize + 2),
      fwVersion: d.getUint16(groupTagSize + 6),
      intervalMs: tenths * 100,
      neighbourCount: frame[groupTagSize + 9],
      listed: _neighbours(d, _beaconSize, k),
      relays: [for (var i = 0; i < r; i++) d.getUint32(relaysAt + 1 + 4 * i)],
    ),
  );
}

void _putNeighbours(ByteData d, int at, List<BoxNeighbour> list) {
  for (final (i, n) in list.indexed) {
    d
      ..setUint32(at + 5 * i, n.boxId)
      ..setInt8(at + 5 * i + 4, n.rssi);
  }
}

List<BoxNeighbour> _neighbours(ByteData d, int at, int k) =>
    [for (var i = 0; i < k; i++) BoxNeighbour(d.getUint32(at + 5 * i), d.getInt8(at + 5 * i + 4))];

bool _sameList(List<Object> a, List<Object> b) =>
    a.length == b.length && Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);

/// The hotspot name of a configured box, e.g. `Vroo-A1B2C3`.
String boxSsid(int boxId) => 'Vroo-${_idDigits(boxId)}';

/// The open hotspot a box runs until it's set up, e.g. `Vroo-setup-A1B2C3`.
String setupSsid(int boxId) => 'Vroo-setup-${_idDigits(boxId)}';

String _idDigits(int boxId) => (boxId & 0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0');

/// Whether the box would take [p] as its WPA2 password: 8–63 printable ASCII characters, the BOX_CONFIG rule.
bool isBoxPassword(String p) => p.length >= 8 && p.length <= 63 && p.codeUnits.every((c) => c >= 0x20 && c <= 0x7E);

/// A new hotspot password such as `abcd-efgh-jkmn-pqrs`, without look-alike characters.
/// Pass `Random.secure()` everywhere except tests.
String newBoxPassword(Random r) => [
      for (var g = 0; g < 4; g++)
        String.fromCharCodes([for (var i = 0; i < 4; i++) _passwordChars.codeUnitAt(r.nextInt(_passwordChars.length))]),
    ].join('-');

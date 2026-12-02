// SPDX-License-Identifier: GPL-3.0-or-later
//
// A simulated ride: a box and a phone at each place, one rider each, over one shared channel (architecture §4.10).
// Boxes relay by sender-chosen relays (§4.8).
// Talkers talk without pause (the worst case); every phone sends heartbeats, and echoes the 1st and every
// echoEvery-th heartbeat it hears from each rider; every box beacons. Each box hands every packet it lets through to its phone.
import 'dart:math';
import 'dart:typed_data';

import 'package:vroo_protocol/vroo_protocol.dart';

import 'channel.dart';
import 'report.dart';
import 'sim_box.dart';

enum Layout {
  /// Everyone hears everyone.
  bunched,

  /// A line: each box hears the boxes within hearRange places of it.
  convoy,
}

class Scenario {
  Scenario({
    required this.boxes,
    this.layout = Layout.bunched,
    this.hearRange = 2,
    this.radio = BoxRadio.lr500,
    this.talkers = 4,
    this.seconds = 20,
    this.seed = 1,
    this.baseLoss = 0.02,
    this.warmupMs = 3000,
    this.idealChannel = false,
  });

  /// Talkers are boxes 0 to talkers − 1 (box 0 is the front of a convoy). They start after [warmupMs], once beacons
  /// have filled the neighbour tables, and only frames sent in the [seconds] after it are measured.
  final int boxes, hearRange, talkers, seconds, seed, warmupMs;
  final Layout layout;
  final BoxRadio radio;

  /// The chance a receiver loses a frame that nothing collided with.
  final double baseLoss;

  /// No collisions and no loss, with airtime still counted: for tests of the rules, not for the sweep.
  final bool idealChannel;
}

/// Packet sizes on the air, envelope included.
const voiceBytes = 83, beatBytes = 60, echoBytes = 47;

/// A voice frame counts for a listener when its phone gets it this soon after it was sent.
const onTimeUs = 300000;

Report runScenario(Scenario s) => _Run(s).run();

/// A phone's packet on its way up to its box.
class _Up {
  _Up(this.packet);
  final SimPacket packet;
}

/// A packet a box hands to its phone, with the ttl it arrived with.
class _Down {
  _Down(this.packet, this.ttl);
  final SimPacket packet;
  final int ttl;
}

/// A packet on the air between boxes.
class _Air {
  _Air(this.packet, this.ttl);
  final SimPacket packet;
  final int ttl;
}

class _Run {
  _Run(this.s)
      : random = Random(s.seed),
        windowStart = s.warmupMs * 1000,
        windowEnd = s.warmupMs * 1000 + s.seconds * 1000000,
        boxes = [for (var i = 0; i < s.boxes; i++) SimBox(0x100000 + i)],
        _seq = List.filled(s.boxes, 0),
        _beatsHeard = [for (var i = 0; i < s.boxes; i++) <int, int>{}],
        _sentFrames = List.filled(s.boxes, 0),
        _onTime = List.filled(s.boxes, 0),
        _channelUse = List.filled(s.boxes, 0),
        _rssiTable = Int8List(s.layout == Layout.bunched ? s.boxes * s.boxes : 0) {
    final n = s.boxes;
    bool hears(int a, int b) => a != b && (s.layout == Layout.bunched || (a - b).abs() <= s.hearRange);
    bool near(int a, int b) => a != b && (s.layout == Layout.bunched || (a - b).abs() <= 2 * s.hearRange);
    _reach = [for (var a = 0; a < n; a++) [for (var b = 0; b < n; b++) if (hears(a, b)) b]];
    for (var a = 0; a < _rssiTable.length ~/ max(n, 1); a++) {
      for (var b = a + 1; b < n; b++) {
        _rssiTable[a * n + b] = _rssiTable[b * n + a] = -40 - random.nextInt(41);
      }
    }
    channel = Channel(
      events: events,
      random: random,
      reach: _reach,
      near: [for (var a = 0; a < n; a++) [for (var b = 0; b < n; b++) if (near(a, b)) b]],
      hears: hears,
      ideal: s.idealChannel,
      baseLoss: s.baseLoss,
      queueCap: 32,
      onStart: _started,
      onReceive: _received,
    );
  }

  final Scenario s;
  final Random random;
  final int windowStart, windowEnd;
  final events = EventQueue();
  final List<SimBox> boxes;
  late final Channel channel;
  late final List<List<int>> _reach;
  final Int8List _rssiTable;

  final List<int> _seq; // each phone's packet counter
  final List<Map<int, int>> _beatsHeard; // each phone's heartbeats heard, by rider

  final List<int> _sentFrames, _onTime, _channelUse;
  final _onTimeByHops = <int, int>{};
  final _delaysMs = <int, List<int>>{};
  final _cost = List.filled(Use.values.length, 0);
  var _relays = 0;

  Report run() {
    final beatUs = scaledIntervalMs(s.boxes) * 1000;
    for (var i = 0; i < s.boxes; i++) {
      events.at(random.nextInt(1000000), () => _beacon(i));
      events.at(random.nextInt(beatUs), () => _beat(i, beatUs));
    }
    for (var t = 0; t < min(s.talkers, s.boxes); t++) {
      events.at(windowStart + random.nextInt(20000), () => _talk(t));
    }
    events.runUntil(windowEnd + onTimeUs + 50000);
    return _report();
  }

  int get _nowMs => events.now ~/ 1000;

  int _rssi(int a, int b) =>
      s.layout == Layout.bunched ? _rssiTable[a * s.boxes + b] : -40 - 10 * (a - b).abs();

  int _hopsApart(int a, int b) =>
      s.layout == Layout.bunched ? 1 : ((a - b).abs() + s.hearRange - 1) ~/ s.hearRange;

  void _beacon(int at) {
    final b = boxes[at].beacon(_nowMs);
    channel.send(at, Frame.air(Use.beacon, 19 + 5 * b.listed.length + 1 + 4 * b.relays.length, s.radio, b));
    final jittered = (b.intervalMs * 1000 * (0.9 + 0.2 * random.nextDouble())).round();
    events.at(events.now + jittered, () => _beacon(at));
  }

  void _beat(int at, int beatUs) {
    _phoneSends(at, PacketType.beat);
    events.at(events.now + beatUs, () => _beat(at, beatUs));
  }

  void _talk(int at) {
    if (events.now >= windowEnd) return;
    _phoneSends(at, PacketType.voice);
    events.at(events.now + 20000, () => _talk(at));
  }

  void _phoneSends(int at, int type) {
    final measured = type == PacketType.voice && events.now >= windowStart && events.now < windowEnd;
    if (measured) _sentFrames[at]++;
    channel.send(at, Frame.phone(_Up(SimPacket(type, at + 1, _seq[at]++, events.now, measured: measured))));
  }

  void _started(Tx tx) {
    final f = tx.frame;
    if (f.use == Use.relay && (f.payload as _Air).packet.measured) _relays++;
    if (tx.start < windowStart || tx.start >= windowEnd) return;
    _cost[f.use.index] += f.costUs;
    _channelUse[tx.at] += f.costUs;
    for (final p in _reach[tx.at]) {
      _channelUse[p] += f.costUs;
    }
  }

  void _received(Tx tx, int at) {
    final box = boxes[at];
    switch (tx.frame.payload) {
      case _Up(:final packet): // the phone's packet reaches its box, which sends it on with ttl 16
        if (box.hear(packet, _nowMs, own: true) == Heard.fresh) {
          channel.send(at, Frame.air(_useOf(packet), _bytesOf(packet), s.radio, _Air(packet, originTtl)));
        }
      case _Down(:final packet, :final ttl):
        _phoneHears(at, packet, ttl);
      case _Air(:final packet, :final ttl):
        final from = boxes[tx.at].boxId;
        box.heardFrom(from, _nowMs);
        final heard = box.hear(packet, _nowMs);
        if (heard == Heard.capped) return;
        if (heard == Heard.fresh) channel.send(at, Frame.phone(_Down(packet, ttl))); // phones get the first copy only
        if (box.relay(packet, ttl, from, _nowMs)) {
          channel.send(at, Frame.air(Use.relay, _bytesOf(packet), s.radio, _Air(packet, ttl - 1)));
        }
      case BoxBeacon b:
        box.heardBeacon(b, _rssi(at, tx.at), _nowMs);
    }
  }

  void _phoneHears(int at, SimPacket p, int ttl) {
    if (p.type == PacketType.voice && p.measured) {
      final delayUs = events.now - p.sentUs;
      (_delaysMs[originTtl + 1 - ttl] ??= []).add(delayUs ~/ 1000);
      if (delayUs <= onTimeUs) {
        _onTime[at]++;
        final hops = _hopsApart(p.src - 1, at);
        _onTimeByHops[hops] = (_onTimeByHops[hops] ?? 0) + 1;
      }
    } else if (p.type == PacketType.beat) {
      final heard = _beatsHeard[at][p.src] = (_beatsHeard[at][p.src] ?? 0) + 1;
      if (heard % echoEvery(s.boxes) == 1) _phoneSends(at, PacketType.echo); // as GroupLink does
    }
  }

  static Use _useOf(SimPacket p) => switch (p.type) {
        PacketType.beat => Use.beat,
        PacketType.echo => Use.echo,
        _ => Use.voice,
      };

  static int _bytesOf(SimPacket p) => switch (p.type) {
        PacketType.beat => beatBytes,
        PacketType.echo => echoBytes,
        _ => voiceBytes,
      };

  Report _report() {
    final total = _sentFrames.fold(0, (a, b) => a + b);
    var chances = 0, onTime = 0;
    var worst = 1.0;
    final chancesByHops = <int, int>{};
    for (var l = 0; l < s.boxes; l++) {
      final possible = total - _sentFrames[l];
      if (possible == 0) continue;
      chances += possible;
      onTime += _onTime[l];
      worst = min(worst, _onTime[l] / possible);
      for (var t = 0; t < s.boxes; t++) {
        if (t != l && _sentFrames[t] > 0) {
          final hops = _hopsApart(t, l);
          chancesByHops[hops] = (chancesByHops[hops] ?? 0) + _sentFrames[t];
        }
      }
    }
    final allCost = _cost.fold(0, (a, b) => a + b);
    int pick(List<int> sorted, double q) => sorted[(q * (sorted.length - 1)).round()];
    return Report(
      scenario: s,
      voiceDelivery: chances == 0 ? 0 : onTime / chances,
      worstDelivery: chances == 0 ? 0 : worst,
      relaysPerFrame: total == 0 ? 0 : _relays / total,
      busiestChannelUse: _channelUse.fold(0, max) / (windowEnd - windowStart),
      delayMsByHops: {
        for (final hops in _delaysMs.keys.toList()..sort())
          hops: () {
            final d = _delaysMs[hops]!..sort();
            return (p50: pick(d, 0.5), p95: pick(d, 0.95));
          }(),
      },
      deliveryByHops: {
        for (final hops in chancesByHops.keys.toList()..sort()) hops: (_onTimeByHops[hops] ?? 0) / chancesByHops[hops]!,
      },
      airtimeShare: {for (final u in Use.values) u.name: allCost == 0 ? 0 : _cost[u.index] / allCost},
      capDrops: boxes.fold(0, (n, b) => n + b.capDrops),
    );
  }
}

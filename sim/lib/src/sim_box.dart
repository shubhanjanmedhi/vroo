// SPDX-License-Identifier: GPL-3.0-or-later
//
// One simulated box. It runs vroo_protocol's rules in vw_mesh_from_*'s order: the group tag (always this group's in a
// simulation), dedupe, the talker cap, then the relay rule, from neighbour sets built from the beacons it hears.
import 'package:vroo_protocol/vroo_protocol.dart';

/// A sealed packet as boxes see it: its plain header fields, and when its phone sent it.
class SimPacket {
  SimPacket(this.type, this.src, this.seq, this.sentUs, {this.measured = false});

  /// A [PacketType], the sender's rider ID, and its packet counter (one session per rider).
  final int type, src, seq;
  final int sentUs;

  /// A voice frame sent inside the measured window.
  final bool measured;
}

class _Neighbour {
  _Neighbour(this.heardMs, this.expiryMs, this.rssi, this.listed);

  final int heardMs, expiryMs, rssi;
  final Set<int> listed;

  bool liveAt(int nowMs) => nowMs - heardMs <= expiryMs;
}

class SimBox {
  SimBox(this.boxId, {int talkerCap = 4}) : _cap = TalkerCap(n: talkerCap);

  final int boxId;
  final _dedupe = Dedupe();
  final TalkerCap _cap;
  final _neighbours = <int, _Neighbour>{};

  /// Voice dropped at the talker cap.
  int capDrops = 0;

  /// Whether a packet from this box's phone or from the air goes on: new (dedupe), and inside the talker cap if it's
  /// VOICE or FILL.
  bool admit(SimPacket p, int nowMs) {
    if (!_dedupe.firstTime(p.src, p.src, p.seq, nowMs)) return false;
    if ((p.type == PacketType.voice || p.type == PacketType.fill) && !_cap.admit(p.src, nowMs)) {
      capDrops++;
      return false;
    }
    return true;
  }

  /// The relay rule, for a new packet with [ttl] heard from box [from].
  bool relays(int ttl, int from, int nowMs) {
    if (ttl <= 1) return false;
    final sender = _neighbours[from];
    final known = sender != null && sender.liveAt(nowMs);
    return shouldRelay(
      ttl: ttl,
      mine: {for (final MapEntry(:key, :value) in _neighbours.entries) if (value.liveAt(nowMs)) key},
      from: known ? from : null,
      theirs: known ? sender.listed : null,
    );
  }

  void heardBeacon(BoxBeacon b, int rssi, int nowMs) => _neighbours[b.boxId] =
      _Neighbour(nowMs, neighbourExpiryMs(b.intervalMs), rssi, {for (final n in b.listed) n.boxId});

  /// This box's beacon now: its live neighbours, the 16 strongest listed, at the interval their count sets.
  BoxBeacon beacon(int nowMs) {
    final live = [
      for (final MapEntry(:key, :value) in _neighbours.entries)
        if (value.liveAt(nowMs)) BoxNeighbour(key, value.rssi),
    ]..sort((a, b) => b.rssi.compareTo(a.rssi));
    return BoxBeacon(
      boxId: boxId,
      fwVersion: 2,
      intervalMs: scaledIntervalMs(live.length),
      neighbourCount: live.length,
      listed: live.take(16).toList(),
    );
  }
}

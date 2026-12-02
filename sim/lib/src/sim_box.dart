// SPDX-License-Identifier: GPL-3.0-or-later
//
// One simulated box. It runs vroo_protocol's rules in vw_mesh_from_*'s order: the group tag (always this group's in a
// simulation), dedupe, the talker cap, then sender-chosen relays (chooseRelays, shouldRelay), from what the beacons
// it hears list and name. Any frame keeps a neighbour live.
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

/// What a box makes of a packet: new, a copy of one it has seen, or new but dropped at the talker cap.
enum Heard { fresh, duplicate, capped }

class _Neighbour {
  _Neighbour(this.heardMs, this.expiryMs, this.rssi, this.listed, this.relays);

  int heardMs;
  final int expiryMs, rssi;

  /// What its last beacon listed, and the relays it named.
  final Set<int> listed, relays;

  bool liveAt(int nowMs) => nowMs - heardMs <= expiryMs;
}

/// A packet seen in the dedupe window, and whether this box has relayed it (or never will: the cap dropped it).
class _Seen {
  _Seen(this.atMs);

  final int atMs;
  bool relayed = false;
}

class SimBox {
  SimBox(this.boxId, {int talkerCap = 4}) : _cap = TalkerCap(n: talkerCap);

  final int boxId;
  final TalkerCap _cap;
  final _neighbours = <int, _Neighbour>{};
  final _seen = <(int, int), _Seen>{};
  int _purgedMs = 0;

  /// Voice dropped at the talker cap.
  int capDrops = 0;

  /// Dedupe, then the talker cap for VOICE and FILL. [own] marks a packet from this box's phone, which goes out from
  /// this box at once and is never relayed again.
  Heard hear(SimPacket p, int nowMs, {bool own = false}) {
    if (nowMs - _purgedMs > 1000) {
      _seen.removeWhere((_, s) => nowMs - s.atMs > dedupeWindowMs);
      _purgedMs = nowMs;
    }
    final key = (p.src, p.seq);
    if (_seen.containsKey(key)) return Heard.duplicate;
    final seen = _seen[key] = _Seen(nowMs)..relayed = own;
    if ((p.type == PacketType.voice || p.type == PacketType.fill) && !_cap.admit(p.src, nowMs)) {
      capDrops++;
      seen.relayed = true;
      return Heard.capped;
    }
    return Heard.fresh;
  }

  /// Whether to relay [p], heard with [ttl] from box [from]: only for a live sender whose last beacon named this box,
  /// and only once, whichever copy that comes on. Marks it relayed.
  bool relay(SimPacket p, int ttl, int from, int nowMs) {
    final seen = _seen[(p.src, p.seq)];
    final sender = _neighbours[from];
    final named = sender != null && sender.liveAt(nowMs) ? sender.relays : null;
    if (seen == null || seen.relayed || !shouldRelay(ttl: ttl, self: boxId, named: named)) return false;
    seen.relayed = true;
    return true;
  }

  /// Any frame from a live neighbour keeps it live. An expired one comes back only with a beacon.
  void heardFrom(int from, int nowMs) {
    final n = _neighbours[from];
    if (n != null && n.liveAt(nowMs)) n.heardMs = nowMs;
  }

  /// Takes a beacon into its sender's entry. A box keeps at most [maxNeighbours], as vw_mesh does: a new one takes an
  /// expired entry, else the one heard longest ago.
  void heardBeacon(BoxBeacon b, int rssi, int nowMs) {
    if (!_neighbours.containsKey(b.boxId) && _neighbours.length >= maxNeighbours) {
      _neighbours.removeWhere((_, n) => !n.liveAt(nowMs));
      if (_neighbours.length >= maxNeighbours) {
        _neighbours.remove(_neighbours.entries.reduce((a, c) => c.value.heardMs < a.value.heardMs ? c : a).key);
      }
    }
    _neighbours[b.boxId] =
        _Neighbour(nowMs, neighbourExpiryMs(b.intervalMs), rssi, {for (final n in b.listed) n.boxId}, b.relays.toSet());
  }

  /// This box's beacon now: its live neighbours, the 32 strongest listed, the relays it chooses, at the interval
  /// their count sets.
  BoxBeacon beacon(int nowMs) {
    final live = {
      for (final MapEntry(:key, :value) in _neighbours.entries)
        if (value.liveAt(nowMs)) key: value,
    };
    final strongest = live.entries.toList()
      ..sort((a, b) => switch (b.value.rssi.compareTo(a.value.rssi)) { 0 => a.key.compareTo(b.key), final c => c });
    return BoxBeacon(
      boxId: boxId,
      fwVersion: 2,
      intervalMs: scaledIntervalMs(live.length),
      neighbourCount: live.length,
      listed: [for (final e in strongest.take(maxBeaconListed)) BoxNeighbour(e.key, e.value.rssi)],
      relays: chooseRelays(self: boxId, neighbours: {
        for (final MapEntry(:key, :value) in live.entries) key: (rssi: value.rssi, listed: value.listed),
      }).toList(),
    );
  }
}

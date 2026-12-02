// SPDX-License-Identifier: GPL-3.0-or-later
//
// The box mesh's rules (architecture §4.8 and §5.4). The firmware's vroo_wire mirrors them in C, and the mesh
// simulator runs these. The talker cap they share with the relay server is TalkerCap, in relay_rules.dart.
import 'dart:math';

import 'box_messages.dart';

/// The neighbours a box keeps (vw_mesh's table).
const maxNeighbours = 64;

/// The neighbours a box names in its beacon to relay for it (architecture §4.8): the fewest that reach every box two
/// hops away, twice where two can, and never more than 8. [neighbours] holds each live neighbour's signal and the
/// box IDs its last beacon listed. A box keeping [maxNeighbours] names nobody: it may have forgotten some of the boxes
/// it hears, and would take them for boxes two hops away. In a group that dense, everyone hears everyone anyway.
Set<int> chooseRelays({required int self, required Map<int, ({int rssi, Set<int> listed})> neighbours}) {
  if (neighbours.length >= maxNeighbours) return {};
  final listedBy = <int, int>{}; // two-hop box → how many neighbours list it
  for (final n in neighbours.values) {
    for (final t in n.listed) {
      if (t != self && !neighbours.containsKey(t)) listedBy[t] = (listedBy[t] ?? 0) + 1;
    }
  }
  final need = {for (final MapEntry(key: t, value: by) in listedBy.entries) t: min(2, by)};
  // Every choice goes to the stronger signal, then the lower box ID.
  final order = neighbours.keys.toList()
    ..sort((a, b) => switch (neighbours[b]!.rssi.compareTo(neighbours[a]!.rssi)) { 0 => a.compareTo(b), final c => c });
  final chosen = <int>{};
  void take(int id) {
    chosen.add(id);
    for (final t in neighbours[id]!.listed) {
      if ((need[t] ?? 0) > 0) need[t] = need[t]! - 1;
    }
  }

  // First, each neighbour that is the only one to list some two-hop box.
  for (final id in order) {
    if (chosen.length == maxBeaconRelays) return chosen;
    if (neighbours[id]!.listed.any((t) => listedBy[t] == 1)) take(id);
  }
  // Then, over and over, the neighbour listing the most two-hop boxes still in need.
  while (chosen.length < maxBeaconRelays) {
    int? best;
    var most = 0;
    for (final id in order) {
      if (chosen.contains(id)) continue;
      final helps = neighbours[id]!.listed.where((t) => (need[t] ?? 0) > 0).length;
      if (helps > most) {
        best = id;
        most = helps;
      }
    }
    if (best == null) break;
    take(best);
  }
  return chosen;
}

/// Whether a box relays a packet with [ttl] that it heard from a neighbour whose last beacon named [named] as its
/// relays: only for a sender that named this box, and only while the ttl it heard is above 1. [named] is null for a
/// sender whose beacon this box hasn't heard, which it never relays for.
bool shouldRelay({required int ttl, required int self, required Set<int>? named}) =>
    ttl > 1 && (named?.contains(self) ?? false);

/// A timer that slows as a group grows: [count] × 100 ms, from 1 s up to 10 s. For box beacons, [count] is the live
/// neighbours; for heartbeats, the riders.
int scaledIntervalMs(int count) => min(max(count * 100, 1000), 10000);

/// A phone echoes the 1st and every [echoEvery]th heartbeat it hears from each rider (architecture §5.4): every 5th
/// up to 10 riders, then 5 × ⌈riders ÷ 10⌉, so a big group's echoes don't grow with the square of its size.
int echoEvery(int riders) => 5 * max(1, (riders / 10).ceil());

/// How long a neighbour box stays live after its last beacon, which stated [statedIntervalMs].
int neighbourExpiryMs(int statedIntervalMs) => 3 * statedIntervalMs + 500;

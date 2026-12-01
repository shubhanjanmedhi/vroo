// SPDX-License-Identifier: GPL-3.0-or-later
//
// The box mesh's rules (architecture §4.8 and §5.4). The firmware's vroo_wire mirrors them in C, and the mesh
// simulator runs these. The talker cap they share with the relay server is TalkerCap, in relay_rules.dart.
import 'dart:math';

/// Whether a box relays a new packet it heard from box [from]: only while the [ttl] it heard is above 1, and only if
/// one of its own live neighbours [mine], other than [from], is missing from [theirs], the neighbours [from]'s last
/// beacon listed. A sender whose beacon hasn't been heard (null) is always relayed for.
bool shouldRelay({required int ttl, required Set<int> mine, required int? from, required Set<int>? theirs}) =>
    ttl > 1 && (from == null || theirs == null || mine.any((n) => n != from && !theirs.contains(n)));

/// A timer that slows as a group grows: [count] × 100 ms, from 1 s up to 10 s. For box beacons, [count] is the live
/// neighbours; for heartbeats, the riders.
int scaledIntervalMs(int count) => min(max(count * 100, 1000), 10000);

/// How long a neighbour box stays live after its last beacon, which stated [statedIntervalMs].
int neighbourExpiryMs(int statedIntervalMs) => 3 * statedIntervalMs + 500;

// SPDX-License-Identifier: GPL-3.0-or-later
//
// One shared Wi-Fi channel (architecture §4.10): events in µs, carrier sense with random backoff, collisions and
// random loss. Events run in (time, order added) order and draw from one seeded Random, so a run repeats exactly.
import 'dart:math';

import 'package:vroo_protocol/vroo_protocol.dart';

import 'airtime.dart';

/// What a transmission carries, for the airtime shares.
enum Use { voice, relay, beat, echo, beacon, phone }

/// One frame to send. An air frame is an ESP-NOW broadcast, heard by every box in reach; a phone frame passes between
/// a box and its own phone.
class Frame {
  Frame.air(this.use, int bytes, BoxRadio radio, this.payload)
      : air = true,
        airUs = onAirUs(bytes, radio),
        costUs = airtimeUs(bytes, radio);

  Frame.phone(this.payload)
      : use = Use.phone,
        air = false,
        airUs = apOnAirUs,
        costUs = apFrameUs;

  final Use use;
  final bool air;

  /// Its time on the air, and its cost to the channel with contention included.
  final int airUs, costUs;

  final Object payload;
}

/// A frame on the air from place [at], from [start] to [end] µs.
class Tx {
  Tx(this.at, this.start, this.end, this.frame);

  final int at, start, end;
  final Frame frame;
}

class EventQueue {
  final _heap = <_Event>[];
  int _added = 0;

  /// The current time in µs.
  int now = 0;

  void at(int timeUs, void Function() run) {
    _heap.add(_Event(timeUs, _added++, run));
    for (var i = _heap.length - 1; i > 0;) {
      final parent = (i - 1) >> 1;
      if (!_heap[i].before(_heap[parent])) break;
      _swap(i, parent);
      i = parent;
    }
  }

  /// Runs every event due by [endUs], in order.
  void runUntil(int endUs) {
    while (_heap.isNotEmpty && _heap.first.time <= endUs) {
      final next = _heap.first, last = _heap.removeLast();
      if (_heap.isNotEmpty) {
        _heap[0] = last;
        for (var i = 0;;) {
          final l = 2 * i + 1, r = l + 1;
          var m = i;
          if (l < _heap.length && _heap[l].before(_heap[m])) m = l;
          if (r < _heap.length && _heap[r].before(_heap[m])) m = r;
          if (m == i) break;
          _swap(i, m);
          i = m;
        }
      }
      now = next.time;
      next.run();
    }
    now = endUs;
  }

  void _swap(int a, int b) {
    final t = _heap[a];
    _heap[a] = _heap[b];
    _heap[b] = t;
  }
}

class _Event {
  _Event(this.time, this.order, this.run);

  final int time, order;
  final void Function() run;

  bool before(_Event o) => time < o.time || time == o.time && order < o.order;
}

/// The channel shared by every place (a box and its phone). Each place sends one frame at a time, from a queue.
class Channel {
  Channel({
    required this.events,
    required this.random,
    required this.reach,
    required this.near,
    required this.hears,
    required this.ideal,
    required this.baseLoss,
    required this.queueCap,
    required this.onStart,
    required this.onReceive,
  })  : _queues = [for (final _ in reach) <Frame>[]],
        _sending = List.filled(reach.length, false),
        _sent = [for (final _ in reach) <Tx>[]];

  final EventQueue events;
  final Random random;

  /// The places each place hears, itself excluded, in order; [near] adds the places they hear, for collisions.
  final List<List<int>> reach, near;
  final bool Function(int a, int b) hears;

  /// No collisions and no loss, with airtime still counted: for tests of the rules.
  final bool ideal;
  final double baseLoss;

  /// Frames a place holds before it drops new ones, like ESP-NOW's full send buffer.
  final int queueCap;

  final void Function(Tx tx) onStart;
  final void Function(Tx tx, int at) onReceive;

  final List<List<Frame>> _queues;
  final List<bool> _sending; // contending or on the air
  final List<List<Tx>> _sent; // each place's recent transmissions, oldest first

  /// Queues [f] at place [at]. False, and nothing sent, when its queue is full.
  bool send(int at, Frame f) {
    if (_queues[at].length >= queueCap) return false;
    _queues[at].add(f);
    if (!_sending[at]) {
      _sending[at] = true;
      _contend(at);
    }
    return true;
  }

  // Waits until the channel sounds idle at [at], then backs off at random: 50 µs plus 0–620 µs for ESP-NOW, and
  // 802.11n's shorter 28 µs plus 0–135 µs for a phone frame.
  void _contend(int at) {
    final busy = _busyUntil(at);
    if (busy > events.now) {
      events.at(busy, () => _contend(at));
      return;
    }
    final backoff = _queues[at].first.air ? 50 + random.nextInt(621) : 28 + random.nextInt(136);
    events.at(events.now + backoff, () => _attempt(at));
  }

  void _attempt(int at) {
    final busy = _busyUntil(at);
    if (busy > events.now) {
      events.at(busy, () => _contend(at));
      return;
    }
    final f = _queues[at].removeAt(0);
    final tx = Tx(at, events.now, events.now + f.airUs, f);
    _sent[at].add(tx);
    onStart(tx);
    events.at(tx.end, () => _end(tx));
  }

  // When the transmissions [at] can sense end. One that started under 20 µs ago can't be sensed yet.
  int _busyUntil(int at) {
    final now = events.now;
    var until = 0;
    for (final p in reach[at]) {
      final sent = _sent[p];
      if (sent.isEmpty) continue;
      final last = sent.last; // a place sends one frame at a time, so only its last can still be on the air
      if (last.start <= now - 20 && last.end > now && last.end > until) until = last.end;
    }
    return until;
  }

  void _end(Tx tx) {
    if (!tx.frame.air) {
      onReceive(tx, tx.at); // between a box and its phone: Wi-Fi retries, whose airtime is in apFrameUs
    } else {
      final clash = ideal ? const <Tx>[] : _overlapping(tx);
      for (final r in reach[tx.at]) {
        // Lost to a transmission the receiver hears (its own included: it can't hear while it sends), or by chance.
        if (!ideal && (clash.any((o) => o.at == r || hears(r, o.at)) || random.nextDouble() < baseLoss)) continue;
        onReceive(tx, r);
      }
    }
    final sent = _sent[tx.at];
    while (sent.isNotEmpty && sent.first.end < events.now - 10000) {
      sent.removeAt(0);
    }
    if (_queues[tx.at].isEmpty) {
      _sending[tx.at] = false;
    } else {
      _contend(tx.at);
    }
  }

  List<Tx> _overlapping(Tx tx) => [
        for (final p in near[tx.at])
          for (final o in _sent[p].reversed.takeWhile((o) => o.end > tx.start))
            if (o.start < tx.end) o,
      ];
}

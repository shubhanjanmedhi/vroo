// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:test/test.dart';
import 'package:vroo_protocol/vroo_protocol.dart';

void main() {
  /// A neighbour heard at [rssi] whose last beacon listed [listed].
  ({int rssi, Set<int> listed}) nb(Set<int> listed, [int rssi = -60]) => (rssi: rssi, listed: listed);

  test('a bunch names no relays, however big', () {
    // 40 boxes that all hear each other, each listing 32 of the other 40 (this box, 0, among them).
    final neighbours = {
      for (var id = 1; id <= 40; id++) id: nb({for (var j = 1; j <= 32; j++) (id + j) % 41}),
    };
    expect(chooseRelays(self: 0, neighbours: neighbours), isEmpty);
  });
  test('down a line with one place either side, both neighbours are named',
      () => expect(chooseRelays(self: 5, neighbours: {4: nb({3, 5}), 6: nb({5, 7})}), {4, 6}));
  test('down a line with two places either side, all four neighbours are named', () {
    final neighbours = {
      8: nb({6, 7, 9, 10}),
      9: nb({7, 8, 10, 11}),
      11: nb({9, 10, 12, 13}),
      12: nb({10, 11, 13, 14}),
    };
    expect(chooseRelays(self: 10, neighbours: neighbours), {8, 9, 11, 12});
  });
  test('a far box listed by three neighbours gets two of them', () {
    final neighbours = {1: nb({0, 9}, -50), 2: nb({0, 9}, -60), 3: nb({0, 9}, -70)};
    expect(chooseRelays(self: 0, neighbours: neighbours), {1, 2}); // the two strongest
  });
  test('at most 8 relays are named', () {
    final neighbours = {for (var i = 1; i <= 12; i++) i: nb({0, 100 + i})}; // each alone reaches its far box
    expect(chooseRelays(self: 0, neighbours: neighbours), {for (var i = 1; i <= 8; i++) i}); // lower IDs on a tie
  });
  test('a box keeping 64 neighbours names nobody: some it hears may be ones it forgot', () {
    final neighbours = {for (var i = 1; i <= maxNeighbours; i++) i: nb({0, 1000 + i})}; // each alone reaches a far box
    expect(chooseRelays(self: 0, neighbours: neighbours), isEmpty);
    neighbours.remove(1);
    expect(chooseRelays(self: 0, neighbours: neighbours), hasLength(8)); // 63: chosen as usual
  });
  test('only a sender that named this box gets a relay', () {
    expect(shouldRelay(ttl: 16, self: 5, named: {5, 7}), isTrue);
    expect(shouldRelay(ttl: 16, self: 5, named: {7}), isFalse);
    expect(shouldRelay(ttl: 16, self: 5, named: null), isFalse); // a sender whose beacon isn't heard
    expect(shouldRelay(ttl: 1, self: 5, named: {5}), isFalse);
  });
  test('echoes thin out as the group grows',
      () => expect([1, 10, 11, 20, 21, 100].map(echoEvery), [5, 5, 10, 10, 15, 50]));
  test('timers scale with the count', () {
    expect([0, 10, 11, 25, 100, 500].map(scaledIntervalMs), [1000, 1000, 1100, 2500, 10000, 10000]);
    expect(neighbourExpiryMs(1000), 3500);
  });
}

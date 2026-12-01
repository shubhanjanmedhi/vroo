// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:test/test.dart';
import 'package:vroo_protocol/vroo_protocol.dart';

void main() {
  test('a bunched group: nobody relays', () => expect(shouldRelay(ttl: 16, mine: {2, 3}, from: 1, theirs: {2, 3}), isFalse));
  test('down a line: the middle box relays', () => expect(shouldRelay(ttl: 16, mine: {1, 3}, from: 1, theirs: {2}), isTrue));
  test('a sender whose beacon has not been heard is relayed for',
      () => expect(shouldRelay(ttl: 16, mine: {1}, from: null, theirs: null), isTrue));
  test('ttl 1 is never relayed', () => expect(shouldRelay(ttl: 1, mine: {1, 3}, from: 1, theirs: {2}), isFalse));
  test('the sender itself does not count as a new neighbour',
      () => expect(shouldRelay(ttl: 16, mine: {1}, from: 1, theirs: {}), isFalse));
  test('timers scale with the count', () {
    expect([0, 10, 11, 25, 100, 500].map(scaledIntervalMs), [1000, 1000, 1100, 2500, 10000, 10000]);
    expect(neighbourExpiryMs(1000), 3500);
  });
}

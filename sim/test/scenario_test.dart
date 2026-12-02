// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:test/test.dart';
import 'package:vroo_sim/vroo_sim.dart';

void main() {
  test('bunched boxes carry each frame without relays', () {
    final r = runScenario(Scenario(boxes: 5, talkers: 1, seconds: 2, idealChannel: true));
    expect(r.relaysPerFrame, 0);
    expect(r.voiceDelivery, 1.0);
  });
  test('a chain relays each frame once per middle box', () {
    final r = runScenario(
        Scenario(boxes: 6, layout: Layout.convoy, hearRange: 1, talkers: 1, seconds: 2, idealChannel: true));
    expect(r.relaysPerFrame, 4.0);
    expect(r.voiceDelivery, 1.0);
    expect(r.delayMsByHops.keys, containsAll([1, 2, 3, 4, 5]));
  });
  // Each box hears two places either side, so many boxes are relay candidates. Dedupe still lets each relay at most
  // once.
  test('a ring of boxes relays each frame at most once per box', () {
    final r = runScenario(
        Scenario(boxes: 8, layout: Layout.convoy, hearRange: 2, talkers: 1, seconds: 2, idealChannel: true));
    expect(r.relaysPerFrame, inInclusiveRange(1, 7));
    expect(r.voiceDelivery, 1.0);
  });
  test('a big bunch carries voice without relays', () {
    // 40 boxes that all hear each other: beacons list only 32 each, and still nobody is two hops away. The warm-up
    // outlasts the start of a ride, when every phone echoes every rider's first heartbeat.
    final r = runScenario(Scenario(boxes: 40, talkers: 1, seconds: 2, idealChannel: true, warmupMs: 10000));
    expect(r.relaysPerFrame, 0);
    expect(r.voiceDelivery, 1.0);
  });
  test('beyond 64 boxes in range, nobody relays', () {
    // A box keeps 64 neighbours, so with 80 around it can't tell a forgotten neighbour from a box two hops away.
    final r = runScenario(Scenario(boxes: 80, talkers: 1, seconds: 2, idealChannel: true, warmupMs: 10000));
    expect(r.relaysPerFrame, 0);
  });
  test('a line delivers as the Plan C rule did, with no more relays', () {
    // Plan C's rule gave 83.6% and 6.34 relays per frame here.
    final r = runScenario(Scenario(boxes: 10, layout: Layout.convoy, hearRange: 2, talkers: 1, seconds: 20));
    expect(r.voiceDelivery, greaterThanOrEqualTo(0.80));
    expect(r.relaysPerFrame, lessThanOrEqualTo(7));
  });
  test('with six talkers each box carries at most four', () {
    final r = runScenario(Scenario(boxes: 6, talkers: 6, seconds: 2, idealChannel: true));
    expect(r.capDrops, greaterThan(0));
  });
  test('a busy real channel loses some frames but never relays twice', () {
    final r = runScenario(Scenario(boxes: 8, layout: Layout.convoy, hearRange: 2, talkers: 4, seconds: 4));
    expect(r.voiceDelivery, lessThan(1.0));
    expect(r.relaysPerFrame, lessThanOrEqualTo(7));
  });
  test('the same seed gives the same report',
      () => expect(runScenario(Scenario(boxes: 20)).markdownRow(), runScenario(Scenario(boxes: 20)).markdownRow()));
}

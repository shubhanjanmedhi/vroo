// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:test/test.dart';
import 'package:vroo_sim/vroo_sim.dart';

void main() {
  test('airtime of a voice frame at each speed', () {
    expect(airtimeUs(83, BoxRadio.lr250), 4892);
    expect(airtimeUs(83, BoxRadio.lr500), 2876);
    expect(airtimeUs(83, BoxRadio.fast1m), 1560);
  });
}

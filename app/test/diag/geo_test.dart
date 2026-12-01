// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:vroo/diag/geo.dart';

void main() {
  test('one degree of latitude is about 111.2 km', () => expect(distanceM(0, 0, 1, 0), closeTo(111195, 1)));
  test('two points 100 m apart', () => expect(distanceM(12.9716, 77.5946, 12.97250, 77.5946), closeTo(100.1, 0.5)));
  test('metres to a rider need both positions', () {
    const here = Fix(12.9716, 77.5946, 5);
    expect(metresTo(here, 12.97250, 77.5946), 100);
    expect(metresTo(null, 12.97250, 77.5946), isNull);
    expect(metresTo(here, null, 77.5946), isNull);
  });
}

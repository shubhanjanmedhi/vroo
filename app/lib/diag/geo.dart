// SPDX-License-Identifier: GPL-3.0-or-later
//
// Distances between riders, for field tests (diagnostics only, spec PS3).
import 'dart:math';

/// A GPS fix: degrees, and its accuracy in metres.
class Fix {
  const Fix(this.lat, this.lon, this.accuracyM);

  final double lat, lon;
  final int accuracyM;
}

/// The great-circle distance between two points in metres (haversine, on a sphere of radius 6 371 km).
double distanceM(double lat1, double lon1, double lat2, double lon2) {
  double rad(double degrees) => degrees * pi / 180;
  final a = pow(sin(rad(lat2 - lat1) / 2), 2) + cos(rad(lat1)) * cos(rad(lat2)) * pow(sin(rad(lon2 - lon1) / 2), 2);
  return 2 * 6371000 * asin(sqrt(a));
}

/// Whole metres from [from] to ([lat], [lon]), or null when either end is unknown.
int? metresTo(Fix? from, double? lat, double? lon) =>
    from == null || lat == null || lon == null ? null : distanceM(from.lat, from.lon, lat, lon).round();

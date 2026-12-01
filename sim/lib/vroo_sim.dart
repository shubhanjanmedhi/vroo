// SPDX-License-Identifier: GPL-3.0-or-later

/// Vroo's mesh simulator: vroo_protocol's box rules for 5 to 200 boxes over a model of one shared Wi-Fi channel
/// (architecture §4.10).
library;

export 'package:vroo_protocol/vroo_protocol.dart' show BoxRadio;

export 'src/airtime.dart';
export 'src/channel.dart' show Use;
export 'src/report.dart';
export 'src/scenario.dart';

// SPDX-License-Identifier: GPL-3.0-or-later
//
// The mesh simulator (docs/architecture.md §4.10). From sim/:
//   dart run bin/vroo_sim.dart --boxes 100 --layout convoy --radio lr500 --talkers 4 [--seconds 20] [--seed 1]
//   dart run bin/vroo_sim.dart sweep
import 'dart:io';

import 'package:vroo_sim/vroo_sim.dart';

void main(List<String> args) {
  if (args.firstOrNull == 'sweep') {
    print(Report.markdownHeader);
    for (final boxes in [5, 10, 50, 100, 200]) {
      for (final layout in Layout.values) {
        for (final radio in BoxRadio.values) {
          for (final talkers in [1, 4]) {
            print(runScenario(Scenario(boxes: boxes, layout: layout, radio: radio, talkers: talkers)).markdownRow());
          }
        }
      }
    }
    return;
  }
  final opts = {for (var i = 0; i + 1 < args.length; i += 2) args[i]: args[i + 1]};
  final Scenario s;
  try {
    s = Scenario(
      boxes: int.parse(opts['--boxes'] ?? '10'),
      layout: Layout.values.byName(opts['--layout'] ?? 'bunched'),
      radio: BoxRadio.values.byName(opts['--radio'] ?? 'lr500'),
      talkers: int.parse(opts['--talkers'] ?? '4'),
      seconds: int.parse(opts['--seconds'] ?? '20'),
      seed: int.parse(opts['--seed'] ?? '1'),
    );
  } on Object {
    stderr.writeln('usage: vroo_sim.dart [--boxes N] [--layout bunched|convoy] [--radio lr250|lr500|fast1m] '
        '[--talkers N] [--seconds S] [--seed N]  |  vroo_sim.dart sweep');
    exit(64);
  }
  final r = runScenario(s);
  print(Report.markdownHeader);
  print(r.markdownRow());
  print('delivery by hops apart: ${r.deliveryByHops.map((h, d) => MapEntry(h, '${(d * 100).toStringAsFixed(1)}%'))}');
  print('delay by hops taken (p50/p95 ms): ${r.delayMsByHops.map((h, d) => MapEntry(h, '${d.p50}/${d.p95}'))}');
}

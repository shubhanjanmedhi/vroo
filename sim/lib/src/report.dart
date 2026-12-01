// SPDX-License-Identifier: GPL-3.0-or-later
import 'scenario.dart';

/// What one simulated ride measured, over the frames sent in its measured window.
class Report {
  Report({
    required this.scenario,
    required this.voiceDelivery,
    required this.worstDelivery,
    required this.relaysPerFrame,
    required this.busiestChannelUse,
    required this.delayMsByHops,
    required this.deliveryByHops,
    required this.airtimeShare,
    required this.capDrops,
  });

  final Scenario scenario;

  /// The share of voice frames phones got on time (within 300 ms), over every listener; and the worst listener's.
  final double voiceDelivery, worstDelivery;

  /// Relay transmissions per voice frame.
  final double relaysPerFrame;

  /// The airtime offered at the busiest box, as a share of the run: everything it hears and sends, contention
  /// included. Over 1.0 means more than one channel can carry.
  final double busiestChannelUse;

  /// Phone-to-phone delay by the hops a frame took (17 minus its ttl on arrival).
  final Map<int, ({int p50, int p95})> delayMsByHops;

  /// On-time delivery by how many hops apart talker and listener are (1 in a bunched group).
  final Map<int, double> deliveryByHops;

  /// Each kind of traffic's share of all airtime: voice, relay, beat, echo, beacon and phone (box↔phone Wi-Fi).
  final Map<String, double> airtimeShare;

  /// Voice frames the boxes dropped at their talker cap.
  final int capDrops;

  /// Delivery to listeners 8 or more hops from the talker, or null when there are none.
  double? get farDelivery {
    final far = deliveryByHops.entries.where((e) => e.key >= 8 && e.key <= 16);
    return far.isEmpty ? null : far.map((e) => e.value).reduce((a, b) => a + b) / far.length;
  }

  static const markdownHeader =
      '| Boxes | Layout | Radio | Talkers | Delivery | Worst | 8+ hops | Relays per frame | Busiest channel | '
      'Delay p50/p95, 1 hop | Delay p50/p95, most hops | Airtime: voice · relay · beat · echo · beacon · phone | '
      'Cap drops |\n'
      '|---|---|---|---|---|---|---|---|---|---|---|---|---|';

  String markdownRow() {
    final s = scenario;
    String pct(double x) => '${(x * 100).toStringAsFixed(1)}%';
    String delay(int? hops) {
      final d = delayMsByHops[hops];
      return d == null ? '–' : '${d.p50}/${d.p95} ms ($hops)';
    }

    final most = delayMsByHops.keys.isEmpty ? null : delayMsByHops.keys.reduce((a, b) => a > b ? a : b);
    final shares = ['voice', 'relay', 'beat', 'echo', 'beacon', 'phone'].map((k) => pct(airtimeShare[k]!)).join(' · ');
    return '| ${s.boxes} | ${s.layout.name} | ${s.radio.name} | ${s.talkers} | ${pct(voiceDelivery)} | '
        '${pct(worstDelivery)} | ${farDelivery == null ? '–' : pct(farDelivery!)} | '
        '${relaysPerFrame.toStringAsFixed(2)} | ${pct(busiestChannelUse)} | ${delay(1)} | ${delay(most)} | '
        '$shares | $capDrops |';
  }
}

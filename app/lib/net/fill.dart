// SPDX-License-Identifier: GPL-3.0-or-later
//
// "Pretend extra talkers" for field tests (spec DG2): FILL packets that load the links like voice, but are never
// played (architecture §5.3).
import 'dart:math';
import 'dart:typed_data';

/// What arrived from one pretend talker: FILL packets received, and frames missed.
class FillStats {
  int received = 0, lost = 0;
  int? _newest;

  /// Counts frame [frameNo]: a gap after the newest frame counts as lost, and a late frame that fills one is taken
  /// back. (Repeats never get here: the replay guard drops them.)
  void add(int frameNo) {
    received++;
    final newest = _newest;
    if (newest == null || frameNo > newest) {
      if (newest != null) lost += frameNo - newest - 1;
      _newest = frameNo;
    } else if (lost > 0) {
      lost--;
    }
  }
}

/// One pretend talker: its own random rider ID and session, with packet and frame counters from 0.
class FillStream {
  FillStream(Random random, {required int notId})
      : src = _riderId(random, notId),
        session = random.nextInt(1 << 32);

  final int src, session;
  int seq = 0, frameNo = 0;

  /// The next FILL: its frame number, then 40 random bytes, so it's VOICE-sized and boxes cap it like a talker.
  Uint8List nextPayload(Random random) {
    final payload = Uint8List(44);
    ByteData.sublistView(payload).setUint32(0, frameNo++);
    for (var i = 4; i < payload.length; i++) {
      payload[i] = random.nextInt(256);
    }
    return payload;
  }

  static int _riderId(Random random, int notId) {
    while (true) {
      final id = random.nextInt(1 << 32);
      if (id != notId) return id;
    }
  }
}

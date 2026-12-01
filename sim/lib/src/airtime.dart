// SPDX-License-Identifier: GPL-3.0-or-later
//
// The airtime model (architecture §4.10). The long-range preamble is an assumption: Espressif doesn't publish it.
import 'package:vroo_protocol/vroo_protocol.dart';

/// Bytes an ESP-NOW frame adds to its payload: the MAC header, the vendor action header and the FCS.
const espNowOverheadBytes = 43;

/// DIFS (50 µs) plus the mean random backoff (310 µs): the contention an ESP-NOW frame pays on average.
const meanContentionUs = 360;

/// One phone↔box Wi-Fi frame, including ACK and contention.
const apFrameUs = 200;

/// The part of [apFrameUs] a phone↔box frame is on the air (data, SIFS and ACK); the rest is its contention.
const apOnAirUs = 100;

/// How long one ESP-NOW frame of [payloadBytes] is on the air: the preamble, then its bits at the radio's rate.
int onAirUs(int payloadBytes, BoxRadio radio) {
  final (preambleUs, bitsPerUs) = switch (radio) {
    BoxRadio.lr250 => (500, 0.25),
    BoxRadio.lr500 => (500, 0.5),
    BoxRadio.fast1m => (192, 1.0),
  };
  return preambleUs + ((payloadBytes + espNowOverheadBytes) * 8 / bitsPerUs).round();
}

/// One ESP-NOW frame including contention: what it costs the channel.
int airtimeUs(int payloadBytes, BoxRadio radio) => meanContentionUs + onAirUs(payloadBytes, radio);

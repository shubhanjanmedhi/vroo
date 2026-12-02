// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';
import 'dart:typed_data';

import 'constants.dart';

/// A group invite, as carried by the QR code: the secret, the group's display name (spec 6.3), and the relay server
/// for mobile data, if the rider showing it has one.
class Invite {
  const Invite(this.secret, this.name, {this.relay});

  final Uint8List secret;
  final String name;

  /// The relay server as the rider typed it, or null.
  final String? relay;
}

/// The longest relay server an invite carries.
const maxInviteRelay = 255;

/// `vroo://join?v=1&s=<base64url secret, unpadded>&n=<name>[&r=<relay>]` (architecture §5.1).
String encodeInvite(Invite i) {
  final relay = i.relay;
  return 'vroo://join?v=$protocolVersion&s=${base64Url.encode(i.secret).replaceAll('=', '')}'
      '&n=${Uri.encodeComponent(i.name)}'
      '${relay != null && relay.isNotEmpty && relay.length <= maxInviteRelay ? '&r=${Uri.encodeComponent(relay)}' : ''}';
}

/// The invite in [text], or null unless it's a v1 Vroo invite carrying a 32-byte secret. QR codes and links come from
/// anyone, so nothing in them makes it throw. A relay field that's empty, too long or badly escaped is left out, and
/// the invite still works.
Invite? decodeInvite(String text) {
  try {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || uri.scheme != 'vroo' || uri.host != 'join') return null;
    // Each field on its own, so a bad relay field can't spoil the rest.
    final raw = {
      for (final part in uri.query.split('&'))
        if (part.indexOf('=') case final at when at > 0) part.substring(0, at): part.substring(at + 1),
    };
    String? field(String key) => switch (raw[key]) { final v? => Uri.decodeQueryComponent(v), null => null };
    final s = field('s');
    if (field('v') != '$protocolVersion' || s == null) return null;
    final secret = base64Url.decode(base64Url.normalize(s));
    if (secret.length != secretSize) return null;
    final name = field('n') ?? '';
    String? relay;
    try {
      relay = field('r');
    } on FormatException {
      relay = null;
    } on ArgumentError {
      relay = null;
    }
    if (relay != null && (relay.isEmpty || relay.length > maxInviteRelay)) relay = null;
    return Invite(secret, name, relay: relay);
  } on FormatException {
    return null;
  } on ArgumentError {
    return null; // a percent-escape that isn't hex
  }
}

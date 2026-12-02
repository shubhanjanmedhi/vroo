// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:test/test.dart';
import 'package:vroo_protocol/vroo_protocol.dart';

import 'fixtures.dart';

void main() {
  const link = 'vroo://join?v=1&s=AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8&n=Sunday%20ride';

  test('encodes the v1 invite link', () {
    expect(encodeInvite(Invite(secret, 'Sunday ride')), link);
  });

  test('decodes what it encodes', () {
    final i = decodeInvite(link)!;
    expect(i.secret, secret);
    expect(i.name, 'Sunday ride');
  });

  test('a missing name decodes as empty', () {
    expect(decodeInvite(link.split('&n=').first)!.name, '');
  });

  test('rejects foreign or broken links', () {
    expect(decodeInvite(link.replaceFirst('vroo://', 'https://')), isNull);
    expect(decodeInvite(link.replaceFirst('v=1', 'v=2')), isNull);
    expect(decodeInvite('vroo://join?v=1&s=AAEC&n=x'), isNull); // not 32 bytes
    expect(decodeInvite('not a link'), isNull);
  });

  test('an invite can carry the relay server', () {
    final withRelay = encodeInvite(Invite(secret, 'Sunday ride', relay: 'relay.example.org:47100'));
    expect(withRelay, '$link&r=relay.example.org%3A47100');
    final i = decodeInvite(withRelay)!;
    expect([i.name, i.relay], ['Sunday ride', 'relay.example.org:47100']);
  });

  test('an invite made before relays still works', () => expect(decodeInvite(link)!.relay, isNull));

  test('a bad relay field is left out, and the invite still works', () {
    for (final r in ['x' * 256, '', '%E0%A4']) { // too long, empty, not UTF-8
      final i = decodeInvite('$link&r=$r');
      expect(i?.name, 'Sunday ride', reason: r);
      expect(i?.relay, isNull, reason: r);
    }
    expect(encodeInvite(Invite(secret, 'Sunday ride', relay: 'x' * 256)), link); // too long to carry
  });

  test('broken percent-escapes are rejected, not thrown', () {
    for (final bad in ['vroo://join?v=%ff', 'vroo://join?v=1&s=%ff', '$link%C3']) {
      expect(decodeInvite(bad), isNull, reason: bad);
    }
  });
}

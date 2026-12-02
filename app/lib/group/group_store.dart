// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:vroo_protocol/vroo_protocol.dart';

import '../net/relay_address.dart';
import '../rider_store.dart';
import '../secrets.dart';

/// The group this phone rides with, kept on the phone as its invite link, which holds the group secret.
class GroupStore {
  static const _key = 'group_invite';

  Future<Invite?> load() async {
    final link = await readSecret(_key);
    return link == null ? null : decodeInvite(link);
  }

  Future<void> save(Invite i) => writeSecret(_key, encodeInvite(i));

  Future<void> clear() => deleteSecret(_key);
}

/// Saves a group joined from its QR code. A QR that carries a relay server sets this rider's too, when it's a valid
/// address: everyone in a group must use the same relay to hear each other. Returns that relay, or null.
Future<String?> saveJoinedGroup(Invite invite) async {
  await GroupStore().save(Invite(invite.secret, invite.name));
  final relay = invite.relay?.trim();
  if (relay == null || parseRelayAddress(relay) == null) return null;
  await RiderStore().saveRelayServer(relay);
  return relay;
}

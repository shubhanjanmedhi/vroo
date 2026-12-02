// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';

import '../net/box_setup.dart';
import '../secrets.dart';

/// The box this phone uses, kept on the phone with its Wi-Fi password.
class BoxStore {
  static const _key = 'box';

  Future<SavedBox?> load() async {
    final json = await readSecret(_key);
    if (json == null) return null;
    final m = jsonDecode(json) as Map<String, Object?>;
    return SavedBox(boxId: m['boxId']! as int, ssid: m['ssid']! as String, password: m['password']! as String);
  }

  Future<void> save(SavedBox b) =>
      writeSecret(_key, jsonEncode({'boxId': b.boxId, 'ssid': b.ssid, 'password': b.password}));

  Future<void> clear() => deleteSecret(_key);
}

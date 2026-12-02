// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the group secret and box passwords live (spec PS5): the iPhone's Keychain, readable once the phone has been
/// unlocked after starting and never leaving it, or Android's encrypted storage. Neither goes into cloud backups
/// (Android's manifest turns backups off).
const _secure = FlutterSecureStorage(iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device));

/// [key]'s secret, or null. One an older version left in shared preferences moves over first.
Future<String?> readSecret(String key) async {
  final secret = await _secure.read(key: key);
  if (secret != null) return secret;
  final prefs = await SharedPreferences.getInstance();
  final old = prefs.getString(key);
  if (old == null) return null;
  await _secure.write(key: key, value: old);
  await prefs.remove(key);
  return old;
}

Future<void> writeSecret(String key, String value) => _secure.write(key: key, value: value);

Future<void> deleteSecret(String key) async {
  await _secure.delete(key: key);
  await (await SharedPreferences.getInstance()).remove(key);
}

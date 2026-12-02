# Plan G: Ride With Friends Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The founder's riding group can ride together on mobile data with as little setup as possible:
- the relay server travels in the group's QR code
- the group secret and box passwords stay on the phone, out of backups
- a rider can leave a group
- the home screen says what's still missing before a first ride
- the founder has a plain guide to giving everyone the app

**Architecture:** These are small changes to what exists. The invite gains an optional relay field. Two stores move to secure storage. The home screen gets a leave button and a checklist card. A new doc covers sharing the app.

**Tech Stack:** Flutter 3.47 and Dart 3.13. One new dependency: `flutter_secure_storage` ^11.2.0 (BSD-3).

**Spec:**
- docs/spec.md:
  - §6.1, first launch
  - §6.3, start, join and latecomers
  - GR6, leave and forget
  - PS4, PS5
  - §7.10 PL3, distribution
- docs/architecture.md: §5.1 (the QR) and §9 (dependencies).
- docs/todo.md M2:
  - start and join, including leave or forget
  - onboarding
  - group secret and box passwords out of backups
  - builds and distribution for the group

**Where this sits:** M2, the group release. It comes after Plan F. Not in this plan:
- hosting the relay server, which is the founder's decision (Plan E Task 8)
- the full first-launch flow with every permission explained (spec 6.1); this plan's checklist covers what a mobile-data ride needs
- the Bluetooth fallback (Plan D)
- any device step: the founder tests later (2026-12-01)

## Global Constraints

- **Plans A–F still apply:**
  - SPDX headers on new files
  - permissive dependencies only, and no proprietary SDKs (D34)
  - the founder commits: one hand-over at the end, and the executor never commits
  - no personal data in the repository
  - the copy rules: plain words, and no other company's name
- **The QR:**
  - Format: `vroo://join?v=1&s=<secret>&n=<name>[&r=<relay>]`.
  - `r` is optional, the relay server as the rider typed it, percent-encoded, at most 255 characters.
  - A missing, empty or over-long `r` leaves the relay out, but the invite still works.
  - QR codes made before this plan keep working.
- **The relay on joining:**
  - A QR's relay replaces the joining rider's Relay server setting, because everyone in a group must use the same relay to hear each other.
  - The group screen then says: `Mobile data goes through the group's relay server, <relay>.`
  - A QR without a relay leaves the rider's setting alone.
- **The relay on showing:** the QR a phone shows carries its current Relay server setting, when that's a valid address (`parseRelayAddress`). So a group can change relay by having one rider show a fresh QR.
- **Secrets:**
  - The saved group (its invite, which holds the secret) and the saved box (its Wi-Fi password) live in `flutter_secure_storage`.
  - On iOS: `KeychainAccessibility.first_unlock_this_device`, not synchronizable, so they're readable once the phone has been unlocked after starting, and never leave the phone.
  - On Android: the plugin's encrypted storage, with `android:allowBackup="false"` in the app manifest, so no app data goes to cloud backups.
  - Values saved by older versions in `shared_preferences` move over on first load, and are deleted from there.
  - The rider's name, ID, relay, mode, mic sensitivity and diagnostics setting stay in `shared_preferences`.
- **The new dependency:** `flutter_secure_storage` ^11.2.0. Its licence is BSD-3. On Android it uses Google's open-source Tink library (Apache-2.0), and on iOS the Keychain. Record it as decisions.md D37, and as a row in architecture §9.
- **Leaving a group:**
  - A **Leave group** button under the group on the home screen.
  - It confirms first: `Leave <name>? You'll need its QR code to join again.`, with Cancel and Leave.
  - It forgets the group on this phone only.
- **The checklist ("Before your first ride")** is a card at the top of the home screen, shown only while an item is missing. Items, in order, each with its reason:
  1. `Type your name` — `Others hear it in the helmet.`
  2. `Start or join a group` — `Everyone in the group hears each other.`
  3. `Set up a box, or type a relay server` — `So your voice can reach the others.`
  4. On Android only: `Let Vroo run in the background` — `So the ride keeps going with the screen off.` It has an **Allow** button, which requests `Permission.ignoreBatteryOptimizations`. Add `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` to the app manifest.
  - Done items drop off the card; the card goes once all are done.

## Review Focus

1. **QR codes made before this plan, and hostile ones.** An invite without `r` decodes as before. An `r` that's over 255 characters, or not percent-decodable, leaves the relay out but keeps the invite. Tests: Task 1 'an invite made before relays still works', 'a bad relay field is left out, and the invite still works'.
2. **A rider with their own relay joins a group with another.** The group's relay wins, and the group screen says so. Test: Task 1 'joining sets the group's relay server, and says so'.
3. **An update from a version that kept secrets in shared preferences.** The saved group and box survive the update, move to secure storage, and leave nothing behind. Test: Task 2 'a group and box saved by an older version move to secure storage'.
4. **Leaving a group, then starting a ride.** Home shows no group, and Start ride asks the rider to join one. Test: Task 3 'leaving a group forgets it, after a confirmation'.
5. **A checklist that doesn't nag.** It's hidden when everything is done, and the battery item appears only on Android. Tests: Task 4 'the checklist lists what's missing, and goes when everything is done', 'the background item shows only on Android'.

---

### Task 1: The relay server travels in the QR code

**Files:**
- Modify:
  - `packages/vroo_protocol/lib/src/invite.dart`, `test/invite_test.dart`
  - `app/lib/ui/group_screen.dart`, `app/lib/ui/home_screen.dart` (reload the relay field after the group screen closes)
- Create: `app/test/group_screen_test.dart`
- Docs: architecture §5.1 (the QR format).

**Interfaces:**
- Produces:
  ```dart
  class Invite { const Invite(this.secret, this.name, {this.relay}); final Uint8List secret; final String name; final String? relay; }
  // GroupScreen gains: String Function()? relayNow (the rider's current setting, for the QR) — or reads RiderStore
  /// Saves a joined group, and the group's relay server, if its QR carries one. Returns that relay, or null.
  Future<String?> saveJoinedGroup(Invite invite);   // in app/lib/group/group_store.dart
  ```

- [ ] **Step 1: Write the failing tests.**
  - **invite_test:**
    - `an invite can carry the relay server`: `Invite(secret, 'Sunday ride', relay: 'relay.example.org:47100')` round-trips. The link contains `&r=relay.example.org%3A47100`.
    - `an invite made before relays still works`: a link without `r` decodes with relay null.
    - `a bad relay field is left out, and the invite still works`: `r` of 256 characters, an empty `r`, and `r=%E0%A4` all give a valid invite with relay null.
  - **group_screen_test** (with `SharedPreferences.setMockInitialValues` and `FlutterSecureStorage.setMockInitialValues` from Task 2, or shared preferences until Task 2 lands):
    - `joining sets the group's relay server, and says so`: the rider's relay is `old.example.org`; `saveJoinedGroup` of an invite with relay `relay.example.org` makes `RiderStore().relayServer()` `relay.example.org`, and returns it.
    - `a QR without a relay leaves the rider's setting alone`.
    - `the QR shown carries this phone's relay server`: GroupScreen in show mode, with the relay set, renders a `QrImageView` whose data decodes to an invite with that relay.

- [ ] **Step 2: Run them.** `cd packages/vroo_protocol && dart test`; `cd app && flutter test test/group_screen_test.dart`. Expected: FAIL (`relay` isn't a parameter; `saveJoinedGroup` isn't defined).

- [ ] **Step 3: Implement.**
  - `encodeInvite` adds `&r=` only for a non-empty relay of 255 characters or fewer.
  - `decodeInvite` reads `r` with the same limits, and a bad `r` never makes it throw or return null.
  - The group screen's scan path calls `saveJoinedGroup`, and shows the "Mobile data goes through…" line when it returns a relay.
  - Show mode builds the QR from the saved group plus the current setting.

- [ ] **Step 4: Run the tests.** `dart test && dart analyze` in vroo_protocol; `flutter test && flutter analyze` in the app. Expected: all pass, and no issues.

---

### Task 2: Secrets stay on the phone

**Files:**
- Modify:
  - `app/pubspec.yaml` (`flutter_secure_storage: ^11.2.0`)
  - `app/lib/group/group_store.dart`, `app/lib/box/box_store.dart`
  - `app/android/app/src/main/AndroidManifest.xml` (`android:allowBackup="false"`)
  - `app/test/stores_test.dart`, plus any test that saves a group or box through the stores
- Docs:
  - **architecture §9:** the dependency row.
  - **architecture:** a sentence in §5.1 on where the secret is kept.
  - **decisions.md:** D37.
  - **todo:** tick the backups item.

**Interfaces:**
- Consumes: Task 1's `saveJoinedGroup`.
- Produces: `GroupStore` and `BoxStore` keep their methods (`load`, `save`, `clear`). Both take an optional `FlutterSecureStorage` for tests.

- [ ] **Step 1: Write the failing tests** in `stores_test.dart`, with `FlutterSecureStorage.setMockInitialValues({})` and `SharedPreferences.setMockInitialValues`:
  - `the group and box live in secure storage, not in shared preferences`: after `save`, the secure mock holds them, and shared preferences doesn't.
  - `a group and box saved by an older version move to secure storage`:
    - shared preferences starts with `group_invite` and `box` as today's code writes them
    - `load()` returns them
    - afterwards, the secure mock holds them and shared preferences has neither key
  - `clear removes them from both`.

- [ ] **Step 2: Run them.** `cd app && flutter test test/stores_test.dart`. Expected: FAIL (still in shared preferences).

- [ ] **Step 3: Implement.**
  - iOS options: `IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device)`.
  - The manifest's `<application>` gains `android:allowBackup="false"`.

- [ ] **Step 4: Run all app tests and the builds.**
  - `cd app && flutter test && flutter analyze`.
  - `flutter build apk --debug`, then `flutter build ios --debug --no-codesign` (run it twice if the first fails on the minimum platform after the Android build, a known quirk).
  - Expected: all pass, and both build.

---

### Task 3: Leaving a group

**Files:**
- Modify: `app/lib/ui/home_screen.dart`, `app/test/widget_test.dart`

- [ ] **Step 1: Write the failing test** `leaving a group forgets it, after a confirmation`:
  - The home screen shows a saved group "Sunday ride".
  - Tap **Leave group**. The dialog shows `Leave Sunday ride? You'll need its QR code to join again.`
  - **Cancel** keeps the group.
  - **Leave group**, then **Leave**, forgets it: home says `No group yet.` and the store is empty.
  - Start ride then says `Type your name, and start or join a group first.`

- [ ] **Step 2: Run it.** Expected: FAIL (no Leave group button).

- [ ] **Step 3: Implement** the button in the Group section, shown only with a saved group, and the dialog.

- [ ] **Step 4: Run the app tests.** `flutter test && flutter analyze`. Expected: all pass, and no issues.

---

### Task 4: Before your first ride

**Files:**
- Create: `app/lib/ui/first_ride_card.dart`, `app/test/first_ride_card_test.dart`
- Modify:
  - `app/lib/ui/home_screen.dart` (the card at the top; the Android battery status and request through `permission_handler`)
  - `app/android/app/src/main/AndroidManifest.xml` (`REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`)
- Docs: **todo:** M2 onboarding, a note that the first-ride checklist is in, and the full first-launch flow is still to come.

**Interfaces:**
- Produces:
  ```dart
  /// The checklist card, or nothing when every item is done.
  class FirstRideCard extends StatelessWidget {
    const FirstRideCard({required this.hasName, required this.hasGroup, required this.hasPath,
        required this.android, required this.backgroundAllowed, required this.onAllowBackground});
  }
  ```

- [ ] **Step 1: Write the failing tests** in `first_ride_card_test.dart`:
  - `the checklist lists what's missing, and goes when everything is done`:
    - with nothing done (on Android, background not allowed), all four items and their reasons show, in order
    - with everything done, the card isn't there (`find.byType(Card)` finds nothing)
  - `the background item shows only on Android`: with `android: false` and everything else done, there's no card at all.
  - `Allow asks to run in the background`: tapping **Allow** calls `onAllowBackground`.

- [ ] **Step 2: Run them.** Expected: FAIL (`FirstRideCard` isn't defined).

- [ ] **Step 3: Implement** the card and wire it into the home screen.
  - `hasPath` means a saved box, or a relay that `parseRelayAddress` accepts.
  - On Android, the home screen reads `Permission.ignoreBatteryOptimizations.status` at start, and again when the app comes back to the front.

- [ ] **Step 4: Run the app tests.** `flutter test && flutter analyze`. Expected: all pass, and no issues.

---

### Task 5: Giving the app to the group

**Files:**
- Create: `docs/sharing.md`
- Modify: `README.md` ("Trying it" links to it), `docs/development.md` (a row for building the shareable APK), `docs/todo.md`

- [ ] **Step 1: Write `docs/sharing.md`** for the founder, in plain words:
  - **Android:**
    - build: `cd app && flutter build apk --release`; the file is `app/build/app/outputs/flutter-apk/app-release.apk`
    - share it, for example in the group chat
    - each rider allows installing apps from that chat app, when the phone asks, and installs it
    - updates install over the top with the group kept, as long as the same Mac builds them; uninstalling forgets the group
  - **iPhone:**
    - cable installs from the founder's Mac, reinstalled every 7 days with a free Apple account
    - or a paid account ($99 a year), which lasts a year and allows TestFlight (D22)
  - **The relay server:**
    - mobile-data rides need one (Plan E Task 8)
    - once one rider types it, it travels in the group's QR code
  - **What to do at the meeting point:** one rider starts the group, everyone joins from the QR, each phone runs the checklist, then Start ride.
  - **A note** that Google's developer-verification rules for sideloaded apps, rolling out in 2026–27, may require registering as a developer, and that installing over USB keeps working.

- [ ] **Step 2: Hand over** (one commit for the whole plan). Suggested message: `feat: ride with friends: relay in the QR, secrets kept on the phone, leave group, first-ride checklist, sharing guide`.

**Plan G is done when:** every suite passes (as Plan F lists), both debug builds succeed, and the docs are updated.

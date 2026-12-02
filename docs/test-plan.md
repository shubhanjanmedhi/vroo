# Test plan

Status: final draft · revised 2026-10-24 · Requirements are in [spec.md](spec.md), the design under test in [architecture.md](architecture.md) and the box in [hardware.md](hardware.md).

## 1. Levels

| Level | What | Where | When |
|---|---|---|---|
| Unit | `vroo_protocol` (envelope, packets, encryption, dedupe, relay, bridge and cap rules), path policy, talk slots, voice gate, jitter buffer, mixer, alert state machine | `dart test`, on the Mac and in CI | Every change |
| Firmware host tests | Box envelope parsing, groupTag filter, dedupe, relay rule, talker cap. Same test vectors as `vroo_protocol` | On the Mac | Every firmware change |
| Simulation | Mesh simulator with 10, 50, 100 and 200 boxes, bunched and strung out (architecture 4.10). Delivery, delay per hop count, airtime split | On the Mac | M1, and whenever timers or rules change |
| Bench | 2 to 3 phones, each paired with an intercom and joined to its own box, on a table. Voice both ways, calls, locked screens, box power cut, app killed and restarted, mode switching | Real phones and boxes | Each build before a ride |
| Big bench | About 10 boxes on a table or in a room, with "pretend extra talkers". Beacon and heartbeat scaling, talker cap, busy tone | Real boxes | M2 |
| Field | Bikes on the road, below | Quiet roads, founder's group | M1 and M2 milestones |

Simulators can't test intercom audio, phone Wi-Fi or Bluetooth, or box radios. The bench and field levels are the real proof. The simulator only covers what can't be tested on bikes: groups of 100.

## 2. Device matrix

Fill this in before the M1 field tests.

| Rider | Phone model | OS version | Intercom brand and model | Box ID | Box and antenna position | Bike USB (switched?) |
|---|---|---|---|---|---|---|
| | | | | | | |

Desk test devices for M1 (founder, 2026-10-27): one iPhone, one Android phone and one ESP32. Record their models and OS versions during setup. Box-to-box tests need a second ESP32.

| Desk device | Model and version | Notes |
|---|---|---|
| Desk ESP32 | ESP32-D0WD-V3 (revision 3.1), 4 MB flash, 40 MHz crystal | CP2102 USB-serial, `/dev/cu.usbserial-0001` on the Mac. Shipped with Espressif's AT firmware 2.4.0. Wi-Fi long-range (LR) mode: supported (ESP-IDF v5.5 Wi-Fi guide). Long serial reads drop through the Mac's USB-C hub; flashing at 115200 works |
| Desk iPhone | iPhone 13, iOS 27.0.1, with a SIM | Free Apple account: joins the box's Wi-Fi in Settings (D22). Xcode 26.6 (iOS 26.5 SDK) builds and installs on iOS 27 |
| Desk Android | Android 11 (API 30), a 2019 mid-range phone, no SIM | Has one Wi-Fi radio only: joining the box drops the home Wi-Fi, so its internet would have to come from mobile data |

Hardware addresses and box names stay out of this file: they identify one person's device.

## 3. Field tests

Every test runs in a diagnostics build with logging on. Logs go back to the developer, who turns them into numbers.

| # | Test | Setup | Measure | Pass (proposed) |
|---|---|---|---|---|
| FT1 | Box range per hop | 2 bikes on a quiet straight road. Ride apart slowly until "dropped off", then close in until "is back". Repeat for each antenna position (tail, handlebar, windscreen) and each radio speed (long-range 250 kbps, long-range 500 kbps, 1 Mbps) | Distance at loss and at recovery, signal | Record the numbers. They set the default speed and antenna position |
| FT2 | Box capacity | Parked, 3 boxes, "pretend extra talkers" stepped 0 to 4, at each radio speed | Lost packets, delay, box drops | 5% loss or less with N = 4 voices at the chosen speed. Otherwise lower N and record it |
| FT3 | Relay chain | M1: 3 bikes in a line, the middle box relays (2 hops). M2: 5 bikes (up to 4 hops) | End-to-end delay and loss | 400 ms or less and 5% loss or less end to end, at each hop count tested |
| FT4 | Phone stays on box and data | 30-minute ride, all screens locked, regroups at lights | Phone stays joined to its box? Internet path works at the same time? Rejoin time, app deaths | No app deaths. Box link and internet both up 95% or more of the ride, rejoin within 10 s |
| FT5 | Phone calls | Call each rider while riding: answer with the intercom button, with auto-answer, decline, make an outgoing call | Normal ringtone? Group silent both ways? Resume time? Box keeps relaying? | All calls answerable as usual, no audio leaks, resume within 2 s |
| FT6 | Internet and bridge | One rider with no box (data only). Another rides beyond box range with data, then switches to airplane mode | Box-less rider hears everyone? Far rider bridged? "Move closer" when every path is gone? | All work as specced |
| FT7 | Battery and heat | 2-hour ride, once on bike power and once without | Phone battery % per hour, intercom battery (in call mode the whole time), box and phone temperature on a sunny mount | Within spec targets. Note any charging pauses and when each intercom dies |
| FT8 | Navigation and music | Voice guidance from each navigation app the riders use, during the group. A music app playing | Prompts audible? What happens to music? | Prompts audible on at least one navigation app. Music behaviour documented |
| FT9 | Rain and vibration | Boxes on bikes through rain (or a hose test) and rough roads | Box still working, case dry, connectors tight | All boxes survive. Fix the case or mount if not |
| FT10 | Bluetooth fallback | 2 to 3 phones, no boxes, data off. First with wired earphones, then with Bluetooth intercoms. Parked, then riding close together | Does voice pass at all? Loss, delay, range. Does the intercom's own audio get worse? | With earphones: works within a few tens of metres. With intercoms: record the result. If it harms intercom audio, keep Bluetooth off while an intercom is connected (D20) |
| FT11 | Modes and switching | Riders with boxes in "Box + data", then "Box only". One box-less rider. Data deliberately throttled, then cut | Bluetooth comes on when data is slow or gone, and off again after recovery. No gap in voice. Box-less rider bridged over Bluetooth | Matches the spec 6.4 table. No audible gap on switching |
| FT12 | Talk slots | 6 riders (or pretend talkers) talking at once at a stop | First 4 heard, 5th and 6th get a busy tone and are heard when a slot frees | As specced |

## 4. Safety

- Nobody touches a phone or box while riding. Change settings at stops, or have a pillion handle the phone.
- Range tests run on quiet roads at low speed, within traffic law.
- Keep box cables clear of steering, chain and hot parts.
- If something misbehaves on a ride, stop somewhere safe before looking at it.

## 5. Results

Each field session ends with a short note added to this file: date, riders, phones, boxes, settings, what passed or failed, and the knob changes it led to. Decisions that change because of results go in decisions.md.

### 2026-10-27 desk checks (Plan A)

- **Box, from a Mac (Task 7):** setup and bridge probes pass (setup, forwarding within 500 ms, duplicate and foreign-group drops counted), the reset button works, and the status light follows the rules. On macOS, run the probe from Terminal: the editor's Local Network permission may not cover it.
- **Android, foreground (Task 9, U3):** box link ok / probe false on the box, true on home Wi-Fi. The phone joined the box through Android's own prompt, then got a box status every second after Register, and the box let it go 30 s after it last spoke. With no SIM, and only one Wi-Fi radio, the phone had no internet while on the box. Box plus mobile data still needs a phone with a SIM.

### 2026-10-27 Plan A bench (the box, the desk iPhone and the desk Android)

The Android app set the box up from scratch (fresh password) and started the group, which it sent to the box; the box moved to the group's channel 1, and the Android followed it by itself. The iPhone used **Use a box someone set up**, joined the box's Wi-Fi in Settings (the free account can't join from the app, U9), and joined the group from a photo of the QR code.

| Expected | Result |
|---|---|
| Each phone lists the other by name within 3 s | Pass, once both phones were on the box's Wi-Fi. At first the iPhone jumped to the home Wi-Fi, which has internet; on the road there's none to jump to |
| The round-trip time shows, under 200 ms | Shows, but over: Android 264 ms, iPhone 431 ms, at one heartbeat a second. Likely the phones' Wi-Fi power saving between packets. Measure again with voice running (50 packets a second) |
| The box line shows 2 phones | Pass (3 for up to 30 s while the box forgot a connection the iPhone had replaced) |
| Internet shows ✓ on both | iPhone pass: mobile data while on the box's Wi-Fi. The Android has no SIM, so its ✗ is right |
| Both show the box down within 3 s of the power cut | Pass on both |
| Both show it up again within 20 s, without touching the phones | iPhone pass: up 12.6 s after it showed down, including about 10 s with the box unpowered. Android fail: it doesn't rejoin by itself, and each new request shows Android's Connect prompt |

- **iOS join path:** manual (Settings), as D22 expects.
- **Fixed during the bench:**
  - The iPhone's box socket died when the box's Wi-Fi dropped. It's now replaced.
  - A restarted box handed the address an iPhone silently reuses to the Android. Each boot now starts its address pool at random.
  - A join made in iPhone Settings now counts as joined.
- **Still open:**
  - Android rejoining without the prompt.
  - Live QR scanning on the iPhone (the photo route works).
  - The round trip with voice running.
  - The iPhone's first run after Local Network is granted needed an app restart.

### 2026-10-28 audio checks (Plan B, Tasks 6 and 7)

Run with the `vroo_audio` example app on the desk phones, with Bluetooth earphones (the founder's intercom wasn't used).

- **Android audio check:** route Bluetooth and loudspeaker, hear yourself ok on both. Speech, intercom off and on, and locked 2 min not yet confirmed. Calls wait for a phone with a SIM.
- **iOS audio check:** route Bluetooth (24 kHz) and loudspeaker (48 kHz), hear yourself ok, speech ok, after the fix below. Earphones off and on, locked 2 min, and the call checks not yet run.
- **Fixed during the check:** the iPhone was silent at first: the mic level stayed at -90 dBFS, and the test message was made but never played. iOS stops the audio engine whenever the hardware's format changes, which happens just after every start as the route settles, and on every route change. The plugin now restarts the engine with a fresh mic tap in the new format each time, except during a call, whose end restarts it.

### 2026-11-18 Plan B bench, part 1 (the desk iPhone, the desk Android, one box on a battery)

Release builds of the app on both phones, after the review fixes. Bluetooth earphones on the iPhone; the Android on its loudspeaker and on earphones.

- **Voice both ways through the box:** works, on the loudspeaker and on earphones (founder).
- **Round trip with voice running:** mostly 10–30 ms, with spikes up to about 500 ms. Plan A measured 264–431 ms with heartbeats only, so the phones' Wi-Fi power saving between packets was the cause, as suspected.
- **Loss (the Android heard on the iPhone):** 0.3% over the first 4 minutes. One minute reached about 7%; the cause is unknown, so watch it in the full bench.
- **Earphones out and back in:** the iPhone moved to the loudspeaker and back to the earphones by itself, within 3 s.
- **Box power cut:** the iPhone rejoined by itself, 53 s after it showed the box down (Plan A: 12.6 s). iOS rejoins on its own schedule.
- **Fixed during the bench:**
  - The Android couldn't load the voice codec: the library wasn't linked with Android's maths library, so the Android carried no voice at all. Mac tests and the iPhone can't show this, because Apple's system library includes the maths functions.
  - An unhandled network error every 5 s on the Android with no SIM: a failed internet check is now just "no internet".
- **Found:** the Android had Vroo restricted in the background (its battery setting), which can stop the ride when the phone locks. Set Vroo's battery use to unrestricted before the lock tests. M2's onboarding must walk riders to this setting (spec 6.1).
- **Not run yet:** both phones locked for 10 minutes, the Android swipe-away, the iPhone restart, the call, Siri, and a navigation prompt.

### 2026-12-01 Simulation (Plan C)

`cd sim && dart run bin/vroo_sim.dart sweep`, seed 1: every layout runs for 20 s after a 3 s warm-up, with the talkers talking without pause (the worst case). The model and its limits are in architecture §4.10.

- **Delivery** counts a voice frame when a listener's phone gets it within 300 ms. **Worst** is the worst listener's. **8+ hops** is delivery to riders 8 to 16 hops from the talker.
- **Busiest channel** is the airtime offered at the busiest box, contention included: over 100% means more than one channel can carry.
- **Delay** is phone to phone, by the hops a frame took (the number in brackets).

| Boxes | Layout | Radio | Talkers | Delivery | Worst | 8+ hops | Relays per frame | Busiest channel | Delay p50/p95, 1 hop | Delay p50/p95, most hops | Airtime: voice · relay · beat · echo · beacon · phone | Cap drops |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 5 | bunched | lr250 | 1 | 97.5% | 97.0% | – | 0.12 | 38.3% | 5/8 ms (1) | 14/15 ms (2) | 63.9% · 7.6% · 5.4% · 3.7% · 4.5% · 14.8% | 0 |
| 5 | bunched | lr250 | 4 | 11.9% | 11.5% | – | 0.32 | 120.2% | 620/883 ms (1) | 987/1175 ms (2) | 63.5% · 26.5% · 1.4% · 0.4% · 1.0% · 7.2% | 0 |
| 5 | bunched | lr500 | 1 | 97.7% | 96.9% | – | 0.00 | 23.3% | 3/4 ms (1) | 3/4 ms (1) | 61.6% · 0.0% · 5.4% · 3.9% · 4.6% · 24.5% | 0 |
| 5 | bunched | lr500 | 4 | 92.7% | 91.0% | – | 0.00 | 80.3% | 4/6 ms (1) | 4/6 ms (1) | 71.6% · 0.0% · 1.6% · 1.1% · 1.4% · 24.4% | 0 |
| 5 | bunched | fast1m | 1 | 98.0% | 97.6% | – | 0.13 | 16.4% | 2/2 ms (1) | 3/4 ms (2) | 47.7% · 6.3% · 4.2% · 3.1% · 3.7% · 35.1% | 0 |
| 5 | bunched | fast1m | 4 | 94.3% | 92.8% | – | 0.00 | 52.9% | 2/4 ms (1) | 2/4 ms (1) | 59.0% · 0.0% · 1.3% · 1.0% · 1.1% · 37.6% | 0 |
| 5 | convoy | lr250 | 1 | 85.8% | 81.8% | – | 2.17 | 90.1% | 5/8 ms (1) | 15/20 ms (3) | 27.1% · 62.1% · 2.3% · 1.2% · 1.8% · 5.5% | 0 |
| 5 | convoy | lr250 | 4 | 22.6% | 8.5% | – | 0.44 | 152.9% | 239/668 ms (1) | 134/134 ms (4) | 62.3% · 28.4% · 1.3% · 0.4% · 1.0% · 6.6% | 0 |
| 5 | convoy | lr500 | 1 | 94.2% | 90.2% | – | 2.36 | 58.9% | 3/3 ms (1) | 9/12 ms (3) | 24.4% · 61.3% · 2.1% · 1.3% · 1.8% · 9.1% | 0 |
| 5 | convoy | lr500 | 4 | 62.3% | 50.2% | – | 0.71 | 117.2% | 5/16 ms (1) | 18/38 ms (3) | 49.1% · 36.1% · 1.1% · 0.5% · 0.9% · 12.3% | 0 |
| 5 | convoy | fast1m | 1 | 96.2% | 92.2% | – | 2.40 | 34.8% | 2/2 ms (1) | 5/6 ms (3) | 22.4% · 57.2% · 2.0% · 1.2% · 1.7% · 15.6% | 0 |
| 5 | convoy | fast1m | 4 | 62.2% | 45.6% | – | 0.69 | 69.9% | 2/3 ms (1) | 13/13 ms (3) | 44.7% · 32.2% · 1.0% · 0.5% · 0.8% · 20.7% | 0 |
| 10 | bunched | lr250 | 1 | 28.6% | 28.2% | – | 2.31 | 112.6% | 205/908 ms (1) | 783/994 ms (2) | 18.0% · 63.7% · 3.6% · 3.9% · 3.5% · 7.4% | 0 |
| 10 | bunched | lr250 | 4 | 3.3% | 2.2% | – | 0.64 | 134.3% | 1151/1780 ms (1) | 1724/2287 ms (2) | 40.1% · 48.6% · 2.2% · 1.0% · 2.0% · 6.2% | 0 |
| 10 | bunched | lr500 | 1 | 95.8% | 95.3% | – | 0.00 | 36.7% | 3/5 ms (1) | 3/5 ms (1) | 39.2% · 0.0% · 6.8% · 10.9% · 7.0% · 36.1% | 0 |
| 10 | bunched | lr500 | 4 | 16.2% | 14.4% | – | 1.18 | 138.6% | 296/937 ms (1) | 765/1247 ms (2) | 32.8% · 51.3% · 1.6% · 1.1% · 1.5% · 11.7% | 0 |
| 10 | bunched | fast1m | 1 | 96.4% | 95.2% | – | 0.00 | 26.3% | 2/2 ms (1) | 2/2 ms (1) | 29.6% · 0.0% · 5.2% · 8.5% · 5.3% · 51.3% | 0 |
| 10 | bunched | fast1m | 4 | 83.2% | 79.4% | – | 0.26 | 82.0% | 2/7 ms (1) | 6/11 ms (2) | 38.0% · 11.0% · 1.7% · 2.3% · 1.7% · 45.3% | 0 |
| 10 | convoy | lr250 | 1 | 53.3% | 46.1% | – | 4.02 | 98.2% | 5/9 ms (1) | 38/43 ms (7) | 15.2% · 73.2% · 2.6% · 2.2% · 2.1% · 4.8% | 0 |
| 10 | convoy | lr250 | 4 | 16.5% | 12.1% | – | 0.95 | 147.6% | 154/514 ms (1) | 212/212 ms (7) | 44.0% · 45.7% · 1.9% · 0.9% · 1.5% · 6.0% | 0 |
| 10 | convoy | lr500 | 1 | 83.6% | 77.3% | – | 6.34 | 78.2% | 3/3 ms (1) | 21/21 ms (7) | 10.4% · 76.8% · 1.8% · 1.7% · 1.5% · 7.8% | 0 |
| 10 | convoy | lr500 | 4 | 38.6% | 27.5% | – | 1.95 | 127.7% | 8/27 ms (1) | 32/48 ms (6) | 28.6% · 59.0% · 1.2% · 0.6% · 1.0% · 9.5% | 0 |
| 10 | convoy | fast1m | 1 | 89.2% | 86.6% | – | 6.88 | 50.6% | 2/2 ms (1) | 11/15 ms (6) | 8.7% · 72.8% · 1.5% · 2.1% · 1.3% · 13.4% | 0 |
| 10 | convoy | fast1m | 4 | 58.5% | 44.3% | – | 3.32 | 110.2% | 3/8 ms (1) | 14/25 ms (7) | 18.4% · 63.9% · 0.8% · 0.6% · 0.7% · 15.7% | 0 |
| 50 | bunched | lr250 | 1 | 0.1% | 0.0% | – | 2.21 | 195.9% | 2073/3112 ms (1) | 2113/2925 ms (2) | 3.3% · 73.9% · 2.1% · 9.3% · 7.1% · 4.3% | 0 |
| 50 | bunched | lr250 | 4 | 0.0% | 0.0% | – | 0.92 | 201.7% | 2840/3638 ms (1) | 2881/3592 ms (2) | 10.0% · 69.6% · 1.9% · 5.8% · 8.7% · 4.0% | 0 |
| 50 | bunched | lr500 | 1 | 0.1% | 0.0% | – | 5.24 | 209.4% | 1238/1510 ms (1) | 1260/1605 ms (2) | 3.3% · 77.3% · 1.2% · 7.5% · 3.6% · 7.0% | 0 |
| 50 | bunched | lr500 | 4 | 0.0% | 0.0% | – | 1.90 | 215.4% | 1537/1933 ms (1) | 1614/1925 ms (2) | 10.0% · 73.5% · 1.1% · 4.4% · 4.2% · 6.8% | 0 |
| 50 | bunched | fast1m | 1 | 18.1% | 17.6% | – | 16.36 | 231.1% | 281/606 ms (1) | 303/616 ms (2) | 3.2% · 79.7% · 0.6% · 3.4% · 1.3% · 11.9% | 0 |
| 50 | bunched | fast1m | 4 | 0.4% | 0.2% | – | 5.21 | 240.8% | 677/947 ms (1) | 699/988 ms (2) | 8.8% · 75.9% · 0.6% · 1.5% · 1.6% · 11.6% | 0 |
| 50 | convoy | lr250 | 1 | 22.8% | 0.0% | 22.8% | 10.21 | 91.3% | 5/6 ms (1) | 98/114 ms (16) | 4.8% · 82.9% · 0.8% · 3.7% · 3.4% · 4.5% | 0 |
| 50 | convoy | lr250 | 4 | 5.2% | 0.0% | 4.4% | 3.13 | 149.2% | 265/647 ms (1) | 216/654 ms (16) | 15.5% · 73.6% · 0.7% · 2.7% · 2.8% · 4.8% | 0 |
| 50 | convoy | lr500 | 1 | 43.3% | 0.0% | 52.1% | 19.87 | 76.7% | 3/3 ms (1) | 58/68 ms (16) | 3.0% · 84.6% · 0.5% · 2.5% · 2.2% · 7.1% | 0 |
| 50 | convoy | lr500 | 4 | 14.3% | 0.0% | 12.7% | 5.67 | 130.4% | 10/31 ms (1) | 68/91 ms (16) | 10.2% · 77.8% · 0.4% · 2.0% · 1.9% · 7.7% | 0 |
| 50 | convoy | fast1m | 1 | 50.0% | 0.0% | 66.7% | 22.94 | 48.5% | 2/2 ms (1) | 32/37 ms (16) | 2.3% · 80.5% · 0.4% · 2.5% · 1.7% · 12.6% | 0 |
| 50 | convoy | fast1m | 4 | 25.9% | 0.0% | 27.4% | 10.87 | 114.0% | 5/10 ms (1) | 35/45 ms (16) | 6.0% · 78.4% · 0.3% · 1.3% · 1.1% · 12.9% | 0 |
| 100 | bunched | lr250 | 1 | 0.1% | 0.1% | – | 2.38 | 258.0% | 2758/3502 ms (1) | 2912/3588 ms (2) | 1.9% · 70.8% · 1.6% · 12.0% · 9.4% · 4.3% | 0 |
| 100 | bunched | lr250 | 4 | 0.0% | 0.0% | – | 1.12 | 265.3% | 3286/4550 ms (1) | 3411/4663 ms (2) | 6.4% · 69.5% · 1.5% · 9.3% · 9.3% · 4.0% | 0 |
| 100 | bunched | lr500 | 1 | 0.2% | 0.1% | – | 6.93 | 274.9% | 1472/2021 ms (1) | 1520/2095 ms (2) | 2.0% · 75.8% · 0.9% · 10.6% · 3.7% · 7.0% | 0 |
| 100 | bunched | lr500 | 4 | 0.0% | 0.0% | – | 2.92 | 280.3% | 1859/2480 ms (1) | 1864/2449 ms (2) | 6.5% · 77.8% · 0.9% · 4.9% · 3.3% · 6.7% | 0 |
| 100 | bunched | fast1m | 1 | 0.9% | 0.8% | – | 19.25 | 313.1% | 592/812 ms (1) | 1059/1059 ms (3) | 2.0% · 77.7% · 0.4% · 6.6% · 1.2% · 12.1% | 0 |
| 100 | bunched | fast1m | 4 | 0.1% | 0.0% | – | 6.76 | 315.4% | 829/1056 ms (1) | 1046/1046 ms (3) | 6.0% · 77.6% · 0.4% · 3.0% · 1.4% · 11.6% | 0 |
| 100 | convoy | lr250 | 1 | 13.0% | 0.0% | 28.5% | 11.97 | 96.2% | 5/8 ms (1) | 97/118 ms (16) | 2.9% · 82.4% · 0.5% · 5.6% · 4.1% · 4.6% | 0 |
| 100 | convoy | lr250 | 4 | 2.7% | 0.0% | 4.8% | 3.46 | 156.7% | 230/717 ms (1) | 229/778 ms (16) | 9.8% · 76.5% · 0.4% · 4.9% · 3.6% · 4.7% | 0 |
| 100 | convoy | lr500 | 1 | 23.5% | 0.0% | 59.5% | 21.68 | 76.3% | 3/3 ms (1) | 58/68 ms (16) | 2.0% · 83.0% · 0.3% · 4.3% · 3.0% · 7.3% | 0 |
| 100 | convoy | lr500 | 4 | 7.6% | 0.0% | 14.3% | 6.11 | 131.8% | 9/23 ms (1) | 65/86 ms (16) | 7.1% · 78.4% · 0.3% · 3.8% · 2.7% · 7.7% | 0 |
| 100 | convoy | fast1m | 1 | 25.9% | 0.0% | 71.5% | 24.09 | 47.9% | 1/2 ms (1) | 31/37 ms (16) | 1.6% · 78.9% · 0.3% · 4.1% · 2.4% · 12.7% | 0 |
| 100 | convoy | fast1m | 4 | 12.8% | 0.0% | 28.0% | 10.80 | 111.1% | 5/10 ms (1) | 35/45 ms (16) | 4.7% · 77.5% · 0.2% · 2.7% · 1.8% · 13.0% | 0 |
| 200 | bunched | lr250 | 1 | 0.0% | 0.0% | – | 1.79 | 364.1% | 3665/5016 ms (1) | 3839/4967 ms (2) | 1.1% · 66.2% · 2.2% · 16.9% · 9.2% · 4.4% | 0 |
| 200 | bunched | lr250 | 4 | 0.0% | 0.0% | – | 0.96 | 364.3% | 3625/5398 ms (1) | 3775/5288 ms (2) | 3.9% · 58.8% · 2.2% · 14.8% · 16.5% · 3.8% | 0 |
| 200 | bunched | lr500 | 1 | 0.0% | 0.0% | – | 6.36 | 398.6% | 1803/2232 ms (1) | 1861/2388 ms (2) | 1.2% · 73.6% · 1.3% · 13.7% · 2.9% · 7.3% | 0 |
| 200 | bunched | lr500 | 4 | 0.0% | 0.0% | – | 2.60 | 394.3% | 2208/2682 ms (1) | 2119/2119 ms (3) | 4.0% · 71.8% · 1.2% · 12.4% · 3.6% · 7.0% | 0 |
| 200 | bunched | fast1m | 1 | 0.0% | 0.0% | – | 22.28 | 451.8% | 782/994 ms (1) | 701/701 ms (3) | 1.2% · 74.3% · 0.6% · 10.2% · 1.4% · 12.3% | 0 |
| 200 | bunched | fast1m | 4 | 0.1% | 0.1% | – | 8.53 | 450.0% | 939/1220 ms (1) | 901/901 ms (3) | 3.8% · 76.5% · 0.6% · 5.8% · 1.4% · 11.8% | 0 |
| 200 | convoy | lr250 | 1 | 6.0% | 0.0% | 25.0% | 10.97 | 95.5% | 5/8 ms (1) | 99/113 ms (16) | 1.5% · 81.5% · 0.5% · 7.4% · 4.3% · 4.8% | 0 |
| 200 | convoy | lr250 | 4 | 1.3% | 0.0% | 4.4% | 3.30 | 153.0% | 216/674 ms (1) | 203/633 ms (16) | 5.7% · 78.2% · 0.5% · 6.6% · 4.1% · 4.8% | 0 |
| 200 | convoy | lr500 | 1 | 11.3% | 0.0% | 56.4% | 20.80 | 77.5% | 3/3 ms (1) | 57/66 ms (16) | 1.1% · 81.5% · 0.4% · 6.0% · 3.3% · 7.6% | 0 |
| 200 | convoy | lr500 | 4 | 3.8% | 0.0% | 13.9% | 5.92 | 127.1% | 7/22 ms (1) | 64/80 ms (16) | 4.2% · 78.8% · 0.4% · 5.6% · 3.2% · 7.8% | 0 |
| 200 | convoy | fast1m | 1 | 13.1% | 0.0% | 72.7% | 24.49 | 47.7% | 2/2 ms (1) | 32/37 ms (16) | 0.9% · 77.7% · 0.3% · 5.3% · 2.7% · 13.1% | 0 |
| 200 | convoy | fast1m | 4 | 6.9% | 0.0% | 29.9% | 11.63 | 113.7% | 2/7 ms (1) | 34/41 ms (16) | 2.8% · 77.2% · 0.3% · 4.3% · 2.2% · 13.2% | 0 |

The talkers' timing, which the seed sets, moves the results by several points, so the rulings for five bunched boxes use seeds 1 to 5 (delivery for each seed, then the mean and the worst; and the busiest channel's highest):

| Radio | Talkers | Seeds 1–5 | Mean | Worst | Busiest channel |
|---|---|---|---|---|---|
| lr250 | 2 | 97.0 · 97.5 · 95.8 · 96.7 · 97.3% | 96.9% | 95.8% | 64.8% |
| lr250 | 3 | 88.7 · 95.0 · 83.9 · 94.6 · 74.3% | 87.3% | 74.3% | 102.2% |
| lr250 | 4 | 11.9 · 28.4 · 20.1 · 25.7 · 42.8% | 25.8% | 11.9% | 120.4% |
| lr500 | 2 | 97.8 · 97.7 · 97.0 · 97.0 · 97.7% | 97.4% | 97.0% | 42.7% |
| lr500 | 3 | 96.8 · 97.5 · 88.3 · 96.0 · 96.5% | 95.0% | 88.3% | 63.8% |
| lr500 | 4 | 92.7 · 95.6 · 89.9 · 97.0 · 87.8% | 92.6% | 87.8% | 81.0% |
| fast1m | 2 | 98.0 · 97.6 · 97.5 · 97.7 · 97.7% | 97.7% | 97.5% | 28.5% |
| fast1m | 3 | 97.8 · 97.8 · 94.7 · 97.9 · 97.7% | 97.2% | 94.7% | 40.9% |
| fast1m | 4 | 94.3 · 97.2 · 95.8 · 97.8 · 90.6% | 95.1% | 90.6% | 53.5% |

**Reading it:**

- **Small groups work, within limits.** Five boxes bunched together carry one or two talkers at 97–98% at every speed. Four talkers average 95% at 1 Mbps (worst seed 91%) and 93% at 500 kbps, where they need 81% of the channel, and don't fit at 250 kbps (26%): their voice alone needs the whole channel.
- **The relay rule doesn't scale yet. This is the main finding.** Relays take 28–85% of the airtime in every convoy. In a bunch they should take next to none, and they do in the runs that work (at most 0.13 relays per frame), but they take 49–80% in the runs that collapse:
  - **Down a line** where each box hears two places either side, the sender's beacon never lists the receiver's farthest neighbour. So nearly every box relays every packet, and each frame goes out about 5 times on every stretch of road.
  - **In a bunch,** nobody should relay, but only while every box's neighbour list is complete. A box drops a neighbour whose beacons it misses for three intervals in a row (a talker's own box misses many while it sends), and a beacon lists at most 16 boxes. Either way, the boxes see a neighbour the sender didn't list, and every box relays that sender's packets. The relays cause collisions, which lose more beacons, and the group collapses. At 500 kbps, 10 boxes with four talkers get 16%, and 50 boxes with one talker get 0.1%. At 250 kbps, even 10 boxes with one talker get 29%.
- **Box-to-phone Wi-Fi is the next biggest load:** 36–51% of the airtime in the 10-box bunches that don't collapse, because every box passes every packet to its phone on the same channel.
- **Echoes:** at 100 boxes, each phone echoes every rider's heartbeats: about as many frames as the voice itself.
- **Long convoys:** a frame goes 16 hops at most (the ttl), and delivery 8–16 hops away is 4–73%.
- **The model is pessimistic under heavy load.** It redraws a waiting sender's backoff after every busy spell, where 802.11 freezes it, so it overstates collisions when many boxes wait.

**Rulings (Plan C, Task 6):**

1. **Default radio speed:** the test is the slowest speed at which 5 bunched boxes with 4 talkers get at least 95% delivery, with the busiest channel at 70% or less. Over five seeds, only 1 Mbps passes, and only on average: 95.1% (worst seed 90.6%) at 53%. 500 kbps gets 92.6% at 81%, and 250 kbps 25.8%. By the test, the default would become 1 Mbps. **Ruling: the default stays 500 kbps until FT1 and FT2.** The pass is within the spread between seeds, the long-range preamble behind the 500 kbps airtime is an assumption, and reach is what the box is for. Both field tests try every speed. FT2 compares four talkers at 1 Mbps with three at 500 kbps (95.0% on average, worst seed 88.3%), and sets N.
2. **Phones' Wi-Fi share:** under 30% in every 50-box run, but only because relays take the airtime; it's 36–51% in the 10-box bunches that don't collapse. So the todo item "Bundle box-to-phone packets every 20 ms" is added anyway.
3. **Echoes:** not the biggest share after voice in the 100-box runs: relays lead in all of them, and after relays, phone frames lead in 7 of 12 and echoes in 5. But echoes grow with the square of the group, and at 100 boxes they're as many frames as four talkers' voice. So "Scale echoes with group size" is added anyway.
4. **Long convoys:** delivery 8+ hops away in a 200-box convoy is 4–73%, under 95%. Recorded beside D21.
5. **The relay rule** gets its own todo item (M1), to be simulated before the 10-box bench: boxes that relay only when the sender names them.

### 2026-12-02 Simulation (Plan F: sender-chosen relays)

The same sweep as Plan C's, seed 1, with three changes. Boxes relay by sender-chosen relays (architecture §4.8, D36), any frame keeps a neighbour live, and phones echo less in big groups. Like a box, each simulated box keeps 64 neighbours, and a box keeping 64 names no relays. The columns are as in Plan C's entry.

| Boxes | Layout | Radio | Talkers | Delivery | Worst | 8+ hops | Relays per frame | Busiest channel | Delay p50/p95, 1 hop | Delay p50/p95, most hops | Airtime: voice · relay · beat · echo · beacon · phone | Cap drops |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 5 | bunched | lr250 | 1 | 97.2% | 96.7% | – | 0.00 | 35.4% | 5/7 ms (1) | 5/7 ms (1) | 69.0% · 0.0% · 5.9% · 4.1% · 5.0% · 16.0% | 0 |
| 5 | bunched | lr250 | 4 | 63.7% | 63.1% | – | 0.00 | 117.3% | 23/71 ms (1) | 23/71 ms (1) | 83.3% · 0.0% · 1.8% · 0.9% · 1.5% · 12.5% | 0 |
| 5 | bunched | lr500 | 1 | 97.8% | 97.4% | – | 0.00 | 23.4% | 3/4 ms (1) | 3/4 ms (1) | 61.6% · 0.0% · 5.4% · 3.9% · 4.6% · 24.5% | 0 |
| 5 | bunched | lr500 | 4 | 92.9% | 91.5% | – | 0.00 | 80.2% | 4/6 ms (1) | 4/6 ms (1) | 71.7% · 0.0% · 1.6% · 1.0% · 1.3% · 24.4% | 0 |
| 5 | bunched | fast1m | 1 | 98.0% | 97.6% | – | 0.00 | 15.3% | 2/2 ms (1) | 2/2 ms (1) | 50.9% · 0.0% · 4.5% · 3.3% · 4.0% · 37.4% | 0 |
| 5 | bunched | fast1m | 4 | 94.1% | 92.6% | – | 0.00 | 52.8% | 2/4 ms (1) | 2/4 ms (1) | 59.1% · 0.0% · 1.3% · 0.9% · 1.1% · 37.6% | 0 |
| 5 | convoy | lr250 | 1 | 82.3% | 78.6% | – | 2.40 | 95.1% | 5/8 ms (1) | 15/20 ms (3) | 25.7% · 64.3% · 2.2% · 0.9% · 1.8% · 5.0% | 0 |
| 5 | convoy | lr250 | 4 | 25.1% | 10.7% | – | 0.28 | 137.1% | 176/520 ms (1) | 711/761 ms (3) | 69.2% · 19.8% · 1.5% · 0.4% · 1.2% · 7.8% | 0 |
| 5 | convoy | lr500 | 1 | 93.9% | 90.5% | – | 2.66 | 62.8% | 3/3 ms (1) | 9/12 ms (3) | 22.9% · 63.9% · 2.0% · 1.0% · 1.7% · 8.5% | 0 |
| 5 | convoy | lr500 | 4 | 62.6% | 48.7% | – | 0.78 | 121.5% | 7/18 ms (1) | 16/23 ms (3) | 47.3% · 38.3% · 1.0% · 0.5% · 0.9% · 11.9% | 0 |
| 5 | convoy | fast1m | 1 | 96.3% | 92.1% | – | 2.74 | 37.5% | 1/2 ms (1) | 5/6 ms (3) | 20.8% · 60.2% · 1.8% · 1.0% · 1.6% · 14.5% | 0 |
| 5 | convoy | fast1m | 4 | 61.6% | 45.1% | – | 0.66 | 68.8% | 2/3 ms (1) | 10/17 ms (3) | 45.3% · 31.5% · 1.0% · 0.5% · 0.9% · 20.9% | 0 |
| 10 | bunched | lr250 | 1 | 95.2% | 94.1% | – | 0.00 | 52.1% | 5/10 ms (1) | 5/10 ms (1) | 47.0% · 0.0% · 8.0% · 11.6% · 8.3% · 25.2% | 0 |
| 10 | bunched | lr250 | 4 | 21.1% | 15.6% | – | 0.13 | 127.4% | 269/788 ms (1) | 738/961 ms (2) | 68.0% · 9.9% · 3.0% · 1.8% · 3.1% · 14.2% | 0 |
| 10 | bunched | lr500 | 1 | 96.2% | 95.3% | – | 0.00 | 36.8% | 3/5 ms (1) | 3/5 ms (1) | 39.1% · 0.0% · 6.8% · 10.5% · 7.0% · 36.5% | 0 |
| 10 | bunched | lr500 | 4 | 74.0% | 67.7% | – | 0.00 | 99.2% | 6/13 ms (1) | 6/13 ms (1) | 57.9% · 0.0% · 2.5% · 3.2% · 2.6% · 33.8% | 0 |
| 10 | bunched | fast1m | 1 | 96.6% | 95.9% | – | 0.00 | 26.6% | 2/2 ms (1) | 2/2 ms (1) | 29.3% · 0.0% · 5.2% · 8.4% · 5.4% · 51.7% | 0 |
| 10 | bunched | fast1m | 4 | 83.3% | 79.0% | – | 0.00 | 73.2% | 2/6 ms (1) | 2/6 ms (1) | 42.6% · 0.0% · 1.9% · 2.6% · 1.9% · 51.0% | 0 |
| 10 | convoy | lr250 | 1 | 54.4% | 48.4% | – | 4.35 | 101.6% | 5/10 ms (1) | 40/45 ms (8) | 14.5% · 74.5% · 2.5% · 1.8% · 2.3% · 4.5% | 0 |
| 10 | convoy | lr250 | 4 | 10.5% | 6.0% | – | 1.06 | 151.3% | 290/615 ms (1) | 314/314 ms (7) | 41.9% · 48.4% · 1.8% · 0.8% · 1.6% · 5.4% | 0 |
| 10 | convoy | lr500 | 1 | 84.2% | 80.1% | – | 6.69 | 80.3% | 3/3 ms (1) | 21/26 ms (6) | 10.0% · 77.7% · 1.8% · 1.4% · 1.6% · 7.4% | 0 |
| 10 | convoy | lr500 | 4 | 36.3% | 28.1% | – | 2.21 | 138.5% | 11/39 ms (1) | 28/28 ms (7) | 26.5% · 62.2% · 1.2% · 0.6% · 1.1% · 8.4% | 0 |
| 10 | convoy | fast1m | 1 | 88.2% | 86.3% | – | 7.00 | 51.4% | 2/2 ms (1) | 11/11 ms (7) | 8.4% · 73.6% · 1.5% · 1.9% · 1.4% · 13.1% | 0 |
| 10 | convoy | fast1m | 4 | 58.9% | 49.7% | – | 3.84 | 116.8% | 3/8 ms (1) | 17/17 ms (8) | 16.7% · 67.1% · 0.7% · 0.5% · 0.7% · 14.3% | 0 |
| 50 | bunched | lr250 | 1 | 61.3% | 60.3% | – | 1.35 | 153.3% | 17/300 ms (1) | 51/51 ms (3) | 15.9% · 27.2% · 2.7% · 17.1% · 7.2% · 29.9% | 0 |
| 50 | bunched | lr250 | 4 | 0.3% | 0.1% | – | 0.24 | 158.2% | 775/1058 ms (1) | 804/1130 ms (2) | 39.4% · 16.0% · 2.5% · 10.6% · 6.9% · 24.4% | 0 |
| 50 | bunched | lr500 | 1 | 85.9% | 84.9% | – | 1.36 | 119.9% | 3/40 ms (1) | 10/70 ms (2) | 12.0% · 19.2% · 2.1% · 13.3% · 4.5% · 48.9% | 0 |
| 50 | bunched | lr500 | 4 | 37.3% | 35.3% | – | 0.48 | 193.1% | 16/130 ms (1) | 69/453 ms (3) | 29.5% · 15.2% · 1.3% · 6.4% · 2.9% · 44.6% | 0 |
| 50 | bunched | fast1m | 1 | 94.1% | 93.3% | – | 1.48 | 95.8% | 2/4 ms (1) | 7/7 ms (3) | 8.1% · 14.1% · 1.4% · 7.6% · 2.7% · 66.0% | 0 |
| 50 | bunched | fast1m | 4 | 62.1% | 53.7% | – | 0.89 | 209.7% | 4/12 ms (1) | 8/8 ms (3) | 14.9% · 14.1% · 0.7% · 3.5% · 1.3% · 65.6% | 0 |
| 50 | convoy | lr250 | 1 | 23.7% | 0.0% | 24.6% | 11.15 | 97.9% | 5/9 ms (1) | 100/119 ms (16) | 4.4% · 83.2% · 0.7% · 3.7% · 3.6% · 4.4% | 0 |
| 50 | convoy | lr250 | 4 | 3.3% | 0.0% | 1.8% | 2.94 | 152.4% | 301/556 ms (1) | 401/662 ms (16) | 15.4% · 73.2% · 0.7% · 3.0% · 3.2% · 4.7% | 0 |
| 50 | convoy | lr500 | 1 | 41.7% | 0.0% | 49.5% | 19.45 | 77.8% | 3/3 ms (1) | 59/68 ms (16) | 2.9% · 84.3% · 0.5% · 2.8% · 2.4% · 7.1% | 0 |
| 50 | convoy | lr500 | 4 | 13.8% | 0.0% | 11.7% | 5.77 | 137.2% | 11/37 ms (1) | 71/96 ms (16) | 9.6% · 78.2% · 0.4% · 2.3% · 2.0% · 7.4% | 0 |
| 50 | convoy | fast1m | 1 | 49.0% | 0.0% | 65.5% | 22.65 | 49.8% | 1/2 ms (1) | 32/37 ms (16) | 2.2% · 80.2% · 0.4% · 2.8% · 1.9% · 12.5% | 0 |
| 50 | convoy | fast1m | 4 | 26.1% | 0.0% | 27.6% | 11.34 | 120.9% | 5/10 ms (1) | 36/46 ms (16) | 5.6% · 78.9% · 0.2% · 1.5% · 1.2% · 12.6% | 0 |
| 100 | bunched | lr250 | 1 | 10.1% | 9.7% | – | 0.88 | 205.1% | 498/1072 ms (1) | 481/481 ms (3) | 9.7% · 13.3% · 2.0% · 37.6% · 7.2% · 30.1% | 0 |
| 100 | bunched | lr250 | 4 | 0.0% | 0.0% | – | 0.14 | 200.5% | 1043/1445 ms (1) | 1061/1464 ms (2) | 24.0% · 7.8% · 2.0% · 29.8% · 7.9% · 28.6% | 0 |
| 100 | bunched | lr500 | 1 | 67.2% | 65.8% | – | 0.00 | 210.1% | 4/107 ms (1) | 4/107 ms (1) | 6.8% · 1.7% · 1.2% · 34.4% · 3.5% · 52.3% | 0 |
| 100 | bunched | lr500 | 4 | 18.2% | 14.8% | – | 0.42 | 248.9% | 128/534 ms (1) | 358/358 ms (3) | 22.1% · 10.0% · 1.0% · 14.9% · 2.9% · 49.1% | 0 |
| 100 | bunched | fast1m | 1 | 80.4% | 79.2% | – | 0.00 | 189.7% | 2/22 ms (1) | 2/22 ms (1) | 4.1% · 0.2% · 0.7% · 22.9% · 1.9% · 70.2% | 0 |
| 100 | bunched | fast1m | 4 | 54.0% | 46.7% | – | 0.17 | 339.4% | 3/27 ms (1) | 6/54 ms (2) | 9.2% · 1.8% · 0.4% · 11.4% · 1.1% · 76.2% | 0 |
| 100 | convoy | lr250 | 1 | 12.1% | 0.0% | 25.7% | 11.49 | 98.9% | 5/8 ms (1) | 99/115 ms (16) | 2.8% · 81.6% · 0.5% · 5.9% · 4.7% · 4.5% | 0 |
| 100 | convoy | lr250 | 4 | 1.2% | 0.0% | 1.5% | 3.10 | 153.8% | 375/628 ms (1) | 444/763 ms (16) | 9.9% · 75.4% · 0.4% · 5.4% · 4.2% · 4.7% | 0 |
| 100 | convoy | lr500 | 1 | 23.1% | 0.0% | 57.6% | 21.71 | 78.2% | 3/3 ms (1) | 58/68 ms (16) | 1.9% · 82.6% · 0.3% · 4.7% · 3.2% · 7.3% | 0 |
| 100 | convoy | lr500 | 4 | 7.5% | 0.0% | 14.1% | 6.36 | 136.9% | 12/40 ms (1) | 71/100 ms (16) | 6.8% · 78.5% · 0.3% · 4.1% · 2.9% · 7.5% | 0 |
| 100 | convoy | fast1m | 1 | 25.8% | 0.0% | 71.0% | 24.08 | 47.9% | 2/2 ms (1) | 32/37 ms (16) | 1.5% · 78.5% · 0.3% · 4.4% · 2.6% · 12.7% | 0 |
| 100 | convoy | fast1m | 4 | 12.9% | 0.0% | 27.9% | 11.35 | 118.7% | 5/11 ms (1) | 36/46 ms (16) | 4.4% · 77.8% · 0.2% · 3.0% · 1.9% · 12.8% | 0 |
| 200 | bunched | lr250 | 1 | 0.0% | 0.0% | – | 0.32 | 285.6% | 1615/2783 ms (1) | 1867/3148 ms (2) | 2.7% · 3.6% · 2.9% · 58.7% · 11.4% · 20.8% | 0 |
| 200 | bunched | lr250 | 4 | 0.2% | 0.1% | – | 0.04 | 261.7% | 1618/2421 ms (1) | 1781/2296 ms (2) | 12.4% · 2.0% · 3.2% · 44.2% · 13.6% · 24.7% | 0 |
| 200 | bunched | lr500 | 1 | 39.0% | 38.2% | – | 0.00 | 373.7% | 55/454 ms (1) | 55/454 ms (1) | 3.7% · 0.3% · 1.3% · 43.9% · 4.2% · 46.7% | 0 |
| 200 | bunched | lr500 | 4 | 8.5% | 6.1% | – | 0.06 | 359.2% | 316/698 ms (1) | 242/691 ms (2) | 13.9% · 1.0% · 1.4% · 27.0% · 3.8% · 52.8% | 0 |
| 200 | bunched | fast1m | 1 | 59.4% | 58.5% | – | 0.00 | 404.4% | 2/47 ms (1) | 2/47 ms (1) | 1.9% · 0.0% · 0.7% · 31.8% · 1.8% · 63.8% | 0 |
| 200 | bunched | fast1m | 4 | 38.8% | 36.0% | – | 0.09 | 573.1% | 4/67 ms (1) | 8/53 ms (2) | 5.4% · 0.5% · 0.5% · 19.0% · 1.2% · 73.4% | 0 |
| 200 | convoy | lr250 | 1 | 6.2% | 0.0% | 26.5% | 11.89 | 99.7% | 5/8 ms (1) | 99/114 ms (16) | 1.5% · 81.1% · 0.5% · 7.4% · 4.8% · 4.7% | 0 |
| 200 | convoy | lr250 | 4 | 1.1% | 0.0% | 3.1% | 3.15 | 151.4% | 304/567 ms (1) | 330/747 ms (16) | 5.4% · 77.8% · 0.5% · 7.0% · 4.5% · 4.8% | 0 |
| 200 | convoy | lr500 | 1 | 11.0% | 0.0% | 53.5% | 20.78 | 78.2% | 3/3 ms (1) | 58/69 ms (16) | 1.1% · 81.0% · 0.4% · 6.4% · 3.6% · 7.5% | 0 |
| 200 | convoy | lr500 | 4 | 3.8% | 0.0% | 14.7% | 6.51 | 138.3% | 11/33 ms (1) | 70/95 ms (16) | 4.0% · 78.7% · 0.3% · 5.9% · 3.4% · 7.6% | 0 |
| 200 | convoy | fast1m | 1 | 12.9% | 0.0% | 71.7% | 24.11 | 48.2% | 1/2 ms (1) | 32/37 ms (16) | 0.8% · 77.2% · 0.3% · 5.8% · 2.9% · 13.0% | 0 |
| 200 | convoy | fast1m | 4 | 6.8% | 0.0% | 29.6% | 12.11 | 122.3% | 3/8 ms (1) | 35/43 ms (16) | 2.7% · 77.1% · 0.2% · 4.5% · 2.4% · 13.0% | 0 |

The rows whose delivery moved by more than 5 points against Plan C:

| Boxes | Layout | Radio | Talkers | Delivery, Plan C | Delivery, Plan F | Relays per frame, Plan C | Plan F |
|---|---|---|---|---|---|---|---|
| 5 | bunched | lr250 | 4 | 11.9% | 63.7% | 0.32 | 0.00 |
| 10 | bunched | lr250 | 1 | 28.6% | 95.2% | 2.31 | 0.00 |
| 10 | bunched | lr250 | 4 | 3.3% | 21.1% | 0.64 | 0.13 |
| 10 | bunched | lr500 | 4 | 16.2% | 74.0% | 1.18 | 0.00 |
| 10 | convoy | lr250 | 4 | 16.5% | 10.5% | 0.95 | 1.06 |
| 50 | bunched | lr250 | 1 | 0.1% | 61.3% | 2.21 | 1.35 |
| 50 | bunched | lr500 | 1 | 0.1% | 85.9% | 5.24 | 1.36 |
| 50 | bunched | lr500 | 4 | 0.0% | 37.3% | 1.90 | 0.48 |
| 50 | bunched | fast1m | 1 | 18.1% | 94.1% | 16.36 | 1.48 |
| 50 | bunched | fast1m | 4 | 0.4% | 62.1% | 5.21 | 0.89 |
| 100 | bunched | lr250 | 1 | 0.1% | 10.1% | 2.38 | 0.88 |
| 100 | bunched | lr500 | 1 | 0.2% | 67.2% | 6.93 | 0.00 |
| 100 | bunched | lr500 | 4 | 0.0% | 18.2% | 2.92 | 0.42 |
| 100 | bunched | fast1m | 1 | 0.9% | 80.4% | 19.25 | 0.00 |
| 100 | bunched | fast1m | 4 | 0.1% | 54.0% | 6.76 | 0.17 |
| 200 | bunched | lr500 | 1 | 0.0% | 39.0% | 6.36 | 0.00 |
| 200 | bunched | lr500 | 4 | 0.0% | 8.5% | 2.60 | 0.06 |
| 200 | bunched | fast1m | 1 | 0.0% | 59.4% | 22.28 | 0.00 |
| 200 | bunched | fast1m | 4 | 0.1% | 38.8% | 8.53 | 0.09 |

**After the start of a ride.** The sweep measures from 3 s after the boxes start. In big groups that's still the start of a ride: beacons come every 5–10 s, so neighbour tables are filling, and every phone is echoing every rider's first heartbeat. The same bunched groups, measured from 30 s:

| Boxes | Radio | Talkers | Delivery | Relays per frame | Busiest channel | Box-to-phone share of airtime |
|---|---|---|---|---|---|---|
| 50 | lr250 | 1 | 96.2% | 0.00 | 93.4% | 60.5% |
| 50 | lr250 | 4 | 7.0% | 0.03 | 161.6% | 35.2% |
| 50 | lr500 | 1 | 97.3% | 0.00 | 78.9% | 72.8% |
| 50 | lr500 | 4 | 66.6% | 0.04 | 206.8% | 67.8% |
| 50 | fast1m | 1 | 97.6% | 0.00 | 69.6% | 83.4% |
| 50 | fast1m | 4 | 71.3% | 0.00 | 185.9% | 81.2% |
| 100 | lr250 | 1 | 79.9% | 0.00 | 177.2% | 58.0% |
| 100 | lr250 | 4 | 1.0% | 0.00 | 198.4% | 43.8% |
| 100 | lr500 | 1 | 92.0% | 0.00 | 149.2% | 76.9% |
| 100 | lr500 | 4 | 55.8% | 0.00 | 311.7% | 76.3% |
| 100 | fast1m | 1 | 96.5% | 0.00 | 130.4% | 89.1% |
| 100 | fast1m | 4 | 70.2% | 0.00 | 333.3% | 89.1% |
| 200 | lr250 | 1 | 15.0% | 0.00 | 311.4% | 37.0% |
| 200 | lr250 | 4 | 0.2% | 0.00 | 266.8% | 34.8% |
| 200 | lr500 | 1 | 65.5% | 0.00 | 338.5% | 62.4% |
| 200 | lr500 | 4 | 19.8% | 0.00 | 387.2% | 62.2% |
| 200 | fast1m | 1 | 83.0% | 0.00 | 326.4% | 82.2% |
| 200 | fast1m | 4 | 60.3% | 0.00 | 630.9% | 88.5% |

Five bunched boxes over seeds 1 to 5, as in Plan C's entry:

| Radio | Talkers | Seeds 1–5 | Mean | Worst | Busiest channel |
|---|---|---|---|---|---|
| lr250 | 2 | 97.4 · 97.5 · 96.6 · 95.8 · 97.4% | 97.0% | 95.8% | 64.8% |
| lr250 | 3 | 94.8 · 95.3 · 86.6 · 94.3 · 93.5% | 92.9% | 86.6% | 94.8% |
| lr250 | 4 | 63.7 · 63.4 · 64.5 · 58.7 · 61.1% | 62.3% | 58.7% | 118.3% |
| lr500 | 2 | 97.8 · 97.8 · 96.6 · 96.9 · 97.5% | 97.3% | 96.6% | 42.7% |
| lr500 | 3 | 96.8 · 97.5 · 88.2 · 96.6 · 97.0% | 95.2% | 88.2% | 61.8% |
| lr500 | 4 | 92.9 · 95.8 · 89.8 · 97.0 · 87.6% | 92.6% | 87.6% | 80.9% |
| fast1m | 2 | 97.8 · 98.0 · 97.6 · 97.5 · 97.7% | 97.7% | 97.5% | 28.0% |
| fast1m | 3 | 97.6 · 97.9 · 95.4 · 97.8 · 97.9% | 97.3% | 95.4% | 40.8% |
| fast1m | 4 | 94.1 · 97.4 · 96.3 · 97.9 · 89.9% | 95.1% | 89.9% | 53.4% |

**Reading it:**

- **Bunched groups no longer collapse.**
  - Once a ride has settled, relays in a bunch are at or near zero at every size, 0.04 per frame at most.
  - With one talker, 50 boxes get 96–98% at every speed, and 100 boxes get 80% at 250 kbps, 92% at 500 kbps and 96.5% at 1 Mbps.
  - Under Plan C's rule, every 50-box run was under 20%.
  - Just after the start, the sweep's big-group rows still show some relays (up to 1.5 per frame), while neighbour tables fill.
- **Lines are unchanged:** on average 0.5 points below Plan C, between −6.0 and +2.5 points. In a line, two relays for each far box means nearly every box relays, as before.
- **Above 64 boxes in range of each other, a box names no relays.** A box keeps 64 neighbours. With more around, it can't tell a box it has forgotten from one two hops away, so it would name relays everywhere. In a group that dense, everyone hears everyone anyway.
- **What still limits big bunches is box-to-phone traffic.** Each box passes every packet to its phone on the same channel. That's 35–89% of the airtime in the settled runs above, and more than the channel carries at 100 boxes with four talkers. Bundling box-to-phone packets stays a todo M2 item.
- **The simulator is ahead of the app on heartbeats.** It scales heartbeats with group size, as architecture §5.4 says, but the app still sends one a second (todo M2). Up to 10 riders that's the same; for big groups, these results assume less heartbeat traffic than today's app sends.
- **Small groups at 500 kbps and 1 Mbps are as before,** within a point. At 250 kbps, five boxes with four talkers rose from 12% to 64%: under Plan C's rule, missed beacons on that slow, busy channel set off relays. The default-radio ruling from Plan C's entry stands: 500 kbps until FT1 and FT2.

**Echoes (Plan F, Task 4):** phones now echo the 1st and every (5 × ⌈riders ÷ 10⌉)th heartbeat from each rider, where they echoed the 1st and every 5th.
- **The 20-second sweep can't show this.** At 100 riders heartbeats come every 10 s, so each phone hears each rider only 2 or 3 times, and nearly every echo is the first, which is always echoed.
- **Over 2 minutes at 100 boxes** ("before" echoes the 1st and every 5th):

  | Layout | Radio | Talkers | Echo share, before → after | Delivery, before → after |
  |---|---|---|---|---|
  | Bunched | 500 kbps | 1 | 20.6% → 10.6% | 81.0% → 89.5% |
  | Bunched | 1 Mbps | 1 | 14.1% → 6.4% | 87.1% → 93.1% |
  | Bunched | 1 Mbps | 4 | 5.2% → 2.7% | 63.1% → 66.6% |
  | Line | 500 kbps | 1 | 2.7% → 1.5% | 24.1% → 24.9% |
  | Line | 1 Mbps | 4 | 1.7% → 0.8% | 13.3% → 13.5% |

- **The first echoes still come in a burst.** Every phone echoes every rider's first heartbeat, so 100 riders starting together send about 10,000 echoes in the first 10 seconds. Spreading the first echoes out in big groups is a todo M2 item.

**Rulings (Plan F, Task 3):** no bunched group of up to 50 is under 50% with one talker (the lowest is 61%, at 250 kbps in the sweep), and lines lost 0.5 points on average, under the 5 the plan allows. So neither needs a new todo item. The todo relay item is done, up to 64 boxes in range of each other.

# Plan F: Mesh Relays That Scale Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The box mesh keeps working as groups grow. Riders bunched together stop flooding the channel with relays, strung-out lines keep their delivery, and echoes thin out in big groups. The simulator proves each change before the boxes run it.

**Architecture:**
- **Sender-chosen relays replace the neighbour-difference rule** (architecture §4.8):
  - Each box names, in its beacon, the neighbours that relay for it. They're the fewest that reach every box two hops away, twice where two can.
  - A box relays only for a sender that named it.
  - The same rules run in three places: `vroo_protocol` (Dart, the reference), `vw_mesh` (C, the boxes) and `sim/`.
- **Any frame keeps a neighbour live,** not only its beacon. Under load, a box no longer forgets the neighbours it's hearing.
- **Echoes scale with group size** in `GroupLink`, as box beacons already do. (The phones' heartbeat still runs every second: todo M2.)

**Tech Stack:** Dart 3.13 (`vroo_protocol`, `sim/`), Flutter 3.47 (the app), C99 in `vroo_wire` with host tests, and ESP-IDF v5.5.6 for the firmware build. No new dependencies.

**Spec:**
- docs/spec.md: GR2, G11, BX8 and §10 U11.
- docs/architecture.md: §4.8 (the rule this plan replaces), §4.10, §5.2 (the beacon table) and §5.4.
- docs/test-plan.md §5, "2026-12-01 Simulation (Plan C)": the findings this plan answers.
- **The spike behind this plan** (2026-12-01; a throwaway copy of the simulator, seed 1):

  | Layout | Radio | Talkers | Plan C rule | Sender-chosen, one relay per far box | Sender-chosen, two relays, any-frame liveness |
  |---|---|---|---|---|---|
  | 20 bunched | 1 Mbps | 4 | 2.1% | 89.6% | 89.4% |
  | 50 bunched | 1 Mbps | 1 | 18.1% | 91.5% | 92.3% |
  | 10 bunched | 500 kbps | 4 | 16.2% | 73.1% | 74.5% |
  | 10 in a line | 500 kbps | 1 | 83.6% | 54.1% | 84.2% |
  | 50 in a line | 500 kbps | 1 | 43.3% | 31.8% | 40.1% |

  - **One relay per far box** fixes bunches, but breaks lines: one missed copy ends the chain.
  - **Two relays per far box, with any-frame liveness,** fixes bunches and keeps lines as they were.
  - **Bundling box-to-phone packets** helped small bunches with several talkers, but was mixed elsewhere. It stays a todo M2 item, outside this plan.

**Where this sits:** M1, the todo item "The relay rule doesn't scale". It runs after Plan C's code and before Plan C's bench, so the boxes are first tested with the rule they'll keep. Not in this plan:
- bundling box-to-phone packets (todo M2)
- the hidden-terminal losses down long lines, which the simulator overstates (its carrier sense reaches only as far as decoding)
- any device step: the founder tests later (2026-12-01)

## Global Constraints

- **Plans A, B, C and E still apply:**
  - protocol v1, the SPDX line on every new file, permissive dependencies only, and no proprietary SDKs (D34)
  - the founder commits: each task ends with a hand-over (changed files and a suggested message), and the executor never commits
  - no personal data in the repository
- **The relay rule, normative for Dart, C and the simulator:**
  - **Two-hop boxes:** a box's two-hop set is every box its live neighbours' last beacons list, less its live neighbours and itself.
  - **Need:** each two-hop box needs as many relays as neighbours list it, up to 2.
  - **Choosing:** first, every neighbour that is the only one to list some two-hop box. Then, over and over, the neighbour that lists the most two-hop boxes still in need. Stop when no box is in need, or no neighbour helps. Never name more than 8 in all; wherever there's a choice, take the stronger signal, then the lower box ID.
  - **Recompute** the relays each time the box builds a beacon.
  - **Relaying:** a box relays a packet (ttl above 1, sent on with ttl − 1) only if the box it heard it from is a live neighbour whose last beacon named it. Packets from unknown senders aren't relayed.
  - **A later copy:** a packet seen but not yet relayed is relayed when a later copy comes from a box that named this one. It's relayed once only, and phones get only the first copy.
  - **Its own phones' packets** always go out on the air.
- **Liveness:**
  - Any frame from a neighbour keeps it live: a beacon, or a packet of this group. A packet refreshes a neighbour only while it's still live; once expired, only a beacon brings it back.
  - A neighbour expires 3 × the interval its last beacon stated, plus 500 ms, after its last frame.
  - A packet from a MAC whose beacon hasn't been heard makes no neighbour.
- **BOX_BEACON layout:**
  - version 1, type `0x12`, box ID u32, firmware version u16, interval u8 (tenths, 10–100), neighbours u8
  - listed k u8 (0–32), then k × (box ID u32, RSSI i8), strongest first
  - relays r u8 (0–8), then r × box ID u32
  - At most 212 bytes with the envelope, so it still fits ESP-NOW's 250.
  - A beacon whose counts overrun the frame, or exceed 32 or 8, is refused.
  - The firmware version stays 2: Plan C's beacon layout never shipped.
- **BOX_STATUS is unchanged:** it still lists the 16 strongest neighbours for the phone.
- **Echoes:** a phone echoes the 1st and every (5 × max(1, ⌈riders / 10⌉))th heartbeat it hears from each rider. riders = the riders it hears + 1. Up to 10 riders, that's every 5th, as now.
- **Box memory:** a neighbour entry keeps up to 32 listed IDs and 8 relays. The mesh state stays static, about 55 KB.

## Review Focus

1. **A bunch bigger than a beacon list.** 40 boxes that all hear each other, whose beacons list only 32 each, name no relays and relay nothing. Tests: Task 1 'a bunch names no relays, however big'; Task 2 'a bunch of 40 relays nothing'; Task 3's sweep.
2. **A relay misses a copy down a line.** Two relays per far box keep the line delivering. Tests: Task 1 'a far box listed by three neighbours gets two of them'; Task 3 'a line delivers as the Plan C rule did, with no more relays'.
3. **A neighbour heard only through packets, on a busy channel.** It stays live while its packets keep coming, and it expires on time once everything stops. Test: Task 2 'packets keep a neighbour live, and silence still ends it'.
4. **A first copy from a box that didn't name this one, then a copy from one that did.** It's relayed once, and the phones get it once. Test: Task 2 'a later copy from a box that named this one is relayed once, and phones get one copy'.
5. **Strangers' beacons:** more than 32 listed, more than 8 relays, relays overrunning the frame, or a foreign group's beacon naming this box. Each is ignored and changes nothing. Tests: Task 1 'malformed beacons are refused'; Task 2 'beacons that overrun are ignored, with relays too'.

---

### Task 1: The rule and the beacon in `vroo_protocol`

**Files:**
- Modify:
  - `packages/vroo_protocol/lib/src/box_messages.dart`
  - `lib/src/mesh_rules.dart`
  - `test/box_messages_test.dart`, `test/mesh_rules_test.dart`
  - `tool/gen_c_vectors.dart`
  - `firmware/host_test/vectors.h` (regenerated)
- Docs:
  - **architecture §4.8:** the relay rule and liveness, as in the Global Constraints, with a sentence on why (the simulation).
  - **architecture §5.2:** the beacon row.
  - **decisions.md:** D36, *Claude's call*: sender-chosen relays with two per far box, any-frame liveness, and the spike's table.

**Interfaces:**
- Produces:
  ```dart
  const maxBeaconListed = 32, maxBeaconRelays = 8;
  class BoxBeacon { …; final List<int> relays; }   // at most 8; listed now at most 32
  /// The neighbours to name as relays (Global Constraints), from each live neighbour's signal and its last beacon's list.
  Set<int> chooseRelays({required int self, required Map<int, ({int rssi, Set<int> listed})> neighbours});
  /// Whether to relay a packet with [ttl] heard from a sender whose last beacon named [named] (null: unknown sender).
  bool shouldRelay({required int ttl, required int self, required Set<int>? named});
  ```
  `shouldRelay`'s old signature goes: Task 3 moves the simulator to the new one.

- [ ] **Step 1: Write the failing tests.**
  - **mesh_rules_test** (replacing the five old rule tests; the timer test stays):
    - `a bunch names no relays, however big`: self 0; 40 neighbours, each listing 32 of the others (box IDs 1–40, lists drawn from 0–40). Result empty.
    - `down a line with one place either side, both neighbours are named`: self 5; neighbours 4 (lists {3, 5}) and 6 (lists {5, 7}). Result {4, 6}.
    - `down a line with two places either side, all four neighbours are named`: self 10; neighbours 8 {6, 7, 9, 10}, 9 {7, 8, 10, 11}, 11 {9, 10, 12, 13} and 12 {10, 11, 13, 14}, all at −60. Result {8, 9, 11, 12}.
    - `a far box listed by three neighbours gets two of them`: self 0; neighbours 1, 2, 3, each listing {0, 9}, at −50, −60 and −70. Result {1, 2}: the two strongest.
    - `at most 8 relays are named`: self 0; 12 neighbours, each the only one to list its own far box. Result has 8 members.
    - `only a sender that named this box gets a relay`: `shouldRelay(ttl: 16, self: 5, named: {5, 7})` is true. `named: {7}` is false, `named: null` is false, and `ttl: 1` with `named: {5}` is false.
  - **box_messages_test:**
    - `a beacon carries its relays`: a beacon with one listed neighbour and relays [0x0D0E0F, 0x0A0B0C] round-trips, and its length is 8 + 11 + 5 + 1 + 8.
    - The malformed test also refuses: listed 33; relays 9; and relays overrunning the frame (r = 2 with room for 1).
    - The existing 'a beacon travels inside the envelope' gains `relays: const []`, and its length becomes 8 + 11 + 5 + 1.

- [ ] **Step 2: Run them.** `cd packages/vroo_protocol && dart test`. Expected: compile failures for `relays`, `chooseRelays` and the new `shouldRelay`.

- [ ] **Step 3: Implement** the layout, `chooseRelays` and `shouldRelay`, as the Global Constraints say. `chooseRelays` ignores a neighbour's list entries for itself and for its own neighbours, and returns at most 8.

- [ ] **Step 4: Regenerate the vectors.**
  - `VEC_BEACON` becomes box 0xA1B2C3, fw 2, interval 1000, 1 neighbour (0x0D0E0F, −70), relays none. That's what a box sends when its one neighbour lists nobody, so Task 2 produces it byte for byte.
  - `VEC_BEACON_EMPTY` gains the empty relay count.
  - New: `VEC_BEACON_RELAYS`, the round-trip beacon above.
  - Run: `cd packages/vroo_protocol && dart run tool/gen_c_vectors.dart ../../firmware/host_test/vectors.h`.

- [ ] **Step 5: Run the tests.**
  - `cd packages/vroo_protocol && dart test && dart analyze`. Expected: all pass, and no issues.
  - The firmware host tests may now fail on the beacon vectors. Task 2 fixes them, and its first run shows which.

- [ ] **Step 6: Docs**, as listed in Files.

- [ ] **Step 7: Hand over.** Suggested message: `feat(protocol): sender-chosen relays and the beacon that names them`.

---

### Task 2: Sender-chosen relays in `vw_mesh`

**Files:**
- Modify:
  - `firmware/components/vroo_wire/include/vroo_wire.h`, `vroo_wire.c`, `vw_mesh.c`
  - `firmware/host_test/test_vroo_wire.c`

**Interfaces:**
- Consumes: Task 1's layout and vectors.
- Produces:
  ```c
  #define VW_BEACON_LISTED 32
  #define VW_BEACON_RELAYS 8
  #define VW_STATUS_LISTED 16                          // BOX_STATUS keeps 16; VW_BOX_STATUS_MAX uses it
  // vw_neighbour_t: listed[VW_BEACON_LISTED], plus relays_count and relays[VW_BEACON_RELAYS] from its beacon
  // vw_mesh_t: my_relays_count, my_relays[VW_BEACON_RELAYS], recomputed by vw_mesh_beacon
  // vw_dedupe_slot_t gains: bool relayed
  vw_dedupe_slot_t *vw_dedupe_seen(vw_dedupe_t *d, uint32_t src, uint32_t session, uint32_t seq, uint32_t now_ms);
  ```
  `vw_mesh_*` keep their signatures. `vw_mesh_from_air`'s rules become the Global Constraints'. A later copy from a sender that named this box returns result `VW_SEND` with `to_phones` false and `to_air` true.

- [ ] **Step 1: Write the failing host tests.** Each block names its Dart twin where there is one.
  - **Plan C blocks whose rule changes:**
    - 'down a line: the middle box relays' now needs A's beacon to name this box.
    - 'a sender whose beacon has not been heard is relayed for' becomes `an unknown sender isn't relayed`: to_phones and not to_air.
  - `a box named by the sender relays, and one not named doesn't`.
  - `a bunch of 40 relays nothing`: 40 beacons from 40 MACs, each listing 32 of the others and naming no relays, then a packet from one of them. to_phones, not to_air.
  - `a later copy from a box that named this one is relayed once, and phones get one copy`:
    - the first copy, from A (which named nobody), gives SEND with to_phones and not to_air
    - a copy from B (which named this box) gives to_air with ttl − 1 and not to_phones
    - a third copy, from B again, gives DROP_DUP
  - `packets keep a neighbour live, and silence still ends it`: a beacon stating 1000 ms at t = 0, then packets from the same MAC every 1000 ms up to t = 10000. The neighbour is live at 13500 and gone at 13501.
  - `the beacon names the relays this box chose`: the line with one place either side from Task 1 (two beacons). The beacon's relay list holds both neighbours' box IDs.
  - `a box whose one neighbour lists nobody sends VEC_BEACON exactly`.
  - `beacons that overrun are ignored, with relays too`: listed 33, relays 9, relays overrunning the frame, and a foreign group's beacon naming this box. Each gives DROP_TAG and leaves neighbours at 0.
  - `VEC_BEACON_RELAYS decodes into a neighbour that names two relays`.

- [ ] **Step 2: Run them.** `cmake --build firmware/host_test/build && firmware/host_test/build/test_vroo_wire`. Expected: build failure (new fields), or failed asserts.

- [ ] **Step 3: Implement.** The choice runs over at most 64 neighbours of 32 entries each, so a plain loop is fine. Use stack arrays sized by the defines; nothing is allocated.

- [ ] **Step 4: Run the host tests, then build the firmware.**
  - Host tests: `vroo_wire: all tests passed`, with no warnings under `-Wall -Wextra -Wpedantic -Werror`.
  - `cd firmware && idf.py build`: "Project build complete", no warnings, and the DRAM figure recorded in the ledger.
  - `bash firmware/flasher/build.sh`: its manifest check passes.

- [ ] **Step 5: Hand over.** Suggested message: `feat(box): relay only for senders that name this box; any frame keeps a neighbour live`.

---

### Task 3: The simulator on the new rule, and its results

**Files:**
- Modify:
  - `sim/lib/src/sim_box.dart`, `sim/lib/src/scenario.dart`
  - `sim/test/scenario_test.dart`
- Docs:
  - **test-plan §5:** a dated "Simulation (Plan F)" entry.
  - **spec §10 U11**, and **todo:** tick the relay item, or restate what's left.
  - **defensive-publication.md §4.6:** a paragraph on sender-chosen relays, two per far box, and any-frame liveness, so the technique is published prior art (D34).

**Interfaces:**
- Consumes: Task 1's `chooseRelays`, `shouldRelay`, `BoxBeacon.relays` and `maxBeaconListed`.

- [ ] **Step 1: Write the failing tests** in `scenario_test.dart`:
  - `a big bunch carries voice without relays`: 40 boxes, bunched, 1 talker, 2 s, ideal channel. relaysPerFrame is 0 and voiceDelivery is 1.0. Under Plan C's rule, the 16-entry lists make every box relay.
  - `a line delivers as the Plan C rule did, with no more relays`: 10 boxes, convoy, hearRange 2, 1 talker, 500 kbps, 20 s, seed 1. voiceDelivery ≥ 0.80 and relaysPerFrame ≤ 7. Plan C's rule gave 83.6% and 6.34.
  - The Plan C tests stay. The chain still relays exactly 4.0 per frame: in a line with one place either side, every middle box is named.

- [ ] **Step 2: Run them.** `cd sim && dart test`. Expected: the big-bunch test fails (relays above 0); the others may pass.

- [ ] **Step 3: Implement.**
  - **Neighbours:** `SimBox` keeps each neighbour's listed set and relays from its beacon, and any frame from a known neighbour refreshes it.
  - **Beacons:** `beacon()` lists up to 32 and names `chooseRelays(…)`. A beacon costs 19 + 5k + 1 + 4r bytes.
  - **Relaying:** relay by `shouldRelay(ttl:, self:, named:)`, on the first copy or on a later copy from a sender that named this box, once per packet.

- [ ] **Step 4: Run the tests.** `cd sim && dart test && dart analyze`. Expected: all pass, and no issues.

- [ ] **Step 5: Run the sweep, and write it up.**
  - `cd sim && dart run bin/vroo_sim.dart sweep`, with the output kept in the scratchpad.
  - The five-seed table for 5 bunched boxes again.
  - In test-plan §5:
    - the new table
    - the change from Plan C row by row, for the rows that moved by more than 5 points
    - a short reading
  - Rule on what's left:
    - If any bunched group of up to 50 still collapses (under 50% with one talker), record why and add a todo item.
    - If lines lose more than 5 points against Plan C on average, record it and add a todo item.
  - Update U11 and the todo line.

- [ ] **Step 6: Hand over.** Suggested message: `feat(sim): the mesh on sender-chosen relays, and its results`.

---

### Task 4: Echoes that scale with group size

**Files:**
- Modify: `app/lib/net/group_link.dart`, `app/test/group_link_test.dart`, `sim/lib/src/scenario.dart`
- Docs: **architecture §5.4**, the echo row; **todo:** tick "Scale echoes with group size".

**Interfaces:**
- Produces: `int echoEvery(int riders)` in `vroo_protocol`'s `mesh_rules.dart`, for the app and the simulator alike: 5 × max(1, ⌈riders / 10⌉).

- [ ] **Step 1: Write the failing tests.**
  - **mesh_rules_test:** `echoes thin out as the group grows`: `[1, 10, 11, 20, 21, 100].map(echoEvery)` is `[5, 5, 10, 10, 15, 50]`.
  - **group_link_test:** `in a group of 20, each rider's 1st and every 10th heartbeat is echoed`:
    - 19 riders each send 11 heartbeats, 1 s apart, all inside fake time.
    - The phone sends 2 echoes to each of them: the 1st and the 11th.
    - A test with 2 riders still echoes the 1st and 6th, as the existing echo tests expect.

- [ ] **Step 2: Run them.** `cd packages/vroo_protocol && dart test`, and `cd app && flutter test test/group_link_test.dart`. Expected: FAIL (`echoEvery` isn't defined).

- [ ] **Step 3: Implement.**
  - In GroupLink, echo when `heard % echoEvery(_peers.length + 1) == 1`.
  - The simulator echoes by the same rule, with riders = boxes.

- [ ] **Step 4: Run all suites:**
  - `dart test` in vroo_protocol and in sim
  - `flutter test && flutter analyze` in the app
  - then the sweep's 100-box rows, to report the echo share before and after in test-plan §5

  Expected: all pass, and no issues.

- [ ] **Step 5: Hand over.** Suggested message: `feat: echoes thin out in big groups`.

**Plan F is done when:**
- Every suite passes: `dart test` in vroo_protocol, vroo_opus, server and sim; `flutter test` in vroo_audio, vroo_net and the app; the firmware host tests; `idf.py build`; and both Kotlin suites.
- The sweep and its write-up are in test-plan §5, and the defensive publication has the technique.

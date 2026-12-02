// SPDX-License-Identifier: GPL-3.0-or-later
//
// vroo_wire: the parts of protocol v1 a box needs (docs/architecture.md §5.2): envelope and header parsing,
// dedupe, and box messages. Plain C99 with no ESP-IDF includes, so the host tests build it too.
#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#define VW_PROTOCOL_VERSION 1
#define VW_HEADER_SIZE 15
#define VW_AEAD_TAG_SIZE 16
#define VW_GROUP_TAG_SIZE 8
#define VW_DEDUPE_WINDOW_MS 10000
#define VW_DEDUPE_SLOTS 2048
#define VW_BOX_MSG_VERSION 1
#define VW_BOX_CONFIG 0x10
#define VW_BOX_STATUS 0x11
#define VW_BOX_STATUS_SIZE 30

typedef struct { uint8_t version, type, ttl; uint32_t src, session, seq; } vw_header_t;

// Splits an envelope into groupTag and packet. False if it's too short to hold a sealed packet (39 bytes).
bool vw_unwrap(const uint8_t *dgram, size_t len, const uint8_t **group_tag, const uint8_t **packet, size_t *packet_len);

// False if the packet is shorter than a header or isn't protocol v1.
bool vw_parse_header(const uint8_t *packet, size_t len, vw_header_t *out);

// relayed: this box has relayed the packet, or never will (its talker cap dropped it).
typedef struct { uint32_t src, session, seq, t_ms; bool used, relayed; } vw_dedupe_slot_t;
typedef struct { vw_dedupe_slot_t slots[VW_DEDUPE_SLOTS]; } vw_dedupe_t;

void vw_dedupe_init(vw_dedupe_t *d);

// The slot for packet (src, session, seq): the live one if it was seen within the window (*first = false), otherwise
// a fresh one, not yet relayed (*first = true). now_ms may wrap around.
vw_dedupe_slot_t *vw_dedupe_note(vw_dedupe_t *d, uint32_t src, uint32_t session, uint32_t seq, uint32_t now_ms,
                                 bool *first);

// True for the first copy of packet (src, session, seq) within the window. now_ms may wrap around.
bool vw_dedupe_first(vw_dedupe_t *d, uint32_t src, uint32_t session, uint32_t seq, uint32_t now_ms);

typedef struct {
    bool has_tag, has_channel, has_password, has_radio, has_tx_power, has_cap, has_ttl;
    uint8_t tag[8];
    uint8_t channel;
    char password[64];
    uint8_t radio;    // a VW_RADIO_* speed
    uint8_t tx_power; // quarter-dBm, 8-80
    uint8_t cap;      // the talker cap N, 1-8
    uint8_t ttl;      // 1-16
} vw_box_config_t;

// False, leaving *out untouched, unless b is a well-formed BOX_CONFIG holding values the box accepts:
// channel 1, 6 or 11, a password of 8-63 printable ASCII characters, and the radio fields' ranges above.
bool vw_decode_box_config(const uint8_t *b, size_t len, vw_box_config_t *out);

typedef struct {
    uint32_t box_id;
    uint16_t fw_version;
    uint32_t uptime_s;
    bool setup_mode;
    uint8_t phones;
    uint32_t rx_from_phones, tx_to_phones, drop_dup, drop_tag;
    // Firmware 2: the mesh counters, the radio settings, and the least free stack and heap in bytes.
    uint32_t rx_from_boxes, tx_to_boxes, relayed, drop_cap, drop_air;
    uint8_t radio, tx_power, cap, ttl;
    uint16_t stack_free_min;
    uint32_t heap_free_min;
} vw_box_status_t;

// ---- The box mesh (architecture §4.8): what to do with each frame from a phone or from the air.

#define VW_BOX_BEACON 0x12
#define VW_FW_VERSION 2
#define VW_ESPNOW_MAX 250
#define VW_MAX_NEIGHBOURS 64
#define VW_BEACON_LISTED 32 // neighbours a beacon lists
#define VW_BEACON_RELAYS 8  // relays a beacon names
#define VW_STATUS_LISTED 16 // neighbours a status lists
#define VW_TWO_HOP_MAX 128  // two-hop boxes a box weighs when it chooses its relays
#define VW_MAX_TALKERS 8
#define VW_BOX_STATUS_MAX (62 + 5 * VW_STATUS_LISTED)
enum { VW_RADIO_LR250 = 0, VW_RADIO_LR500 = 1, VW_RADIO_1M = 2 };
#define VW_DEFAULT_RADIO VW_RADIO_LR500 // mirrors Dart's defaultBoxRadio
#define VW_DEFAULT_CAP 4
#define VW_DEFAULT_TTL 16

typedef enum { VW_SEND, VW_DROP_TAG, VW_DROP_DUP, VW_DROP_CAP, VW_BEACON_SEEN } vw_result_t;

typedef struct {
    vw_result_t result;
    bool to_phones; // hand the frame, as it arrived, to this box's phones (for a phone's frame: all but the sender)
    bool to_air;    // broadcast it over ESP-NOW
    uint8_t ttl;    // the air copy's ttl: write it into body byte 2 (envelope byte 10) before broadcasting
} vw_action_t;

typedef struct {
    bool used;
    uint8_t mac[6];
    int8_t rssi;
    uint8_t listed_count, relays_count;
    uint32_t box_id, heard_ms, expiry_ms;
    uint32_t listed[VW_BEACON_LISTED]; // the box IDs its last beacon listed
    uint32_t relays[VW_BEACON_RELAYS]; // and the relays it named
} vw_neighbour_t;

typedef struct { bool used; uint32_t src, t_ms; } vw_talker_t;

// All of a box's mesh state, with no allocation (about 55 KB): keep it static.
typedef struct vw_mesh {
    uint32_t box_id;
    bool has_tag;
    uint8_t tag[VW_GROUP_TAG_SIZE];
    uint8_t cap, ttl;
    vw_dedupe_t dedupe;
    vw_neighbour_t neighbours[VW_MAX_NEIGHBOURS];
    uint8_t my_relays_count; // the relays this box names, chosen afresh for each beacon
    uint32_t my_relays[VW_BEACON_RELAYS];
    struct { uint32_t id; uint8_t listers, need; } two_hop[VW_TWO_HOP_MAX]; // scratch for choosing them
    vw_talker_t talkers[VW_MAX_TALKERS];
    vw_box_status_t counts; // vw_mesh_from_* count rx_from_phones, rx_from_boxes, drop_dup, drop_tag and drop_cap
} vw_mesh_t;

// Starts empty, with cfg's tag, cap and ttl (defaults 4 and 16).
void vw_mesh_init(vw_mesh_t *m, uint32_t box_id, const vw_box_config_t *cfg);

// Applies cfg's tag, cap and ttl, where set. A different tag clears the neighbours and talkers.
void vw_mesh_configure(vw_mesh_t *m, const vw_box_config_t *cfg);

// A datagram from one of this box's phones: this group's new packets go to the other phones and the air, with the
// ttl lowered to the box's; a voice packet from a fifth talker (VOICE or FILL, while cap others are active) is dropped.
vw_action_t vw_mesh_from_phone(vw_mesh_t *m, const uint8_t *dgram, size_t len, uint32_t now_ms);

// A frame from another box: a beacon updates its sender's neighbour entry, and any frame keeps it live. This group's
// new packets go to the phones, and are relayed with ttl - 1 when the box they came from named this one (a later copy
// from such a box is relayed once, if the first wasn't, with to_phones false). Unknown senders aren't relayed.
vw_action_t vw_mesh_from_air(vw_mesh_t *m, const uint8_t *frame, size_t len, const uint8_t mac[6], int8_t rssi,
                             uint32_t now_ms);

// Chooses this box's relays and writes its beacon (groupTag ‖ beacon), returning its size, or 0 without a tag or room.
size_t vw_mesh_beacon(vw_mesh_t *m, uint8_t *out, size_t cap, uint32_t now_ms);

// The time to the next beacon, before jitter: vw_scaled_interval_ms of the live neighbours.
uint32_t vw_mesh_beacon_interval_ms(const vw_mesh_t *m, uint32_t now_ms);

// count x 100 ms, from 1 s up to 10 s (architecture §5.4).
uint32_t vw_scaled_interval_ms(uint32_t count);

// Live neighbours: heard (any frame) within 3 x the interval their last beacon stated, plus 500 ms.
uint8_t vw_mesh_neighbours(const vw_mesh_t *m, uint32_t now_ms);

// Writes BOX_STATUS and returns its size, or 0 without room: 30 bytes when m is NULL (setup mode), else 62 + 5k with
// the k strongest live neighbours (k up to VW_STATUS_LISTED). Every number comes from s; only the neighbours come
// from m.
size_t vw_encode_box_status(const vw_box_status_t *s, const vw_mesh_t *m, uint32_t now_ms, uint8_t *out, size_t cap);

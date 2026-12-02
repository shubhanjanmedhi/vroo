// SPDX-License-Identifier: GPL-3.0-or-later
//
// The box mesh's decisions (docs/architecture.md §4.8), mirroring vroo_protocol's mesh_rules.dart and TalkerCap:
// for each frame from a phone or from the air, whether to hand it to the phones, broadcast it, or drop it.
#include <string.h>

#include "vroo_wire.h"

#define BEACON_SIZE 19 // with the envelope, before the listed neighbours
#define MESH_STATUS_SIZE 62
#define TALKER_ACTIVE_MS 1000

static uint32_t get32(const uint8_t *p) {
    return (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3];
}

static void put32(uint8_t *p, uint32_t v) {
    p[0] = (uint8_t)(v >> 24);
    p[1] = (uint8_t)(v >> 16);
    p[2] = (uint8_t)(v >> 8);
    p[3] = (uint8_t)v;
}

static bool live(const vw_neighbour_t *n, uint32_t now) { return n->used && now - n->heard_ms <= n->expiry_ms; }

void vw_mesh_init(vw_mesh_t *m, uint32_t box_id, const vw_box_config_t *cfg) {
    memset(m, 0, sizeof *m); // also an empty dedupe table
    m->box_id = box_id;
    m->cap = VW_DEFAULT_CAP;
    m->ttl = VW_DEFAULT_TTL;
    vw_mesh_configure(m, cfg);
}

void vw_mesh_configure(vw_mesh_t *m, const vw_box_config_t *cfg) {
    if (cfg->has_tag && (!m->has_tag || memcmp(m->tag, cfg->tag, VW_GROUP_TAG_SIZE) != 0)) {
        memcpy(m->tag, cfg->tag, VW_GROUP_TAG_SIZE);
        m->has_tag = true;
        memset(m->neighbours, 0, sizeof m->neighbours);
        memset(m->talkers, 0, sizeof m->talkers);
    }
    if (cfg->has_cap) m->cap = cfg->cap;
    if (cfg->has_ttl) m->ttl = cfg->ttl;
}

// The talker cap: a rider holds a slot while their voice was admitted in the last second.
static bool admit(vw_mesh_t *m, uint32_t src, uint32_t now) {
    vw_talker_t *mine = NULL, *free_slot = NULL;
    int active = 0;
    for (int i = 0; i < VW_MAX_TALKERS; i++) {
        vw_talker_t *t = &m->talkers[i];
        if (t->used && now - t->t_ms > TALKER_ACTIVE_MS) t->used = false;
        if (!t->used) {
            if (!free_slot) free_slot = t;
            continue;
        }
        active++;
        if (t->src == src) mine = t;
    }
    if (!mine) {
        if (active >= m->cap || !free_slot) return false;
        mine = free_slot;
        mine->used = true;
        mine->src = src;
    }
    mine->t_ms = now;
    return true;
}

// The checks a packet passes before it goes anywhere: this group's tag and a v1 header of a packet type (1-5, so
// nothing a box would read as a beacon gets onto the air), then dedupe, then the cap for VOICE (2) and FILL (5).
// *slot is the packet's dedupe slot for every result but DROP_TAG. Duplicates are counted by the caller, since a
// later copy from the air may still be relayed.
static vw_result_t check_packet(vw_mesh_t *m, const uint8_t *frame, size_t len, uint32_t now, bool from_air,
                                vw_header_t *h, vw_dedupe_slot_t **slot) {
    const uint8_t *tag, *packet;
    size_t packet_len;
    if (len > VW_ESPNOW_MAX || !m->has_tag || !vw_unwrap(frame, len, &tag, &packet, &packet_len) ||
        memcmp(tag, m->tag, VW_GROUP_TAG_SIZE) != 0 || !vw_parse_header(packet, packet_len, h) || h->type < 1 ||
        h->type > 5) {
        m->counts.drop_tag++;
        return VW_DROP_TAG;
    }
    if (from_air) m->counts.rx_from_boxes++;
    bool first;
    *slot = vw_dedupe_note(&m->dedupe, h->src, h->session, h->seq, now, &first);
    if (!first) return VW_DROP_DUP;
    if ((h->type == 2 || h->type == 5) && !admit(m, h->src, now)) {
        (*slot)->relayed = true; // dropped entirely: no later copy gets relayed either
        m->counts.drop_cap++;
        return VW_DROP_CAP;
    }
    return VW_SEND;
}

vw_action_t vw_mesh_from_phone(vw_mesh_t *m, const uint8_t *dgram, size_t len, uint32_t now_ms) {
    vw_action_t a = {.result = VW_DROP_TAG};
    vw_header_t h;
    vw_dedupe_slot_t *slot;
    m->counts.rx_from_phones++;
    a.result = check_packet(m, dgram, len, now_ms, false, &h, &slot);
    if (a.result == VW_DROP_DUP) m->counts.drop_dup++;
    if (a.result != VW_SEND) return a;
    slot->relayed = true; // it goes out from this box now
    a.to_phones = a.to_air = true;
    a.ttl = h.ttl < m->ttl ? h.ttl : m->ttl;
    return a;
}

static vw_neighbour_t *find(vw_mesh_t *m, const uint8_t mac[6]) {
    for (int i = 0; i < VW_MAX_NEIGHBOURS; i++) {
        if (m->neighbours[i].used && memcmp(m->neighbours[i].mac, mac, 6) == 0) return &m->neighbours[i];
    }
    return NULL;
}

// Whether neighbour n's last beacon named box_id among its relays.
static bool names(const vw_neighbour_t *n, uint32_t box_id) {
    for (int i = 0; i < n->relays_count; i++) {
        if (n->relays[i] == box_id) return true;
    }
    return false;
}

// Whether f is a beacon this box can take: an interval of 1-10 s, and at most VW_BEACON_LISTED listed and
// VW_BEACON_RELAYS relays, all inside the frame. Sets *k and *r.
static bool beacon_fits(const uint8_t *f, size_t len, uint8_t *k, uint8_t *r) {
    if (len < BEACON_SIZE || f[16] < 10 || f[16] > 100) return false;
    *k = f[18];
    size_t relays_at = BEACON_SIZE + 5u * *k;
    if (*k > VW_BEACON_LISTED || len <= relays_at) return false;
    *r = f[relays_at];
    return *r <= VW_BEACON_RELAYS && len >= relays_at + 1 + 4u * *r;
}

// Takes a beacon into its sender's entry: the same MAC's, else a free or expired one, else the one heard longest ago.
static vw_result_t on_beacon(vw_mesh_t *m, const uint8_t *f, size_t len, const uint8_t mac[6], int8_t rssi,
                             uint32_t now) {
    uint8_t k, r;
    if (!beacon_fits(f, len, &k, &r)) {
        m->counts.drop_tag++;
        return VW_DROP_TAG;
    }
    uint8_t tenths = f[16];
    vw_neighbour_t *n = find(m, mac);
    for (int i = 0; i < VW_MAX_NEIGHBOURS && !n; i++) {
        if (!live(&m->neighbours[i], now)) n = &m->neighbours[i];
    }
    if (!n) {
        n = &m->neighbours[0];
        for (int i = 1; i < VW_MAX_NEIGHBOURS; i++) {
            if (now - m->neighbours[i].heard_ms > now - n->heard_ms) n = &m->neighbours[i];
        }
    }
    n->used = true;
    memcpy(n->mac, mac, 6);
    n->rssi = rssi;
    n->box_id = get32(f + 10);
    n->heard_ms = now;
    n->expiry_ms = 3u * tenths * 100 + 500;
    n->listed_count = k;
    for (int i = 0; i < k; i++) n->listed[i] = get32(f + BEACON_SIZE + 5 * i);
    n->relays_count = r;
    for (int i = 0; i < r; i++) n->relays[i] = get32(f + BEACON_SIZE + 5 * k + 1 + 4 * i);
    return VW_BEACON_SEEN;
}

vw_action_t vw_mesh_from_air(vw_mesh_t *m, const uint8_t *frame, size_t len, const uint8_t mac[6], int8_t rssi,
                             uint32_t now_ms) {
    vw_action_t a = {.result = VW_DROP_TAG};
    if (len < VW_GROUP_TAG_SIZE + 2 || len > VW_ESPNOW_MAX || !m->has_tag ||
        memcmp(frame, m->tag, VW_GROUP_TAG_SIZE) != 0 || frame[VW_GROUP_TAG_SIZE] != VW_PROTOCOL_VERSION) {
        m->counts.drop_tag++;
        return a;
    }
    if (frame[VW_GROUP_TAG_SIZE + 1] == VW_BOX_BEACON) {
        a.result = on_beacon(m, frame, len, mac, rssi, now_ms);
        return a;
    }
    vw_header_t h;
    vw_dedupe_slot_t *slot;
    a.result = check_packet(m, frame, len, now_ms, true, &h, &slot);
    if (a.result == VW_DROP_TAG) return a;
    vw_neighbour_t *from = find(m, mac);
    if (from && !live(from, now_ms)) from = NULL; // a packet doesn't bring an expired neighbour back
    if (from) from->heard_ms = now_ms;           // any frame of this group keeps a neighbour live
    // The relay rule (shouldRelay): only for a live sender whose last beacon named this box, and once per packet.
    bool relay = h.ttl > 1 && from && names(from, m->box_id) && !slot->relayed;
    if (a.result == VW_DROP_DUP && !relay) {
        m->counts.drop_dup++;
        return a;
    }
    if (a.result == VW_DROP_CAP) return a;
    a.to_phones = a.result == VW_SEND; // a later copy, relayed now, isn't handed to the phones again
    a.result = VW_SEND;
    if (relay) {
        slot->relayed = true;
        a.to_air = true;
        a.ttl = (uint8_t)(h.ttl - 1);
    }
    return a;
}

// Whether a goes before b: the stronger signal, then the lower box ID (the Dart rules' order).
static bool before(const vw_neighbour_t *a, const vw_neighbour_t *b) {
    return a->rssi > b->rssi || (a->rssi == b->rssi && a->box_id < b->box_id);
}

// Puts the live neighbours into out, in that order (insertion sort). Returns how many.
static int strongest(const vw_mesh_t *m, uint32_t now, const vw_neighbour_t *out[VW_MAX_NEIGHBOURS]) {
    int n = 0;
    for (int i = 0; i < VW_MAX_NEIGHBOURS; i++) {
        const vw_neighbour_t *nb = &m->neighbours[i];
        if (!live(nb, now)) continue;
        int j = n++;
        for (; j > 0 && before(nb, out[j - 1]); j--) out[j] = out[j - 1];
        out[j] = nb;
    }
    return n;
}

static size_t listed_count(int live_count, size_t max) { return (size_t)live_count < max ? (size_t)live_count : max; }

static int two_hop_index(const vw_mesh_t *m, int count, uint32_t id) {
    for (int i = 0; i < count; i++) {
        if (m->two_hop[i].id == id) return i;
    }
    return -1;
}

static void take_relay(vw_mesh_t *m, const vw_neighbour_t *nb, int count) {
    m->my_relays[m->my_relays_count++] = nb->box_id;
    for (int j = 0; j < nb->listed_count; j++) {
        int t = two_hop_index(m, count, nb->listed[j]);
        if (t >= 0 && m->two_hop[t].need > 0) m->two_hop[t].need--;
    }
}

// Chooses the relays this box names (chooseRelays): the fewest live neighbours whose beacons reach every box two hops
// away, two of them wherever two can, at most VW_BEACON_RELAYS, in strongest() order wherever there's a choice.
static void choose_relays(vw_mesh_t *m, uint32_t now) {
    const vw_neighbour_t *nb[VW_MAX_NEIGHBOURS];
    bool chosen[VW_MAX_NEIGHBOURS] = {false};
    int n = strongest(m, now, nb), count = 0;
    m->my_relays_count = 0;
    // With the table full, some boxes it hears may be ones it forgot, which it would take for boxes two hops away. In
    // a group that dense, everyone hears everyone anyway: name nobody.
    if (n >= VW_MAX_NEIGHBOURS) return;
    for (int i = 0; i < n; i++) { // the two-hop boxes, and how many neighbours list each
        for (int j = 0; j < nb[i]->listed_count; j++) {
            uint32_t id = nb[i]->listed[j];
            bool neighbour = id == m->box_id;
            for (int x = 0; x < n && !neighbour; x++) neighbour = nb[x]->box_id == id;
            if (neighbour) continue;
            int t = two_hop_index(m, count, id);
            if (t >= 0) {
                m->two_hop[t].listers++;
            } else if (count < VW_TWO_HOP_MAX) {
                m->two_hop[count].id = id;
                m->two_hop[count].listers = 1;
                count++;
            }
        }
    }
    for (int t = 0; t < count; t++) m->two_hop[t].need = m->two_hop[t].listers < 2 ? m->two_hop[t].listers : 2;
    for (int i = 0; i < n && m->my_relays_count < VW_BEACON_RELAYS; i++) { // first, the only one to list some box
        bool alone = false;
        for (int j = 0; j < nb[i]->listed_count && !alone; j++) {
            int t = two_hop_index(m, count, nb[i]->listed[j]);
            alone = t >= 0 && m->two_hop[t].listers == 1;
        }
        if (alone) {
            take_relay(m, nb[i], count);
            chosen[i] = true;
        }
    }
    while (m->my_relays_count < VW_BEACON_RELAYS) { // then, over and over, the one listing the most still in need
        int best = -1, most = 0;
        for (int i = 0; i < n; i++) {
            if (chosen[i]) continue;
            int helps = 0;
            for (int j = 0; j < nb[i]->listed_count; j++) {
                int t = two_hop_index(m, count, nb[i]->listed[j]);
                helps += t >= 0 && m->two_hop[t].need > 0;
            }
            if (helps > most) {
                best = i;
                most = helps;
            }
        }
        if (best < 0) break;
        take_relay(m, nb[best], count);
        chosen[best] = true;
    }
}

// Writes "neighbours u8, listed k u8, k x (box ID u32, RSSI i8)" with up to max listed, the beacon's and the status's
// common part.
static void put_neighbours(const vw_mesh_t *m, uint32_t now, uint8_t *out, size_t max) {
    const vw_neighbour_t *nb[VW_MAX_NEIGHBOURS];
    int n = strongest(m, now, nb);
    size_t k = listed_count(n, max);
    out[0] = (uint8_t)n;
    out[1] = (uint8_t)k;
    for (size_t i = 0; i < k; i++) {
        put32(out + 2 + 5 * i, nb[i]->box_id);
        out[2 + 5 * i + 4] = (uint8_t)nb[i]->rssi;
    }
}

uint8_t vw_mesh_neighbours(const vw_mesh_t *m, uint32_t now_ms) {
    uint8_t n = 0;
    for (int i = 0; i < VW_MAX_NEIGHBOURS; i++) n += live(&m->neighbours[i], now_ms);
    return n;
}

uint32_t vw_scaled_interval_ms(uint32_t count) { return count >= 100 ? 10000 : count <= 10 ? 1000 : count * 100; }

uint32_t vw_mesh_beacon_interval_ms(const vw_mesh_t *m, uint32_t now_ms) {
    return vw_scaled_interval_ms(vw_mesh_neighbours(m, now_ms));
}

size_t vw_mesh_beacon(vw_mesh_t *m, uint8_t *out, size_t cap, uint32_t now_ms) {
    if (!m->has_tag) return 0;
    choose_relays(m, now_ms);
    uint8_t n = vw_mesh_neighbours(m, now_ms);
    size_t relays_at = BEACON_SIZE + 5 * listed_count(n, VW_BEACON_LISTED);
    size_t size = relays_at + 1 + 4u * m->my_relays_count;
    if (cap < size) return 0;
    memcpy(out, m->tag, VW_GROUP_TAG_SIZE);
    out[8] = VW_BOX_MSG_VERSION;
    out[9] = VW_BOX_BEACON;
    put32(out + 10, m->box_id);
    out[14] = (uint8_t)(VW_FW_VERSION >> 8);
    out[15] = (uint8_t)VW_FW_VERSION;
    out[16] = (uint8_t)(vw_scaled_interval_ms(n) / 100);
    put_neighbours(m, now_ms, out + 17, VW_BEACON_LISTED);
    out[relays_at] = m->my_relays_count;
    for (int i = 0; i < m->my_relays_count; i++) put32(out + relays_at + 1 + 4 * i, m->my_relays[i]);
    return size;
}

size_t vw_encode_box_status(const vw_box_status_t *s, const vw_mesh_t *m, uint32_t now_ms, uint8_t *out, size_t cap) {
    size_t size =
        m ? MESH_STATUS_SIZE + 5 * listed_count(vw_mesh_neighbours(m, now_ms), VW_STATUS_LISTED) : VW_BOX_STATUS_SIZE;
    if (cap < size) return 0;
    out[0] = VW_BOX_MSG_VERSION;
    out[1] = VW_BOX_STATUS;
    put32(out + 2, s->box_id);
    out[6] = (uint8_t)(s->fw_version >> 8);
    out[7] = (uint8_t)s->fw_version;
    put32(out + 8, s->uptime_s);
    out[12] = s->setup_mode ? 1 : 0;
    out[13] = s->phones;
    put32(out + 14, s->rx_from_phones);
    put32(out + 18, s->tx_to_phones);
    put32(out + 22, s->drop_dup);
    put32(out + 26, s->drop_tag);
    if (!m) return size;
    put32(out + 30, s->rx_from_boxes);
    put32(out + 34, s->tx_to_boxes);
    put32(out + 38, s->relayed);
    put32(out + 42, s->drop_cap);
    put32(out + 46, s->drop_air);
    out[50] = s->radio;
    out[51] = s->tx_power;
    out[52] = s->cap;
    out[53] = s->ttl;
    out[54] = (uint8_t)(s->stack_free_min >> 8);
    out[55] = (uint8_t)s->stack_free_min;
    put32(out + 56, s->heap_free_min);
    put_neighbours(m, now_ms, out + 60, VW_STATUS_LISTED);
    return size;
}

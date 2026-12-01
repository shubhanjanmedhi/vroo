// SPDX-License-Identifier: GPL-3.0-or-later
#include "bridge.h"

#include <errno.h>
#include <stdlib.h>
#include <string.h>

#include "config.h"
#include "esp_log.h"
#include "esp_random.h"
#include "esp_system.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "led.h"
#include "lwip/sockets.h"
#include "mesh.h"

#define DATA_PORT 47000
#define CONTROL_PORT 47001
#define MAX_PHONES 4
#define PHONE_TIMEOUT_US (30 * 1000000LL)
#define STATUS_EVERY_US 1000000LL
#define BEACON_LOG_EVERY_US (10 * 1000000LL)
#define REFUSED_LOG_EVERY_US 1000000LL
#define TTL_AT 10 // the ttl byte in an envelope: groupTag (8), then the packet's version and type

static const char *TAG = "vroo_box";

typedef struct {
    uint32_t ip;   // network byte order
    uint16_t port; // network byte order
    int64_t heard_us;
    bool used;
} phone_t;

static struct {
    bool setup_mode;
    vw_box_config_t cfg;
    phone_t phones[MAX_PHONES];
    vw_mesh_t mesh; // every decision, and the packet counters (mesh.counts)
    int data_sock, control_sock;
    int64_t beacon_logged_us, refused_logged_us;
} s;

static uint32_t ms(int64_t now_us) { return (uint32_t)(now_us / 1000); }

static bool phone_live(const phone_t *p, int64_t now) { return p->used && now - p->heard_us <= PHONE_TIMEOUT_US; }

static bool phone_is(const phone_t *p, const struct sockaddr_in *a) {
    return p->used && p->ip == a->sin_addr.s_addr && p->port == a->sin_port;
}

// Refreshes the sender's entry. A new sender takes a free or expired entry, else the least recently heard.
static void phone_heard(const struct sockaddr_in *from, int64_t now) {
    phone_t *slot = NULL;
    for (int i = 0; i < MAX_PHONES && !slot; i++) {
        if (phone_is(&s.phones[i], from)) slot = &s.phones[i];
    }
    for (int i = 0; i < MAX_PHONES && !slot; i++) {
        if (!phone_live(&s.phones[i], now)) slot = &s.phones[i];
    }
    if (!slot) {
        slot = &s.phones[0];
        for (int i = 1; i < MAX_PHONES; i++) {
            if (s.phones[i].heard_us < slot->heard_us) slot = &s.phones[i];
        }
    }
    slot->ip = from->sin_addr.s_addr;
    slot->port = from->sin_port;
    slot->heard_us = now;
    slot->used = true;
}

static uint8_t phones_live(int64_t now) {
    uint8_t n = 0;
    for (int i = 0; i < MAX_PHONES; i++) n += phone_live(&s.phones[i], now);
    return n;
}

static void send_to_phone(int sock, const phone_t *p, const uint8_t *buf, size_t len) {
    struct sockaddr_in to = {.sin_family = AF_INET, .sin_port = p->port, .sin_addr.s_addr = p->ip};
    sendto(sock, buf, len, 0, (struct sockaddr *)&to, sizeof to);
}

// Hands a frame, as it arrived, to every live phone but the sender (NULL for a frame from the air).
static void to_phones(const uint8_t *buf, size_t len, const struct sockaddr_in *sender, int64_t now) {
    for (int i = 0; i < MAX_PHONES; i++) {
        if (!phone_live(&s.phones[i], now) || (sender && phone_is(&s.phones[i], sender))) continue;
        send_to_phone(s.data_sock, &s.phones[i], buf, len);
        s.mesh.counts.tx_to_phones++;
    }
}

// Broadcasts a frame with the action's ttl. False, counted and logged at most once a second, if ESP-NOW refuses it.
static bool to_air(uint8_t *buf, size_t len, uint8_t ttl, int64_t now) {
    buf[TTL_AT] = ttl;
    if (mesh_send(buf, len)) {
        s.mesh.counts.tx_to_boxes++;
        return true;
    }
    s.mesh.counts.drop_air++;
    if (now - s.refused_logged_us >= REFUSED_LOG_EVERY_US) {
        ESP_LOGW(TAG, "air refused");
        s.refused_logged_us = now;
    }
    return false;
}

static size_t status_bytes(uint8_t *out, int64_t now) {
    vw_box_status_t st = s.mesh.counts;
    st.box_id = s.mesh.box_id;
    st.fw_version = VW_FW_VERSION;
    st.uptime_s = (uint32_t)(now / 1000000);
    st.setup_mode = s.setup_mode;
    st.phones = phones_live(now);
    if (s.setup_mode) return vw_encode_box_status(&st, NULL, 0, out, VW_BOX_STATUS_MAX);
    st.radio = s.cfg.radio;
    st.tx_power = mesh_tx_power();
    st.cap = s.mesh.cap;
    st.ttl = s.mesh.ttl;
    st.stack_free_min = (uint16_t)uxTaskGetStackHighWaterMark(NULL); // bytes, in ESP-IDF's FreeRTOS
    st.heap_free_min = esp_get_minimum_free_heap_size();
    return vw_encode_box_status(&st, &s.mesh, ms(now), out, VW_BOX_STATUS_MAX);
}

static void on_data(int64_t now) {
    static uint8_t buf[1500];
    struct sockaddr_in from;
    socklen_t from_len = sizeof from;
    int n = recvfrom(s.data_sock, buf, sizeof buf, 0, (struct sockaddr *)&from, &from_len);
    if (n < 0 || from.sin_family != AF_INET) return;
    phone_heard(&from, now);
    if (s.setup_mode) { // nothing to pass on until the box has a group
        s.mesh.counts.rx_from_phones++;
        s.mesh.counts.drop_tag++;
        return;
    }
    vw_action_t a = vw_mesh_from_phone(&s.mesh, buf, (size_t)n, ms(now));
    if (a.to_phones) to_phones(buf, (size_t)n, &from, now);
    if (a.to_air) to_air(buf, (size_t)n, a.ttl, now);
}

static void on_air(mesh_frame_t *f, int64_t now) {
    vw_action_t a = vw_mesh_from_air(&s.mesh, f->data, f->len, f->mac, f->rssi, ms(now));
    if (a.to_phones) to_phones(f->data, f->len, NULL, now);
    if (a.to_air && to_air(f->data, f->len, a.ttl, now)) s.mesh.counts.relayed++;
}

static void on_control(int64_t now) {
    uint8_t buf[128];
    struct sockaddr_in from;
    socklen_t from_len = sizeof from;
    int n = recvfrom(s.control_sock, buf, sizeof buf, 0, (struct sockaddr *)&from, &from_len);
    if (n < 0 || from.sin_family != AF_INET) return;
    phone_heard(&from, now);
    vw_box_config_t c;
    if (!vw_decode_box_config(buf, (size_t)n, &c) || (s.setup_mode && !c.has_password)) return;
    bool empty = !(c.has_tag || c.has_channel || c.has_password || c.has_radio || c.has_tx_power || c.has_cap ||
                   c.has_ttl);
    bool restart = s.setup_mode || (c.has_channel && c.channel != s.cfg.channel) ||
                   (c.has_password && strcmp(c.password, s.cfg.password) != 0);
    if (c.has_tag) {
        memcpy(s.cfg.tag, c.tag, sizeof c.tag);
        s.cfg.has_tag = true;
    }
    if (c.has_channel) s.cfg.channel = c.channel;
    if (c.has_password) {
        memcpy(s.cfg.password, c.password, sizeof c.password);
        s.cfg.has_password = true;
    }
    if (c.has_radio) s.cfg.radio = c.radio;
    if (c.has_tx_power) {
        s.cfg.tx_power = c.tx_power;
        s.cfg.has_tx_power = true;
    }
    if (c.has_cap) s.cfg.cap = c.cap;
    if (c.has_ttl) s.cfg.ttl = c.ttl;
    if (!s.setup_mode) { // live: the radio at once, and the tag, cap and ttl for the next frame
        mesh_apply(&c);
        vw_mesh_configure(&s.mesh, &c);
    }
    if (!empty) config_save(&s.cfg); // an empty config only asks for a status
    uint8_t status[VW_BOX_STATUS_MAX];
    sendto(s.control_sock, status, status_bytes(status, now), 0, (struct sockaddr *)&from, sizeof from);
    if (!restart) {
        if (!empty) ESP_LOGI(TAG, "config saved");
        return;
    }
    ESP_LOGI(TAG, "config saved, restarting");
    vTaskDelay(pdMS_TO_TICKS(300)); // let the status reply leave first
    esp_restart();
}

// Sends this box's beacon, and returns when the next is due: the scaled interval with ±10% jitter, so neighbours
// don't stay in step.
static int64_t beacon(int64_t now) {
    static uint8_t buf[VW_ESPNOW_MAX];
    size_t len = vw_mesh_beacon(&s.mesh, buf, sizeof buf, ms(now));
    if (len > 0 && !mesh_send(buf, len)) s.mesh.counts.drop_air++;
    if (now - s.beacon_logged_us >= BEACON_LOG_EVERY_US) {
        ESP_LOGI(TAG, "beacon nb=%u", vw_mesh_neighbours(&s.mesh, ms(now)));
        s.beacon_logged_us = now;
    }
    uint32_t interval_ms = vw_mesh_beacon_interval_ms(&s.mesh, ms(now));
    return now + 1000LL * (interval_ms * 9 / 10 + esp_random() % (interval_ms / 5 + 1));
}

static int udp_socket(uint16_t port) {
    int sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    struct sockaddr_in addr = {.sin_family = AF_INET, .sin_port = htons(port), .sin_addr.s_addr = htonl(INADDR_ANY)};
    if (sock < 0 || bind(sock, (struct sockaddr *)&addr, sizeof addr) != 0) {
        ESP_LOGE(TAG, "udp port %u: errno %d", port, errno);
        abort();
    }
    return sock;
}

static led_mode_t light(int64_t now) {
    if (s.setup_mode) return LED_SETUP;
    bool boxes = vw_mesh_neighbours(&s.mesh, ms(now)) > 0;
    if (phones_live(now)) return boxes ? LED_PHONE_BOXES : LED_PHONE;
    return boxes ? LED_NO_PHONE_BOXES : LED_NO_PHONE;
}

static void bridge_task(void *arg) {
    (void)arg;
    s.data_sock = udp_socket(DATA_PORT);
    s.control_sock = udp_socket(CONTROL_PORT);
    int air_fd = s.setup_mode ? -1 : mesh_fd();
    int64_t next_status = esp_timer_get_time() + STATUS_EVERY_US;
    int64_t next_beacon = s.setup_mode ? INT64_MAX : esp_timer_get_time();
    for (;;) {
        int64_t now = esp_timer_get_time();
        if (now >= next_beacon) next_beacon = beacon(now);
        if (now >= next_status) {
            uint8_t status[VW_BOX_STATUS_MAX];
            size_t len = status_bytes(status, now);
            for (int i = 0; i < MAX_PHONES; i++) {
                if (phone_live(&s.phones[i], now)) send_to_phone(s.control_sock, &s.phones[i], status, len);
            }
            led_set(light(now));
            next_status = now + STATUS_EVERY_US;
        }
        int64_t wait_us = (next_status < next_beacon ? next_status : next_beacon) - now;
        if (wait_us < 0) wait_us = 0;
        struct timeval tv = {.tv_sec = (time_t)(wait_us / 1000000), .tv_usec = (suseconds_t)(wait_us % 1000000)};
        fd_set ready;
        FD_ZERO(&ready);
        FD_SET(s.data_sock, &ready);
        FD_SET(s.control_sock, &ready);
        int max_fd = s.data_sock > s.control_sock ? s.data_sock : s.control_sock;
        if (air_fd >= 0) {
            FD_SET(air_fd, &ready);
            if (air_fd > max_fd) max_fd = air_fd;
        }
        if (select(max_fd + 1, &ready, NULL, NULL, &tv) <= 0) continue;
        now = esp_timer_get_time();
        if (FD_ISSET(s.data_sock, &ready)) on_data(now);
        if (FD_ISSET(s.control_sock, &ready)) on_control(now);
        if (air_fd >= 0 && FD_ISSET(air_fd, &ready)) {
            static mesh_frame_t f;
            while (mesh_take(&f)) on_air(&f, now);
        }
    }
}

void bridge_start(uint32_t box_id, const vw_box_config_t *cfg, bool setup_mode) {
    s.cfg = *cfg;
    s.setup_mode = setup_mode;
    vw_mesh_init(&s.mesh, box_id, cfg);
    xTaskCreate(bridge_task, "bridge", 4096, NULL, 5, NULL);
}

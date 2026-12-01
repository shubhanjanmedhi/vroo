// SPDX-License-Identifier: GPL-3.0-or-later
//
// ESP-NOW between boxes (docs/architecture.md §4.8): broadcast frames from the station interface, which has long range
// on, on the hotspot's channel. Received frames wait in a queue for the bridge task, which an eventfd wakes.
#include "mesh.h"

#include <string.h>
#include <unistd.h>

#include "esp_log.h"
#include "esp_now.h"
#include "esp_vfs_eventfd.h"
#include "esp_wifi.h"
#include "freertos/FreeRTOS.h"
#include "freertos/queue.h"

#define QUEUE_DEPTH 32

static const char *TAG = "vroo_box";
static const uint8_t BROADCAST[6] = {0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF};
static QueueHandle_t s_queue;
static int s_fd = -1;

// Runs in the Wi-Fi task: copies the frame and wakes the bridge, without blocking. A full queue drops the frame.
static void on_recv(const esp_now_recv_info_t *info, const uint8_t *data, int len) {
    if (len < 1 || len > VW_ESPNOW_MAX) return;
    mesh_frame_t f = {.rssi = (int8_t)info->rx_ctrl->rssi, .len = (uint8_t)len};
    memcpy(f.mac, info->src_addr, sizeof f.mac);
    memcpy(f.data, data, (size_t)len);
    if (xQueueSend(s_queue, &f, 0) != pdTRUE) return;
    uint64_t one = 1;
    write(s_fd, &one, sizeof one);
}

void mesh_start(const vw_box_config_t *cfg) {
    s_queue = xQueueCreate(QUEUE_DEPTH, sizeof(mesh_frame_t));
    esp_vfs_eventfd_config_t efd = ESP_VFS_EVENTD_CONFIG_DEFAULT();
    ESP_ERROR_CHECK(esp_vfs_eventfd_register(&efd));
    s_fd = eventfd(0, 0);
    ESP_ERROR_CHECK(esp_now_init());
    ESP_ERROR_CHECK(esp_now_register_recv_cb(on_recv));
    esp_now_peer_info_t peer = {.ifidx = WIFI_IF_STA, .channel = 0, .encrypt = false}; // packets are sealed already
    memcpy(peer.peer_addr, BROADCAST, sizeof peer.peer_addr);
    ESP_ERROR_CHECK(esp_now_add_peer(&peer));
    mesh_apply(cfg);
    static const char *const names[] = {"lr250", "lr500", "1m"};
    ESP_LOGI(TAG, "mesh on ch=%d radio=%s", cfg->channel, cfg->radio <= VW_RADIO_1M ? names[cfg->radio] : "?");
}

void mesh_apply(const vw_box_config_t *cfg) {
    if (cfg->has_radio) {
        esp_now_rate_config_t rate = {
            .phymode = cfg->radio == VW_RADIO_1M ? WIFI_PHY_MODE_11B : WIFI_PHY_MODE_LR,
            .rate = cfg->radio == VW_RADIO_LR250   ? WIFI_PHY_RATE_LORA_250K
                    : cfg->radio == VW_RADIO_LR500 ? WIFI_PHY_RATE_LORA_500K
                                                   : WIFI_PHY_RATE_1M_L,
        };
        esp_err_t err = esp_now_set_peer_rate_config(BROADCAST, &rate);
        if (err != ESP_OK) ESP_LOGE(TAG, "radio speed %d: %s", cfg->radio, esp_err_to_name(err));
    }
    if (cfg->has_tx_power) {
        esp_err_t err = esp_wifi_set_max_tx_power((int8_t)cfg->tx_power);
        if (err != ESP_OK) ESP_LOGE(TAG, "tx power %d: %s", cfg->tx_power, esp_err_to_name(err));
    }
}

bool mesh_send(const uint8_t *frame, size_t len) { return esp_now_send(BROADCAST, frame, len) == ESP_OK; }

int mesh_fd(void) { return s_fd; }

bool mesh_take(mesh_frame_t *out) {
    if (xQueueReceive(s_queue, out, 0) == pdTRUE) return true;
    // Empty: clear the wake-up (this eventfd's read never blocks), then look once more, so a frame queued just
    // before the clear isn't left waiting for the next one.
    uint64_t n;
    read(s_fd, &n, sizeof n);
    return xQueueReceive(s_queue, out, 0) == pdTRUE;
}

uint8_t mesh_tx_power(void) {
    int8_t power = 0;
    return esp_wifi_get_max_tx_power(&power) == ESP_OK && power > 0 ? (uint8_t)power : 0;
}

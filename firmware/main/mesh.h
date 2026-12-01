// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "vroo_wire.h"

typedef struct { uint8_t mac[6]; int8_t rssi; uint8_t len; uint8_t data[VW_ESPNOW_MAX]; } mesh_frame_t;

// Starts ESP-NOW on the station interface, with a broadcast peer on the hotspot's channel, at cfg's radio speed and
// transmit power. Call after the Wi-Fi has started in AP+STA mode.
void mesh_start(const vw_box_config_t *cfg);

// Applies cfg's radio speed and transmit power, where set, at once.
void mesh_apply(const vw_box_config_t *cfg);

// Broadcasts one frame. False when ESP-NOW refuses it (its buffers are full, say).
bool mesh_send(const uint8_t *frame, size_t len);

// An eventfd that's readable while frames wait, for select.
int mesh_fd(void);

// Takes the next waiting frame from the 32-deep queue. False once none is waiting.
bool mesh_take(mesh_frame_t *out);

// The transmit power in use, in quarter-dBm, for the status.
uint8_t mesh_tx_power(void);

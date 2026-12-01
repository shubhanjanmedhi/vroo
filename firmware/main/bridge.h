// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <stdbool.h>
#include <stdint.h>

#include "vroo_wire.h"

// Starts the bridge task, which makes every decision through vroo_wire's vw_mesh:
// - data port 47000 on 192.168.4.1: a phone's new packet for this group goes to every other phone heard in the last
//   30 s, and out over ESP-NOW;
// - ESP-NOW (normal mode only, after mesh_start): a new packet for this group goes to the phones, and is relayed by the
//   relay rule; beacons keep the neighbour table, and this box beacons at the scaled interval;
// - control port 47001: takes BOX_CONFIG, and sends BOX_STATUS (with the mesh fields) to every phone each second.
// Any datagram on either port refreshes the 4-entry phone table.
void bridge_start(uint32_t box_id, const vw_box_config_t *cfg, bool setup_mode);

// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <stdbool.h>

#include "vroo_wire.h"

// Opens NVS, erasing it first if it holds an incompatible layout.
void config_init(void);

// Loads the saved config from NVS namespace "vroo" (keys pw, tag, ch, radio, cap, ttl, txp). The channel, radio, cap
// and ttl are always set (defaults 6, long range 500 kbps, 4 and 16); the transmit power only once saved, else the
// Wi-Fi driver's default stays. True if a password is saved, which means normal mode.
bool config_load(vw_box_config_t *c);

void config_save(const vw_box_config_t *c);
void config_erase(void);

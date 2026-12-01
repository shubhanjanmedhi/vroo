// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

typedef enum {
    LED_SETUP,          // blinks once a second
    LED_NO_PHONE,       // one 100 ms flash every 2 s
    LED_NO_PHONE_BOXES, // two 100 ms flashes every 2 s: other boxes heard, no phone
    LED_PHONE,          // solid on
    LED_PHONE_BOXES,    // solid, with a 100 ms off-blink every 2 s: a phone, and other boxes heard
} led_mode_t;

void led_start(led_mode_t mode);
void led_set(led_mode_t mode);

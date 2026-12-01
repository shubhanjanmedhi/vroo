// SPDX-License-Identifier: GPL-3.0-or-later
#include "led.h"

#include <stdbool.h>
#include <stdint.h>

#include "driver/gpio.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "sdkconfig.h"

#ifdef CONFIG_VROO_LED_ACTIVE_HIGH
#define LED_ON 1
#else
#define LED_ON 0
#endif

static volatile led_mode_t s_mode;

static void led_task(void *arg) {
    (void)arg;
    for (uint32_t tick = 0;; tick++) { // one tick every 100 ms
        uint32_t t = tick % 20;
        bool on;
        switch (s_mode) {
        case LED_SETUP: on = tick % 10 < 5; break;
        case LED_NO_PHONE: on = t == 0; break;
        case LED_NO_PHONE_BOXES: on = t == 0 || t == 2; break;
        case LED_PHONE_BOXES: on = t != 0; break;
        default: on = true; break; // LED_PHONE
        }
        gpio_set_level(CONFIG_VROO_LED_GPIO, on ? LED_ON : !LED_ON);
        vTaskDelay(pdMS_TO_TICKS(100));
    }
}

void led_start(led_mode_t mode) {
    s_mode = mode;
    gpio_reset_pin(CONFIG_VROO_LED_GPIO);
    gpio_set_direction(CONFIG_VROO_LED_GPIO, GPIO_MODE_OUTPUT);
    xTaskCreate(led_task, "led", 2048, NULL, 1, NULL);
}

void led_set(led_mode_t mode) { s_mode = mode; }

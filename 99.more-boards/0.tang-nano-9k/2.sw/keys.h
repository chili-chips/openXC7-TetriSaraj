/*
 *  SPDX-FileCopyrightText: 2026 Chili.CHIPS
 *
 *  SPDX-License-Identifier: BSD-3-Clause
 *
 *  Game keys from the UART console, as the five Basys 3 buttons.
 */

#ifndef __KEYS_H__
#define __KEYS_H__

#include <stdint.h>

#define BUTTON_UP 0x01
#define BUTTON_RIGHT 0x02
#define BUTTON_LEFT 0x04
#define BUTTON_DOWN 0x08
#define BUTTON_CENTER 0x10

#define KEYS_HELP "Keys: w/s or Up/Down = move, a/d or Left/Right = push to centre, space = rotate/restart\n"

// One byte in, BUTTON_* bits out. *esc keeps the escape-sequence state
// between calls (start at 0): ESC [ A..D and ESC O A..D are the arrows.
uint8_t key_decode(uint8_t *esc, uint8_t c);

#endif

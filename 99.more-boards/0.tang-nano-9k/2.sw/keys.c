/*
 *  SPDX-FileCopyrightText: 2026 Chili.CHIPS
 *
 *  SPDX-License-Identifier: BSD-3-Clause
 */

#include "keys.h"

uint8_t key_decode(uint8_t *esc, uint8_t c)
{
	if (*esc == 1) {                        // after ESC
		*esc = (c == '[' || c == 'O') ? 2 : 0;
		return 0;
	}
	if (*esc == 2) {                        // after ESC [
		*esc = 0;
		switch (c) {
		case 'A': return BUTTON_UP;
		case 'B': return BUTTON_DOWN;
		case 'C': return BUTTON_RIGHT;
		case 'D': return BUTTON_LEFT;
		default:  return 0;
		}
	}
	switch (c) {
	case 27:            *esc = 1; return 0;
	case 'w': case 'W': return BUTTON_UP;
	case 's': case 'S': return BUTTON_DOWN;
	case 'a': case 'A': return BUTTON_LEFT;
	case 'd': case 'D': return BUTTON_RIGHT;
	case ' ':           return BUTTON_CENTER;
	default:            return 0;
	}
}

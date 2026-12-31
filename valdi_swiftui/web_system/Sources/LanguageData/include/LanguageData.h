#pragma once

#include <stdint.h>

/// What Foundation knows of languages (names, formats, orders) comes in packs, which `tools/language_packs.py` makes.
/// Where to put one of this size. It stays there for as long as the program runs.
__attribute__((export_name("language_data_room")))
void* language_data_room(uint32_t size);

/// Has Foundation go by the pack that was put there. What was asked before is remembered as it was answered then, so packs
/// come before the app starts. 0 when it was taken, else ICU's number for what is wrong.
__attribute__((export_name("language_data_add")))
int32_t language_data_add(const void* pack);

#include "LanguageData.h"

#include <stdlib.h>

// Foundation asks ICU, whose data is 34 MB for all languages and stands in its library under this name. The linker takes the name from
// here and leaves the library's data out: this is a pack with nothing in it, and the page brings those that the reader needs.
// The name has ICU's version. With an SDK of another one the whole data is back; `tools/language_packs.py` says so then.
#define ICU_VERSION 76
__attribute__((aligned(16))) const struct {
    uint16_t header_size;
    uint8_t magic[2];
    uint16_t info_size, reserved;
    uint8_t is_big_endian, charset, size_of_char, reserved_byte;
    uint8_t format[4], format_version[4], data_version[4];
    uint8_t padding[8];
    uint32_t count;
} icudt76_dat = {32, {0xda, 0x27}, 20, 0, 0, 0, 2, 0, {'C', 'm', 'n', 'D'}, {1, 0, 0, 0}, {ICU_VERSION, 1, 0, 0}, {0}, 0};

// ICU's, by the name that Swift's copy of it has.
extern void swift_udata_setCommonData(const void* data, int32_t* error);

// ICU reads it in place, as numbers of up to 16 bytes.
void* language_data_room(uint32_t size) { return aligned_alloc(16, (size + 15u) & ~15u); }

int32_t language_data_add(const void* pack) {
    int32_t error = 0;
    swift_udata_setCommonData(pack, &error);
    // A negative number is a remark, not an error.
    return error > 0 ? error : 0;
}

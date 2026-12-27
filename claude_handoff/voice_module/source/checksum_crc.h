#pragma once
// plain CRC-32, what CRC32_ProcessSingleBuffer of the Source SDK gives
#include <cstdint>
typedef uint32_t CRC32_t;
inline CRC32_t CRC32_ProcessSingleBuffer(const void* p, int len) {
	static uint32_t table[256];
	static bool made = false;
	if (!made) {
		for (uint32_t i = 0; i < 256; i++) {
			uint32_t c = i;
			for (int k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320u ^ (c >> 1) : c >> 1;
			table[i] = c;
		}
		made = true;
	}
	uint32_t c = 0xFFFFFFFFu;
	const uint8_t* b = (const uint8_t*)p;
	while (len-- > 0) c = table[(c ^ *b++) & 0xFF] ^ (c >> 8);
	return c ^ 0xFFFFFFFFu;
}

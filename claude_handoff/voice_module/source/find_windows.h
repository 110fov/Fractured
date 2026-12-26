#pragma once
// Finds SV_BroadcastVoiceData by what it does, for engines whose bytes no pattern knows: it is
// the one function that reads the convar sv_voiceenable, and it asks the client for its slot.
#include <cstdint>
#include <cstring>
#include <windows.h>

inline void* FindBroadcastVoice(HMODULE m) {
	uint8_t* base = (uint8_t*)m;
	auto nt = (IMAGE_NT_HEADERS*)(base + ((IMAGE_DOS_HEADER*)base)->e_lfanew);
	auto sec = IMAGE_FIRST_SECTION(nt);
	static const char NAME[] = "\0sv_voiceenable";
	uint8_t *text = nullptr, *textEnd = nullptr, *name = nullptr;
	for (int i = 0; i < nt->FileHeader.NumberOfSections; i++) {
		uint8_t* a = base + sec[i].VirtualAddress;
		size_t n = sec[i].Misc.VirtualSize;
		if (sec[i].Characteristics & IMAGE_SCN_MEM_EXECUTE) { if (!text) { text = a; textEnd = a + n; } continue; }
		if (!(sec[i].Characteristics & IMAGE_SCN_MEM_READ)) continue;
		for (size_t k = 0; !name && k + sizeof(NAME) <= n; k++) if (a[k] == 0 && !std::memcmp(a + k, NAME, sizeof(NAME))) name = a + k + 1;
	}
	if (!text || !name || textEnd - text < 256) return nullptr;
	textEnd -= 32;

	uint8_t* convar = nullptr;
	void* found = nullptr;
#if defined _WIN64
	auto rel = [](uint8_t* p) { int32_t d; std::memcpy(&d, p, 4); return p + 4 + d; };
	for (uint8_t* p = text; p < textEnd; p++) // lea rdx, name ; lea rcx, convar
		if (p[0] == 0x48 && p[1] == 0x8D && p[2] == 0x15 && rel(p + 3) == name && p[7] == 0x48 && p[8] == 0x8D && p[9] == 0x0D) { convar = rel(p + 10); break; }
	if (!convar) return nullptr;
	for (uint8_t* p = text; p < textEnd; p++) { // mov rax, [convar.m_pParent]
		if (p[0] != 0x48 || p[1] != 0x8B || (p[2] & 0xC7) != 0x05) continue;
		uint8_t* at = rel(p + 3);
		if (at < convar + 0x28 || at > convar + 0x60) continue;
		DWORD64 ib = 0;
		auto f = RtlLookupFunctionEntry((DWORD64)p, &ib, nullptr);
		if (!f) continue;
		uint8_t* start = (uint8_t*)ib + f->BeginAddress;
		bool slot = false; // call [rax+78h] = GetPlayerSlot
		for (int k = 0; k < 320 && start + k + 3 < textEnd; k++) if (start[k] == 0xFF && start[k + 1] == 0x50 && start[k + 2] == 0x78) { slot = true; break; }
		if (!slot || p - start > 64) continue;
		if (found && found != start) return nullptr; // two of them: better none than the wrong one
		found = start;
	}
#else
	auto abs = [](uint8_t* p) { uint32_t d; std::memcpy(&d, p, 4); return (uint8_t*)d; };
	for (uint8_t* p = text; p < textEnd; p++) // push name ; mov ecx, convar
		if (p[0] == 0x68 && abs(p + 1) == name && p[5] == 0xB9) { convar = abs(p + 6); break; }
	if (!convar) return nullptr;
	for (uint8_t* p = text + 16; p < textEnd; p++) { // mov eax, [convar.m_pParent]
		if (p[0] != 0xA1 && !(p[0] == 0x8B && (p[1] & 0xC7) == 0x05)) continue;
		uint8_t* at = abs(p + (p[0] == 0xA1 ? 1 : 2));
		if (at < convar + 0x14 || at > convar + 0x30) continue;
		uint8_t* start = nullptr;
		for (int k = 0; k < 16; k++) if (p[-k] == 0x55 && p[-k + 1] == 0x8B && p[-k + 2] == 0xEC) { start = p - k; break; }
		if (!start) continue;
		bool slot = false; // call [eax+3Ch] = GetPlayerSlot
		for (int k = 0; k < 320 && start + k + 3 < textEnd; k++) if (start[k] == 0xFF && start[k + 1] == 0x50 && start[k + 2] == 0x3C) { slot = true; break; }
		if (!slot) continue;
		if (found && found != start) return nullptr;
		found = start;
	}
#endif
	return found;
}

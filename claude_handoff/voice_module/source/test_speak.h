#pragma once
// TEST BUILD ONLY: a bot says a sound file (24 kHz mono 16 bit raw), packed like a player's game does it
#include <cstdio>
static void* TestClient(int slot) {
	uint8_t* p = (uint8_t*)detour_BroadcastVoiceData.GetTarget();
	for (int i = 0; i < 560; i++) // cmp edi,eax ; jge ; mov rax,[clients]
		if (p[i] == 0x3B && p[i + 1] == 0xF8 && p[i + 2] == 0x7D && p[i + 4] == 0x48 && p[i + 5] == 0x8B && p[i + 6] == 0x05) {
			int32_t d; std::memcpy(&d, p + i + 7, 4);
			uint8_t** list = *(uint8_t***)(p + i + 11 + d);
			return list && list[slot] ? list[slot] + 8 : nullptr;
		}
	return nullptr;
}
// TestSpeak(slot, file, packet) -> bytes sent, user id, or nothing at the end
LUA_FUNCTION_STATIC(eightbit_testspeak) {
	static SteamOpus::Opus_FrameDecoder* talker[128] = {};
	int slot = (int)LUA->CheckNumber(1), k = (int)LUA->CheckNumber(3);
	void* cl = TestClient(slot);
	if (!cl) { LUA->PushNumber(-1); return 1; }
	FILE* h = fopen(LUA->CheckString(2), "rb");
	if (!h) { LUA->PushNumber(-2); return 1; }
	static int16_t pcm[1440]; static char pk[20480];
	fseek(h, (long)k * sizeof(pcm), SEEK_SET);
	size_t n = fread(pcm, 1, sizeof(pcm), h); fclose(h);
	if (n < sizeof(pcm)) return 0;
	if (k == 0) { delete talker[slot]; talker[slot] = nullptr; }
	if (!talker[slot]) talker[slot] = new SteamOpus::Opus_FrameDecoder();
	int w = SteamVoice::CompressIntoBuffer(76561197960265728ull + slot + 1, talker[slot], (char*)pcm, sizeof(pcm), pk, sizeof(pk), 24000);
	if (w > 0) detour_BroadcastVoiceData.GetTarget<SV_BroadcastVoiceData>()(cl, w, pk, 0);
	LUA->PushNumber(w); LUA->PushNumber(AskClient(cl, SLOT_USERID));
	return 2;
}

// what everybody got, unpacked like his game does it: <user>_<way>.raw
#include <map>
static void TestKeep(int uid, int way, const char* data, int n) {
	static std::map<int, SteamOpus::Opus_FrameDecoder*> ears;
	static char pcm[20480];
	auto& d = ears[uid * 100 + way]; if (!d) d = new SteamOpus::Opus_FrameDecoder();
	int b = SteamVoice::DecompressIntoBuffer(d, data, n, pcm, sizeof(pcm));
	char name[260]; snprintf(name, sizeof(name), "garrysmod/data/claude_test/ear_%d_%d.raw", uid, way);
	FILE* h = fopen(name, "ab"); if (h) { if (b > 0) fwrite(pcm, 1, b, h); fclose(h); }
}

// TestGot(speaker) -> "listener:way=packets ..." since the last time
LUA_FUNCTION_STATIC(eightbit_testgot) {
	int id = (int)LUA->CheckNumber(1); std::string s; char b[64];
	for (auto& l : testGot[id]) for (auto& w : l.second) { snprintf(b, sizeof(b), "%d:%d=%d ", l.first, w.first, w.second); s += b; }
	testGot[id].clear();
	LUA->PushString(s.c_str()); return 1;
}

// TestEars(userid): this bot hears everything the rules send it
LUA_FUNCTION_STATIC(eightbit_testears) { testEars.insert((int)LUA->CheckNumber(1)); return 0; }

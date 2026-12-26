// speech -> packets like a player's game makes them -> the server's effect -> decoded like another player's game
#include <cstdio>
#include <cstdlib>
#include <vector>
#include <cstring>
#include <chrono>
#include "../mod/source/voice.h"
static std::vector<int16_t> rd(const char* f) { std::vector<int16_t> v; FILE* h = fopen(f, "rb"); if (!h) return v; int16_t b[4096]; size_t n; while ((n = fread(b, 2, 4096, h)) > 0) v.insert(v.end(), b, b + n); fclose(h); return v; }
static void wr(const char* f, const std::vector<int16_t>& v) { FILE* h = fopen(f, "wb"); fwrite(v.data(), 2, v.size(), h); fclose(h); }
// in.raw out.raw pitch effect [onAt offAt in packets] [way] [under]
int main(int c, char** a) {
	auto in = rd(a[1]);
	float pitch = (float)atof(a[3]); int eff = atoi(a[4]);
	int on = c > 5 ? atoi(a[5]) : 0, off = c > 6 ? atoi(a[6]) : 1 << 30;
	int way = c > 7 ? atoi(a[7]) : 0, under = c > 8 ? atoi(a[8]) : 0;
	SteamOpus::Opus_FrameDecoder talker, listener;
	static Voice v; v.effect = eff; if (pitch != 1) { v.pitched = true; v.pitch.Set(pitch); }
	v.under = under;
	EffectSettings set; set.damp1 = 0.85f; set.prootCutoff = 0.7f; set.prootGain = 0.7f;
	static char p1[20480], p2[20480], pcm[20480];
	std::vector<int16_t> out; int packets = 0, bad = 0, crc = 0, in1 = 0, out1 = 0, k = 0; double us = 0, worst = 0;
	const int CH = 480 * 3;
	for (size_t i = 0; i + CH <= in.size(); i += CH, k++) {
		int n = SteamVoice::CompressIntoBuffer(76561190000000001ull, &talker, (char*)&in[i], CH * 2, p1, sizeof(p1), 24000);
		if (n <= 0) { bad++; continue; }
		const char* send = p1; int m = n;
		if (k >= on && k < off) {
			auto t = std::chrono::steady_clock::now();
			int w = v.Begin(7, set, p1, n) ? v.Make(way, p2, sizeof(p2)) : 0;
			double d = std::chrono::duration<double, std::micro>(std::chrono::steady_clock::now() - t).count(); us += d; if (d > worst) worst = d;
			if (w <= 0) bad++; else { send = p2; m = w; }
		}
		CRC32_t want; memcpy(&want, send + m - 4, 4); if (want != CRC32_ProcessSingleBuffer(send, m - 4)) crc++;
		int b = SteamVoice::DecompressIntoBuffer(&listener, send, m, pcm, sizeof(pcm));
		if (b <= 0) { bad++; continue; }
		if (b / 2 != CH) printf("packet %d: %d samples instead of %d\n", k, b / 2, CH);
		out.insert(out.end(), (int16_t*)pcm, (int16_t*)pcm + b / 2); packets++; in1 += n; out1 += m;
	}
	wr(a[2], out);
	printf("packets %d bad %d crc wrong %d bytes in %d out %d samples in %zu out %zu cost %.0f us a packet, worst %.0f\n", packets, bad, crc, in1, out1, in.size(), out.size(), packets ? us / packets : 0, worst);
}

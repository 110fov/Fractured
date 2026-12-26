#pragma once
// One player's voice on its way through the server. It is unpacked once, gets what belongs to the
// speaker (pitch, mask, water in the mouth), then for every way it is heard (direct, over a radio,
// under water) what belongs to that way, and is packed again.
#include <cstdint>
#include <memory>
#include <unordered_map>
#include "opus_framedecoder.h"
#include "steam_voice.h"
#include "audio_effects.h"
#include "pitch_shift.h"
#include "voice_fx.h"

struct EffectSettings {
	float prootCutoff = 0.1f;
	float prootGain = 1.5f;
	float damp1 = 0.1f; // of the old mask, kept so SetDamp1 goes on working
};

// how somebody hears it: 0 direct, 1..4 over a radio (good .. bad signal), +8 with the head under water
enum { WAY_RADIO = 7, WAY_UNDER = 8, WAYS = 16 };

struct Voice {
	SteamOpus::Opus_FrameDecoder codec;
	PitchShifter pitch;
	VoiceFx::GasMask mask;
	VoiceFx::FacePlate plate;
	VoiceFx::UnderWater mouth;
	int effect = AudioEffects::EFF_NONE;
	bool pitched = false, under = false, skipped = true;
	uint32_t packets = 0;

	struct Way {
		SteamOpus::Opus_FrameDecoder codec;
		VoiceFx::Water water;
		VoiceFx::Radio radio;
	};
	std::unique_ptr<Way> ways[WAYS];

	bool Plain() const { return effect == AudioEffects::EFF_NONE && !pitched; }

	static constexpr int MOST = 10 * 1024; // samples in a packet
	int samples = 0;
	uint64_t steamid = 0;
	alignas(16) float base[MOST];

	// false: not something that can be changed
	bool Begin(int uid, const EffectSettings& set, const char* data, int nBytes) {
		alignas(8) static char pcm[MOST * 2];
		samples = 0;
		if (nBytes < (int)(sizeof(uint64_t) + sizeof(CRC32_t))) return false;
		// what was said in between was not listened to
		if (skipped) { codec.Restart(); skipped = false; }
		int bytes = SteamVoice::DecompressIntoBuffer(&codec, data, nBytes, pcm, sizeof(pcm));
		if (bytes <= 0) return false;
		int c = bytes / 2;
		int16_t* s = (int16_t*)pcm;
		if (pitched) pitch.Process(s, c);
		if (effect == AudioEffects::EFF_REVERB) AudioEffects::Reverb((uint16_t*)pcm, c);
		if (effect == AudioEffects::EFF_PROOT) AudioEffects::ProotFilter((uint16_t*)pcm, c, uid, set.prootCutoff, set.prootGain);
		for (int i = 0; i < c; i++) base[i] = s[i];
		if (effect == AudioEffects::EFF_MASKVOICE) mask.Run(base, c);
		if (effect == AudioEffects::EFF_FACEPLATE) plate.Run(base, c);
		if (under) mouth.Run(base, c);
		std::memcpy(&steamid, data, sizeof(steamid));
		samples = c;
		packets++;
		return true;
	}

	int Make(int way, char* out, int outMax) {
		alignas(16) static float f[MOST];
		static int16_t s[MOST];
		if (samples <= 0) return 0;
		auto& w = ways[way];
		if (!w) w.reset(new Way());
		std::memcpy(f, base, samples * sizeof(float));
		bool ear = way & WAY_UNDER;
		int level = way & WAY_RADIO;
		if (level) { w->radio.Run(f, samples, level); if (ear) w->water.Run(f, samples, 2); }
		else if (under && !ear) w->water.Run(f, samples, 0);
		else if (under && ear) w->water.Run(f, samples, 1);
		else if (ear) w->water.Run(f, samples, 2);
		for (int i = 0; i < samples; i++) s[i] = (int16_t)std::min(std::max(f[i], -32768.0f), 32767.0f);
		w->codec.Follow(codec);
		return SteamVoice::CompressIntoBuffer(steamid, &w->codec, (char*)s, samples * 2, out, outMax, 24000);
	}
};

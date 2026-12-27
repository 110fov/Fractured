#pragma once
// What a voice goes through: a gas mask, a face plate, water, a walkie-talkie. 24 kHz mono, samples
// as floats in the range of 16 bit. Every one keeps its own memory, so one object per voice.
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstring>

namespace VoiceFx {
	constexpr float RATE = 24000.0f, TAU = 6.2831853f;

	struct Biquad {
		float b0 = 1, b1 = 0, b2 = 0, a1 = 0, a2 = 0, z1 = 0, z2 = 0;
		float operator()(float x) {
			float y = b0 * x + z1;
			z1 = b1 * x - a1 * y + z2;
			z2 = b2 * x - a2 * y;
			return y;
		}
		static Biquad Make(float B0, float B1, float B2, float A0, float A1, float A2) {
			Biquad q; q.b0 = B0 / A0; q.b1 = B1 / A0; q.b2 = B2 / A0; q.a1 = A1 / A0; q.a2 = A2 / A0; return q;
		}
		static Biquad Low(float f, float Q = 0.7071f) {
			float w = TAU * f / RATE, c = std::cos(w), a = std::sin(w) / (2 * Q);
			return Make((1 - c) / 2, 1 - c, (1 - c) / 2, 1 + a, -2 * c, 1 - a);
		}
		static Biquad High(float f, float Q = 0.7071f) {
			float w = TAU * f / RATE, c = std::cos(w), a = std::sin(w) / (2 * Q);
			return Make((1 + c) / 2, -1 - c, (1 + c) / 2, 1 + a, -2 * c, 1 - a);
		}
		static Biquad Peak(float f, float Q, float dB) {
			float A = std::pow(10.0f, dB / 40), w = TAU * f / RATE, c = std::cos(w), a = std::sin(w) / (2 * Q);
			return Make(1 + a * A, -2 * c, 1 - a * A, 1 + a / A, -2 * c, 1 - a / A);
		}
	};

	struct Noise {
		uint32_t s = 0x9E3779B9u;
		uint32_t Next() { s ^= s << 13; s ^= s >> 17; s ^= s << 5; return s; }
		float Uni() { return (Next() >> 8) * (1.0f / 16777216.0f); }          // 0..1
		float Wave() { return Uni() * 2 - 1; }                                 // -1..1
		float In(float a, float b) { return a + (b - a) * Uni(); }
	};

	// how loud it is right now: quick up, slow down
	struct Follow {
		float e = 0, up, dn;
		Follow(float upMs, float dnMs) : up(1 - std::exp(-1000.0f / (upMs * RATE))), dn(1 - std::exp(-1000.0f / (dnMs * RATE))) {}
		float operator()(float x) { x = std::fabs(x); e += (x - e) * (x > e ? up : dn); return e; }
	};

	inline float Soft(float x, float top) { return top * std::tanh(x / top); }

	// Rubber over nose and mouth. The air in it booms at 500-1200 Hz like a cup held before the
	// face, the s and f sounds stay inside, the voice membrane buzzes along, the valve flutters.
	class GasMask {
		Biquad hp = Biquad::High(170), boom = Biquad::Peak(560, 2.2f, 9), nose = Biquad::Peak(1180, 3.0f, 6),
			hole = Biquad::Peak(1900, 1.6f, -8), l1 = Biquad::Low(2300, 0.54f), l2 = Biquad::Low(2300, 1.31f),
			valve = Biquad::Peak(2600, 2.0f, 10), valveLow = Biquad::Low(3400);
		float cup[64] = {}; int at = 0;
		Follow env{ 4, 60 };
		Noise n;
	public:
		void Run(float* x, int c) {
			for (int i = 0; i < c; i++) {
				float y = hp(x[i] + 1e-6f);
				// the walls of the mask, 12 cm there and back
				float back = cup[(at - 17) & 63];
				float in = y + back * 0.42f;
				cup[at++ & 63] = -in;
				y = nose(boom(in * 0.62f));
				y = l2(l1(hole(y)));
				float e = env(y);
				y = Soft(y * 1.15f, 15000) + valveLow(valve(n.Wave())) * std::min(e * 0.035f, 260.0f);
				x[i] = y;
			}
		}
	};

	// a hard plate before the mouth, open at the sides: boxy, a little dull, no more than that
	class FacePlate {
		Biquad box = Biquad::Peak(420, 1.4f, 4), mid = Biquad::Peak(2600, 1.2f, -5), low = Biquad::Low(4600);
		float plate[32] = {}; int at = 0;
	public:
		void Run(float* x, int c) {
			for (int i = 0; i < c; i++) {
				float in = x[i] + 1e-6f + plate[(at - 9) & 31] * 0.3f;
				plate[at++ & 31] = in;
				x[i] = Soft(low(mid(box(in * 0.8f))), 24000);
			}
		}
	};

	// Talking with the head under water: the words come out in bubbles. They break the voice up,
	// make it waver, and each one gives its own rising blip.
	class UnderWater {
		struct Bubble { float left = 0, ph = 0, f = 0, rise = 0, amp = 0, fall = 0; };
		Biquad hp = Biquad::High(110), low = Biquad::Low(950, 0.8f), throat = Biquad::Peak(330, 1.6f, 6);
		float line[256] = {}; int at = 0;
		float lfo = 0, lfo2 = 0.3f, gate = 1, want = 1; int next = 0;
		Follow env{ 5, 90 };
		Bubble b[4];
		Noise n;
	public:
		void Run(float* x, int c) {
			for (int i = 0; i < c; i++) {
				float e = env(x[i]);
				line[at & 255] = x[i] + 1e-6f;
				// the way through the water changes all the time
				lfo += 4.3f / RATE; lfo -= std::floor(lfo);
				lfo2 += 6.7f / RATE; lfo2 -= std::floor(lfo2);
				float d = 40 + 16 * std::sin(TAU * lfo) + 10 * std::sin(TAU * lfo2);
				int k = (int)d; float t = d - k;
				float y = line[(at - k) & 255] * (1 - t) + line[(at - k - 1) & 255] * t;
				at++;
				if (--next <= 0) { next = (int)n.In(0.022f * RATE, 0.075f * RATE); want = n.Uni() < 0.3f ? n.In(0.05f, 0.3f) : n.In(0.55f, 1.0f); }
				gate += (want - gate) * 0.006f;
				y = low(throat(hp(y))) * (0.12f + 0.88f * gate);
				// bubbles come with the breath of the words
				if (n.Uni() < (0.4f + 17.0f * std::min(e / 1800.0f, 1.0f)) / RATE)
					for (auto& q : b) if (q.left <= 0) {
						q.left = n.In(0.03f, 0.085f) * RATE; q.ph = 0;
						q.f = n.In(230, 780); q.rise = n.In(5, 14); q.fall = n.In(35, 80) / RATE;
						q.amp = n.In(0.3f, 0.9f) * std::min(500 + e * 0.9f, 5200.0f);
						break;
					}
				for (auto& q : b) if (q.left > 0) {
					q.ph += q.f / RATE; q.f *= 1 + q.rise / RATE; q.amp *= 1 - q.fall; q.left--;
					y += q.amp * std::sin(TAU * q.ph) * std::min(q.left / 60.0f, 1.0f);
				}
				x[i] = y;
			}
		}
	};

	// Water between the mouth and the ear
	class Water {
		int kind = -1;
		Biquad a, b, room;
		float gain = 1;
	public:
		// 0: said under water, heard above it   1: both under water   2: said above, heard under water
		void Run(float* x, int c, int k) {
			if (k != kind) {
				kind = k;
				float f = k == 0 ? 520.0f : k == 1 ? 1300.0f : 430.0f;
				a = Biquad::Low(f, 0.54f); b = Biquad::Low(f, 1.1f);
				room = Biquad::Peak(k == 1 ? 480.0f : 210.0f, 1.2f, 5);
				gain = k == 0 ? 0.45f : k == 1 ? 0.9f : 0.5f;
			}
			for (int i = 0; i < c; i++) x[i] = Soft(room(b(a(x[i] + 1e-6f))) * gain, 24000);
		}
	};

	// A hand radio: small microphone, everything pushed to the same loudness, the narrow band of a
	// voice channel, a cheap little speaker, hiss. The weaker the signal (1 good .. 4 bad) the more
	// hiss, and the voice starts to break away.
	class Radio {
		Biquad h1 = Biquad::High(380, 0.54f), h2 = Biquad::High(380, 1.31f), l1 = Biquad::Low(2900, 0.54f), l2 = Biquad::Low(2900, 1.31f),
			speaker = Biquad::Peak(1650, 1.8f, 5), nh = Biquad::High(500), nl = Biquad::Low(3300);
		Follow env{ 3, 140 };
		Noise n;
		float gain = 1, key = 0, fade = 1, fadeTo = 1; int fadeFor = 0;
		std::chrono::steady_clock::time_point last;
	public:
		void Run(float* x, int c, int level) {
			auto now = std::chrono::steady_clock::now();
			if (now - last > std::chrono::milliseconds(250)) key = 1; // the button was just pressed
			last = now;
			static const float HISS[4] = { 190, 520, 1150, 2300 }, BREAKS[4] = { 0, 0.25f, 1.2f, 3.5f }, DEEP[4] = { 1, 0.5f, 0.3f, 0.08f };
			int L = std::min(std::max(level, 1), 4) - 1;
			for (int i = 0; i < c; i++) {
				float y = h2(h1(x[i] + 1e-6f));
				float e = env(y);
				float g = std::min(8500.0f / (e + 350.0f), 7.0f);
				gain += (g - gain) * (g < gain ? 0.02f : 0.0012f);
				y = Soft(y * gain * 1.25f, 10500);
				if (fadeFor > 0) { if (--fadeFor == 0) fadeTo = 1; }
				else if (n.Uni() < BREAKS[L] / RATE) { fadeTo = n.In(DEEP[L], 1) * DEEP[L]; fadeFor = (int)(n.In(0.03f, 0.16f) * RATE); }
				fade += (fadeTo - fade) * 0.02f;
				// a strong carrier keeps the hiss down, a lost one lets it up
				float hiss = HISS[L] * (1 - 0.35f * std::min(e / 5000.0f, 1.0f)) + (1 - fade) * 2600 + key * 4200;
				key *= 0.9987f;
				y = y * fade * (1 - 0.8f * key) + nl(nh(n.Wave())) * hiss * 1.9f;
				y = speaker(l2(l1(y)) * 0.72f);
				x[i] = Soft(y, 20000);
			}
		}
	};
}

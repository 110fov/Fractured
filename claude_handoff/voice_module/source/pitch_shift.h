#pragma once
// Raises or lowers a voice without making it faster or slower.
//
// The voice is written into a ring and read back at another speed. Going up, the reader catches
// up with the writer; before it does it jumps back by a whole number of voice periods (the place
// where the wave looks most like where it is now) and fades over, so the splice is not heard.
// Mono, 16 bit, any packet size. About 10-25 ms behind the voice.
#include <cmath>
#include <cstdint>
#include <cstring>

class PitchShifter {
public:
	static constexpr float LOWEST = 0.5f, HIGHEST = 2.0f;

	explicit PitchShifter(float sampleRate = 24000.0f) : rate(sampleRate) {
		std::memset(ring, 0, sizeof(ring));
	}

	void Set(float factor) {
		if (!(factor == factor)) return; // not a number
		target = factor < LOWEST ? LOWEST : factor > HIGHEST ? HIGHEST : factor;
	}
	float Get() const { return target; }

	void Process(int16_t* s, int count) {
		for (int i = 0; i < count; i++) {
			// slides to a new pitch in about a tenth of a second
			pitch += (target - pitch) * 0.0008f;
			if (std::fabs(pitch - filterFor) > 0.01f) Filter();

			Write(s[i]);
			float y = Read(rd);
			if (fade > 0) {
				float a = 0.5f - 0.5f * std::cos(3.14159265f * (float)fade / FADE); // 1 -> 0, the old place
				y = y * (1.0f - a) + Read(old) * a;
				old += pitch;
				fade--;
			}
			rd += pitch;
			if (fade == 0) {
				double behind = (double)wr - rd;
				if (behind < NEAR_ + FADE * (pitch > 1.0f ? pitch - 1.0f : 0.0f)) Jump(-1);
				else if (behind > FAR_) Jump(1);
			}
			s[i] = (int16_t)(y > 32767.0f ? 32767.0f : y < -32768.0f ? -32768.0f : y);
		}
	}

private:
	static constexpr int SIZE = 4096, MASK = SIZE - 1; // samples kept
	static constexpr int FADE = 120;                   // 5 ms
	static constexpr int WINDOW = 260;                 // how much of the wave is compared
	static constexpr int SHORTEST = 50, LONGEST = 420; // 480 .. 57 Hz
	static constexpr int NEAR_ = 6, FAR_ = 900;

	float rate;
	float ring[SIZE];
	int64_t wr = SIZE;          // samples written so far
	double rd = SIZE - 300, old = 0;
	float pitch = 1.0f, target = 1.0f, filterFor = 1.0f;
	int fade = 0;

	// what would end up above the highest tone that fits is taken out first (4th order low pass)
	bool lp = false;
	float b0[2] = {}, a1[2] = {}, a2[2] = {}, z1[2] = {}, z2[2] = {};

	void Filter() {
		filterFor = pitch;
		lp = pitch > 1.03f;
		if (!lp) return;
		const float Q[2] = { 0.54119610f, 1.30656296f };
		float w = 2.0f * 3.14159265f * 0.45f / pitch, cs = std::cos(w), sn = std::sin(w);
		for (int k = 0; k < 2; k++) {
			float al = sn / (2.0f * Q[k]), a0 = 1.0f + al;
			b0[k] = (1.0f - cs) * 0.5f / a0;
			a1[k] = -2.0f * cs / a0;
			a2[k] = (1.0f - al) / a0;
		}
	}

	void Write(float x) {
		if (lp) for (int k = 0; k < 2; k++) {
			float y = b0[k] * x + z1[k];
			z1[k] = 2.0f * b0[k] * x - a1[k] * y + z2[k];
			z2[k] = b0[k] * x - a2[k] * y;
			x = y;
		}
		ring[wr & MASK] = x;
		wr++;
	}

	float At(int64_t i) const { return ring[i & MASK]; }

	float Read(double p) const {
		int64_t i = (int64_t)std::floor(p);
		float t = (float)(p - (double)i);
		float a = At(i - 1), b = At(i), c = At(i + 1), d = At(i + 2);
		float c1 = 0.5f * (c - a), c2 = a - 2.5f * b + 2.0f * c - 0.5f * d, c3 = 0.5f * (d - a) + 1.5f * (b - c);
		return ((c3 * t + c2) * t + c1) * t + b;
	}

	// way: -1 back into what was said, 1 closer to now
	void Jump(int way) {
		int64_t here = (int64_t)rd;
		float best = -2.0f;
		int lag = (SHORTEST + LONGEST) / 2;
		float own = 1.0f;
		for (int j = 1; j <= WINDOW; j++) own += At(here - j) * At(here - j);
		for (int L = SHORTEST; L <= LONGEST; L++) {
			float sum = 0.0f, pow = 1.0f;
			int64_t there = here + (int64_t)way * L;
			for (int j = 1; j <= WINDOW; j++) {
				float q = At(there - j);
				sum += At(here - j) * q;
				pow += q * q;
			}
			// of two places that fit alike the farther one, so there are fewer splices
			float fit = sum / std::sqrt(own * pow) + 0.00015f * L;
			if (fit > best) { best = fit; lag = L; }
		}
		old = rd;
		rd += (double)way * lag;
		fade = FADE;
	}
};

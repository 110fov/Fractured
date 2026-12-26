// gm_8bit, Z-City build, changed for Fractured (LGPL-2.1, see LICENSE).
// Based on github.com/uzelezz123/8bit_zcity, itself based on github.com/Meachamp/gm_8bit.
// Changes: SetPitch / EFF_PITCH (pitch_shift.h); new gas mask, face plates, voices under water and
// over the radio (voice_fx.h), each listener gets the voice the way he hears it; the engine of
// December 2026 is found again,
// a function that is not found no longer stops the Lua file that loads the module, effects can
// be switched in the middle of a sentence, no Source SDK needed to build.
#include <GarrysMod/Lua/Interface.h>
#include <GarrysMod/ModuleLoader.hpp>
#include <GarrysMod/Symbol.hpp>
#include <Platform.hpp>
#include <scanning/symbolfinder.hpp>
#include <detouring/hook.hpp>
#include <cstdint>
#include <cstring>
#include <memory>
#include <string>
#include <chrono>
#include <thread>
#include <unordered_map>
#include <unordered_set>
#include <vector>
#include "net.h"
#include "voice.h"

#ifdef SYSTEM_WINDOWS
	#define WIN32_LEAN_AND_MEAN
	#define NOMINMAX
	#include <windows.h>
	#include "find_windows.h"

	static const std::vector<Symbol> BroadcastVoiceSyms = {
#if defined ARCHITECTURE_X86
		Symbol::FromSignature("\x55\x8B\xEC\xA1****\x83\xEC\x50\x83\x78\x30\x00\x0F\x84****\x53\x8D\x4D\xD8\xC6\x45\xB4\x01\xC7\x45*****"),
		Symbol::FromSignature("\x55\x8B\xEC\x8B\x0D****\x83\xEC\x58\x81\xF9****"),
		Symbol::FromSignature("\x55\x8B\xEC\xA1****\x83\xEC\x50"),
#elif defined ARCHITECTURE_X86_64
		Symbol::FromSignature("\x48\x89\x5C\x24*\x56\x57\x41\x56\x48\x81\xEC****\x8B\xF2\x4C\x8B\xF1"),
		// December 2026
		Symbol::FromSignature("\x48\x89\x5C\x24*\x56\x57\x41\x56\x48\x81\xEC****\x48\x8B\x05****\x4C\x8B\xF1\x4C\x8B\x50*\x48\x8D\x48*\x49\x8B\xD9\x49\x8B\xF8\x8B\xF2"),
#endif
	};
#endif

#ifdef SYSTEM_LINUX
	#include <dlfcn.h>
	#include <sys/mman.h>
	#include <unistd.h>
	static const std::vector<Symbol> BroadcastVoiceSyms = {
		Symbol::FromName("_Z21SV_BroadcastVoiceDataP7IClientiPcx"),
		Symbol::FromName("_Z21SV_BroadcastVoiceDataP7IClientiPcl"),
		Symbol::FromSignature("\x55\x48\x8D\x05****\x48\x89\xE5\x41\x57\x41\x56\x41\x89\xF6\x41\x55\x49\x89\xFD\x41\x54\x49\x89\xD4\x53\x48\x89\xCB\x48\x81\xEC****\x48\x8B\x3D****\x48\x39\xC7\x74\x25"),
	};

	typedef bool (*MuteFuncProto)(int entidx);
	static MuteFuncProto external_mute_func = nullptr;
	static void LinkMuted() {
		void* p = dlopen("gmsv_zsvoicechat_linux.dll", RTLD_NOW | RTLD_NOLOAD);
		if (p) { external_mute_func = (MuteFuncProto)dlsym(p, "shouldBeMuted"); dlclose(p); }
	}
#endif

// IClient, by place in its table: INetChannelHandler has 10 functions after the destructor, then
// Connect, Inactivate, Reconnect, Disconnect, GetPlayerSlot, GetUserID, ... IsHearingClient is the
// 38th. GCC keeps two destructors.
#if defined SYSTEM_WINDOWS && defined ARCHITECTURE_X86
	#define CLIENTCALL __thiscall
#else
	#define CLIENTCALL
#endif
typedef int(CLIENTCALL* ClientInt)(void*);
typedef bool(CLIENTCALL* ClientHears)(void*, int);
#ifdef SYSTEM_WINDOWS
	enum { SLOT_PLAYERSLOT = 15, SLOT_USERID = 16, SLOT_HEARS = 37, SLOT_ROOM = 38 };
#else
	enum { SLOT_PLAYERSLOT = 16, SLOT_USERID = 17, SLOT_HEARS = 38, SLOT_ROOM = 39 };
#endif
static int AskClient(void* cl, int slot) { return (*(ClientInt**)cl)[slot](cl); }

struct State {
	EffectSettings set;
	bool broadcastPackets = false;
	uint16_t port = 4000;
	std::string ip = "127.0.0.1";
	std::unordered_map<int, std::unique_ptr<Voice>> voices;
	std::unordered_set<int> under;                 // user ids with the head under water
	std::unordered_map<int, std::unordered_map<int, int>> radio; // [speaker][listener] = 1..4
	// The game asks who hears whom only every 5 seconds. Lua is asked here at the first word and
	// then 5 times a second: [speaker][listener] = 1 hears, 2 as a voice in the room
	struct Rule { std::unordered_map<int, int> to; double asked = -10, told = -10; };
	std::unordered_map<int, Rule> rules;
	int ask = 0;                                   // the Lua function that knows the rules
	bool sending = false;
	int pass = -1;                                 // which way of hearing is being sent right now
	int speaker = 0;
	uint32_t wanted = 0;                           // the ways somebody asked for
	void* lastClient = nullptr;
	uint32_t heard = 0;
};

static Net* net_handl = nullptr;
static State* g = nullptr;
static char scratch[20 * 1024];

typedef void (*SV_BroadcastVoiceData)(void* cl, int nBytes, char* data, int64_t xuid);
static Detouring::Hook detour_BroadcastVoiceData;

// ---- who hears it how
enum { PASS_OFF = -1, PASS_ASK = -2 };
static void** hearsAt = nullptr; // the place in the client's table
static ClientHears hearsWas = nullptr, roomWas = nullptr;

static double Now() {
	return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count();
}
// what Lua said about this listener, -1 if nothing or too long ago
static int RuleFor(void* listener) {
	if (!g || !g->sending) return -1;
	auto it = g->rules.find(g->speaker);
	if (it == g->rules.end() || Now() - it->second.told > 1.0) return -1;
	auto l = it->second.to.find(AskClient(listener, SLOT_USERID));
	return l == it->second.to.end() ? -1 : l->second;
}

static int WayFor(int listener) {
	if (listener == g->speaker) return 0;
	int way = g->under.count(listener) ? WAY_UNDER : 0;
	auto it = g->radio.find(g->speaker);
	if (it != g->radio.end()) {
		auto l = it->second.find(listener);
		if (l != it->second.end()) way |= l->second & WAY_RADIO;
	}
	return way;
}

#ifdef EIGHTBIT_TEST
#include <map>
static std::unordered_set<int> testEars;
static std::map<int, std::map<int, std::map<int, int>>> testGot; // [speaker][listener][way] packets
#endif

// The engine asks this for every player before it sends him a voice. While one way of hearing is
// being sent, the others hear nothing.
static bool CLIENTCALL hook_Hears(void* self, int from) {
	int rule = RuleFor(self);
	bool r = rule < 0 ? hearsWas(self, from) : (rule & 1) != 0;
#ifdef EIGHTBIT_TEST
	if (testEars.count(AskClient(self, SLOT_USERID))) r = true; // a bot never listens by itself
#endif
#ifdef EIGHTBIT_TEST
	if (g && g->pass != PASS_ASK && r && (g->pass == PASS_OFF || WayFor(AskClient(self, SLOT_USERID)) == g->pass))
		testGot[g->speaker][AskClient(self, SLOT_USERID)][g->pass == PASS_OFF ? 99 : g->pass]++;
#endif
	if (!r || !g || g->pass == PASS_OFF) return r;
	int way = WayFor(AskClient(self, SLOT_USERID));
	if (g->pass == PASS_ASK) { g->wanted |= 1u << way; return false; }
	return way == g->pass;
}

static bool CLIENTCALL hook_Room(void* self, int from) {
	int rule = RuleFor(self);
	return rule < 0 ? roomWas(self, from) : (rule & 2) != 0;
}

static bool Writable(void* p, bool on) {
#ifdef SYSTEM_WINDOWS
	static DWORD old = 0; DWORD tmp;
	return VirtualProtect(p, sizeof(void*), on ? PAGE_READWRITE : old, on ? &old : &tmp) != 0;
#else
	if (!on) return true;
	uintptr_t page = (uintptr_t)sysconf(_SC_PAGESIZE), a = (uintptr_t)p & ~(page - 1);
	return mprotect((void*)a, (uintptr_t)p + sizeof(void*) - a, PROT_READ | PROT_WRITE) == 0;
#endif
}
static bool HookHears(void* cl) {
	void** at = *(void***)cl + SLOT_HEARS;
	if (hearsAt == at) return true;
	if (hearsAt || !Writable(at, true)) return false;
	hearsWas = (ClientHears)at[0];
	at[0] = (void*)&hook_Hears;
	Writable(at, false);
	if (Writable(at + 1, true)) {
		roomWas = (ClientHears)at[1];
		at[1] = (void*)&hook_Room;
		Writable(at + 1, false);
	}
	hearsAt = at;
	return true;
}
static void UnhookHears() {
	if (!hearsAt || !Writable(hearsAt, true)) return;
	if (*hearsAt == (void*)&hook_Hears) *hearsAt = (void*)hearsWas;
	Writable(hearsAt, false);
	if (roomWas && Writable(hearsAt + 1, true)) {
		if (hearsAt[1] == (void*)&hook_Room) hearsAt[1] = (void*)roomWas;
		Writable(hearsAt + 1, false);
		roomWas = nullptr;
	}
	hearsAt = nullptr;
}

static Voice& VoiceOf(int uid) {
	auto& p = g->voices[uid];
	if (!p) p.reset(new Voice());
	return *p;
}
static void DropIfPlain(int uid) {
	auto it = g->voices.find(uid);
	if (it != g->voices.end() && it->second->Plain()) g->voices.erase(it);
}

#ifdef EIGHTBIT_TEST
static void TestKeep(int uid, int way, const char* data, int n);
#endif

static GarrysMod::Lua::ILuaBase* luaState = nullptr;
static std::thread::id luaThread;

static void hook_BroadcastVoiceData(void* cl, int nBytes, char* data, int64_t xuid) {
	auto original = detour_BroadcastVoiceData.GetTrampoline<SV_BroadcastVoiceData>();
	if (!g || !cl || !data || nBytes <= 0) return original(cl, nBytes, data, xuid);
	g->heard++;

#ifdef SYSTEM_LINUX
	if (external_mute_func && external_mute_func(AskClient(cl, SLOT_PLAYERSLOT) + 1)) return original(cl, nBytes, data, xuid);
#endif

	if (g->broadcastPackets && nBytes > (int)sizeof(uint64_t) && nBytes <= (int)sizeof(scratch)) {
		// the user's steamid64 goes first; the one in the packet can be faked by the client
#if defined ARCHITECTURE_X86
		std::memcpy(scratch, (char*)cl + 181, sizeof(uint64_t));
#else
		std::memcpy(scratch, (char*)cl + 189, sizeof(uint64_t));
#endif
		std::memcpy(scratch + sizeof(uint64_t), data + sizeof(uint64_t), nBytes - sizeof(uint64_t));
		net_handl->SendPacket(g->ip.c_str(), g->port, scratch, nBytes);
	}

	int uid = AskClient(cl, SLOT_USERID);
	if (g->ask && std::this_thread::get_id() == luaThread) {
		double now = Now();
		if (now - g->rules[uid].asked > 0.2) {
			g->rules[uid].asked = now;
			luaState->ReferencePush(g->ask);
			luaState->PushNumber(uid);
			if (luaState->PCall(1, 0, 0) != 0) luaState->Pop(); // it reports its own errors
			if (!g) return original(cl, nBytes, data, xuid);
		}
		if (!g->rules[uid].to.empty()) HookHears(cl);
	}
	struct Sending { Sending() { g->sending = true; } ~Sending() { if (g) g->sending = false; } } sending;
	g->speaker = uid;
	auto it = g->voices.find(uid);
	auto rd = g->radio.find(uid);
	bool split = !g->under.empty() || (rd != g->radio.end() && !rd->second.empty());
	bool own = it != g->voices.end() && !it->second->Plain();
	if (!split && !own) {
		if (it != g->voices.end()) it->second->skipped = true;
		return original(cl, nBytes, data, xuid);
	}

	if (split && HookHears(cl)) {
		g->wanted = 0;
		g->pass = PASS_ASK;
		original(cl, nBytes, data, xuid);
	} else g->wanted = 1;

	bool under = g->under.count(uid) != 0;
	// everybody hears it as it was said
	if (!own && !under && (g->wanted & ~1u) == 0) {
		g->pass = PASS_OFF;
		if (it != g->voices.end()) it->second->skipped = true;
		if (g->wanted || !split) original(cl, nBytes, data, xuid);
		return;
	}

	Voice& v = VoiceOf(uid);
	v.under = under;
	bool can = v.Begin(uid, g->set, data, nBytes);
	for (int way = 0; way < WAYS; way++) {
		if (!(g->wanted & (1u << way))) continue;
		if (split) g->pass = way;
		int n = can && (own || under || way) ? v.Make(way, scratch, sizeof(scratch)) : 0;
#ifdef EIGHTBIT_TEST
		TestKeep(uid, way, n > 0 ? scratch : data, n > 0 ? n : nBytes);
#endif
		if (n > 0) original(cl, n, scratch, xuid);
		else original(cl, nBytes, data, xuid);
	}
	g->pass = PASS_OFF;
}
LUA_FUNCTION_STATIC(eightbit_damp1) { g->set.damp1 = (float)LUA->CheckNumber(1); return 0; }
LUA_FUNCTION_STATIC(eightbit_prootcutoff) { g->set.prootCutoff = (float)LUA->CheckNumber(1); return 0; }
LUA_FUNCTION_STATIC(eightbit_prootgain) { g->set.prootGain = (float)LUA->CheckNumber(1); return 0; }
LUA_FUNCTION_STATIC(eightbit_setbroadcastip) { g->ip = std::string(LUA->CheckString(1)); return 0; }
LUA_FUNCTION_STATIC(eightbit_setbroadcastport) { g->port = (uint16_t)LUA->CheckNumber(1); return 0; }
LUA_FUNCTION_STATIC(eightbit_broadcast) { g->broadcastPackets = LUA->GetBool(1); return 0; }

// EnableEffect(userid, effect). The pitch is kept apart: a gas mask put on by somebody with a
// squeaky voice is heard as a squeaky voice in a gas mask.
LUA_FUNCTION_STATIC(eightbit_enableEffect) {
	int id = (int)LUA->CheckNumber(1);
	int eff = (int)LUA->CheckNumber(2);
	if (eff == AudioEffects::EFF_PITCH) {
		Voice& v = VoiceOf(id);
		if (!v.pitched) { v.pitched = true; v.pitch.Set(1.5f); }
		return 0;
	}
	if (eff == AudioEffects::EFF_NONE) {
		auto it = g->voices.find(id);
		if (it != g->voices.end()) { it->second->effect = eff; DropIfPlain(id); }
		return 0;
	}
	VoiceOf(id).effect = eff;
	return 0;
}

// SetPitch(userid, factor): 1.5 = half as high again, 1 = the voice as it is
LUA_FUNCTION_STATIC(eightbit_setpitch) {
	int id = (int)LUA->CheckNumber(1);
	float f = (float)LUA->CheckNumber(2);
	if (f > 0.995f && f < 1.005f) {
		auto it = g->voices.find(id);
		if (it != g->voices.end()) { it->second->pitched = false; it->second->pitch = PitchShifter(); DropIfPlain(id); }
		return 0;
	}
	Voice& v = VoiceOf(id);
	v.pitched = true;
	v.pitch.Set(f);
	return 0;
}

// SetUnderwater(userid, bool): the head is under water, for what they say and for what they hear
LUA_FUNCTION_STATIC(eightbit_setunderwater) {
	int id = (int)LUA->CheckNumber(1);
	if (LUA->GetBool(2)) g->under.insert(id); else g->under.erase(id);
	return 0;
}

// SetRadio(speaker, listener, signal): 0 not over a radio, 1 good signal .. 4 hardly any
LUA_FUNCTION_STATIC(eightbit_setradio) {
	int from = (int)LUA->CheckNumber(1), to = (int)LUA->CheckNumber(2), level = (int)LUA->CheckNumber(3);
	if (level > 0) { g->radio[from][to] = level > 4 ? 4 : level; return 0; }
	auto it = g->radio.find(from);
	if (it != g->radio.end()) { it->second.erase(to); if (it->second.empty()) g->radio.erase(it); }
	return 0;
}

// SetHears(speaker, listener, hears, in the room): counts for a second, then the game's own answer again
LUA_FUNCTION_STATIC(eightbit_sethears) {
	auto& r = g->rules[(int)LUA->CheckNumber(1)];
	r.to[(int)LUA->CheckNumber(2)] = (LUA->GetBool(3) ? 1 : 0) | (LUA->GetBool(4) ? 2 : 0);
	r.told = Now();
	return 0;
}

// SetAsk(function(userid)): called when somebody starts to talk and while they do, to call SetHears
LUA_FUNCTION_STATIC(eightbit_setask) {
	if (g->ask) { LUA->ReferenceFree(g->ask); g->ask = 0; }
	if (LUA->IsType(1, GarrysMod::Lua::Type::Function)) { LUA->Push(1); g->ask = LUA->ReferenceCreate(); }
	return 0;
}

// Forget(userid): they left
LUA_FUNCTION_STATIC(eightbit_forget) {
	int id = (int)LUA->CheckNumber(1);
	g->voices.erase(id); g->under.erase(id); g->radio.erase(id); g->rules.erase(id);
	for (auto& p : g->rules) p.second.to.erase(id);
	for (auto& p : g->radio) p.second.erase(id);
	return 0;
}

// GetVoice(userid) -> effect, pitch, packets changed, packets heard from everybody
LUA_FUNCTION_STATIC(eightbit_getvoice) {
	auto it = g->voices.find((int)LUA->CheckNumber(1));
	bool is = it != g->voices.end();
	LUA->PushNumber(is ? it->second->effect : 0);
	LUA->PushNumber(is && it->second->pitched ? it->second->pitch.Get() : 1);
	LUA->PushNumber(is ? it->second->packets : 0);
	LUA->PushNumber(g->heard);
	return 4;
}

#ifdef EIGHTBIT_TEST
	#include "test_speak.h"
#endif

static void Func(GarrysMod::Lua::ILuaBase* LUA, const char* name, GarrysMod::Lua::CFunc f) { LUA->PushString(name); LUA->PushCFunction(f); LUA->SetTable(-3); }
static void Num(GarrysMod::Lua::ILuaBase* LUA, const char* name, double n) { LUA->PushString(name); LUA->PushNumber(n); LUA->SetTable(-3); }

GMOD_MODULE_OPEN()
{
	luaState = LUA;
	luaThread = std::this_thread::get_id();
	g = new State();
	net_handl = new Net();

	void* sv_bcast = nullptr;
	{
		SourceSDK::ModuleLoader engine("engine");
		SymbolFinder symfinder;
		if (engine.IsValid()) {
			for (const auto& sym : BroadcastVoiceSyms) {
				sv_bcast = symfinder.Resolve(engine.GetModule(), sym.name.c_str(), sym.length);
				if (sv_bcast) break;
			}
#ifdef SYSTEM_WINDOWS
			if (!sv_bcast) sv_bcast = FindBroadcastVoice((HMODULE)engine.GetModule());
#endif
		}
	}

	bool working = sv_bcast
		&& detour_BroadcastVoiceData.Create(Detouring::Hook::Target(sv_bcast), reinterpret_cast<void*>(&hook_BroadcastVoiceData))
		&& detour_BroadcastVoiceData.Enable();
#ifdef SYSTEM_LINUX
	LinkMuted();
#endif

	LUA->PushSpecial(GarrysMod::Lua::SPECIAL_GLOB);
	LUA->PushString("eightbit");
	LUA->CreateTable();
		Func(LUA, "SetDamp1", eightbit_damp1);
		Func(LUA, "SetProotCutoff", eightbit_prootcutoff);
		Func(LUA, "SetProotGain", eightbit_prootgain);
		Func(LUA, "EnableEffect", eightbit_enableEffect);
		Func(LUA, "SetPitch", eightbit_setpitch);
		Func(LUA, "SetUnderwater", eightbit_setunderwater);
		Func(LUA, "SetRadio", eightbit_setradio);
		Func(LUA, "Forget", eightbit_forget);
		Func(LUA, "SetHears", eightbit_sethears);
		Func(LUA, "SetAsk", eightbit_setask);
		Func(LUA, "GetVoice", eightbit_getvoice);
		Func(LUA, "EnableBroadcast", eightbit_broadcast);
		Func(LUA, "SetBroadcastIP", eightbit_setbroadcastip);
		Func(LUA, "SetBroadcastPort", eightbit_setbroadcastport);
#ifdef EIGHTBIT_TEST
		Func(LUA, "TestEars", eightbit_testears);
		Func(LUA, "TestGot", eightbit_testgot);
		Func(LUA, "TestSpeak", eightbit_testspeak);
#endif
		// false: this engine is not known, voices stay as they are
		LUA->PushString("Working"); LUA->PushBool(working); LUA->SetTable(-3);
		Num(LUA, "EFF_NONE", AudioEffects::EFF_NONE);
		Num(LUA, "EFF_MASKVOICE", AudioEffects::EFF_MASKVOICE);
		Num(LUA, "EFF_REVERB", AudioEffects::EFF_REVERB);
		Num(LUA, "EFF_PROOT", AudioEffects::EFF_PROOT);
		Num(LUA, "EFF_PITCH", AudioEffects::EFF_PITCH);
		Num(LUA, "EFF_FACEPLATE", AudioEffects::EFF_FACEPLATE);
	LUA->SetTable(-3);
	LUA->Pop();
	return 0;
}

GMOD_MODULE_CLOSE()
{
	UnhookHears();
	detour_BroadcastVoiceData.Destroy();
	delete net_handl; net_handl = nullptr;
	delete g; g = nullptr;
	return 0;
}

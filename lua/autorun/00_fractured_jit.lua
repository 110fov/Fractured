-- LuaJIT compiles code that runs often into machine code. With this many files it never gets
-- done: there is room for 1000 pieces, they are used up within a second, everything is thrown
-- away and it starts over, for as long as the map runs. Measured with 20 people fighting on
-- gm_construct, a tick took 14.2 ms with the compiler and 9.8 ms without it, a frame on the
-- client 26 ms and 18 ms. So it stays off, on both sides.
-- hg_perf_jit 1 brings it back.
AddCSLuaFile()

if not jit or not jit.off then return end
local cv = CreateConVar("hg_perf_jit", "0", FCVAR_ARCHIVE, "Let LuaJIT compile the mod's code (slower with this many files)", 0, 1)

local function Apply()
	if cv:GetBool() then
		jit.on()
	else
		jit.off()
		jit.flush()
	end
end
Apply()
cvars.AddChangeCallback("hg_perf_jit", Apply, "fractured_jit")
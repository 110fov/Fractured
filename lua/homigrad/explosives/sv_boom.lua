-- Every explosion in the mod plays one of a few particle clouds. This adds the extra layers of
-- cl_boom.lua to all of them, wherever they are set off, and lights oil that lies near.
util.AddNetworkString("hg_boom_fx")

-- cloud: size, kind (0 plain, 1 fire, 2 metal)
local CLOUDS = {
	of_hd_explosion = { 1, 0 }, of_jb_explosion = { 1.05, 2 }, of_rtbr_explosion_rpg = { 1.3, 1 },
	pcf_jack_groundsplode_medium = { 1.1, 0 }, pcf_jack_groundsplode_small = { 0.8, 0 },
	gf2_rocket_large_explosion_01 = { 0.8, 1 }, vFire_Burst_Main = false,
}

function hg.SendBoomFX(pos, size, kind)
	net.Start("hg_boom_fx")
	net.WriteVector(pos)
	net.WriteFloat(size)
	net.WriteUInt(kind or 0, 2)
	net.SendPVS(pos)
	if hg.oil and hg.oil.Ignite then hg.oil.Ignite(pos, 190 * size) end
end

hg.OldParticleEffect = hg.OldParticleEffect or ParticleEffect
function ParticleEffect(name, pos, ...)
	local c = CLOUDS[name]
	if c and isvector(pos) then hg.SendBoomFX(pos, c[1], c[2]) end
	return hg.OldParticleEffect(name, pos, ...)
end
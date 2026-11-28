--[[ Sound occlusion (client side)
	Sounds the client plays itself for other entities (footsteps, predicted effects, clientside props...)
	get muffled when there's a wall between your head and the source. Server sounds: sv_wallmuffle.lua
]]

local hg_muffle = ConVarExists("hg_muffle") and GetConVar("hg_muffle") or CreateConVar("hg_muffle", "1", {FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY}, "Muffle sounds that come from behind walls", 0, 1)
local hg_muffle_dsp = ConVarExists("hg_muffle_dsp") and GetConVar("hg_muffle_dsp") or CreateConVar("hg_muffle_dsp", "14", {FCVAR_ARCHIVE, FCVAR_REPLICATED}, "DSP preset used for muffled sounds", 0, 255)

local trace = {mask = MASK_SOLID_BRUSHONLY}

local function Occlusion(from, to, filter)
	trace.start = from
	trace.endpos = to
	trace.filter = filter
	local tr = util.TraceLine(trace)
	if not tr.Hit or tr.Fraction > 0.97 then return 0 end
	if tr.HitPos:DistToSqr(to) < 12 * 12 then return 0 end

	trace.start = to
	trace.endpos = from
	local back = util.TraceLine(trace)
	if back.StartSolid then return 2 end
	return tr.HitPos:Distance(back.HitPos) > 24 and 2 or 1
end

hook.Add("EntityEmitSound", "zc_muffle", function(data)
	if not hg_muffle:GetBool() then return end
	if (data.SoundLevel or 75) <= 0 then return end

	local lp = LocalPlayer()
	if not IsValid(lp) then return end

	local ent = data.Entity
	if not IsValid(ent) then return end
	if ent == lp or ent:GetOwner() == lp or ent == lp.FakeRagdoll then return end
	if ent:IsWeapon() and ent:GetOwner() == lp then return end

	local pos = ent:WorldSpaceCenter()
	local occ = Occlusion(EyePos(), pos, {ent, lp, lp.FakeRagdoll})
	if occ == 0 then return end

	data.DSP = hg_muffle_dsp:GetInt()
	data.Volume = (data.Volume or 1) * (occ == 2 and 0.3 or 0.55)
	data.Pitch = math.max((data.Pitch or 100) - (occ == 2 and 10 or 6), 1)
	return true
end)

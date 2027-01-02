-- A big blade goes through more than cloth: it opens somebody from the ribs to the hip
-- (cl_belly_wound.lua: the long cut), or it goes all the way and there are two of them. Drawn right
-- back it does that often, in a normal blow now and then. Swords do it a little more often than axes,
-- a machete seldom and only drawn back, and the small ones never.
local CHANCE = CreateConVar("hg_slice_chance", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "How often a cut with a sword or a big axe opens a body or goes through it (1 = normal)", 0, 10)
-- { opened, in two }, of a hundred charged blows into the trunk
local SWORD, AXE, BLADE, SMALL = { 26, 16 }, { 24, 13 }, { 5, 1 }, { 0, 0 }
local NORMAL = 0.3 -- times that for a blow that was not drawn back
local BIG = {
	weapon_hg_katana = SWORD, weapon_hg_zweihander = { 30, 22 }, weapon_hg_dragonslayer = { 36, 32 },
	weapon_hg_fireaxe = AXE, weapon_hg_axe = AXE,
	weapon_hg_machete = BLADE, weapon_hg_taiga = BLADE, weapon_hg_kukri = SMALL, weapon_hg_cleaver = SMALL,
}
local OPEN = { "My guts... they're coming out...", "It went right through my belly...", "I'm open. Oh god, I'm all open.", "I have to hold it in. I have to hold it in." }

-- something with an edge: what it opens is a cut and not a hole
function hg.IsBlade(wep) return IsValid(wep) and (BIG[wep:GetClass()] ~= nil or wep.HeavyGeo and wep.HeavyGeo.sword or false) end

-- every way a belly is opened comes through here: a cut (side: 1 or -1) or a torn hole (nil)
local function Deep(ent, side)
	local body = ent:IsPlayer() and IsValid(ent.FakeRagdoll) and ent.FakeRagdoll or ent
	if IsValid(body.StomachGoreEnt) then return end
	hg.AttachStomachGore(body, side)
	local own = body:IsPlayer() and body or hg.RagdollOwner(body)
	local org = IsValid(own) and own:IsPlayer() and own:Alive() and own.organism or body.organism
	if not org or org.godmode then return end
	org.internalBleed = math.min((org.internalBleed or 0) + 28, 60)
	org.painadd = math.min((org.painadd or 0) + 110, 150)
	org.shock = math.min((org.shock or 0) + 40, 75)
	if IsValid(own) and own:IsPlayer() and own:Alive() then
		if hg.organism.AddWoundManual then
			hg.organism.AddWoundManual(own, 160, vector_origin, angle_zero, own:LookupBone("ValveBiped.Bip01_Spine1") or 0, CurTime())
			own:SetNetVar("wounds", org.wounds)
		end
		if own.Notify and not org.otrub then own:Notify(OPEN[math.random(#OPEN)], 4, "hg_slice", 0.4, nil, Color(255, 90, 80)) end
	end
end

hg.OpenBelly = Deep

-- the blow that kills: what is there a moment later is the corpse, not the player
local function BodyOf(ent)
	if IsValid(ent) and ent:IsPlayer() and not ent:Alive() then return ent:GetNWEntity("RagdollDeath") end
	return ent
end

-- from the damage code (organism/tier_1/sv_input.lua): a blow into the chest or the belly
function hg.SliceBody(ent, org, dmg, wep, attacker, at, low)
	local odds = IsValid(wep) and BIG[wep:GetClass()]
	if not odds or odds == SMALL then return end
	-- (the other button pushes with the handle)
	if wep.GetAttackType and wep:GetAttackType() == 2 then return end
	-- (one that was mostly blocked does not get that deep. A machete deals its cut in several small ones)
	if dmg < (wep.MultiDmg1 and 1 or 8) then return end
	local full = wep.hgSwing and (wep.hgSwing.power or 0) > 0.6
	if not full and odds == BLADE then return end
	-- (the point of a sword goes in and comes out again, it opens nobody up)
	local way = wep.GetSwingDir and wep:GetSwingDir() or 0
	if wep.HeavyGeo and wep.HeavyGeo.sword and way == 6 then return end
	-- (one roll for one blow, however often it touches)
	local blow = wep.HitEnts or wep.hgSwing or CurTime()
	local rolled = wep.hgBodyRolled
	if not rolled or rolled.blow ~= blow then rolled = { blow = blow } wep.hgBodyRolled = rolled end
	if rolled[ent] then return end
	rolled[ent] = true

	local mul = CHANCE:GetFloat() * (1 + 0.5 * (wep.hgMomentum or 0)) * (full and 1 or NORMAL)
	-- flat across the waist there is only the spine in the way: that is where a body comes in two
	local pelvis = ent:LookupBone("ValveBiped.Bip01_Pelvis")
	pelvis = pelvis and ent:GetBoneMatrix(pelvis)
	local waist = low or pelvis and at and at:Distance(pelvis:GetTranslation()) < 13
	local flat = way == 1 or way == 2
	local open, two = odds[1] * mul, odds[2] * mul * (flat and (waist and 1.7 or 1) or 0.6)
	local roll = math.random() * 100
	local dir = ent:GetPos() - (IsValid(attacker) and attacker:GetPos() or ent:GetPos())
	dir.z = 0
	if hg.RipBody and not org.torsoamputated and roll < two then
		timer.Simple(0, function()
			local body = BodyOf(ent)
			if IsValid(body) then hg.RipBody(body, dir:GetNormalized() * 9000, IsValid(attacker) and attacker or nil) end
		end)
	elseif roll < open + two then
		local side = math.random(2) == 1 and 1 or -1
		timer.Simple(0, function()
			local body = BodyOf(ent)
			if IsValid(body) then Deep(body, side) end
		end)
	end
end

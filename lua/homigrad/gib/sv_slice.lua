-- A big blade that was drawn right back and let go goes through more than cloth: now and then it opens
-- somebody from the ribs to the hip (cl_belly_wound.lua: the long cut), and once in a while it goes
-- all the way and there are two of them. Swords do it more often than axes.
local CHANCE = CreateConVar("hg_slice_chance", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "How often a charged cut with a sword or a big axe opens a body or goes through it (1 = normal)", 0, 10)
-- { opened, in two }, of a hundred charged blows into the trunk
local SWORD, AXE, BLADE = { 15, 8 }, { 9, 4 }, { 5, 1 }
local BIG = {
	weapon_hg_katana = SWORD, weapon_hg_zweihander = { 17, 12 }, weapon_hg_dragonslayer = { 22, 20 },
	weapon_hg_fireaxe = AXE, weapon_hg_axe = AXE,
	weapon_hg_machete = BLADE, weapon_hg_taiga = BLADE, weapon_hg_kukri = BLADE, weapon_hg_cleaver = BLADE,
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

-- from the damage code (organism/tier_1/sv_input.lua): a blow into the chest or the belly
function hg.SliceBody(ent, org, dmg, wep, attacker, at, low)
	local odds = IsValid(wep) and BIG[wep:GetClass()]
	local swing = odds and wep.hgSwing
	if not swing or (swing.power or 0) <= 0.6 or dmg < 1 then return end -- (a cut is dealt in several small ones)
	-- (the point of a sword goes in and comes out again, it opens nobody up)
	if wep.HeavyGeo and wep.HeavyGeo.sword and wep.GetSwingDir and wep:GetSwingDir() == 6 then return end
	-- (one roll for one blow, however often it touches)
	if swing.bodyRolled == ent then return end
	swing.bodyRolled = ent
	local mul = CHANCE:GetFloat() * (1 + 0.5 * (wep.hgMomentum or 0))
	-- flat across the waist there is only the spine in the way: that is where a body comes in two
	local dir_ = wep.GetSwingDir and wep:GetSwingDir()
	local pelvis = ent:LookupBone("ValveBiped.Bip01_Pelvis")
	pelvis = pelvis and ent:GetBoneMatrix(pelvis)
	local waist = low or pelvis and at and at:Distance(pelvis:GetTranslation()) < 13
	if waist and (dir_ == 1 or dir_ == 2) then odds = { odds[1] + 3, math.min(odds[2] * 3.5, 55) }
	elseif dir_ == 1 or dir_ == 2 then odds = { odds[1], odds[2] * 1.3 }
	else odds = { odds[1], odds[2] * 0.5 } end
	local roll = math.random() * 100
	local dir = ent:GetPos() - (IsValid(attacker) and attacker:GetPos() or ent:GetPos())
	dir.z = 0
	if hg.RipBody and not org.torsoamputated and roll < odds[2] * mul then
		timer.Simple(0, function() if IsValid(ent) then hg.RipBody(ent, dir:GetNormalized() * 9000, IsValid(attacker) and attacker or nil) end end)
	elseif roll < (odds[1] + odds[2]) * mul then
		local side = math.random(2) == 1 and 1 or -1
		-- (the blow that kills: the body is there a moment later)
		timer.Simple(0, function()
			if not IsValid(ent) then return end
			local body = ent
			if ent:IsPlayer() and not ent:Alive() then body = ent:GetNWEntity("RagdollDeath") end
			if IsValid(body) then Deep(body, side) end
		end)
	end
end
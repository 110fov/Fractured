-- Blood vomit from very hard blunt hits to the stomach.
-- A heavy club / crush hit to HITGROUP_STOMACH has a chance (certain on the
-- hardest hits) to make the victim throw up blood a moment later: the existing
-- hg.organism.Vomit (sound, blood stream, mask handling, lying-on-back choke),
-- extra internal bleeding, a blood pool under the mouth, a thought, and blood
-- on the victim's own screen (hg.SendBloodScreen -> cl_screen_blood.lua).
--
-- Console: bloodvomit_test (admin / singleplayer) - runs it on yourself
--          hg_bloodvomit_min  (convar, damage where the chance starts, default 22)
--          hg_bloodvomit_sure (convar, damage where it is certain, default 42)

local cvMin = CreateConVar("hg_bloodvomit_min", "22", FCVAR_ARCHIVE, "Blunt stomach damage where blood vomit becomes possible", 1, 500)
local cvSure = CreateConVar("hg_bloodvomit_sure", "42", FCVAR_ARCHIVE, "Blunt stomach damage where blood vomit is certain", 1, 500)

local COOLDOWN = 6
local MAX_CHANCE_BELOW_SURE = 0.6

local phrases = {
	"Blood... I'm throwing up blood...",
	"Something tore in there...",
	"That's blood. That's a lot of blood.",
	"My stomach... something burst...",
}

local function OwnerOf(ent)
	if not IsValid(ent) then return nil end
	if ent:IsPlayer() then return ent end
	if hg.RagdollOwner then
		local o = hg.RagdollOwner(ent)
		if IsValid(o) and o:IsPlayer() then return o end
	end
end

local function MouthPool(ply)
	local ent = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply) or ply
	if not IsValid(ent) then return end
	local bone = ent:LookupBone("ValveBiped.Bip01_Head1")
	local pos = bone and ent:GetBonePosition(bone) or ent:EyePos()
	local tr = util.TraceLine({ start = pos, endpos = pos - Vector(0, 0, 120), filter = { ent, ply }, mask = MASK_SOLID_BRUSHONLY })
	if tr.Hit then
		util.Decal("Blood", tr.HitPos + tr.HitNormal, tr.HitPos - tr.HitNormal)
	end
end

local function Run(ply, severity)
	if not IsValid(ply) or not ply:Alive() then return end
	local org = ply.organism
	if not org or not org.alive then return end
	if not hg.organism or not hg.organism.Vomit then return end
	ply.hgBloodVomitNext = CurTime() + COOLDOWN

	-- the gut is hurt: some extra internal bleeding, scaled with the hit
	org.internalBleed = (org.internalBleed or 0) + 0.4 + 0.8 * severity

	timer.Simple(math.Rand(0.35, 0.8), function()
		if not IsValid(ply) or not ply:Alive() or not ply.organism then return end
		hg.organism.Vomit(ply)
		-- (it comes up a moment after the sound was started)
		timer.Simple(hg.organism.VOMIT_LEAD or 0, function()
			if not IsValid(ply) or not ply:Alive() or not ply.organism then return end
			MouthPool(ply)
			if hg.SendBloodScreen and not ply.organism.otrub then
				hg.SendBloodScreen(ply, 0.45 + 0.5 * severity)
			end
		end)
		if not ply.organism.otrub and ply.Notify then
			ply:Notify(phrases[math.random(#phrases)], 6, "bloodvomit", 0)
		end
		-- the hardest hits bring up a second, smaller mouthful
		if severity > 0.75 then
			timer.Simple(math.Rand(1.6, 2.4), function()
				if IsValid(ply) and ply:Alive() and ply.organism then
					hg.organism.Vomit(ply)
					timer.Simple(hg.organism.VOMIT_LEAD or 0, function() if IsValid(ply) and ply:Alive() then MouthPool(ply) end end)
				end
			end)
		end
	end)
end

hook.Add("HomigradDamage", "hg_blood_vomit", function(victim, dmgInfo, hitgroup)
	if hitgroup ~= HITGROUP_STOMACH or not dmgInfo then return end
	if not dmgInfo:IsDamageType(DMG_CLUB + DMG_CRUSH) or dmgInfo:IsDamageType(DMG_FALL) then return end
	local ply = OwnerOf(victim)
	if not ply or (ply.hgBloodVomitNext or 0) > CurTime() then return end

	local dmg = hg.RawHitDamage and hg.RawHitDamage(dmgInfo) or dmgInfo:GetDamage() or 0
	local lo, hi = cvMin:GetFloat(), math.max(cvSure:GetFloat(), cvMin:GetFloat() + 1)
	if dmg < lo then return end
	local chance = dmg >= hi and 1 or MAX_CHANCE_BELOW_SURE * (dmg - lo) / (hi - lo)
	if math.random() > chance then return end
	Run(ply, math.Clamp((dmg - lo) / (hi - lo), 0, 1))
end)

hook.Add("PlayerSpawn", "hg_blood_vomit", function(ply) ply.hgBloodVomitNext = 0 end)

hg.BloodVomit = Run

concommand.Add("bloodvomit_test", function(ply, _, args)
	if not IsValid(ply) or (not game.SinglePlayer() and not ply:IsAdmin()) then return end
	Run(ply, math.Clamp(tonumber(args[1]) or 1, 0, 1))
end)

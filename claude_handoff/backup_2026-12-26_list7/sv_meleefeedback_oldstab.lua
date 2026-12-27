--[[ Beefier melee impacts
	hg.MeleeImpactFeedback is called by weapon_melee (both attack types), the fists (weapon_hands_sh)
	and ragdoll punches. It adds:
	  * flesh: blood burst, bone crunch on heavy blunt hits, stagger/knockback scaled by weapon weight,
	    concussion + knockdown chance on heavy blows to the head, hit flash + shake for the victim
	  * world: sparks on metal, shake for heavy weapons
	  * attacker: hit-stop style view kick so hits feel like they connect
]]

local hg_meleebeef = CreateConVar("hg_meleebeef", "1", {FCVAR_ARCHIVE, FCVAR_NOTIFY, FCVAR_REPLICATED}, "Beefier melee impact feedback (stagger, knockdowns, effects)", 0, 1)
local hg_meleeknockdown = CreateConVar("hg_meleeknockdown", "1", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Heavy melee hits to the head can knock people down", 0, 1)

util.AddNetworkString("zc_meleehit")

local crunch = {
	"physics/body/body_medium_break2.wav",
	"physics/body/body_medium_break3.wav",
	"physics/body/body_medium_break4.wav",
}

local heavyThud = {
	"physics/body/body_medium_impact_hard1.wav",
	"physics/body/body_medium_impact_hard2.wav",
	"physics/body/body_medium_impact_hard3.wav",
	"physics/body/body_medium_impact_hard4.wav",
	"physics/body/body_medium_impact_hard5.wav",
	"physics/body/body_medium_impact_hard6.wav",
}

-- A stab needs a wet, sharp impact. The generic body thud alone made knife
-- hits sound like a punch and masked the dedicated blade sound, especially
-- when both landed in the same tick.
local stabSounds = {
	"snd_jack_hmcd_knifestab.wav",
	"snd_jack_hmcd_slash.wav",
	"physics/flesh/flesh_impact_hard1.wav",
}
for _, snd in ipairs(stabSounds) do
	if file.Exists("sound/" .. snd, "GAME") then util.PrecacheSound(snd) end
end

-- Both PlayEffects (base melee) and this feedback module can react to the
-- same hit. Debounce per victim so the blade sound is played exactly once,
-- while either path can still provide it if the other one is missing.
local fleshSndAt = setmetatable({}, {__mode = "k"})

local soundUsable = {}
local function IsSoundUsable(snd)
	if not snd or snd == "" then return false end

	local cached = soundUsable[snd]
	if cached ~= nil then return cached end

	-- Soundscript names have no file extension and are provided by the game.
	-- Raw files must exist on the server, otherwise a dedicated server sends
	-- a path no client can precache and the hit is silent.
	local raw = snd:match("%.wav$") or snd:match("%.mp3$") or snd:match("%.ogg$")
	local ok = (not raw) or file.Exists("sound/" .. snd, "GAME")
	soundUsable[snd] = ok
	return ok
end

-- What a blade sounds like going into somebody (fractured/stab, mixed out of recordings of cloth and
-- flesh): dull and close, through clothes where there are clothes, and drawn out again after a stab
local BLADES = { "knifestab", "knife_hit", "knife_stab", "hmcd_slash", "cleaver/hit", "katanahit", "axehit" }
local BARE = { Head1 = true, Neck1 = true, L_Hand = true, R_Hand = true }
local function Bare(ent, pos)
	if not pos then return false end
	local best, off
	for i = 0, ent:GetBoneCount() - 1 do
		local name = ent:GetBoneName(i)
		if name and string.StartWith(name, "ValveBiped.Bip01_") then
			local at = ent:GetBonePosition(i)
			local d = at and at:DistToSqr(pos)
			if d and (not off or d < off) then best, off = string.sub(name, 18), d end
		end
	end
	return best and (BARE[best] or string.find(best, "Finger", 1, true) ~= nil) or false
end
local function Emit(ent, snd, level, pitch, vol)
	hg.hitSoundOpen = true
	ent:EmitSound(snd, level, pitch, vol, CHAN_AUTO)
	hg.hitSoundOpen = nil
end
local function BladeSound(ent, snd, pos, wep)
	local blade
	for _, part in ipairs(BLADES) do if string.find(snd, part, 1, true) then blade = part break end end
	if not blade or not (ent:IsPlayer() or ent:IsRagdoll() or ent:IsNPC()) then return false end
	local bare = Bare(ent, pos)
	local big = blade == "katanahit" or blade == "axehit" or blade == "cleaver/hit"
	local cut = blade == "hmcd_slash" or big
	if not cut and IsValid(wep) then
		local kind = wep.GetAttackType and wep:GetAttackType() or 1
		cut = wep.allowsec and kind == 2 or wep:GetNetVar("mode") and kind == 1 and false or cut
	end
	local dead = ent:IsRagdoll() and 0.92 or 1
	if cut then
		Emit(ent, "fractured/stab/" .. (bare and "skin" .. math.random(6) or "cut" .. math.random(4)) .. ".wav", big and 68 or 64, math.random(94, 108) * dead, big and 0.8 or 0.7)
		-- (the big ones go through bone as well)
		if big then Emit(ent, snd, 64, math.random(92, 104), 0.45) end
	else
		Emit(ent, "fractured/stab/" .. (bare and "skin" or "cloth") .. math.random(6) .. ".wav", 64, math.random(93, 109) * dead, 0.75)
		timer.Simple(math.Rand(0.17, 0.26), function()
			if IsValid(ent) then Emit(ent, "fractured/stab/out" .. math.random(4) .. ".wav", 58, math.random(94, 108), 0.45) end
		end)
	end
	return true
end

function hg.PlayFleshHitSound(ent, snd, pos, cooldown, wep)
	if not snd or snd == "" then return end
	if not IsSoundUsable(snd) then snd = "Flesh.ImpactHard" end
	if IsValid(ent) then
		local now = CurTime()
		if (fleshSndAt[ent] or 0) + (cooldown or 0.06) > now then return end
		if BladeSound(ent, snd, pos, wep) then fleshSndAt[ent] = now return end
	end

	local now = CurTime()
	cooldown = cooldown or 0.06
	if IsValid(ent) then
		if (fleshSndAt[ent] or 0) + cooldown > now then return end
		fleshSndAt[ent] = now
		hg.hitSoundOpen = true
		ent:EmitSound(snd, 72, math.random(95, 108), 1)
		hg.hitSoundOpen = nil
	elseif pos then
		hg.HitSound(snd, pos, 72, math.random(95, 108), 1)
	end
end

local function SendHit(ply, intensity, victim, dir)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	net.Start("zc_meleehit")
		net.WriteFloat(math.Clamp(intensity, 0, 3))
		net.WriteBool(victim)
		net.WriteNormal(dir or vector_up)
	net.Send(ply)
end

local function IsSoft(ent)
	return IsValid(ent) and (ent:IsPlayer() or ent:IsNPC() or ent:IsRagdoll())
end

local function NearHead(ent, pos)
	if not IsValid(ent) then return false end
	local bone = ent:LookupBone("ValveBiped.Bip01_Head1")
	if not bone then return false end
	local m = ent:GetBoneMatrix(bone)
	if not m then return false end
	return m:GetTranslation():DistToSqr(pos) < 9 * 9
end

function hg.MeleeImpactFeedback(attacker, ent, hitpos, normal, dmg, dmgtype, weight, trace)
	if not hg_meleebeef:GetBool() then return end
	if not hitpos then return end

	normal = normal or (IsValid(attacker) and attacker:GetAimVector() or vector_up)
	weight = weight or 1
	dmg = dmg or 0

	local blunt = dmgtype ~= DMG_SLASH
	local force = dmg * math.max(weight, 0.4) -- how "heavy" the blow was

	if IsSoft(ent) then
		local victim = (hg.RagdollOwner and hg.RagdollOwner(ent)) or ent
		local headhit = NearHead(ent, hitpos)

		-- blood
		if dmg > 4 then
			local ed = EffectData()
			ed:SetOrigin(hitpos)
			ed:SetNormal(-normal)
			ed:SetScale(math.Clamp(force / 10, 1, 4))
			ed:SetFlags(3)
			ed:SetColor(0)
			util.Effect("BloodImpact", ed, true, true)
		end

		if dmg > 2 and hg.WeaponBlood and IsValid(attacker) and attacker.GetActiveWeapon then
			hg.WeaponBlood(attacker:GetActiveWeapon(), blunt and (headhit and 0.07 or 0.03) or math.Clamp(dmg / 200, 0.06, 0.18))
		end

		-- a deep cut or a really heavy blow throws a cloud, by how hard it was
		if hg.BloodMist and not headhit and ((not blunt and dmg > 14) or (blunt and force > 45)) and (ent.hgMistNext or 0) < CurTime() then
			ent.hgMistNext = CurTime() + 0.3
			hg.BloodMist(victim, hitpos, -normal, 4 + math.Clamp(force / 6, 0, 9), false, force > 35 and 2 or 0)
		end

		-- heavy blunt blows crunch
		if blunt and force > 28 then
			hg.HitSound(crunch[math.random(#crunch)], hitpos, 70, math.random(90, 110), math.Clamp(force / 60, 0.4, 1))
		end
		if force > 15 then
			local thudVol = blunt and 0.7 or 0.45
			hg.HitSound(heavyThud[math.random(#heavyThud)], hitpos, 65, math.random(85, 100), thudVol)
		end

		-- Blade hits get their own stab sound. Prefer the weapon's configured
		-- flesh sound, but always fall back to a known blade impact.
		if not blunt and dmg > 0.5 then
			local wep = IsValid(attacker) and attacker.GetActiveWeapon and attacker:GetActiveWeapon() or nil
			local snd = IsValid(wep) and (wep.AttackHitFlesh or wep.Attack2HitFlesh) or nil
			if not snd or snd == "" then snd = stabSounds[math.random(#stabSounds)] end
			hg.PlayFleshHitSound(ent, snd, hitpos, nil, wep)
		end

		if IsValid(victim) and victim:IsPlayer() and victim:Alive() then
			local org = victim.organism
			-- what comes through a guard may shove, but never floors (melee_combat/sv_melee_combat.lua)
			local guarded = CurTime() - (victim.hgGuardedAt or -1) < 0.1

			-- stagger: push them in the swing direction, heavier weapon = bigger shove
			if not IsValid(victim.FakeRagdoll) and victim:OnGround() then
				local push = normal * math.Clamp(force * 7, 40, 380)
				push.z = math.max(push.z, 0) + 30
				victim:SetVelocity(push)
			end

			local vp = math.min(force, 40)
			victim:ViewPunch(Angle(math.Rand(-1, 1) * vp / 4 - vp / 6, math.Rand(-1, 1) * vp / 4, math.Rand(-1, 1) * vp / 3))

			if org then
				-- getting your bell rung
				if headhit and blunt then
					org.disorientation = (org.disorientation or 0) + math.Clamp(force / 12, 0.3, 4)

					if hg_meleeknockdown:GetBool() and force > 32 and not guarded and not IsValid(victim.FakeRagdoll) and math.random() < math.Clamp((force - 32) / 40 + 0.25, 0, 0.9) then
						timer.Simple(0, function()
							if IsValid(victim) and victim:Alive() and hg.LightStunPlayer then
								hg.LightStunPlayer(victim, math.Clamp(force / 25, 1, 3))
								local rag = victim.FakeRagdoll
								if IsValid(rag) and hg.realPhysNum then
									local head = rag:GetPhysicsObjectNum(hg.realPhysNum(rag, 10))
									if IsValid(head) then head:ApplyForceCenter(normal * force * 250) end
								end
							end
						end)
					end
				elseif blunt and force > 40 and not guarded and not IsValid(victim.FakeRagdoll) and hg_meleeknockdown:GetBool() and math.random() < 0.2 then
					-- huge body blow can floor you too
					timer.Simple(0, function()
						if IsValid(victim) and victim:Alive() and hg.LightStunPlayer then
							hg.LightStunPlayer(victim, 1)
						end
					end)
				end
			end

			SendHit(victim, force / 15 * (headhit and 1.6 or 1), true, normal)

			-- drawn frames for a blow to the head (cl_impact_frames.lua)
			if headhit and hg.ImpactFrames then
				local k = math.Clamp((blunt and 0.24 or 0.16) + force / 42, 0.2, 1)
				local with = IsValid(attacker) and attacker.GetActiveWeapon and attacker:GetActiveWeapon()
				local fists = IsValid(with) and with:GetClass() == "weapon_hands_sh"
				if hg.InBeatdown() then
					-- hooks and uppercuts
					if fists and weight > 1 then k = math.max(k, 0.78) end
					if guarded then k = k * 0.35 end
				else
					-- anywhere else only a really heavy one
					k = not guarded and hg.HardHeadBlow(dmg, blunt, weight, fists)
				end
				if k then hg.ImpactFrames(victim, k, normal) end
			end
		end
	else
		-- world / props
		local mat = trace and trace.MatType
		if mat == MAT_METAL or mat == MAT_GRATE or mat == MAT_VENT or mat == MAT_COMPUTER then
			local ed = EffectData()
			ed:SetOrigin(hitpos)
			ed:SetNormal(-normal)
			ed:SetMagnitude(math.Clamp(force / 15, 1, 3))
			ed:SetScale(1)
			ed:SetRadius(math.Clamp(force / 10, 2, 6))
			util.Effect("Sparks", ed, true, true)
		end
	end

	local active = IsValid(attacker) and attacker.GetActiveWeapon and attacker:GetActiveWeapon() or nil
	if not (IsValid(active) and active.NoHitstop) then
		SendHit(attacker, force / 20, false, normal)
	end
end

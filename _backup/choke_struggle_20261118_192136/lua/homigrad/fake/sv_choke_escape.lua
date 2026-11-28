-- Choke escape system (server)
-- Lets the player being choked struggle with E: every press performs a
-- physical kick toward the strangler, shakes the victim's HUD, and rolls a
-- small chance to break the choke and knock the strangler down.
-- Works with both weapon_hands_sh chokes and weapon_hg_fiberwire strangles
-- (they share the rag.Strangler / rag.StrangleLocked flags).

local hg = hg
local vector_up = Vector(0, 0, 1)

local cvarChance = CreateConVar("hg_chokeescape_chance", "0.03", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Chance per struggle kick to escape a choke", 0, 1)
local cvarDebounce = CreateConVar("hg_chokeescape_debounce", "0.4", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Minimum seconds between struggle kicks", 0.1, 2)

-- Cleanly end a choke regardless of which weapon started it
local function BreakChoke(rag)
	local strangler = rag.Strangler

	if IsValid(strangler) and strangler:IsPlayer() then
		local wep = strangler:GetActiveWeapon()
		if IsValid(wep) then
			if wep.StopChoke and wep.GetIsChoking and wep:GetIsChoking() then
				wep:StopChoke()
			end
			if wep.BreakStrangle and wep.GetStrangling and wep:GetStrangling() then
				wep:BreakStrangle()
			end
		end

		-- cover the case where the choking weapon is not the active one
		local hands = strangler:GetWeapon("weapon_hands_sh")
		if IsValid(hands) and hands ~= wep and hands.GetIsChoking and hands:GetIsChoking() then
			hands:StopChoke()
		end
		local fw = strangler:GetWeapon("weapon_hg_fiberwire")
		if IsValid(fw) and fw ~= wep and fw.GetStrangling and fw:GetStrangling() then
			fw:BreakStrangle()
		end
	end

	-- safety net in case no weapon could clean up
	if rag.StrangleLocked ~= nil or rag.Strangler ~= nil then
		rag.Strangler = nil
		rag.StrangleLocked = nil
		if rag._oldCollisionGroup then
			rag:SetCollisionGroup(rag._oldCollisionGroup)
			rag._oldCollisionGroup = nil
		end
	end
end

hg.BreakChoke = hg.BreakChoke or BreakChoke

-- 3% (configurable) escape: break the choke and kick the strangler down
local function EscapeChoke(ply, rag, strangler)
	BreakChoke(rag)

	ply:SetNWBool("BeingChoked", false)
	ply:SetNWFloat("ChokeEscapedAt", CurTime())
	rag.chokeKick = nil

	if IsValid(strangler) and strangler:IsPlayer() and strangler:Alive() then
		if not IsValid(strangler.FakeRagdoll) then
			-- shove queued forces, then ragdoll them so the forces land on the fall
			-- (deferred like LegAttack does, so we don't fake mid-command)
			local away = strangler:GetPos() - rag:GetPos()
			away.z = 0
			away:Normalize()

			hg.AddForceRag(strangler, 0, away * 4200 + vector_up * 1100, 0.3)
			hg.AddForceRag(strangler, 1, away * 2600 + vector_up * 500, 0.3)
			timer.Simple(0, function()
				if IsValid(strangler) and strangler:Alive() and not IsValid(strangler.FakeRagdoll) then
					hg.Fake(strangler)
				end
			end)
		else
			local rag2 = strangler.FakeRagdoll
			local phys = rag2:GetPhysicsObjectNum(hg.realPhysNum(rag2, 0))
			if IsValid(phys) then
				phys:ApplyForceCenter(((rag2:GetPos() - rag:GetPos()):GetNormalized() + vector_up * 0.4):GetNormalized() * 5000)
			end
		end

		strangler:EmitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", 70, math.random(90, 105))
		strangler:ViewPunch(Angle(-6, math.Rand(-4, 4), math.Rand(-6, 6)))
	end

	rag:EmitSound("player/shove_0" .. math.random(1, 5) .. ".wav", 70, math.random(95, 110))
end

-- One struggle kick: alternate legs, snap toward the strangler, then let the
-- steering hook carry the kick through its extend/retract phases
local function DoChokeKick(ply, rag)
	local strangler = rag.Strangler
	if not IsValid(strangler) then return end

	local org = ply.organism
	if org then
		if org.otrub then return end -- unconscious: cannot struggle
		if org.stamina and org.stamina.subadd ~= nil then
			org.stamina.subadd = org.stamina.subadd + 2 -- struggling is exhausting
		end
	end

	-- kick direction: from the victim's head toward the strangler's chest
	local headPhys = rag:GetPhysicsObjectNum(hg.realPhysNum(rag, 10))
	local headPos = IsValid(headPhys) and headPhys:GetPos() or rag:GetPos()
	local chestPos = strangler:GetPos() + strangler:OBBCenter()
	local dir = chestPos - headPos
	dir:Normalize()

	-- alternate legs so the struggle reads naturally
	ply.chokeKickSide = not ply.chokeKickSide
	local thigh, calf, foot
	if ply.chokeKickSide then
		thigh, calf, foot = 8, 9, 14  -- right leg
	else
		thigh, calf, foot = 11, 12, 13 -- left leg
	end

	local footPhys = rag:GetPhysicsObjectNum(hg.realPhysNum(rag, foot))
	if IsValid(footPhys) then
		footPhys:ApplyForceCenter((dir + vector_up * 0.35):GetNormalized() * 1400)
	end
	local calfPhys = rag:GetPhysicsObjectNum(hg.realPhysNum(rag, calf))
	if IsValid(calfPhys) then
		calfPhys:ApplyForceCenter((dir + vector_up * 0.2):GetNormalized() * 900)
	end

	-- guided kick: briefly steer the kicking leg toward the strangler with
	-- jitter (looks like a panicked kick), then pull it back in
	rag.chokeKick = {
		legThigh = thigh,
		legCalf = calf,
		legFoot = foot,
		startTime = CurTime(),
		endTime = CurTime() + 0.3,
		phase = 1,
	}

	rag:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 62, math.random(90, 110))
	rag:EmitSound("player/clothes_generic_foley_0" .. math.random(1, 5) .. ".wav", 60, math.random(95, 115))

	-- tell the victim's client to shake the prompt
	ply:SetNWFloat("ChokeKickAt", CurTime())

	if math.random() < cvarChance:GetFloat() then
		EscapeChoke(ply, rag, strangler)
	end
end

-- E press detection for the strangled player (one kick per fresh press)
hook.Add("StartCommand", "ChokeEscapeInput", function(ply, cmd)
	if not ply:Alive() or not ply:GetNWBool("BeingChoked") then
		ply.chokeUseHeld = nil
		return
	end

	if not cmd:KeyDown(IN_USE) then
		ply.chokeUseHeld = nil
		return
	end

	if ply.chokeUseHeld then return end -- must release and press again
	ply.chokeUseHeld = true

	if (ply.nextChokeKick or 0) > CurTime() then return end
	ply.nextChokeKick = CurTime() + cvarDebounce:GetFloat()

	local rag = ply.FakeRagdoll
	if not IsValid(rag) or rag.StrangleLocked ~= true then return end

	DoChokeKick(ply, rag)
end)

-- carry active kicks through their extend/retract phases each tick
hook.Add("Think", "ChokeEscapeSteerKicks", function()
	local now = CurTime()

	for _, ply in ipairs(player.GetAll()) do
		local rag = ply.FakeRagdoll
		if not IsValid(rag) then continue end

		local kick = rag.chokeKick
		if not kick then continue end

		if now >= kick.endTime or not IsValid(rag.Strangler) then
			rag.chokeKick = nil
			continue
		end

		local strangler = rag.Strangler
		local chestPos = strangler:GetPos() + strangler:OBBCenter()

		if kick.phase == 1 then
			if now >= kick.startTime + 0.18 then
				kick.phase = 2
			end

			-- extend toward the strangler, jittering like a real struggle
			local jitter = Vector(math.Rand(-7, 7), math.Rand(-7, 7), math.Rand(-7, 7))
			hg.ShadowControl(rag, kick.legFoot, 0.12, nil, nil, nil, chestPos + jitter, 900, 420)

			local mid = (chestPos + rag:GetPos()) * 0.5
			hg.ShadowControl(rag, kick.legCalf, 0.12, nil, nil, nil, mid, 500, 260)
		else
			-- retract: fold the leg back toward the body
			local hipPos = rag:GetPos() + vector_up * 10
			hg.ShadowControl(rag, kick.legFoot, 0.15, nil, nil, nil, hipPos, 420, 260)
		end
	end
end)

-- keep the networked "being choked" flag in sync with either choke weapon
hook.Add("Think", "ChokeEscapeState", function()
	for _, ply in ipairs(player.GetAll()) do
		local rag = ply.FakeRagdoll
		local choked = IsValid(rag) and rag.StrangleLocked == true and IsValid(rag.Strangler)

		if choked ~= ply:GetNWBool("BeingChoked") then
			ply:SetNWBool("BeingChoked", choked)
		end
	end
end)

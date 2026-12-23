-- Fractured: burning while faked.
--
-- A conscious player whose fake ragdoll is on fire thrashes: legs kick,
-- arms flail up and around, the head whips side to side and the body rolls
-- over now and then (stop-drop-and-roll). Modelled on artagdoll's "burning"
-- behaviour (sine-driven torque on calves and arms, per-limb phase and speed)
-- but standalone, driving Fractured's own fake ragdoll.
--
-- Forces are added as angular velocity (mass-independent, so it behaves the
-- same on any model) with damping, so the limbs swing hard without spinning
-- up. The thrashing tires out over ~25 s of burning and stops when the player
-- goes unconscious, dies, can't move, or the fire goes out. A hand that is
-- grabbing something (ConsRH / ConsLH) or a player steering their arms (attack
-- keys) keeps control of the arms; the legs keep kicking.
-- Darkening / burn wounds are handled by burn/sv_burn.lua already.
--
-- cvars: hg_burnfake_anims 0/1, hg_burnfake_strength 0-3 (default 1)
-- test:  burnfake_test [seconds]  (admin / singleplayer: fakes you and sets the body on fire)

local hg_burnfake_anims = CreateConVar("hg_burnfake_anims", "1", FCVAR_ARCHIVE, "Burning faked players thrash and roll", 0, 1)
local hg_burnfake_strength = CreateConVar("hg_burnfake_strength", "1", FCVAR_ARCHIVE, "Strength of the burning-fake thrashing", 0, 3)

local LIMBS = {
	-- name, kind, side
	{ "ValveBiped.Bip01_R_Calf", "leg" },
	{ "ValveBiped.Bip01_L_Calf", "leg" },
	{ "ValveBiped.Bip01_R_Thigh", "thigh" },
	{ "ValveBiped.Bip01_L_Thigh", "thigh" },
	{ "ValveBiped.Bip01_R_UpperArm", "arm", "R" },
	{ "ValveBiped.Bip01_L_UpperArm", "arm", "L" },
	{ "ValveBiped.Bip01_R_Forearm", "forearm", "R" },
	{ "ValveBiped.Bip01_L_Forearm", "forearm", "L" },
	{ "ValveBiped.Bip01_Head1", "head" },
	{ "ValveBiped.Bip01_Spine2", "chest" },
}

-- angular acceleration (deg/s^2) per limb kind, and how fast it oscillates (rad/s)
local ACC = { leg = 2600, thigh = 1100, arm = 2000, forearm = 1500, head = 900, chest = 500 }
local SPEED = { leg = 8, thigh = 6, arm = 7, forearm = 9, head = 5.5, chest = 3 }
local DAMP = 0.08 -- share of the current spin removed per tick

local function Resolve(rag)
	local list = {}
	for i, l in ipairs(LIMBS) do
		local bone = rag:LookupBone(l[1])
		local pb = bone and rag:TranslateBoneToPhysBone(bone)
		local phys = pb and pb >= 0 and rag:GetPhysicsObjectNum(pb)
		if IsValid(phys) and rag:GetBoneName(rag:TranslatePhysBoneToBone(pb)) == l[1] then
			list[#list + 1] = { phys = phys, kind = l[2], side = l[3], seed = i * 1.7 + math.Rand(0, 6), speed = SPEED[l[2]] * math.Rand(0.85, 1.15) }
		end
	end
	return list
end

local function CanThrash(ply, rag)
	if not (IsValid(ply) and ply:Alive() and IsValid(rag) and ply.FakeRagdoll == rag) then return false end
	if not rag:IsOnFire() or rag:WaterLevel() >= 2 then return false end
	local org = ply.organism
	if org and (org.otrub or org.canmove == false or org.alive == false) then return false end
	return true
end

local active = {}

hook.Add("Think", "FRAC_BurningFake", function()
	if not hg_burnfake_anims:GetBool() then
		if next(active) then active = {} end
		return
	end

	local now, dt = CurTime(), FrameTime()
	if dt <= 0 then return end
	local mul = hg_burnfake_strength:GetFloat()

	for _, ply in player.Iterator() do
		local rag = ply.FakeRagdoll
		if not IsValid(rag) or not rag:IsOnFire() then
			active[ply] = nil
			continue
		end
		if not CanThrash(ply, rag) then continue end

		local st = active[ply]
		if not st or st.rag ~= rag then
			st = { rag = rag, start = now, limbs = Resolve(rag), nextRoll = now + math.Rand(0.6, 1.4), rollDir = math.random(0, 1) * 2 - 1 }
			active[ply] = st
		end

		-- tires out: full strength for ~6 s, down to 35% by ~25 s
		local k = math.Clamp(1 - (now - st.start - 6) / 28, 0.35, 1) * mul
		local stamina = ply.organism and ply.organism.stamina
		if stamina and stamina[1] and stamina.max then
			k = k * Lerp(math.Clamp(stamina[1] / stamina.max, 0, 1), 0.6, 1)
		end
		if k <= 0 then continue end

		local steering = ply:KeyDown(IN_ATTACK) or ply:KeyDown(IN_ATTACK2)

		for _, l in ipairs(st.limbs) do
			local phys = l.phys
			if not IsValid(phys) then continue end
			if (l.kind == "arm" or l.kind == "forearm") and (steering or (l.side == "R" and IsValid(rag.ConsRH)) or (l.side == "L" and IsValid(rag.ConsLH))) then
				continue
			end

			local t = now * l.speed + l.seed
			local s, c = math.sin(t), math.cos(t)
			local a = ACC[l.kind] * k * dt
			local v

			if l.kind == "leg" or l.kind == "thigh" then
				v = Vector(0, 0, s * a)                        -- knee / hip bend: kicking
			elseif l.kind == "arm" or l.kind == "forearm" then
				v = Vector(0, s * a, (c - 0.4) * a)            -- up/down + swinging out
			elseif l.kind == "head" then
				v = Vector(s * a, 0, c * a * 0.4)              -- whipping side to side
			else
				v = Vector(s * a, c * a * 0.3, 0)              -- chest writhing
			end

			phys:AddAngleVelocity(v - phys:GetAngleVelocity() * DAMP)
			phys:Wake()
		end

		-- roll over now and then, mostly the same way, sometimes back
		if now >= st.nextRoll then
			st.nextRoll = now + math.Rand(1.1, 2.4)
			if math.random() < 0.3 then st.rollDir = -st.rollDir end
			local pelvis = rag:GetPhysicsObjectNum(0)
			if IsValid(pelvis) then
				local fwd = pelvis:GetAngles():Forward()
				for i = 0, rag:GetPhysicsObjectCount() - 1 do
					local p = rag:GetPhysicsObjectNum(i)
					if IsValid(p) then
						p:AddAngleVelocity(p:WorldToLocalVector(fwd * (220 * st.rollDir * k)))
					end
				end
			end
		end
	end
end)

hook.Add("PlayerDisconnected", "FRAC_BurningFake", function(ply) active[ply] = nil end)

concommand.Add("burnfake_test", function(ply, _, args)
	if not IsValid(ply) or not ply:Alive() then return end
	if not game.SinglePlayer() and not ply:IsAdmin() then return end
	local secs = math.Clamp(tonumber(args[1]) or 8, 1, 30)
	if not IsValid(ply.FakeRagdoll) and hg.Fake then hg.Fake(ply) end
	timer.Simple(0.1, function()
		if IsValid(ply) and IsValid(ply.FakeRagdoll) then ply.FakeRagdoll:Ignite(secs) end
	end)
end)

-- Fractured: frantic falling.
--
-- A conscious faked player whose body is dropping through the air flails like
-- someone falling for real: arms windmill (each one sweeping in a circle,
-- opposite to the other), forearms grab at the air, legs bicycle, the head
-- jerks around. The faster the fall, the faster and harder it gets. It stops
-- the moment the body is near the ground, and hands over to the normal fake
-- control / landing.
--
-- Replaces the random jitter impulses that autorun/server/hg_highfall_fake.lua
-- used to add for the first second of a high fall (that file still does the
-- ragdolling; it skips its own flail while this one is on).
--
-- Not while: unconscious / can't move, on fire (sv_burning_fake.lua owns it),
-- neck slashed (sh_neck_slash.lua has its own air flail), in water, grabbing
-- (that arm is left alone), or steering the arms with the attack keys.
--
-- cvars: hg_frantic_fall 0/1, hg_frantic_fall_speed (fall speed u/s, default 280)
-- test:  frantic_fall_test [height]  (admin / singleplayer: fakes you and lifts you up)

local hg_frantic_fall = CreateConVar("hg_frantic_fall", "1", FCVAR_ARCHIVE, "Faked players flail while falling", 0, 1)
local hg_frantic_fall_speed = CreateConVar("hg_frantic_fall_speed", "280", FCVAR_ARCHIVE, "Downward speed (u/s) at which a faked body starts flailing", 100, 2000)
hg.FranticFall = hg_frantic_fall

local LIMBS = {
	{ "ValveBiped.Bip01_R_UpperArm", "arm", 1, "R" },
	{ "ValveBiped.Bip01_L_UpperArm", "arm", -1, "L" },
	{ "ValveBiped.Bip01_R_Forearm", "forearm", 1, "R" },
	{ "ValveBiped.Bip01_L_Forearm", "forearm", -1, "L" },
	{ "ValveBiped.Bip01_R_Thigh", "thigh", 1 },
	{ "ValveBiped.Bip01_L_Thigh", "thigh", -1 },
	{ "ValveBiped.Bip01_R_Calf", "calf", 1 },
	{ "ValveBiped.Bip01_L_Calf", "calf", -1 },
	{ "ValveBiped.Bip01_Head1", "head", 1 },
}

-- angular acceleration (deg/s^2) at full panic
local ACC = { arm = 2600, forearm = 1700, thigh = 1700, calf = 2200, head = 700 }
local DAMP = 0.09
local GROUND_CLEAR = 64 -- stop this close to the ground
local trDown = Vector(0, 0, -GROUND_CLEAR)

local function Resolve(rag)
	local list = {}
	for _, l in ipairs(LIMBS) do
		local bone = rag:LookupBone(l[1])
		local pb = bone and rag:TranslateBoneToPhysBone(bone)
		local phys = pb and pb >= 0 and rag:GetPhysicsObjectNum(pb)
		if IsValid(phys) and rag:GetBoneName(rag:TranslatePhysBoneToBone(pb)) == l[1] then
			list[#list + 1] = { phys = phys, kind = l[2], sign = l[3], side = l[4], jitter = math.Rand(0.9, 1.1) }
		end
	end
	return list
end

local function Allowed(ply, rag)
	if not (ply:Alive() and ply.FakeRagdoll == rag) then return false end
	if rag:IsOnFire() or rag:WaterLevel() >= 1 then return false end
	if ply:GetNWBool("ZC_NeckActive", false) then return false end
	local org = ply.organism
	if org and (org.otrub or org.canmove == false or org.alive == false) then return false end
	return true
end

local state = {}

hook.Add("Think", "FRAC_FranticFall", function()
	if not hg_frantic_fall:GetBool() then
		if next(state) then state = {} end
		return
	end

	local now, dt = CurTime(), FrameTime()
	if dt <= 0 then return end
	local need = hg_frantic_fall_speed:GetFloat()

	for _, ply in player.Iterator() do
		local rag = ply.FakeRagdoll
		local st = state[ply]
		if not IsValid(rag) then
			state[ply] = nil
			continue
		end

		local pelvis = rag:GetPhysicsObjectNum(0)
		if not IsValid(pelvis) then continue end
		local vz = pelvis:GetVelocity().z

		if not st or st.rag ~= rag then
			st = { rag = rag, limbs = Resolve(rag), air = nil, phase = math.Rand(0, 6) }
			state[ply] = st
		end

		if vz > -need or not Allowed(ply, rag) then
			st.air = nil
			continue
		end

		-- near the ground: let the landing happen
		local pos = pelvis:GetPos()
		local tr = util.TraceLine({ start = pos, endpos = pos + trDown, filter = rag, mask = MASK_SOLID })
		if tr.Hit then
			st.air = nil
			continue
		end

		st.air = st.air or now
		local since = now - st.air
		if since < 0.12 then continue end

		-- panic builds over a quarter second and grows with the fall speed
		local fast = math.Clamp((-vz - need) / 900, 0, 1)
		local k = math.min(since / 0.35, 1) * Lerp(fast, 0.75, 1.25)
		st.phase = st.phase + dt * Lerp(fast, 9, 14)
		local t = st.phase
		local steering = ply:KeyDown(IN_ATTACK) or ply:KeyDown(IN_ATTACK2)

		for _, l in ipairs(st.limbs) do
			local phys = l.phys
			if not IsValid(phys) then continue end
			if l.side and (steering or (l.side == "R" and IsValid(rag.ConsRH)) or (l.side == "L" and IsValid(rag.ConsLH))) then
				continue
			end

			local a = ACC[l.kind] * k * l.jitter * dt
			local v
			if l.kind == "arm" then
				-- windmill: two axes 90 degrees apart = a circle, the arms opposite
				local p = t + (l.sign > 0 and 0 or math.pi)
				v = Vector(0, math.sin(p) * a, math.cos(p) * a)
			elseif l.kind == "forearm" then
				v = Vector(0, 0, math.sin(t * 1.3 + l.sign) * a) -- grabbing at the air
			elseif l.kind == "thigh" then
				v = Vector(0, 0, math.sin(t + (l.sign > 0 and 0 or math.pi)) * a) -- bicycling
			elseif l.kind == "calf" then
				v = Vector(0, 0, math.sin(t + (l.sign > 0 and 0 or math.pi) + math.pi * 0.5) * a)
			else
				v = Vector(math.sin(t * 0.7) * a, 0, math.cos(t * 0.9) * a * 0.5)
			end

			phys:AddAngleVelocity(v - phys:GetAngleVelocity() * DAMP)
			phys:Wake()
		end
	end
end)

hook.Add("PlayerDisconnected", "FRAC_FranticFall", function(ply) state[ply] = nil end)

concommand.Add("frantic_fall_test", function(ply, _, args)
	if not IsValid(ply) or not ply:Alive() then return end
	if not game.SinglePlayer() and not ply:IsAdmin() then return end
	local h = math.Clamp(tonumber(args[1]) or 600, 200, 3000)
	if not IsValid(ply.FakeRagdoll) and hg.Fake then hg.Fake(ply) end
	timer.Simple(0.1, function()
		local rag = IsValid(ply) and ply.FakeRagdoll
		if not IsValid(rag) then return end
		-- lift the whole body straight up, keeping its pose
		local up = Vector(0, 0, h)
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local p = rag:GetPhysicsObjectNum(i)
			if IsValid(p) then
				p:SetPos(p:GetPos() + up)
				p:SetVelocity(vector_origin)
				p:Wake()
			end
		end
	end)
end)

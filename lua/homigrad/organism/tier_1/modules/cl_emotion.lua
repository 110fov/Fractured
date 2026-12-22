-- ============================================================================
-- Fractured emotion system (client). The server (sv_emotion.lua) runs the
-- meters and thoughts; this only draws:
--   * the screen tint: grey from isolation, blue-grey from sadness, eased in
--     and out slowly so regrouping brings the colour back gradually
--   * the black figure: stands behind or beside the player and is gone the
--     moment they turn to it; sometimes it screams and runs at them instead
-- ============================================================================
if not CLIENT then return end

local Approach, Clamp = math.Approach, math.Clamp

-- ---------------------------------------------------------------------------
-- screen tint
-- ---------------------------------------------------------------------------
local tgtG, tgtB = 0, 0
local curG, curB = 0, 0

net.Receive("hg_emo_fx", function()
	tgtG = net.ReadUInt(7) / 100
	tgtB = net.ReadUInt(7) / 100
end)

local tab = {
	["$pp_colour_addr"] = 0,
	["$pp_colour_addg"] = 0,
	["$pp_colour_addb"] = 0,
	["$pp_colour_brightness"] = 0,
	["$pp_colour_contrast"] = 1,
	["$pp_colour_colour"] = 1,
	["$pp_colour_mulr"] = 0,
	["$pp_colour_mulg"] = 0,
	["$pp_colour_mulb"] = 0,
}

hook.Add("RenderScreenspaceEffects", "HG_EmotionTint", function()
	local lp = LocalPlayer()
	local alive = IsValid(lp) and lp:Alive()
	local g, b = alive and tgtG or 0, alive and tgtB or 0
	local ft = FrameTime()
	-- in over ~10 s, out over ~8 s
	curG = Approach(curG, g, ft * (g > curG and 0.08 or 0.1))
	curB = Approach(curB, b, ft * (b > curB and 0.08 or 0.1))
	if not alive then curG, curB = 0, 0 end
	if curG < 0.005 and curB < 0.005 then return end

	tab["$pp_colour_colour"] = Clamp(1 - curG * 0.85 - curB * 0.55, 0.15, 1)
	tab["$pp_colour_brightness"] = -(curG * 0.04 + curB * 0.03)
	tab["$pp_colour_contrast"] = 1 - curG * 0.08
	tab["$pp_colour_addb"] = curB * 0.035
	tab["$pp_colour_addr"] = -curB * 0.01
	DrawColorModify(tab)
end)

-- ---------------------------------------------------------------------------
-- the black figure
-- ---------------------------------------------------------------------------
-- It is placed out of view, behind or beside the player, with a faint step now
-- and then so they turn around. The moment any of it is on screen it is gone
-- (GLIMPSE is about four frames: just enough to register). Now and then the
-- server asks for one that charges instead: it screams, sprints at the player
-- and tells the server when it reaches them (which makes them dizzy).
local FIGURE_MDL = "models/player/charple.mdl"
local SCREAM = "hallucination/lurker_scream.wav"
local GLIMPSE = 0.06
local CHARGE_SPEED = 1100
local MIN_DIST = 220 -- never closer than this when it appears
local RUN_SEQS = { "run_all_panicked_01", "run_all_01", "run_all_02" }

local white = Material("models/debug/debugwhite")
local figure -- the one on the map: { ent, charge, admin, born, ... }
local fading -- the last scream, held on to while it fades out
local want   -- asked for, still looking for a spot: { charge, admin, untilT, nextTry }

local function RemoveFigure()
	want = nil
	if not figure then return end
	if IsValid(figure.ent) then figure.ent:Remove() end
	if figure.snd then
		fading = figure.snd
		fading:FadeOut(0.5)
	end
	figure = nil
end

-- 0 = seen and gone, 1 = reached the player, 2 = no room for it
local function Report(result)
	net.Start("hg_emo_halluc")
		net.WriteUInt(result, 2)
	net.SendToServer()
end

-- the real camera (also right while ragdolled)
local function View()
	if MainEyePos then return MainEyePos(), MainEyeAngles() end
	local lp = LocalPlayer()
	return lp:EyePos(), lp:EyeAngles()
end

-- walls, doors and props block it; people and bodies don't
local function NotPeople(ent)
	return not (ent:IsPlayer() or ent:IsRagdoll() or ent:IsNPC() or ent:IsWeapon())
end

local function Clear(from, to)
	return not util.TraceLine({ start = from, endpos = to, filter = NotPeople, mask = MASK_SOLID }).Hit
end

local HULL_MIN, HULL_MAX = Vector(-14, -14, 0), Vector(14, 14, 70)

local function FindSpot(lp)
	local eye, ang = View()
	-- half of the real horizontal field of view, plus a margin
	local half = math.deg(math.atan(math.tan(math.rad(lp:GetFOV() / 2)) * (ScrW() / ScrH()) / (4 / 3)))
	local minYaw = math.min(half + 15, 140)

	for i = 1, 24 do
		local side = math.random() < 0.5 and -1 or 1
		local dir = Angle(0, ang.y + side * math.Rand(minYaw, 180), 0):Forward()
		local dist = i <= 14 and math.Rand(350, 850) or math.Rand(MIN_DIST + 40, 450)
		local tr = util.TraceLine({ start = eye, endpos = eye + dir * dist, filter = NotPeople, mask = MASK_SOLID })
		local room = tr.Fraction * dist - (tr.Hit and 30 or 0)
		if room < MIN_DIST then continue end

		local ground = util.TraceLine({ start = eye + dir * room, endpos = eye + dir * room - Vector(0, 0, 260), filter = NotPeople, mask = MASK_SOLID })
		if not ground.Hit or ground.StartSolid or ground.HitNormal.z < 0.6 then continue end
		local feet = ground.HitPos + Vector(0, 0, 1)
		if util.TraceHull({ start = feet + Vector(0, 0, 4), endpos = feet + Vector(0, 0, 4), mins = HULL_MIN, maxs = HULL_MAX, filter = NotPeople, mask = MASK_SOLID }).Hit then continue end
		if not Clear(eye, feet + Vector(0, 0, 64)) then continue end -- they must be able to see it when they turn
		return feet
	end
end

local function FacePlayer(ent)
	local d = View() - ent:GetPos()
	ent:SetAngles(Angle(0, d:Angle().y, 0))
end

local function Place(pos)
	local ent = ClientsideModel(FIGURE_MDL, RENDERGROUP_TRANSLUCENT)
	if not IsValid(ent) then return end
	ent:SetNoDraw(true)
	ent:SetPos(pos)
	FacePlayer(ent)
	local seq = ent:LookupSequence("idle_all_01")
	if seq and seq >= 0 then ent:ResetSequence(seq) end
	return ent
end

net.Receive("hg_emo_halluc", function()
	local charge, admin = net.ReadBool(), net.ReadBool()
	local lp = LocalPlayer()
	if not IsValid(lp) or not lp:Alive() then return end
	RemoveFigure()
	-- cramped spots have no room for it: keep looking while they move around
	want = { charge = charge, admin = admin, untilT = CurTime() + 20, nextTry = 0 }
end)

local function StartCharge(now)
	local ent = figure.ent
	figure.charging = now
	for _, name in ipairs(RUN_SEQS) do
		local seq = ent:LookupSequence(name)
		if seq and seq >= 0 then ent:ResetSequence(seq) break end
	end
	ent:SetPoseParameter("move_x", 1)
	figure.snd = CreateSound(LocalPlayer(), SCREAM)
	if figure.snd then figure.snd:PlayEx(0.6, 100) end
end

local function Charge(now, ft)
	local ent = figure.ent
	local pos = ent:GetPos()
	local goal = View()
	local flat = Vector(goal.x - pos.x, goal.y - pos.y, 0)
	local left = flat:Length()

	if left < 50 then
		util.ScreenShake(goal, 12, 20, 0.8, 200)
		RemoveFigure()
		Report(1)
		return
	end
	if now - figure.charging > 4 then RemoveFigure() Report(0) return end

	local new = pos + flat:GetNormalized() * math.min(CHARGE_SPEED * ft, left)
	local ground = util.TraceLine({ start = new + Vector(0, 0, 50), endpos = new - Vector(0, 0, 200), filter = NotPeople, mask = MASK_SOLID })
	if ground.Hit and not ground.StartSolid then new.z = Lerp(math.min(ft * 20, 1), pos.z, ground.HitPos.z) end
	ent:SetPos(new)
	FacePlayer(ent)
	ent:SetCycle((now - figure.charging) * 2.6 % 1)
	ent:InvalidateBoneCache()
	-- louder as it closes in
	if figure.snd then figure.snd:ChangeVolume(math.Clamp(1.1 - left / 1500, 0.6, 1), 0.05) end
end

hook.Add("Think", "HG_EmotionHalluc", function()
	if not figure and not want then return end
	local lp = LocalPlayer()
	if not IsValid(lp) or not lp:Alive() then RemoveFigure() return end
	local now = CurTime()

	if want then
		if now < want.nextTry then return end
		want.nextTry = now + 0.4
		local pos = FindSpot(lp)
		if pos then
			local ent = Place(pos)
			if ent then
				figure = { ent = ent, charge = want.charge, admin = want.admin, born = now, moved = now, moves = 0, nextStep = now + math.Rand(1, 2) }
			end
			want = nil
		elseif now > want.untilT then
			want = nil
			Report(2)
		end
		return
	end

	local ent = figure.ent
	if not IsValid(ent) then RemoveFigure() return end
	if figure.charging then Charge(now, FrameTime()) return end

	-- never turned around: it comes anyway
	if figure.charge and now - figure.born > (figure.admin and 1.5 or 8) then StartCharge(now) return end

	FacePlayer(ent)

	-- a faint step or two behind them
	if now >= figure.nextStep then
		sound.Play("player/footsteps/concrete" .. math.random(4) .. ".wav", ent:GetPos(), 65, math.random(85, 95), 0.5)
		figure.second = not figure.second
		figure.nextStep = now + (figure.second and 0.45 or math.Rand(4, 7))
	end

	-- stays behind them as they move; gives up after a while
	local d2 = View():DistToSqr(ent:GetPos())
	if d2 < 160 * 160 and figure.charge then StartCharge(now) return end
	if now - figure.moved > 7 or d2 < 160 * 160 then
		figure.moved = now
		figure.moves = figure.moves + 1
		local pos = figure.moves <= 4 and FindSpot(lp)
		if pos then
			ent:SetPos(pos)
			figure.seenAt = nil
		elseif figure.moves > 4 or d2 < 160 * 160 then
			RemoveFigure()
		end
	end
end)

-- is any of it on screen? (HUDPaint: ToScreen is only right after the 3D view)
local PARTS = { Vector(0, 0, 66), Vector(0, 0, 40), Vector(0, 0, 8) }

local function OnScreen(ent)
	local eye, ang = View()
	local fwd, right = ang:Forward(), ang:Right()
	local w, h = ScrW(), ScrH()
	for _, off in ipairs(PARTS) do
		for side = -1, 1 do
			local p = ent:GetPos() + off + right * (side * 12)
			if (p - eye):Dot(fwd) <= 0 then continue end
			local s = p:ToScreen()
			if s.x >= 0 and s.x <= w and s.y >= 0 and s.y <= h and Clear(eye, p) then return true end
		end
	end
	return false
end

hook.Add("HUDPaint", "HG_EmotionHalluc", function()
	if not figure or figure.charging or not IsValid(figure.ent) then return end
	local now = CurTime()
	if not figure.seenAt then
		if OnScreen(figure.ent) then figure.seenAt = now end
		return
	end
	if now - figure.seenAt < GLIMPSE then return end
	if figure.charge then
		StartCharge(now)
	else
		RemoveFigure()
		Report(0)
	end
end)

hook.Add("PostDrawTranslucentRenderables", "HG_EmotionHalluc", function(depth, skybox)
	if skybox or not figure or not IsValid(figure.ent) then return end
	render.SuppressEngineLighting(true)
	render.MaterialOverride(white)
	render.SetColorModulation(0, 0, 0)
	render.SetBlend(1)
	figure.ent:DrawModel()
	render.SetColorModulation(1, 1, 1)
	render.MaterialOverride(nil)
	render.SuppressEngineLighting(false)
end)

hook.Add("ShutDown", "HG_EmotionHalluc", RemoveFigure)

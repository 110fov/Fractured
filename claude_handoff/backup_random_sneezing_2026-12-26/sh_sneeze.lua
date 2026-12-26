-- Sneezing. The breath goes in, the head goes back, the eyes shut, and then all of it comes out at
-- once: the whole body folds, a hand gets there just about in time. A sniff, a wipe of the nose.
-- Now and then for no reason, more in the cold, in smoke and dust, and after a can of TZP.
--
-- hg.Sneeze(ply)      server
-- sneeze_test         (admin) you

hg = hg or {}
local S = hg.Sneezing or {}
hg.Sneezing = S
local CurTime, IsValid = CurTime, IsValid
local clamp, max, min, sin, exp, rand, random = math.Clamp, math.max, math.min, math.sin, math.exp, math.Rand, math.random
local B = "ValveBiped.Bip01_"
-- seconds into the recording when it comes out
local BURST = { male = { 0.68, 0.6, 0.64, 0.52 }, female = { 0.58, 0.63, 0.62, 0.57 } }
local OVER = 2.3 -- how long after that they are busy with it

if SERVER then
	util.AddNetworkString("hg_sneeze")

	function hg.Sneeze(ply, again)
		if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
		local org = ply.organism
		if not org or org.otrub or org.headamputated or (ply.hgSneezeNext or 0) > CurTime() then return false end
		if ply:GetNWBool("ZC_NeckActive", false) or ply:GetNWBool("BeingChoked", false) or ply:WaterLevel() > 2 then return false end
		local sex = ThatPlyIsFemale(ply) and "female" or "male"
		local i = random(4)
		local hit = BURST[sex][i]
		ply.hgSneezeNext = CurTime() + hit + 0.9
		local ent = hg.GetCurrentCharacter(ply)
		local pitch = 100 + (ply.PlayerClassName == "furry" and 20 or 0)
		ent:EmitSound("zcitysnd/" .. sex .. "/sneez_" .. i .. ".mp3", 72, pitch * rand(0.97, 1.04), 1, CHAN_VOICE)
		net.Start("hg_sneeze")
		net.WriteEntity(ply)
		net.WriteFloat(hit)
		net.SendPVS(ent:GetPos())
		timer.Simple(hit, function()
			if not IsValid(ply) or not ply:Alive() or ply.organism ~= org then return end
			ply:ViewPunch(Angle(7, rand(-1.5, 1.5), rand(-1, 1)))
			local body = hg.GetCurrentCharacter(ply)
			if body == ply then return end
			for _, part in ipairs({ { "Head1", 60 }, { "Spine2", 34 } }) do
				local b = body:LookupBone(B .. part[1])
				local id = b and body:TranslateBoneToPhysBone(b)
				local phys = id and id >= 0 and body:GetPhysicsObjectNum(id)
				local hm = body:GetBoneMatrix(body:LookupBone(B .. "Head1") or 0)
				if IsValid(phys) and hm then phys:AddVelocity(hm:GetAngles():Right() * part[2]) end
			end
		end)
		-- they come in twos
		if not again and random() < 0.28 then timer.Simple(hit + rand(1, 1.5), function() hg.Sneeze(ply, true) end) end
		return true
	end

	local function Hiding() local r = CurrentRound and CurrentRound() return r and r.name == "hideandseek" end
	local function Allowed(ply)
		local class = ply.GetPlayerClass and ply:GetPlayerClass()
		return not (class and class.CanEmitRNDSound ~= nil and not class.CanEmitRNDSound)
	end
	timer.Create("hg_sneeze", 3, 0, function()
		local now = CurTime()
		if Hiding() then return end
		for _, ply in player.Iterator() do
			if not ply:Alive() or not ply.organism then continue end
			if not ply.hgSneezeAt then ply.hgSneezeAt = now + rand(60, 420) end
			-- something in the air: sooner
			if ply.hgDust and ply.hgDust > now and random() < 0.16 then ply.hgSneezeAt = now end
			if ply.hgSneezeAt > now then continue end
			ply.hgSneezeAt = now + rand(170, 480)
			if Allowed(ply) then hg.Sneeze(ply) end
		end
	end)

	-- dust and smoke in the nose
	local function Dusty(pos, far, secs)
		for _, ply in player.Iterator() do
			if ply:Alive() and ply:GetPos():DistToSqr(pos) < far * far then ply.hgDust = CurTime() + secs end
		end
	end
	hook.Add("EntityRemoved", "hg_sneeze", function(ent)
		local c = ent:GetClass()
		if c:find("grenade", 1, true) or c:find("smoke", 1, true) then Dusty(ent:GetPos(), 420, 25) end
	end)

	hook.Add("PlayerSpawn", "hg_sneeze", function(ply) if not OverrideSpawn then ply.hgSneezeAt, ply.hgDust = nil, nil end end)
	concommand.Add("sneeze_test", function(ply)
		if not IsValid(ply) or not (game.SinglePlayer() or ply:IsAdmin()) then return end
		ply.hgSneezeNext = nil
		hg.Sneeze(ply)
	end)
	return
end

---------------------------------------------------------------------------
-- client
---------------------------------------------------------------------------
local going = {}
net.Receive("hg_sneeze", function()
	local ply, hit = net.ReadEntity(), net.ReadFloat()
	if not IsValid(ply) then return end
	local o = { at = CurTime(), hit = CurTime() + hit, len = hit, side = random() < 0.5 and 1 or -1 }
	ply.hgSneeze = o
	going[ply] = o
end)

-- in: the breath before it 0..1. out: the blow itself, there at once and gone again. wipe: after it
local function Ease(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function State(ply)
	local o = ply.hgSneeze
	if not o then return end
	local t = CurTime() - o.hit
	if t > OVER then ply.hgSneeze = nil return end
	-- (it stutters its way up: ah, ah, ...)
	local p = clamp(1 + t / o.len, 0, 1)
	local draw = t < 0 and Ease(p) * (0.86 + 0.14 * sin(p * 15)) or max(1 - t / 0.05, 0)
	local blow = t >= 0 and Ease(t / 0.07) * (t < 0.2 and 1 or exp(-(t - 0.2) * 3.4)) or 0
	local wipe = Ease((t - 0.75) / 0.3) * (1 - Ease((t - 1.75) / 0.45))
	return o, draw, blow, wipe, t
end
S.State = State

-- lean, drop, twist, roll, nod, step for hg.BodyDip (cl_item_hands.lua)
function S.Body(ply)
	local o, draw, blow, wipe, t = State(ply)
	if not o then return end
	local shake = t > 0 and sin(t * 26) * exp(-t * 5) or 0
	return -9 * draw + 24 * blow + 3 * wipe, 0.8 * draw + 3.6 * blow, (4 * draw - 9 * blow + 3 * shake) * o.side, (2 * draw + 4 * blow) * o.side, -17 * draw + 25 * blow + 7 * wipe, 1.5 * blow
end

function S.Face(ply)
	local o, draw, blow, wipe = State(ply)
	if not o then return end
	return { squint = max(draw * 0.9, wipe * 0.4), grimace = blow, pain = draw * 0.45 }, 0.42 * draw + 0.3 * blow, clamp(draw * 1.25 - 0.15 + blow * 1.4, 0, 1)
end

-- the left hand flies up in front of it, then the back of it goes under the nose (cl_tpik.lua)
function S.Hands(ply, ent, wpn)
	if ent ~= ply then return end
	local o, draw, blow, wipe, t = State(ply)
	local H = hg.FracHands
	if not o or not H or not hg.CanUseLeftHand(ply) then return end
	local fr = H.Frame(ply)
	local head = fr and H.BoneMat(ply, B .. "Head1")
	if not head then return end
	local w = Ease((t + 0.24) / 0.22) * (1 - Ease((t - 1.8) / 0.45))
	if w <= 0.01 then return end
	local a = head:GetAngles()
	local out, up = a:Right(), a:Forward()
	local mouth = head:GetTranslation() + out * 5.4 + up * 0.8
	if hg.InOwnEyes and hg.InOwnEyes(ply) then
		local cam, e = EyePos(), ply:EyeAngles()
		if cam:DistToSqr(ply:EyePos()) < 40 * 40 then mouth, out, up = cam + e:Forward() * 4.6 - e:Up() * 4.2, e:Forward(), e:Up() end
	end
	local right = fr.right
	-- a cupped palm against the mouth
	local palm = mouth + out * (1.5 + 0.5 * blow) - up * 0.3
	local ang = H.PalmAngle(right * 0.72 + up * 0.62 + out * 0.1, -out)
	-- the back of the forefinger under the nose, from one side to the other
	local rub = sin((t - 0.75) * 9) * wipe
	local palm2 = mouth + out * 1.7 + up * (1.1 + 0.3 * rub) - right * (0.6 - 1.4 * rub)
	local ang2 = H.PalmAngle(right * 0.9 + up * 0.15 + out * 0.15, -out * 0.55 - up * 0.8)
	palm, ang = LerpVector(wipe, palm, palm2), LerpAngle(wipe, ang, ang2)
	ply.lerp_lh = 1
	local wrist, a3, pole = H.Settle(ply, fr, "L", palm, ang, 22)
	H.Pole(ply, "L", pole, w)
	H.Place(ply, wpn, "L", wrist, a3, w)
	local c = 16 + 10 * blow + 26 * wipe
	H.Fingers(ply, "L", { -c, -c * 1.25, -c * 0.9, w = w })
end

local PUFF, WET = {}, Material("fractured/puke/blob1")
for i = 1, 6 do PUFF[i] = Material("particle/smokesprites_000" .. i) end
hook.Add("Think", "hg_sneeze", function()
	if next(going) == nil then return end
	local now = CurTime()
	for ply, o in pairs(going) do
		if not IsValid(ply) or ply.hgSneeze ~= o then going[ply] = nil continue end
		if now < o.hit then continue end
		going[ply] = nil
		local rag = ply:GetNWEntity("FakeRagdoll")
		local body = IsValid(rag) and rag or ply
		local id = body:LookupBone(B .. "Head1")
		local m = id and body:GetBoneMatrix(id)
		if not m or m:GetTranslation():DistToSqr(EyePos()) > 700 * 700 then continue end
		local a = m:GetAngles()
		local pos, dir = m:GetTranslation() + a:Right() * 6.4 + a:Forward() * 0.8, (a:Right() - a:Forward() * 0.35):GetNormalized()
		local l = render.ComputeLighting(pos, vector_up) + render.GetLightColor(pos)
		local lit = clamp((l.x + l.y + l.z) / 3 * 0.8 + 0.15, 0.15, 1)
		local em = ParticleEmitter(pos)
		if not em then continue end
		for i = 1, 22 do
			local p = em:Add(WET, pos)
			if p then
				p:SetVelocity(dir * rand(90, 230) + VectorRand(-34, 34) + body:GetVelocity())
				p:SetGravity(Vector(0, 0, -260)) p:SetAirResistance(190)
				p:SetDieTime(rand(0.35, 0.8))
				p:SetStartAlpha(150) p:SetEndAlpha(0)
				local s = rand(0.07, 0.2)
				p:SetStartSize(s) p:SetEndSize(s * 0.7)
				p:SetColor(225 * lit, 232 * lit, 235 * lit)
			end
		end
		for i = 1, 7 do
			local p = em:Add(PUFF[random(6)], pos)
			if p then
				p:SetVelocity(dir * rand(40, 150) + VectorRand(-12, 12) + body:GetVelocity())
				p:SetAirResistance(230)
				p:SetDieTime(rand(0.35, 0.9))
				p:SetStartAlpha(38) p:SetEndAlpha(0)
				p:SetStartSize(0.8) p:SetEndSize(rand(5, 10))
				p:SetRoll(rand(0, 360))
				p:SetColor(225 * lit, 232 * lit, 236 * lit)
			end
		end
		em:Finish()
	end
end)

-- your own view: it goes up with the breath, then down and dark for a blink
local function View(ply, view)
	if ply ~= LocalPlayer() or not ply.hgSneeze then return end
	local o, draw, blow = State(ply)
	if not o then return end
	view.angles = view.angles + Angle(-7 * draw + 9 * blow, 0, 2 * blow * o.side)
end
hook.Add("PostHGCalcView", "hg_sneeze", View)
hook.Add("PostPostHGCalcView", "hg_sneeze", View)
hook.Add("RenderScreenspaceEffects", "hg_sneeze", function()
	local ply = LocalPlayer()
	if not IsValid(ply) or not ply.hgSneeze then return end
	local o, draw, blow, _, t = State(ply)
	if not o then return end
	local shut = t < 0 and Ease((t + 0.16) / 0.14) or 1 - Ease((t - 0.1) / 0.22)
	if shut <= 0.01 then return end
	cam.Start2D()
	local w, h = ScrW(), ScrH()
	surface.SetDrawColor(6, 3, 3, 250 * shut)
	surface.DrawRect(0, 0, w, h)
	cam.End2D()
end)
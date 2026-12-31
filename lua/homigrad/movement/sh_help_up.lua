-- Pulling somebody up. Whoever stands above a player that hangs from an edge, climbs, or
-- reaches for it from below gets "E  HELP UP". Then both have their hands on it: the one above
-- goes down for the other and gets them over the edge. With two good arms and some room behind them
-- it is the proper lift: by the shoulders, then by the hips, walking backwards (sh_help_lift.lua).
-- Otherwise they are hauled up by the hands and lie on top: four ways of it (WAYS below), picked at
-- random out of those their arms allow.
--
-- The one below is a ragdoll the whole time and is steered by the physics (sv_body_drive.lua),
-- so a wall, a prop or a bullet still counts. If either of them loses the ground, is knocked over
-- or lets go (DUCK), they fall from where they are.
--
-- hg_help_up 0/1               on or off
-- help_up_test <1-5|off>       (admin) always this way

hg = hg or {}
hg.HelpUp = hg.HelpUp or {}
local HU = hg.HelpUp
local IsValid, CurTime = IsValid, CurTime
local clamp, max, min, abs, sin, pi = math.Clamp, math.max, math.min, math.abs, math.sin, math.pi
local WUP = Vector(0, 0, 1)

-- len: of the pull. both: a hand for each hand. second: what the other hand of the one above does
local WAYS = {
	{ len = 1.15, both = true },
	{ len = 1.4, second = "knee" },     -- one hand, the other on the knee, then on the forearm
	{ len = 1.75, second = "arm", heave = true }, -- both on one arm, in two goes
	{ len = 1.3, second = "collar" },   -- by one hand, then by the scruff of the neck
	{ len = 1.55, both = true, lift = true }, -- by the shoulders, then by the hips (sh_help_lift.lua)
}
HU.WAYS = WAYS
local REACH, PULL, BACK, LAID = 1, 2, 3, 4
HU.REACH, HU.PULL, HU.BACK, HU.LAID = REACH, PULL, BACK, LAID
local STAND = 14 -- how far from the edge the one above stands

local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

-- how far up they are, 0..1, t seconds into the pull
function HU.Haul(way, t)
	local W = WAYS[way]
	if W.lift then return HU.LiftHaul(t) end
	if not W.heave then return Smooth(t / W.len) end
	-- one go, a breath in which they sink a little, and the rest
	return 0.46 * Smooth(t / 0.55) - 0.07 * Smooth((t - 0.55) / 0.3) + 0.61 * Smooth((t - 0.95) / (W.len - 0.95))
end

local function Of(ply)
	local o = ply.hgHelp
	return o and o.helper == ply and o or nil
end
HU.Of = Of

---------------------------------------------------------------------------
-- the one above: where the feet go
---------------------------------------------------------------------------
-- (is the key itself down: the crouching below is put into the same command)
local function Pressed(bind)
	-- (any of the keys it is bound to)
	for code = 1, BUTTON_CODE_LAST or 171 do
		if input.IsButtonDown(code) and string.lower(input.LookupKeyBinding(code) or "") == bind then return true end
	end
	return false
end

hook.Add("StartCommand", "hg_help_up", function(ply, cmd)
	local o = Of(ply)
	if not o then return end
	local quit
	if SERVER then
		-- (keys pressed now, not the ones that started it. Only JUMP counts: the crouching of the
		-- one above comes from their own game as well, and that let go by itself every time)
		local quit = cmd:KeyDown(IN_JUMP)
		if quit and o.keyFree then o.quit = true end
		if not quit then o.keyFree = true end
	elseif ply == LocalPlayer() then
		quit = not vgui.CursorVisible() and (Pressed("+duck") or Pressed("+jump"))
	end
	cmd:ClearMovement()
	for _, key in ipairs({ IN_JUMP, IN_ATTACK, IN_ATTACK2, IN_RELOAD, IN_SPEED, IN_DUCK, IN_FORWARD, IN_BACK, IN_MOVELEFT, IN_MOVERIGHT }) do cmd:RemoveKey(key) end
	if quit then cmd:AddKey(IN_JUMP) end
	local t = CurTime() - o.at
	local to
	if WAYS[o.way].lift or o.stage == HU.BETRAY then
		local want, speed, low
		if o.stage == HU.BETRAY then want, speed, low = HU.BetrayFeet(t) else want, speed, low = HU.LiftFeet(o, t) end
		to = o.lip - o.n * want - ply:GetPos()
		to.z = 0
		local far = to:Length()
		if low and (o.stage ~= REACH or far < 20) then cmd:AddKey(IN_DUCK) end
		if o.stage == BACK or o.stage == LAID then cmd:AddKey(IN_BACK) end
		if far < 1.2 then to = nil else to = to / far * min(far * 7, speed) end
	elseif o.stage == REACH then
		to = o.lip - o.n * STAND - ply:GetPos()
		to.z = 0
		local far = to:Length()
		if far < 20 then cmd:AddKey(IN_DUCK) end
		if far < 2 then to = nil else to = to / far * min(far * 7, 120) end
	elseif o.stage == PULL then
		if HU.Haul(o.way, t) < 0.4 then cmd:AddKey(IN_DUCK) end
	elseif o.stage == BACK and o.back > 4 then
		-- heavy: it goes in steps
		to = -o.n * (40 + 14 * sin(t * 9))
		cmd:AddKey(IN_BACK)
	end
	if to then
		local yaw = Angle(0, cmd:GetViewAngles().y, 0)
		cmd:SetForwardMove(to:Dot(yaw:Forward()))
		cmd:SetSideMove(to:Dot(yaw:Right()))
	end
	ply.hgHelpWalk = to and to:Length2D() or nil
end)

-- (the walking code makes full steps out of whatever it is given)
hook.Add("Move", "hg_help_up", function(ply, mv)
	if not Of(ply) or not ply.hgHelpWalk then return end
	local f, s = mv:GetForwardSpeed(), mv:GetSideSpeed()
	local l = math.sqrt(f * f + s * s)
	if l < 1 then return end
	local v = ply.hgHelpWalk
	mv:SetMaxClientSpeed(v)
	mv:SetMaxSpeed(v)
	mv:SetForwardSpeed(f / l * v)
	mv:SetSideSpeed(s / l * v)
end)

---------------------------------------------------------------------------
if SERVER then
	util.AddNetworkString("hg_help_up")
	local cvOn = CreateConVar("hg_help_up", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "Players can pull each other up over an edge", 0, 1)
	local going = HU.going or {}
	HU.going = going -- [victim] = o
	local rand, random = math.Rand, math.random

	local tr = { mask = MASK_SOLID }
	local function Line(from, to)
		tr.start, tr.endpos, tr.filter = from, to, hg.BodyDrive.Ground
		return util.TraceLine(tr)
	end

	local function Arms(ply)
		local org, can, n = ply.organism, {}, 0
		for _, side in ipairs({ "R", "L" }) do
			local arm = side == "R" and "rarm" or "larm"
			can[side] = not org[arm .. "amputated"] and (org[arm] or 0) < 1 and not org[arm .. "dislocation"] or nil
			if can[side] then n = n + 1 end
		end
		return can, n
	end

	local function Fit(ply)
		local org = ply.organism
		if not org or org.otrub or org.canmove == false or (org.consciousness or 1) < 0.45 or org.seizureActive or ply.ZC_Neck then return false end
		if (org.stun or 0) - CurTime() > 0.8 then return false end
		return ply:Alive() and not ply:InVehicle() and not (ply.GetNetVar and ply:GetNetVar("handcuffed", false))
	end

	local function CanPull(ply)
		if not Fit(ply) or IsValid(ply.FakeRagdoll) or not ply:OnGround() or ply:GetMoveType() ~= MOVETYPE_WALK then return false end
		if ply.hgHelp or ply.hgCraft or ply.hgDress or ply:IsVaulting() or IsValid(ply:GetNWEntity("hg_pull_on")) then return false end
		return select(2, Arms(ply)) > 0
	end

	local function Body(ply) return IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply end
	local function ChestOf(ply)
		local rag = ply.FakeRagdoll
		if not IsValid(rag) then return ply:GetPos() + WUP * (ply:Crouching() and 34 or 50) end
		local b = rag:LookupBone("ValveBiped.Bip01_Spine2")
		return b and rag:GetBonePosition(b) or rag:GetPos()
	end

	-- the edge between the two of them, or nil
	local function Edge(helper, chest)
		local hp = helper:GetPos()
		local to = Vector(hp.x - chest.x, hp.y - chest.y, 0)
		local far = to:Length()
		if far > 74 or hp.z < chest.z - 14 or hp.z > chest.z + 62 then return end
		-- (right over them: the way they look)
		local dir = far > 6 and to / far or Angle(0, helper:EyeAngles().y, 0):Forward() * -1
		local z = hp.z - 5
		local wall = Line(Vector(chest.x, chest.y, z) - dir * 6, Vector(chest.x, chest.y, z) + dir * 60)
		if not wall.Hit or wall.StartSolid or abs(wall.HitNormal.z) > 0.35 then return end
		local n = Vector(wall.HitNormal.x, wall.HitNormal.y, 0)
		n:Normalize()
		local over = wall.HitPos - n * 5
		local top = Line(Vector(over.x, over.y, hp.z + 16), Vector(over.x, over.y, hp.z - 14))
		if not top.Hit or top.StartSolid or top.HitNormal.z < 0.75 then return end
		local lip = Vector(wall.HitPos.x, wall.HitPos.y, top.HitPos.z)
		-- the one above has to get to it, and there has to be something to stand on
		local at = lip - n * STAND
		if (at - hp):Length2D() > 52 then return end
		if Line(hp + WUP * 24, at + WUP * 24).Hit or not Line(at + WUP * 14, at - WUP * 14).Hit then return end
		return lip, n
	end

	-- is this one on the way up something
	local function Climbs(ply, lip, n, chest)
		local rag = ply.FakeRagdoll
		if IsValid(rag) then
			if hg.LedgeGrab and hg.LedgeGrab.State and (hg.LedgeGrab.State(ply) == "hang" or hg.LedgeGrab.State(ply) == "climb") then return true end
			if not (IsValid(rag.ConsLH) or IsValid(rag.ConsRH)) then return false end
			return lip.z > chest.z - 6 and not Line(chest, chest - WUP * 62).Hit
		end
		if ply:GetMoveType() == MOVETYPE_LADDER then return true end
		if ply:GetMoveType() ~= MOVETYPE_WALK or ply:IsVaulting() then return false end
		-- under it, turned to it, too high to get up there alone (or in the air next to it)
		local high = lip.z - ply:GetPos().z
		if high < (ply:OnGround() and 60 or 34) or high > 104 then return false end
		if (chest - lip):Dot(n) > 42 then return false end
		return Angle(0, ply:EyeAngles().y, 0):Forward():Dot(-n) > 0.35
	end

	local function Check(helper, victim)
		if helper == victim or victim.hgHelp or victim.hgSlamBy or (victim.hgHelpNext or 0) > CurTime() then return end
		local chest = ChestOf(victim)
		local hp = helper:GetPos()
		if abs(hp.x - chest.x) > 74 or abs(hp.y - chest.y) > 74 or hp.z < chest.z - 14 or hp.z > chest.z + 62 then return end
		if not Fit(victim) or select(2, Arms(victim)) == 0 then return end
		local rag = victim.FakeRagdoll
		if IsValid(rag) and (rag.hgChoke or rag:IsPlayerHolding() or IsValid(rag.AnimModule)) then return end
		-- they look down at them
		if helper:GetAimVector():Dot((chest + WUP * 10 - helper:GetShootPos()):GetNormalized()) < 0.5 then return end
		local lip, n = Edge(helper, chest)
		if not lip or not Climbs(victim, lip, n, chest) then return end
		return lip, n
	end

	-- who could help whom: a few times a second, and nothing but distances unless two are close
	timer.Create("hg_help_up", 0.15, 0, function()
		if not hg.BodyDrive then return end
		local on = cvOn:GetBool()
		local all = player.GetAll()
		for _, helper in ipairs(all) do
			local who
			if on and #all > 1 and helper:Alive() and not IsValid(helper.FakeRagdoll) and not helper.hgHelp and helper:OnGround() then
				local hp = helper:GetPos()
				for _, victim in ipairs(all) do
					if victim ~= helper and victim:Alive() then
						local p = Body(victim):GetPos()
						if abs(p.x - hp.x) < 90 and abs(p.y - hp.y) < 90 and p.z < hp.z - 4 and p.z > hp.z - 130 and Check(helper, victim) and CanPull(helper) then
							who = victim
							break
						end
					end
				end
			end
			if helper:GetNWEntity("hgHelpWho") ~= (who or NULL) then helper:SetNWEntity("hgHelpWho", who or NULL) end
		end
	end)

	local function Tell(o, stage)
		net.Start("hg_help_up")
		net.WriteEntity(o.helper)
		net.WriteUInt(stage, 3)
		if stage == REACH then
			net.WriteEntity(o.victim)
			net.WriteUInt(o.way, 3)
			net.WriteBool(o.main == "R")
			net.WriteVector(o.lip)
			net.WriteNormal(o.n)
			net.WriteUInt(o.back, 7)
		end
		net.SendPVS(o.lip)
	end

	local function Go(o, stage)
		o.stage, o.at = stage, CurTime()
		Tell(o, stage)
	end

	local function Say(ply, text) if IsValid(ply) and ply.Notify and not ply:IsBot() then ply:Notify(text, 4, "help_up", 0) end end

	function HU.Stop(o, why)
		if o.ended then return end
		o.ended = true
		HU.last = why
		going[o.victim] = nil
		local h, v = o.helper, o.victim
		Tell(o, 0)
		if IsValid(h) then
			h.hgHelp = nil
			if IsValid(o.gun) and o.gun:GetOwner() == h and h:Alive() and not IsValid(h.FakeRagdoll) then h:SelectWeapon(o.gun:GetClass()) end
			-- in the air with nothing to hold on to: down they go too
			if h:Alive() and not IsValid(h.FakeRagdoll) and why == "no ground" then hg.Fake(h, nil, nil, true) end
		end
		if not IsValid(v) then return end
		v.hgHelp = nil
		if IsValid(o.rag) then o.rag.hgHelped = nil end
		v.hgHelpNext = CurTime() + 0.8
		if why == "betrayed" then
			-- (no catching the edge on the way past it)
			v.hgLedgeNext, v.hgHelpNext = CurTime() + 3, CurTime() + 3
		elseif why == "up" then
			v.hgLedgeNext = CurTime() + 3
			-- (lifted onto their feet already)
			if WAYS[o.way].lift then
				if v:Alive() and v.FakeRagdoll == o.rag and Fit(v) then
					hg.FakeUp(v, true)
					if IsValid(h) and h:Alive() then HU.LiftApart(h, v, o.n) end
				end
				return
			end
			timer.Simple(0.45, function()
				if not IsValid(v) or not v:Alive() or v.hgHelp or v.FakeRagdoll ~= o.rag or not IsValid(o.rag) or not Fit(v) then return end
				if hook.Run("Should Fake Up", v) ~= nil then return end
				if not (hg.PlayGetupAnim and hg.PlayGetupAnim(v)) then hg.FakeUp(v) end
			end)
		elseif v:Alive() then
			-- (they may still catch the edge themselves)
			v.hgLedgeNext = CurTime() + 0.25
			if why ~= "missed" then
				Say(v, "I'm slipping!")
				Say(h, "They slipped out of my hands!")
			end
		end
	end

	function HU.Start(helper, victim)
		if not cvOn:GetBool() or not CanPull(helper) then return false end
		local lip, n = Check(helper, victim)
		if not lip then return false end
		local hands, hn = Arms(helper)
		local arms, an = Arms(victim)
		local ways = {}
		if hn == 2 and an == 2 then ways[1] = 1 end
		ways[#ways + 1] = 2
		if hn == 2 then ways[#ways + 1] = 3 ways[#ways + 1] = 4 end
		if #ways > 1 and helper.hgHelpLast then table.RemoveByValue(ways, helper.hgHelpLast) end
		local way = ways[random(#ways)]

		-- face to face: the right hand takes the left one
		local main
		if not WAYS[way].both then
			local pick = {}
			for _, side in ipairs({ "R", "L" }) do if hands[side] and arms[side == "R" and "L" or "R"] then pick[#pick + 1] = side end end
			-- (across, if there is nothing else)
			main = pick[random(max(#pick, 1))] or next(hands)
		else main = "R" end
		local held = main == "R" and "L" or "R"
		if not arms[held] then held = next(arms) end

		-- how far they can go backwards: floor under them, nothing behind them
		local back = 0
		for d = 6, 60, 6 do
			local at = lip - n * (STAND + d)
			if Line(lip - n * STAND + WUP * 30, at - n * 14 + WUP * 30).Hit then break end
			local floor = Line(at + WUP * 18, at - WUP * 12)
			if not floor.Hit or floor.StartSolid then break end
			back = d
		end

		-- two good arms and room to walk back: properly
		if hn == 2 and back >= 26 then way = 5 end
		if HU.force and (HU.force ~= 1 and HU.force ~= 5 or hn == 2 and an == 2) then way = HU.force end
		helper.hgHelpLast = way
		if way == 5 then main, held = "R", "L" end

		if hg.LedgeGrab and hg.LedgeGrab.Release then hg.LedgeGrab.Release(victim) end
		victim.hgLedgeNext = CurTime() + 60
		if not IsValid(victim.FakeRagdoll) then
			victim.hgVoluntaryFakeAt = CurTime() -- held, not a stumble
			victim:SetMoveType(MOVETYPE_WALK)
			hg.Fake(victim, nil, nil, true)
		end
		local rag = victim.FakeRagdoll
		if not IsValid(rag) then victim.hgLedgeNext = nil return false end
		for _, key in ipairs({ "ConsLH", "ConsRH" }) do
			if IsValid(rag[key]) then rag[key]:Remove() end
			rag[key] = nil
		end

		local o = { helper = helper, victim = victim, rag = rag, lip = lip, n = n, way = way, main = main, held = held, back = back, born = CurTime(), over = 0, seed = rand(0, 9) }
		helper.hgHelp, victim.hgHelp = o, o
		rag.hgHelped = true
		going[victim] = o
		helper:SetNWEntity("hgHelpWho", NULL)
		-- both hands are needed for it
		local gun = helper:GetActiveWeapon()
		if IsValid(gun) and gun:GetClass() ~= "weapon_hands_sh" and helper:HasWeapon("weapon_hands_sh") then
			o.gun = gun
			helper:SelectWeapon("weapon_hands_sh")
		end
		Go(o, REACH)
		helper:EmitSound("player/clothes_generic_foley_0" .. random(1, 5) .. ".wav", 60)
		return true
	end

	local STEER = { gain = 12, top = 300, spin = 720, push = 9500 }

	-- where the hands meet
	local function Grip(o, now)
		local hp = o.helper:GetPos()
		local t = now - o.at
		local fd = (hp - o.lip):Dot(-o.n)
		local u = o.stage == REACH and 0 or o.stage == PULL and HU.Haul(o.way, t) or 1
		local b = 0
		if o.stage == BACK then
			-- no room behind them: past their side instead
			if o.back < 26 then b = Smooth(t / 1.3) o.aside = 13 * b fd = max(fd, STAND + 44 * b)
			else b = clamp((fd - STAND - 1) / (o.back - 6), 0, 1) end
		elseif o.stage == LAID then b = 1 end
		if b > 0 and o.back < 26 and o.stage == LAID then fd = STAND + 44 end
		-- (no lower and no further than the arms of the one above get)
		local g = Lerp(u, 17, 12.5) + 12 * Smooth(b / 0.45) -- (dragged on outstretched arms)
		local z = Lerp(u, 9, 33) - 17 * Smooth(b / 0.9)
		return o.lip - o.n * (fd - g) + WUP * z, u, b
	end

	local function Step(o, now, dt)
		local BD, h, v, rag = hg.BodyDrive, o.helper, o.victim, o.rag
		if not IsValid(h) or not h:Alive() or IsValid(h.FakeRagdoll) or not Fit(h) then return "gone" end
		if not IsValid(v) or not v:Alive() or v.FakeRagdoll ~= rag or not IsValid(rag) then return "gone" end
		if not Fit(v) then return "limp" end
		o.body = o.body or BD.Build(rag)
		local body = o.body
		if not body or not BD.Alive(body) then return "gone" end
		if h:OnGround() then o.air = nil else
			o.air = o.air or now
			if now - o.air > 0.12 then return "no ground" end
		end
		if o.stage == HU.BETRAY then return HU.BetrayStep(o, now, dt) end
		if o.quit and now - o.born > 0.5 then return "let go" end
		if not v:IsBot() then
			if v:KeyDown(IN_DUCK) then if o.duckFree then return "let go" end else o.duckFree = true end
		end
		if WAYS[o.way].lift then return HU.LiftStep(o, now, dt, Go) end
		BD.Limp(body, now)

		local P, t, W = body.parts, now - o.at, WAYS[o.way]
		local grip, u, b = Grip(o, now)
		local inn, left = -o.n, WUP:Cross(-o.n)
		local right = -left
		if o.aside then grip = grip + right * (o.main == "R" and -1 or 1) * o.aside end

		-- the body: nearly upright on the wall, then forward over the edge until it lies
		local up = BD.Turn(WUP, left, 6 + 15 * u + 62 * Smooth((b - 0.08) / 0.62))
		local pup = BD.Turn(WUP, left, 3 + 9 * u + 74 * Smooth((b - 0.2) / 0.6))
		-- (pulled by one arm it hangs a little askew)
		local tilt = W.both and 0 or (o.held == "R" and 1 or -1) * 9 * (1 - b)
		up = BD.Turn(up, left:Cross(up), tilt)
		local ang, k = {}, {}
		ang.spine, ang.pelvis = BD.SpineAng(up, left:Cross(up)), BD.PelvisAng(pup, left:Cross(pup))
		BD.Place(body, vector_origin, ang)
		local pos = body.pos
		local shoulder = (pos.upR and pos.upL) and (pos.upR + pos.upL) / 2 or up * 20
		if not W.both and pos["up" .. o.held] then shoulder = LerpVector(0.75, shoulder, pos["up" .. o.held]) end
		local along = (WUP * (1.05 - b) + inn * (0.12 + b)):GetNormalized()
		local root = grip - along * (body.arm * 0.93) - shoulder
		local lip = o.lip
		if o.stage == REACH then
			o.from = o.from or P.pelvis.phys:GetPos()
			-- up on the toes, or a little jump for it
			local high = max(root.z, min(o.from.z, lip.z - 20))
			root = LerpVector(Smooth(t / 0.5), o.from, Vector(root.x, root.y, high))
		end
		-- the weight drags it down and the floor holds it back: as much more as it takes for the
		-- hands to be in the hands
		-- (not held up in the air any more once they lie on top)
		if o.fix then root = root + Vector(o.fix.x, o.fix.y, o.fix.z * (1 - Smooth((b - 0.35) / 0.4))) end
		if b > 0 then root.z = max(root.z, lip.z + Lerp(Smooth(b / 0.34), -11, 5)) end
		local clear = Lerp(Smooth((root.z - lip.z + 4) / 8), 9, -60)
		local out = (root - lip):Dot(o.n)
		if out < clear then root = root + o.n * (clear - out) end
		-- swings a little from the hands while it hangs free
		root = root + right * (sin(now * 5.2 + o.seed) * 1.6 * (1 - b) * u)
		BD.Place(body, root, ang)

		k.pelvis, k.spine, k.head = 0.6, 0.6, 0.35
		local hup = BD.Turn(up, left, -26 + 10 * b)
		ang.head = BD.HeadAng(hup, left:Cross(hup))

		-- the hands
		local worst, off, count = 0, Vector(), 0
		for side, s in pairs({ R = 1, L = -1 }) do
			local sh = pos["up" .. side]
			if sh then
				local held = W.both or side == o.held
				if held then
					local want = grip + right * (W.both and 6 * s or 0)
					if o.stage == REACH then
						-- (from the edge they hung on, up to the hand)
						want = LerpVector(Smooth((t - 0.05) / 0.35), lip + right * (7 * s) + o.n * 3, want)
					end
					BD.Arm(body, ang, side, sh, want, right * (s * 0.7) - inn * 0.5 - WUP * 0.4, right * -s, along)
					k["up" .. side], k["fo" .. side], k["ha" .. side] = 0.75, 0.75, 0.75
					local hand = P["ha" .. side]
					if hand then
						local d = want - hand.phys:GetPos()
						worst, off, count = max(worst, d:Length()), off + d, count + 1
					end
				else
					-- holds on to the edge, pushes down on it, and is put flat in front
					local reach = Smooth((b - 0.25) / 0.45)
					local want = LerpVector(reach, lip + right * (8 * s) + inn * 2 + WUP * 1.5, root + up * 26 + right * (11 * s))
					if reach > 0 then want.z = max(lip.z + 1.5, want.z - 6 * reach) end
					BD.Arm(body, ang, side, sh, want, right * s - inn * 0.4 + WUP * 0.3, -WUP, (inn - WUP * 0.2):GetNormalized())
					k["up" .. side], k["fo" .. side], k["ha" .. side] = 0.45, 0.45, 0.45
				end
			end
		end

		if count > 0 and o.stage ~= LAID and (o.stage ~= REACH or t > 0.4) then
			o.fix = (o.fix or Vector()) + off * (dt * 3.5 / count)
			local n = o.fix:Length()
			if n > 20 then o.fix = o.fix * (20 / n) end
		end

		-- the feet walk up the wall, one knee comes over the edge, then the other
		for i, side in ipairs({ "R", "L" }) do
			local m = i == 1 and 1 or -1
			local hip = pos["th" .. side]
			if hip then
				local a = now * 6.5 + o.seed + i * pi
				local step = 0.5 + 0.5 * sin(a)
				local knee = Smooth((b - (side == o.held and 0.42 or 0.18)) / 0.35)
				local ankle = hip - pup * (body.leg * Lerp(knee, 0.93 - 0.24 * step * (1 - b), 0.6)) + left:Cross(pup) * (body.leg * Lerp(knee, 0.1 + 0.2 * step * (1 - b), 0.12)) + right * (m * Lerp(knee, 2, 9))
				-- never inside the wall
				if ankle.z < lip.z + 2 then
					local d = (ankle - lip):Dot(o.n)
					if d < 3 then ankle = ankle + o.n * (3 - d) end
				end
				BD.Leg(body, ang, side, hip, ankle, (left:Cross(pup) + right * (m * 0.6 * knee)):GetNormalized(), left)
				k["th" .. side], k["ca" .. side], k["ft" .. side] = 0.4, 0.4, 0.25
			end
		end

		if o.stage == LAID then
			local off = 1 - Smooth(t / 0.4)
			if off <= 0 then return "up" end
			for key, w in pairs(k) do k[key] = w * off end
			for _, side in ipairs({ "R", "L" }) do k["up" .. side], k["fo" .. side], k["ha" .. side] = nil, nil, nil end
		end
		BD.Follow(body, root, ang, k, dt, STEER)

		if o.stage == REACH then
			local far = (lip - o.n * STAND - h:GetPos()):Length2D()
			if t > 0.45 and far < 7 and worst < 10 or t > 0.95 and far < 12 and worst < 17 then
				h:EmitSound("physics/body/body_medium_impact_soft" .. random(1, 7) .. ".wav", 62, random(110, 122), 0.6)
				Go(o, PULL)
			elseif t > 2 then return "missed" end
			return
		end
		-- pulled out of the hands by something in the way
		if o.stage ~= LAID then
			o.over = worst > 24 and o.over + dt or 0
			if o.over > 0.3 then return "slipped" end
		end
		if o.stage == PULL then
			if W.heave and not o.second and t > 0.95 then
				o.second = true
				h:EmitSound("player/clothes_generic_foley_0" .. random(1, 5) .. ".wav", 62, 92)
			end
			if t >= W.len then
				rag:EmitSound("physics/body/body_medium_scrape_smooth_loop1.wav", 58, 105, 0.45)
				o.scrape = true
				Go(o, BACK)
			end
		elseif o.stage == BACK then
			if b >= 0.98 or t > 2.6 then Go(o, LAID) end
		end
	end

	hook.Add("Think", "hg_help_up", function()
		if next(going) == nil then return end
		local now, dt = CurTime(), min(FrameTime(), 0.05)
		if dt <= 0 then return end
		for _, o in pairs(going) do
			local ok, why = pcall(Step, o, now, dt)
			if not ok and now > (HU.said or 0) then HU.said = now + 20 ErrorNoHalt("[hg_help_up] " .. tostring(why) .. "\n") end
			if o.scrape and (o.stage == LAID or o.stage == HU.GRIP and CurTime() - o.at > 0.1 or not ok or why) and IsValid(o.rag) then
				o.scrape = nil
				o.rag:StopSound("physics/body/body_medium_scrape_smooth_loop1.wav")
			end
			if not ok or why then HU.Stop(o, ok and why or "error") end
		end
	end)

	hook.Add("KeyPress", "hg_help_up", function(ply, key)
		if key ~= IN_USE then return end
		if ply.hgHelp then HU.Betray(ply, Go) return end
		local who = ply:GetNWEntity("hgHelpWho")
		if IsValid(who) and who:IsPlayer() then HU.Start(ply, who) end
	end)
	hook.Add("PlayerUse", "hg_help_up", function(ply)
		if ply.hgHelp or IsValid(ply:GetNWEntity("hgHelpWho")) then return false end
	end)
	hook.Add("CanControlFake", "hg_help_up", function(_, rag) if IsValid(rag) and rag.hgHelped then return false end end)
	hook.Add("Should Fake Up", "hg_help_up", function(ply) if ply.hgHelp then return false end end)
	-- a proper hit and the hands open
	hook.Add("HomigradDamage", "hg_help_up", function(victim, dmgInfo)
		if next(going) == nil or not IsValid(victim) then return end
		local ply = victim:IsPlayer() and victim or hg.RagdollOwner(victim)
		local o = IsValid(ply) and ply.hgHelp
		if not o then return end
		local dmg = hg.RawHitDamage and hg.RawHitDamage(dmgInfo) or dmgInfo:GetDamage()
		o.hurt = (o.hurt or 0) + dmg
		if o.hurt > 22 then HU.Stop(o, "hit") end
	end)
	local function Leave(ply) if ply.hgHelp then HU.Stop(ply.hgHelp, "gone") end end
	hook.Add("PlayerDeath", "hg_help_up", Leave)
	hook.Add("PlayerDisconnected", "hg_help_up", Leave)
	hook.Add("PostCleanupMap", "hg_help_up", function() for _, o in pairs(going) do HU.Stop(o, "gone") end end)

	concommand.Add("help_up_test", function(ply, _, args)
		if IsValid(ply) and not ply:IsAdmin() then return end
		local w = tonumber(args[1] or "")
		HU.force = w and WAYS[w] and w or nil
	end)
	return
end

---------------------------------------------------------------------------
-- client
---------------------------------------------------------------------------
local H
local B = "ValveBiped.Bip01_"

net.Receive("hg_help_up", function()
	local helper, stage = net.ReadEntity(), net.ReadUInt(3)
	if stage == REACH then
		local o = { helper = helper, victim = net.ReadEntity(), way = net.ReadUInt(3), main = net.ReadBool() and "R" or "L", lip = net.ReadVector(), n = net.ReadNormal(), back = net.ReadUInt(7), stage = REACH, at = CurTime(), born = CurTime(), w = 0 }
		if IsValid(helper) and WAYS[o.way] then helper.hgHelp = o end
		return
	end
	local o = IsValid(helper) and helper.hgHelp
	if not o then return end
	if stage == 0 then
		-- (the hands come back by themselves)
		o.gone = CurTime()
		helper.hgHelp, helper.hgHelpOut = nil, o
	else
		o.stage, o.at = stage, CurTime()
	end
end)

local function Now(ply)
	local o = ply.hgHelp
	if o then
		if CurTime() - o.born > 9 then ply.hgHelp = nil return end -- (the end of it never arrived)
		return o, 1
	end
	o = ply.hgHelpOut
	if not o then return end
	local w = 1 - Smooth((CurTime() - o.gone) / 0.35)
	if w <= 0 then ply.hgHelpOut = nil return end
	return o, w
end

local function Phase(o)
	local t = CurTime() - o.at
	local u = o.stage == REACH and 0 or o.stage == PULL and HU.Haul(o.way, t) or 1
	return t, u
end

-- lean, drop for hg.BodyDip (cl_item_hands.lua): down to them, then the weight goes back
function HU.Body(ply)
	local o, w = Now(ply)
	if not o then return end
	local t, u = Phase(o)
	local lean, drop
	if o.stage == HU.BETRAY then
		local twist, roll, across, nod, foot
		lean, drop, twist, roll, across, nod, foot = HU.BetrayBody(t)
		-- (out of what they were bent into)
		o.need = math.Approach(o.need or 0, 0, FrameTime() * 24)
		return (lean + o.need) * w, drop * w, twist * w, roll * w, across * w, nod * w, w, foot * w
	end
	if WAYS[o.way].lift then
		local twist, roll, across, nod, foot
		lean, drop, twist, roll, across, nod, foot = HU.LiftBody(o)
		local dt = min(FrameTime(), 0.05)
		local far = o.stage ~= LAID and o.gap or -8
		-- (below the arms: further down; above them: up)
		o.need = clamp((o.need or 0) + clamp(far, -14, 14) * dt * 7, -12, 12)
		if abs(far) < 0.5 or far < 0 and o.need > 0 then o.need = math.Approach(o.need, 0, dt * 8) end
		lean, drop = min(lean + o.need * 1.7, 66), max(drop + o.need * 0.45, 0)
		o.lw = Lerp(1 - math.exp(-FrameTime() * 14), o.lw or 0, 1)
		local k = w * o.lw
		return lean * k, drop * k, twist * k, roll * k, across * k, nod * k, k, foot * k
	end
	if o.stage == REACH then
		local k = Smooth(t / 0.4)
		lean, drop = 44 * k, 6 * k
	elseif o.stage == PULL then
		lean, drop = Lerp(u, 44, -15), Lerp(u, 6, 7)
		-- into every go
		if WAYS[o.way].heave then lean = lean - 9 * (sin(clamp(t / 0.55, 0, 1) * pi) + sin(clamp((t - 0.95) / 0.7, 0, 1) * pi)) end
	elseif o.stage == BACK then
		lean, drop = -13 + 18 * Smooth(t / 1.3) + 3 * sin(t * 9), 7
	else
		local k = 1 - Smooth(t / 0.4)
		lean, drop = 14 * k, 6 * k
	end
	-- down as far as it takes to have them by the hands
	local dt = min(FrameTime(), 0.05)
	local far = o.stage ~= LAID and o.gap or -8
	o.need = clamp((o.need or 0) + clamp(far, -5, 14) * dt * (far > 0 and 7 or 3), 0, 26)
	lean, drop = min(lean + o.need * 2, 48), drop + o.need * 0.8
	o.lw = Lerp(1 - math.exp(-FrameTime() * 12), o.lw or 0, 1)
	return lean * w * o.lw, drop * w * o.lw
end

local function Shut(ply, side, w, k) H.Fingers(ply, side, { Lerp(k, 6, -34), Lerp(k, -2, -46), Lerp(k, 0, -30), w = w, thumb = Angle(0, -14 * (1 - k), 0) }) end

local function Put(ply, wpn, fr, side, palm, fingers, normal, w, shut)
	normal = normal - fingers * normal:Dot(fingers)
	if normal:LengthSqr() < 0.01 then normal = -fr.right end
	normal:Normalize()
	local ang = H.PalmAngle(fingers, normal)
	ply[side == "R" and "lerp_rh" or "lerp_lh"] = 1
	local wrist = H.Reach(fr, side, H.WristFor(palm, ang), 23.4)
	local pole = H.ElbowFor(fr, side, wrist, ang)
	ang = H.Bend((wrist - H.Elbow(ply, fr[side], pole, wrist)):GetNormalized(), ang)
	H.Pole(ply, side, pole, w)
	H.Place(ply, wpn, side, wrist, ang, w)
	Shut(ply, side, w, shut)
end

-- the hands of the one above, on the arms that are really there (cl_tpik.lua)
function HU.Hands(ply, ent, wpn)
	local o, w = Now(ply)
	if not o or ent ~= ply then return end
	H = H or hg.FracHands
	local fr = H and H.Frame(ply)
	local v = o.victim
	if not fr or not IsValid(v) then return end
	local body = v:GetNWEntity("FakeRagdoll")
	body = IsValid(body) and body or v
	local W = WAYS[o.way]
	if W.lift or o.stage == HU.BETRAY then return HU.LiftHands(ply, wpn, o, w) end
	local t, u = Phase(o)
	-- reached for it, holding it, let go of
	w = w * (o.stage == REACH and Smooth(t / 0.3) or 1)
	if o.stage == LAID then w = w * (1 - Smooth((t - 0.1) / 0.35)) end
	if w <= 0.01 then return end
	local shut = o.stage == REACH and Smooth((t - 0.38) / 0.12) or o.stage == LAID and 1 - Smooth(t / 0.15) or 1

	local function Take(side, vside, up, sw, across)
		if not (side == "R" and hg.CanUseRightHand or hg.CanUseLeftHand)(ply) then return end
		local s = side == "R" and 1 or -1
		local hm, fm = H.BoneMat(body, B .. vside .. "_Hand"), H.BoneMat(body, B .. vside .. "_Forearm")
		if not hm or not fm then return end
		local wrist = hm:GetTranslation()
		if up == 0 then o.gap = fr[side] and fr[side]:Distance(wrist) - 22 or 0 end
		local arm = fm:GetTranslation() - wrist
		if arm:LengthSqr() < 1 then return end
		arm:Normalize()
		local normal = -fr.right * (s * 0.85) + (across and fr.fwd * -0.5 or -fr.up * 0.2)
		normal = normal - arm * normal:Dot(arm)
		normal:Normalize()
		-- from above the hand comes down onto it
		local open = 1 - shut
		local at = wrist + arm * (1.2 + up) - normal * (1.7 + 2 * open) + fr.up * (3 * open)
		Put(ply, wpn, fr, side, at, (arm + (fr.fwd * 0.35 - fr.up * 0.2) * open):GetNormalized(), normal, sw, shut)
	end

	local held = o.main == "R" and "L" or "R"
	if W.both then
		Take("R", "L", 0, w)
		Take("L", "R", 0, w)
		return
	end
	Take(o.main, held, 0, w)
	local other, s = held, held == "R" and 1 or -1
	if W.second == "arm" then
		Take(other, held, 5.5, w, true)
		return
	end
	-- the other one: leans on the knee, then it is needed as well
	local go = o.stage == REACH and 0 or o.stage == PULL and Smooth((u - 0.3) / 0.35) or 1
	if go < 1 then
		local knee = H.BoneMat(ply, B .. other .. "_Calf")
		if knee and (other == "R" and hg.CanUseRightHand or hg.CanUseLeftHand)(ply) then
			Put(ply, wpn, fr, other, knee:GetTranslation() + fr.up * 2.6 - fr.fwd * 1, (fr.fwd * 0.7 - fr.right * (0.5 * s) - fr.up * 0.4):GetNormalized(), (-fr.up - fr.fwd * 0.3):GetNormalized(), w * (1 - go), 0.35)
		end
	end
	if go <= 0 then return end
	if W.second == "collar" then
		local m = H.BoneMat(body, B .. "Neck1")
		local sm = H.BoneMat(body, B .. "Spine2")
		if m and sm and (other == "R" and hg.CanUseRightHand or hg.CanUseLeftHand)(ply) then
			-- the cloth between the shoulder blades: X up the back, -Y out of it
			local a = sm:GetAngles()
			local rear = a:Right()
			local at = m:GetTranslation() + rear * 3.4 - a:Forward() * 2.5
			local fingers = (at - fr[other]):GetNormalized()
			Put(ply, wpn, fr, other, at, fingers, (-rear + fingers * 0.2):GetNormalized(), w * go, max(shut * Smooth((go - 0.6) / 0.4), 0.15))
			return
		end
	end
	Take(other, held, 5.5, w * go, true)
end

-- the eyes go to them while the hands do
hook.Add("CreateMove", "hg_help_up", function(cmd)
	local ply = LocalPlayer()
	local o = IsValid(ply) and Of(ply)
	if not o or not IsValid(o.victim) then return end
	local k = o.stage == REACH and 7 or o.stage == PULL and 3.5 or o.stage == BACK and 2 or (WAYS[o.way].lift or o.stage == HU.BETRAY) and 1 or 0
	if k == 0 then return end
	local body = o.victim:GetNWEntity("FakeRagdoll")
	body = IsValid(body) and body or o.victim
	local b = body:LookupBone(B .. "Head1")
	local pos = b and body:GetBonePosition(b) or body:WorldSpaceCenter()
	local a, want = cmd:GetViewAngles(), (pos - ply:EyePos()):Angle()
	want.p = clamp(math.NormalizeAngle(want.p), -20, 66)
	want.y = (o.n + (pos - ply:EyePos()):GetNormalized() * 0.4):Angle().y
	if WAYS[o.way].lift then
		want.y = o.n:Angle().y
		want.p = HU.LiftLook(o) or want.p
		k = o.stage == REACH and 7 or 4.5
	end
	if o.stage == HU.BETRAY then want.y, want.p, k = o.n:Angle().y, HU.BetrayLook(CurTime() - o.at), 13 end
	k = 1 - math.exp(-RealFrameTime() * k)
	a.p, a.y = math.ApproachAngle(a.p, want.p, abs(math.AngleDifference(want.p, a.p)) * k), math.ApproachAngle(a.y, want.y, abs(math.AngleDifference(want.y, a.y)) * k)
	cmd:SetViewAngles(a)
end)

local shown, name = 0, ""
hook.Add("HUDPaint", "hg_help_up", function()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local who = ply:GetNWEntity("hgHelpWho")
	local mine = Of(ply)
	local turn = mine and ply:Alive() and HU.CanBetray(mine)
	local on = (turn or IsValid(who) and who:IsPlayer() and ply:Alive() and not ply.hgHelp) and hg.Tip("people")
	shown = math.Approach(shown, on and 1 or 0, RealFrameTime() * 6)
	if shown <= 0 then return end
	local K = hg.Kit
	if not K then return end
	local U, y = K.U, ScrH() * 0.64
	local a = 1 - (1 - shown) ^ 3
	y = y + U(10) * (1 - a)
	if on then name = turn and "BETRAY" or "HELP UP" end
	local text = K.Say and K.Say("helpup" .. (turn and "b" or on and who:EntIndex() or 0), name) or name
	surface.SetFont("FracPull")
	local tw = surface.GetTextSize(name)
	local x = ScrW() / 2 - (U(44) + tw) / 2
	K.Key(x, y - U(15), "E", 255 * a, on and input.IsKeyDown(KEY_E) or false)
	draw.SimpleText(text, "FracPull", x + U(44) + 1, y + 1, Color(0, 0, 0, 190 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	draw.SimpleText(text, "FracPull", x + U(44), y, Color(255, 255, 255, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end)
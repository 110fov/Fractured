-- sv_events.lua
-- Random events for "Homicide Fractured", same anatomy as homicide_fear's
-- events. Registered into the mode with MODE:AddEvent and started per player
-- from sv_fractured.lua's event timer.

local MODE = MODE

-- Line of sight check, self-contained so the events do not depend on
-- helpers that live outside this addon.
local function FracVisible(ply, pos, fig)
	local tr = util.TraceLine({
		start = ply:EyePos(),
		endpos = pos,
		filter = {ply, fig},
		mask = MASK_VISIBLE,
	})

	return tr.Fraction > 0.95
end

-- A position behind or to the side of the player, with some slack on the
-- distance so figures do not always spawn at the same range.
local function FracGetBehindPos(ply, minDist, maxDist)
	local pos = ply:GetPos() + vector_up * 32
	local ang = ply:EyeAngles()
	ang.pitch = 0

	local return_pos = util.TraceHull({
		start = pos,
		endpos = pos - ang:Forward() * maxDist,
		filter = ply,
		maxs = Vector(32, 32, 32),
		mins = -Vector(32, 32, 32),
	}).HitPos

	return_pos = util.TraceLine({
		start = return_pos,
		endpos = return_pos - vector_up * 300,
	}).HitPos

	local dist = return_pos:Distance(pos)

	if dist < maxDist and dist > minDist then return return_pos end

	return false
end

--\\ scary_black_guy - the killer himself, standing where you are not looking

local PANIC_THOUGHTS = {
	"He was right there. HE WAS RIGHT THERE.",
	"Why am I not dead? Why am I not dead.",
	"Run. Hide. Do something. DO SOMETHING.",
	"I can't breathe. I can't breathe.",
	"It's still here. I can feel it watching me.",
}

local EVENT = {}
EVENT.Name = "scary_black_guy"
EVENT.Chance = 0.08

function EVENT:StartScare( ply )
	local pos = FracGetBehindPos(ply, 5, 850)
	if not pos then return false, "failed" end

	self.Ent = ents.Create("ent_zc_anim")
	if not IsValid(self.Ent) then return false, "ent_zc_anim missing" end

	self.Ent:SetPos(pos)
	self.Ent:SetModel("models/Humans/Group01/male_06.mdl")
	self.Ent:SetMaterial("models/debug/debugwhite")
	self.Ent:SetColor(color_black)

	local ang = ply:EyeAngles()
	ang.pitch = 0
	ang.roll = 0
	self.Ent:SetAngles(ang)
	self.Ent:Spawn()
	self.Ent:SetWhiteListToSee(true)
	self.Ent:SetNetVar("CanSeeUserID", {[ply:UserID()] = true})

	-- Only the target ever receives this entity, so nobody else sees him.
	for _, other in player.Iterator() do
		self.Ent:SetPreventTransmit(other, other ~= ply)
	end

	self.Ent:ResetSequence(126)

	local EndIndex = self.Ent:EntIndex()
	timer.Simple(1, function()
		if not IsValid(ply) or not ply:Alive() then return end
		ply:SendLua("Entity(" .. EndIndex .. "):EmitSound(\"cry1.wav\")")
	end)

	self.Started = CurTime()

	return true
end

--126 idle
--13 attack

function EVENT:Think( ply )
	if !ply:Alive() then MODE:StopEvent(ply:UserID()) self:StopScare() return end
	if !IsValid(self.Ent) then MODE:StopEvent(ply:UserID()) return end
	if self.Started + 60 < CurTime() then MODE:StopEvent(ply:UserID()) self:StopScare() return end

	local pos = self.Ent:GetPos() + vector_up * 32
	if IsLookingAt(ply, pos, 0.75) and FracVisible(ply, pos, self.Ent) then
		self.LookinTime = self.LookinTime or CurTime() + 1

		if self.LookinTime < CurTime() then
			self:Run(ply)
		end
	end
end

function EVENT:IsActive( ply )
	return IsValid(self.Ent) and IsValid(ply) and ply:Alive()
end

-- The attack itself: on fractured he doesn't kill you -- he rushes past and
-- leaves you dazed and panicked, then he's gone.
function EVENT:FracturedAttack( ply )
	if self.Attacked then return end
	self.Attacked = true

	-- The same directional screen flash + dazed blinking brain damage uses:
	-- a blinding flash right where he was standing.
	local pos = IsValid(self.Ent) and self.Ent:GetPos() + vector_up * 40 or ply:EyePos()

	net.Start("headtrauma_flash")
		net.WriteVector(pos)
		net.WriteFloat(1)
		net.WriteInt(3000, 20)
	net.Send(ply)

	-- Follow-up flashes keep the daze going for several seconds.
	for _, delay in ipairs({1.6, 3.4, 5.8}) do
		timer.Simple(delay, function()
			if not IsValid(ply) or not ply:Alive() then return end

			net.Start("headtrauma_flash")
				net.WriteVector(ply:EyePos() + Vector(math.Rand(-160, 160), math.Rand(-160, 160), math.Rand(-160, 160)))
				net.WriteFloat(0.8)
				net.WriteInt(2400, 20)
			net.Send(ply)
		end)
	end

	-- Panic hits the body: shock, pain and fear spike.
	local org = ply.organism
	if org then
		org.painadd = (org.painadd or 0) + 40
		org.shock = math.min((org.shock or 0) + 60, 100)
		org.fearadd = (org.fearadd or 0) + 3
	end

	-- The panic pours out as contextual thoughts.
	for delay, text in ipairs(PANIC_THOUGHTS) do
		timer.Simple((delay - 1) * 2.2, function()
			if not IsValid(ply) or not ply:Alive() then return end
			hg.FracThought(ply, text)
		end)
	end
end

function EVENT:Run( ply )
	local entpos = self.Ent:GetPos()
	local vec = LerpVector(15 * FrameTime(), entpos, ply:GetPos())
	self.Ent:SetPos(vec)

	if !self.ScareSoundSend then
		self.ScareSoundSend = true
		self.Ent:ResetSequence(13)
		ply:SendLua("surface.PlaySound(\"lurker_scream.wav\")")
	end

	if vec:Distance(ply:GetPos()) < 50 then
		self:FracturedAttack(ply)

		timer.Simple(0.6, function()
			if IsValid(ply) then
				ply:SendLua("RunConsoleCommand(\"stopsound\")")
			end
		end)

		self.Ent:Remove()
	end
end

function EVENT:StopScare( ply )
	if IsValid(self.Ent) then
		self.Ent:Remove()
	end
end

MODE:AddEvent(EVENT)

--\\ hallucination - a fake player that is never actually there. Only the
-- player hallucinating can see it, it stands around, you can hear it walk and
-- it fades away when you look at it for too long. Harmless.

local VANISH_THOUGHTS = {
	"It wasn't real. It was never real.",
	"There's nobody there. There was nobody there.",
	"My eyes are lying to me.",
	"Did I imagine that?",
}

local EVENT = {}
EVENT.Name = "hallucination"
EVENT.Chance = 0.25

function EVENT:StartScare( ply )
	local pos = FracGetBehindPos(ply, 350, 1100)
	if not pos then return false, "failed" end

	self.Ent = ents.Create("ent_zc_anim")
	if not IsValid(self.Ent) then return false, "ent_zc_anim missing" end

	self.Ent:SetPos(pos)
	self.Ent:SetModel("models/Humans/Group01/male_0" .. math.random(3, 8) .. ".mdl")

	-- A fake PLAYER, not a black figure: normal colours so it reads as
	-- somebody who really is standing there. RENDERMODE_TRANSALPHA lets it
	-- fade away instead of popping out of existence.
	self.Ent:SetRenderMode(RENDERMODE_TRANSALPHA)
	self.Ent:SetColor(Color(255, 255, 255, 255))

	-- Unlike the killer, the hallucination stares straight at you.
	local ang = (ply:GetPos() - pos):Angle()
	ang.pitch = 0
	ang.roll = 0
	self.Ent:SetAngles(ang)
	self.Ent:Spawn()
	self.Ent:SetWhiteListToSee(true)
	self.Ent:SetNetVar("CanSeeUserID", {[ply:UserID()] = true})

	-- Only the hallucinating player ever receives this entity, so nobody
	-- else can see it.
	for _, other in player.Iterator() do
		self.Ent:SetPreventTransmit(other, other ~= ply)
	end

	self.Ent:ResetSequence(126)

	self.Started = CurTime()

	-- Stress hallucinations stick around longer than they used to.
	self.Expire = CurTime() + math.Rand(40, 90)

	-- Fake footsteps from where it stands, so you can hear "somebody".
	self.FootstepTime = CurTime() + math.Rand(2, 5)

	-- Screen flashes, the same pathway head trauma uses.
	self.FlashTime = CurTime() + math.Rand(6, 14)

	return true
end

-- Stress hallucinations flash on the screen like brain damage does.
function EVENT:FlashScreen( ply )
	local dir = Angle(0, math.random(0, 359), 0):Forward()
	local pos = ply:EyePos() + dir * math.Rand(120, 400) + vector_up * math.Rand(-40, 60)

	net.Start("headtrauma_flash")
		net.WriteVector(pos)
		net.WriteFloat(math.Rand(0.4, 0.9))
		net.WriteInt(math.random(1600, 2600), 20)
	net.Send(ply)
end

-- It doesn't pop out of existence: it fades away.
function EVENT:FadeAway( ply )
	if self.Fading then return end
	self.Fading = true

	local ent = self.Ent
	if not IsValid(ent) then
		MODE:StopEvent(ply:UserID())
		return
	end

	sound.Play("ambient/creatures/town_muffled_cry1.wav", ent:GetPos(), 75, 100, 0.9)

	local steps = 10
	for i = 1, steps do
		local alpha = 255 - math.ceil(255 * i / steps)

		timer.Simple(i * 0.15, function()
			if not IsValid(ent) then return end

			ent:SetColor(Color(255, 255, 255, alpha))

			if i >= steps then
				ent:Remove()
			end
		end)
	end

	hg.FracThought(ply, table.Random(VANISH_THOUGHTS))

	timer.Simple(steps * 0.15 + 0.1, function()
		MODE:StopEvent(ply:UserID())
	end)
end

function EVENT:Think( ply )
	if !ply:Alive() then MODE:StopEvent(ply:UserID()) self:StopScare() return end
	if !IsValid(self.Ent) then MODE:StopEvent(ply:UserID()) return end

	-- It slips away on its own if you never notice it.
	if self.Expire < CurTime() then
		self:FadeAway(ply)
		return
	end

	-- Fake footsteps from where it stands.
	if self.FootstepTime < CurTime() then
		self.FootstepTime = CurTime() + math.Rand(1.2, 3)

		sound.Play("player/footsteps/concrete" .. math.random(4) .. ".wav", self.Ent:GetPos() + vector_up * 4, 70, math.random(90, 110), 0.8)
	end

	-- Stress hallucinations flash on the screen like head trauma does.
	if self.FlashTime < CurTime() then
		self.FlashTime = CurTime() + math.Rand(6, 14)
		self:FlashScreen(ply)
	end

	local pos = self.Ent:GetPos() + vector_up * 32
	if IsLookingAt(ply, pos, 0.75) and FracVisible(ply, pos, self.Ent) then
		self.LookinTime = self.LookinTime or CurTime() + math.Rand(0.8, 1.6)

		if self.LookinTime < CurTime() then
			self:Run(ply)
		end
	end
end

function EVENT:IsActive( ply )
	return IsValid(self.Ent) and IsValid(ply) and ply:Alive()
end

function EVENT:Run( ply )
	-- It was never there.
	self:FadeAway(ply)
end

function EVENT:StopScare( ply )
	if IsValid(self.Ent) then
		self.Ent:Remove()
	end
end

MODE:AddEvent(EVENT)

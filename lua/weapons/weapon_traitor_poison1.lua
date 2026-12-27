if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_bandage_sh"
SWEP.PrintName = "Tetrodotoxin syringe"
SWEP.Instructions = "LMB behind somebody: a hand on the shoulder and the needle into the back of the neck. RMB: throw it like a dart. They stagger for ten seconds, go down in convulsions and stop breathing. Who lives through that never walks again."
SWEP.Category = "ZCity Other"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.Primary.Automatic = false
SWEP.HoldType = "slam"
SWEP.ViewModel = ""
SWEP.WorldModel = "models/weapons/w_models/w_jyringe_proj.mdl"
SWEP.Model = "models/weapons/w_models/w_jyringe_proj.mdl"
SWEP.Slot = 3
SWEP.SlotPos = 4
SWEP.WorkWithFake = false
SWEP.showstats = false
SWEP.DeploySnd = ""
SWEP.HolsterSnd = ""
SWEP.ShouldDeleteOnFullUse = false
SWEP.offsetVec = Vector(5, -1.5, -0.6)
SWEP.offsetAng = Angle(0, 0, 0)
SWEP.ModelScale = 0.5
SWEP.modeNames = { [1] = "tetrodotoxin" }
SWEP.modeValuesdef = { [1] = { 1, true } }
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/wep_jack_hmcd_poisonneedle")
	SWEP.IconOverride = "vgui/wep_jack_hmcd_poisonneedle"
	SWEP.BounceWeaponIcon = false
end

local LEN, HIT, OUT, TOSS, GO = 1.75, 0.5, 1.2, 0.55, 0.3 -- the stab, when it is in, when it comes out; the throw, when it leaves
local REACH = 74
local NECK, SHOULDER = "ValveBiped.Bip01_Neck1", "ValveBiped.Bip01_L_UpperArm"

function SWEP:Animation() end
function SWEP:Reload() end
function SWEP:Heal() end
function SWEP:InitializeAdd() self:SetHold(self.HoldType) self.modeValues = { [1] = 1 } end
function SWEP:SetupDataTablesAdd()
	self:NetworkVar("Float", 1, "StabAt")
	self:NetworkVar("Float", 2, "TossAt")
	self:NetworkVar("Entity", 1, "Victim")
end

-- somebody within reach who has their back turned
function SWEP:Target()
	local ply = self:GetOwner()
	local tr = hg.eyeTrace(ply)
	local ent = tr and tr.Entity
	if not IsValid(ent) or not (ent:IsPlayer() or ent:IsRagdoll()) then return nil, false end
	local body = ent:IsPlayer() and ent or hg.RagdollOwner and hg.RagdollOwner(ent)
	if not IsValid(body) or not body:IsPlayer() or not body:Alive() or tr.HitPos:Distance(ply:GetShootPos()) > REACH then return nil, true end
	if ent:IsPlayer() then
		local d = ent:GetPos() - ply:GetPos()
		d.z = 0
		if d:GetNormalized():Dot(Angle(0, ent:EyeAngles().y, 0):Forward()) < 0.35 then return nil, true end
	end
	return body, true
end

local function Busy(self)
	local now = CurTime()
	return self:GetStabAt() > 0 and now - self:GetStabAt() < LEN or self:GetTossAt() > 0
end

function SWEP:PrimaryAttack()
	if Busy(self) then return end
	local ply = self:GetOwner()
	if CLIENT or not hg.CanUseRightHand(ply) then return end
	local who = self:Target()
	if not who then return end
	self:SetVictim(who)
	self:SetStabAt(CurTime())
	ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 48, 110)
end

function SWEP:SecondaryAttack()
	if Busy(self) then return end
	local ply = self:GetOwner()
	if CLIENT or not hg.CanUseRightHand(ply) then return end
	self:SetTossAt(CurTime())
	ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 45, 120)
end

-- the one who has it in the neck stands still for it, and so does the other
hook.Add("SetupMove", "hg_ttx", function(ply, mv)
	local w = ply:GetActiveWeapon()
	if IsValid(w) and w:GetClass() == "weapon_traitor_poison1" and w.GetStabAt and w:GetStabAt() > 0 and CurTime() - w:GetStabAt() < OUT then mv:SetMaxClientSpeed(mv:GetMaxClientSpeed() * 0.4) end
	if ply:GetNWFloat("hgPricked", 0) > CurTime() then mv:SetMaxClientSpeed(mv:GetMaxClientSpeed() * 0.25) end
end)

if SERVER then
	local function Female(ply) return ThatPlyIsFemale and ThatPlyIsFemale(ply) end
	function hg.Tetrodotoxin(ply, by)
		local org = IsValid(ply) and ply.organism
		if not org or org.godmode or org.poison1 then return false end
		org.poison1 = CurTime()
		org.painadd = (org.painadd or 0) + 8
		org.hgTTXBy = by
		ply:Notify("Something just went into the back of my neck.", true, "poison1", 3)
		return true
	end

	function SWEP:Think()
		self:SetHold(self.HoldType)
		local ply, now = self:GetOwner(), CurTime()
		self:NextThink(now)
		if not IsValid(ply) or not ply:IsPlayer() then return true end
		local at, toss = self:GetStabAt(), self:GetTossAt()
		if at > 0 then
			local t, v = now - at, self:GetVictim()
			local body = IsValid(v) and hg.GetCurrentCharacter(v)
			if not self.done and (not IsValid(body) or not v:Alive() or body:GetPos():Distance(ply:GetPos()) > REACH + 40) or not ply:Alive() or ply.organism and ply.organism.otrub then self:SetStabAt(0) return true end
			if t < OUT and body == v then
				v:SetNWFloat("hgPricked", now + 0.2)
				-- close enough for the hand on the shoulder
				local d = v:GetPos() - ply:GetPos()
				d.z = 0
				local gap = d:Length() - 27
				if math.abs(gap) > 2 and ply:IsOnGround() then ply:SetVelocity(d:GetNormalized() * math.Clamp(gap * 7, -110, 110) * FrameTime() * 10) end
			end
			if t >= HIT and not self.done then
				self.done = true
				self:EmitSound("snd_jack_hmcd_needleprick.wav", 42)
				v:ViewPunch(Angle(7, math.Rand(-3, 3), 0))
				v:EmitSound(Female(v) and "vo/npc/female01/pain0" .. math.random(9) .. ".wav" or "vo/npc/male01/pain0" .. math.random(9) .. ".wav", 58, 100, 0.6)
				hg.Tetrodotoxin(v, ply)
			end
			if t >= LEN and self.done then
				self:Remove()
				ply:SelectWeapon("weapon_hands_sh")
			end
		elseif toss > 0 and now - toss >= GO then
			local ent = ents.Create("ent_throwable")
			if IsValid(ent) then
				local dir = ply:GetAimVector()
				ent.WorldModel = self.Model
				ent:SetPos(select(1, hg.eye(ply, 60, hg.GetCurrentCharacter(ply))) + dir * 6)
				ent:SetAngles(dir:Angle())
				ent.PointFirst, ent.mass, ent.MaxSpeed, ent.dragcoef, ent.knockback = true, 0.3, 1500, 0.02, 30
				ent:Spawn()
				ent.wep, ent.owner, ent.localshit, ent.damage = "weapon_traitor_poison1", ply, Vector(0, 0, 0), 3
				ent.AttackHitFlesh, ent.AttackHit, ent.dont_account_for_placement = "snd_jack_hmcd_needleprick.wav", "physics/glass/glass_bottle_impact_hard1.wav", true
				ent:SetModelScale(0.5)
				ent:AddCallback("PhysicsCollide", function(e, data)
					local hit = data.HitEntity
					local who = IsValid(hit) and (hit:IsPlayer() and hit or hit:IsRagdoll() and hg.RagdollOwner(hit))
					if e.ttx or not IsValid(who) or not who:IsPlayer() or not who:Alive() or data.Speed < 250 then return end
					e.ttx = true
					timer.Simple(0, function() hg.Tetrodotoxin(who, ply) if IsValid(e) then e:Remove() end end)
				end)
				local phys = ent:GetPhysicsObject()
				if IsValid(phys) then phys:SetVelocity(dir * 1500 + vector_up * 40) if ent.UpdatePointFirst then ent:UpdatePointFirst() end end
			end
			ply:EmitSound("weapons/knife/knife_slash1.wav", 45, 130, 0.5)
			self:Remove()
			ply:SelectWeapon("weapon_hands_sh")
		end
		return true
	end

	hook.Add("Org Clear", "RemovePoison1", function(org)
		org.poison1, org.poison1notificate, org.hgTTXStep, org.hgTTXBy = nil, nil, nil, nil
	end)

	-- ten seconds of legs that belong to somebody else, then the floor, the fit and no more air
	local FEEL = { "My lips are numb.", "I can't feel my fingers.", "Why won't my legs do what I tell them?", "My tongue... it's so thick." }
	hook.Add("Org Think", "poison1", function(ply, org, dt)
		if not org.poison1 or not ply:IsPlayer() or not ply:Alive() then return end
		local now = CurTime()
		local t, step = now - org.poison1, org.hgTTXStep or 0
		if t < 11 then
			local k = math.Clamp(t / 6, 0.15, 1)
			ply:SetNWFloat("hgDrunkFade", 1)
			ply:SetNWFloat("hgDrunkK", k * 1.25)
			ply:SetNWFloat("hgDrunkTill", now + 2)
			org.slur = math.max(org.slur or 0, k)
			org.disorientation = math.max(org.disorientation or 0, k * 3)
			if t > 2 + step * 2.3 and step < 4 then org.hgTTXStep = step + 1 ply:Notify(FEEL[step + 1], true, "poison1", 2.4) end
			if t > 9.8 and not IsValid(ply.FakeRagdoll) and not ply:InVehicle() then hg.Fake(ply) end
			return
		end
		if step < 10 then
			org.hgTTXStep = 10
			if not IsValid(ply.FakeRagdoll) and not ply:InVehicle() then hg.Fake(ply) end
			if hg.StartSeizure then hg.StartSeizure(ply, math.Rand(12, 16)) end
			if hg.Foam and hg.Foam.Start then hg.Foam.Start(ply, 14, 0.5) end
			ply:EmitSound(Female(ply) and "vo/npc/female01/moan0" .. math.random(5) .. ".wav" or "vo/npc/male01/moan0" .. math.random(5) .. ".wav")
			return
		end
		org.lightstun = math.max(org.lightstun or 0, now + 1.5)
		if t > 15 then org.brain = math.max(org.brain or 0, math.min((t - 15) * 0.02, 0.45)) end
		if t > 17 and step < 11 then org.hgTTXStep = 11 ply:Notify("I can't... breathe...", true, "poison1", 3) end
		-- (the muscles that breathe: somebody has to do it for them until it wears off)
		if t > 17 and t < 80 and org.o2 then org.o2.regen = 0 end
		if t > 24 and step < 12 then
			org.hgTTXStep = 12
			local list = hg.organism.input_list
			if list and list.spine3 and org.spine3 ~= 1 then pcall(list.spine3, org, 0, 1, DamageInfo()) end
			if list and list.spine2 and org.spine2 ~= 1 then pcall(list.spine2, org, 0, 1, DamageInfo()) end
		end
		if t > 80 then org.poison1 = nil end
	end)
	return
end

function SWEP:Think() self:SetHold(self.HoldType) end

function SWEP:DrawHUD()
	if GetViewEntity() ~= LocalPlayer() or LocalPlayer():InVehicle() or not hg.PoisonLook or Busy(self) then return end
	local who, near = self:Target()
	local ent = who and hg.GetCurrentCharacter(who)
	hg.PoisonLook(self, { ent = ent, tag = "Tetrodotoxin", verb = "Inject the neck", note = "Ten seconds later they are on the floor", idle = near and "From behind, into the neck" or nil })
end

local function BoneAt(ent, name)
	local b = IsValid(ent) and ent:LookupBone(name)
	local m = b and ent:GetBoneMatrix(b)
	return m and m:GetTranslation(), m
end

function SWEP:FracHold(ply, ent)
	if ent ~= ply then return end
	local H, I = hg.FracHands, hg.Inject and hg.Inject.Hands
	local fr = H.Frame(ply)
	if not fr then return end
	local E, now = H.Ease, CurTime()
	local st = self.hgT or { at = now, w = 0, c = { draw = 1, models = {} } }
	self.hgT = st
	local dt = math.Clamp(now - st.at, 0, 0.1)
	st.at, st.w = now, math.Approach(st.w, 1, dt / 0.35)
	local f, r, z, e = fr.fwd, fr.right, fr.up, ply:EyeAngles()
	local own = hg.InOwnEyes and hg.InOwnEyes(ply)
	local eye, look = own and EyePos() or ply:EyePos(), e:Forward()
	local tool = I and I.TOOLS and I.TOOLS.syringe
	local long = tool and (tool.tip - tool.fist) * tool.scale or 5
	-- low at the hip, needle down, half hidden behind the hand
	local grip = fr.mid + f * 10 + r * 7.5 - z * 10
	local u = (f * 0.55 - z * 0.75 - r * 0.15):GetNormalized()
	local p, body = 0, { lean = 0, twist = 0 }
	local t = self:GetStabAt() > 0 and now - self:GetStabAt() or 99
	local tt = self:GetTossAt() > 0 and now - self:GetTossAt() or 99
	st.side = nil
	if t < LEN then
		local vic = self:GetVictim()
		local vb = IsValid(vic) and hg.GetCurrentCharacter(vic)
		local neck, nm = BoneAt(vb, NECK)
		local sh = BoneAt(vb, SHOULDER)
		if neck then
			local vf = vb == vic and Angle(0, vic:EyeAngles().y, 0):Forward() or (neck - eye):GetNormalized()
			local nape = neck - vf * 2.4 + z * 1.2
			-- up over the shoulder, and in
			local high = nape - vf * 13 + z * 9 + r * 5
			local up, go, off = E(t / 0.34), E((t - 0.38) / (HIT - 0.38)), E((t - OUT) / 0.35)
			local way = LerpVector(go, (vf * 0.6 - z * 0.8), (vf * 0.86 - z * 0.42 - r * 0.28)):GetNormalized()
			local inn = nape - way * (long - 1.6 * go)
			local shake = t > HIT and t < OUT and VectorRand(-0.05, 0.05) or vector_origin
			local to = LerpVector(go, high, inn) + shake
			local k = up * (1 - off)
			grip, u = LerpVector(k, grip, to), LerpVector(k, u, way):GetNormalized()
			p = E((t - HIT - 0.12) / 0.45)
			body.lean, body.twist = 9 * k, (-14 * up + 26 * go) * (1 - off)
			-- the left one holds them where they are, by the shoulder
			if sh and hg.CanUseLeftHand(ply) then
				local w = E(t / 0.3) * (1 - E((t - OUT - 0.05) / 0.35))
				local la = H.PalmAngle((vf * 0.9 - z * 0.3 + r * 0.1):GetNormalized(), -z)
				ply.lerp_lh = 1
				H.ElbowOut(ply, fr, "L", 9, 8, 1)
				H.Place(ply, self, "L", H.Reach(fr, "L", H.WristFor(sh + z * 2.6 - vf * 1.5, la), 25), la, w)
				H.Fingers(ply, "L", { -18, -30, -24, w = w })
			end
		end
	elseif tt < TOSS then
		local back, go = E(tt / 0.2), E((tt - 0.2) / (GO - 0.2 + 0.08))
		local rear, front = eye - look * 2 + e:Right() * 8 + e:Up() * 1, eye + look * 22 + e:Right() * 4 - e:Up() * 2
		grip = LerpVector(go, LerpVector(back, grip, rear), front)
		u = LerpVector(back, u, look):GetNormalized()
		body.lean, body.twist = -6 * back + 16 * go, -22 * back + 38 * go
	end
	st.body = body
	local cup = -u
	local nose = -r
	nose = (nose - cup * nose:Dot(cup)):GetNormalized()
	if tt < TOSS then nose = -e:Right() cup = (e:Up() + look * 0.2):GetNormalized() nose = (nose - cup * nose:Dot(cup)):GetNormalized() end
	local ang = H.PalmAngle(nose:Cross(cup), nose)
	H.ElbowOut(ply, fr, "R", 10, 8, 2)
	H.Place(ply, self, "R", H.Reach(fr, "R", grip - ang:Forward() * 3.4 - ang:Right() * 1.2, 25), ang, E(st.w))
	H.Fingers(ply, "R", { -34, -52, -36, w = st.w })
	st.grip, st.u, st.n, st.p = grip, u, nose, p
end

function SWEP:FracBody()
	local b = self.hgT and self.hgT.body
	if b then return b.lean, b.twist, 0, 0, 0, 0 end
end

function SWEP:DrawWorldModel()
	if IsValid(self:GetOwner()) then return end
	self:SetModelScale(self.ModelScale)
	self:DrawModel()
end

function SWEP:OnRemove()
	if CLIENT and self.hgT and self.hgT.c then
		for _, m in pairs(self.hgT.c.models or {}) do SafeRemoveEntity(m) end
	end
	if self.BaseClass and self.BaseClass.OnRemove then self.BaseClass.OnRemove(self) end
end

function SWEP:DrawWorldModel2(hidden)
	local st, ply = self.hgT, self:GetOwner()
	local I = hg.Inject and hg.Inject.Hands
	if hidden or not IsValid(ply) or not st or not st.grip or not I or st.at < CurTime() - 0.2 then return end
	if self:GetTossAt() > 0 and CurTime() - self:GetTossAt() > GO then return end
	-- in the hand that is really there
	local b = ply:LookupBone("ValveBiped.Bip01_R_Hand")
	local m = b and ply:GetBoneMatrix(b)
	local grip = st.grip
	if m then grip = m:GetTranslation() + m:GetAngles():Forward() * 3.4 + m:GetAngles():Right() * 1.2 end
	I.DRAW.syringe(st.c, I.TOOLS.syringe, st.u, st.n, grip, st.p, false, false, nil, self)
end
--LOL what r u doin hereee
AddCSLuaFile()

local ADDON_PREFIX = "zcjam"

if SERVER then
	local function MakeCvar(name, default, help, min, max)
		if ConVarExists(name) then return GetConVar(name) end
		return CreateConVar(name, default, bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), help, min, max)
	end

	MakeCvar("zc_jam_enabled", "1", "turning on-off whole addon")
	MakeCvar("zc_jam_basechance", "0.005", "base chance (0.000-1.000) of jamming after shot")
	MakeCvar("zc_jam_heatmax", "0.002", "extra jam chance added when the weapon is hot from sustained fire")
	MakeCvar("zc_jam_loses_round", "1", "whether clearing a jam ejects one round from the mag")
	MakeCvar("zc_jam_notify", "1", "show an notification when a weapon jams")
	MakeCvar("zc_jam_clearspeed", "1", "jam clear speed multiplier (0.1 - very slow 10 - almost instant)", 0.1, 10)
	MakeCvar("zc_jam_blockmagdrop", "1", "stop the dropped mag prop from spawning while clearing a jam")
end

local function CVarBool(name, default)
	local cv = ConVarExists(name) and GetConVar(name) or nil
	if not cv then return default end
	return cv:GetBool()
end

local function CVarFloat(name, default)
	local cv = ConVarExists(name) and GetConVar(name) or nil
	if not cv then return default end
	return cv:GetFloat()
end

local NOJAM_CLASSES = {
	["weapon_taser"] = true,
	["weapon_hg_rpg"] = true,
	["weapon_hg_rebelrpg"] = true,
	["weapon_hg_crossbow"] = true,
	["weapon_ags_30_handheld"] = true,
}

local NOJAM_CATEGORIES = {

}

if SERVER then
	util.AddNetworkString(ADDON_PREFIX .. "_jam")
	util.AddNetworkString(ADDON_PREFIX .. "_clear")
	util.AddNetworkString(ADDON_PREFIX .. "_done")
end

local ZCJam_WrapReload
local function ApplyJamPatch()
	local base = weapons.GetStored("homigrad_base")
	if not base then return end

	if base.zcjam_patched then return end
	base.zcjam_patched = true

	local function IsJammable(self)
		if not self or not IsValid(self) then return false end
		if self.NoJam then return false end
		if NOJAM_CLASSES[self:GetClass()] then return false end
		if self.Category and NOJAM_CATEGORIES[self.Category] then return false end

		local primary = self.Primary
		if not primary or not primary.Ammo then return false end

		local ammoDef = hg and hg.ammotypeshuy and hg.ammotypeshuy[primary.Ammo]
		if ammoDef and ammoDef.BulletSettings and ammoDef.BulletSettings.IsBlank then return false end

		return true
	end

	function base:IsJammed()
		return self:GetNWBool("zcjam_jammed", false)
	end

	local orig_FireBullet = base.FireBullet
	function base:FireBullet(...)
		local ret = orig_FireBullet and orig_FireBullet(self, ...)

		if SERVER then
			self:ZCJam_TryJam()
		end

		return ret
	end

	function base:ZCJam_TryJam()
		if not CVarBool("zc_jam_enabled", true) then return end
		if not IsJammable(self) then return end
		if self:GetNWBool("zcjam_jammed", false) then return end

		-- FireBullet runs once per pellet; roll only once per shot/tick.
		local now = CurTime()
		if (self.zcjam_lastRoll or -1) == now then return end
		self.zcjam_lastRoll = now

		local owner = self:GetOwner()
		if not IsValid(owner) then return end

		local karma = tonumber(owner.Karma)
		if not karma and owner.GetNetVar then
			karma = tonumber(owner:GetNetVar("Karma", 100))
		end
		if not karma then karma = 100 end

		-- Jamming is a low-karma penalty: flat 10% per shot under 50 karma.
		if karma >= 50 then return end
		if math.random() > 0.10 then return end

		self:ZCJam_DoJam()
	end

	function base:ZCJam_DoJam()
		if self:GetNWBool("zcjam_jammed", false) then return end

		self:SetNWBool("zcjam_jammed", true)
		self:SetNWBool("zcjam_clearing", false)
		self.zcjam_heat = 0

		local owner = self:GetOwner()

		if SERVER then
			if IsValid(owner) then
				if CVarBool("zc_jam_notify", true) and owner.Notify then
					owner:Notify("Jam! Press R to unjam weapon", 4, "zcjam_jammed_msg")
				end

				if owner.ViewPunch then
					owner:ViewPunch(Angle(math.Rand(-1, 1), math.Rand(-1.5, 1.5), 0))
				end
			end

			net.Start(ADDON_PREFIX .. "_jam")
				net.WriteEntity(self)
			net.Broadcast()
		end
	end

	local orig_PrimaryAttack = base.PrimaryAttack
	function base:PrimaryAttack(broadcast)

		if CLIENT and not IsFirstTimePredicted() then return end
		if CLIENT and not self:IsClient() then return end

		if self:GetNWBool("zcjam_jammed", false) then
			if not self.zcjam_nextclick or self.zcjam_nextclick < CurTime() then
				self.zcjam_nextclick = CurTime() + 0.25

				if self.Primary and self.Primary.SoundEmpty and self.PlaySnd then
					self:PlaySnd(self.Primary.SoundEmpty, SERVER, CHAN_AUTO)
				end
			end

			return false
		end

		if orig_PrimaryAttack then return orig_PrimaryAttack(self, broadcast) end
	end

	if SERVER then
		ZCJam_WrapReload = function(orig)
			return function(self, ...)
				if self:GetNWBool("zcjam_jammed", false) then
					self:ZCJam_ClearJam()
					return
				end

				if orig then return orig(self, ...) end
			end
		end

		base.Reload = ZCJam_WrapReload(base.Reload)

		function base:ZCJam_ClearJam()
			if self.zcjam_clearing then return end
			if self.reload then return end

			local owner = self:GetOwner()
			if IsValid(owner) and IsValid(owner.FakeRagdoll) and owner.FakeRagdoll.ConsLH then return end

			self.zcjam_clearing = true
			self:SetNWBool("zcjam_clearing", true)

			if self.ReloadStart then self:ReloadStart() end

			local owner2 = self:GetOwner()
			local org = IsValid(owner2) and owner2.organism
			local staminaMul = 1

			if org and org.stamina then
				staminaMul = (2 - (org.stamina[1] / 180)) + ((org.pain / 40) + (org.larm / 3) + (org.rarm / 5)) - (1 - math.Clamp(org.recoilmul or 1, 0.45, 1.4))
				staminaMul = math.Clamp(staminaMul, 0.65, 1.5)
			end

			local baseReloadTime = (self.ReloadTime or 2) * staminaMul
			baseReloadTime = baseReloadTime + (self:Clip1() > 0 and -baseReloadTime / 3 or 0)

			local speed = math.Clamp(CVarFloat("zc_jam_clearspeed", 1), 0.1, 10)
			local clearTime = baseReloadTime / speed
			clearTime = math.max(clearTime, 0.05)

			self.LastReload = CurTime()
			self.StaminaReloadMul = 1
			self.StaminaReloadTime = clearTime
			self.reload = self.LastReload + clearTime
			self.dwr_reverbDisable = true

			local needsRack = self.drawBullet == false
			local clipBefore = self:Clip1()
			local loseRound = CVarBool("zc_jam_loses_round", true) and clipBefore > 0

			if loseRound then
				self:SetClip1(clipBefore - 1)
			end

			local blockMagDrop = CVarBool("zc_jam_blockmagdrop", true)
			local reportedClip = blockMagDrop and math.max(clipBefore, 1) or (loseRound and (clipBefore - 1) or clipBefore)

			net.Start("hgwep reload")
				net.WriteEntity(self)
				net.WriteFloat(self.LastReload)
				net.WriteInt(reportedClip, 10)
				net.WriteFloat(clearTime)
				net.WriteFloat(1)
			net.Broadcast()

			net.Start(ADDON_PREFIX .. "_clear")
				net.WriteEntity(self)
				net.WriteFloat(clearTime)
			net.Broadcast()

			timer.Simple(clearTime + 0.05, function()
				if not IsValid(self) then return end
				self:SetNWBool("zcjam_jammed", false)
				self:SetNWBool("zcjam_clearing", false)
				self.zcjam_clearing = false

				self:SetClip1(loseRound and (clipBefore - 1) or clipBefore)
				if self.SetNWInt then self:SetNWInt("Clip1", self:Clip1()) end

				local clipNow = self:Clip1()

				if self.drawBullet ~= true and clipNow > 0 then
					if needsRack then self.AnimStart_Draw = CurTime() end
					self:Draw(true)
				end

				local rack = needsRack and self.AnimDraw ~= nil
				if rack then
					self.Primary.Next = CurTime() + self.AnimDraw + (self.Primary.Wait or 0)
					self:PlaySnd(self.CockSound or "weapons/shotgun/shotgun_cock.wav", true, CHAN_AUTO)
				end

				net.Start(ADDON_PREFIX .. "_done")
					net.WriteEntity(self)
					net.WriteInt(clipNow, 10)
					net.WriteBool(self.drawBullet == true)
					net.WriteBool(rack)
				net.Broadcast()

				if IsValid(owner) and CVarBool("zc_jam_notify", true) and owner.Notify then
					owner:Notify("Weapon is unjammed", 2, "zcjam_cleared_msg")
				end
			end)
		end
	end

	local function WrapReloadEnd(orig)
		return function(self, ...)
			if self:GetNWBool("zcjam_clearing", false) then

				self.ReloadNext = CurTime() + (self.ReloadCooldown or 0.1)
				if self.Draw then self:Draw() end
				return
			end

			if orig then return orig(self, ...) end
		end
	end

	base.ReloadEnd = WrapReloadEnd(base.ReloadEnd)

	local function DescendsFromBase(t)
		local seen = {}
		local b = t.Base
		while b and not seen[b] do
			if b == "homigrad_base" then return true end
			seen[b] = true
			local bt = weapons.GetStored(b)
			if not bt then return false end
			b = bt.Base
		end
		return false
	end

	for _, info in ipairs(weapons.GetList()) do
		local t = info.ClassName and weapons.GetStored(info.ClassName)

		if t and t ~= base and DescendsFromBase(t) then
			if isfunction(rawget(t, "ReloadEnd")) then
				t.ReloadEnd = WrapReloadEnd(rawget(t, "ReloadEnd"))
			end

			if SERVER and isfunction(rawget(t, "Reload")) then
				t.Reload = ZCJam_WrapReload(rawget(t, "Reload"))
			end
		end
	end

	local orig_Think = base.Think
	function base:Think()
		if orig_Think then orig_Think(self) end

		if SERVER and self.zcjam_heat and self.zcjam_heat > 0 then
			local lastShot = self.LastShootTime and self:LastShootTime() or 0

			if lastShot + 1.5 < CurTime() then
				self.zcjam_heat = math.max(0, self.zcjam_heat - FrameTime() * 4)
			end
		end
	end
end

hook.Add("PostGamemodeLoaded", "zcity_weaponjam_patch", ApplyJamPatch)

if CLIENT then
	local function PatchCreateMag()
		if not hg or not hg.CreateMag then return end

		if hg.CreateMag_zcjam_patched then return end
		hg.CreateMag_zcjam_patched = true

		local orig_CreateMag = hg.CreateMag
		function hg.CreateMag(self, ...)
			local blockCvar = ConVarExists("zc_jam_blockmagdrop") and GetConVar("zc_jam_blockmagdrop") or nil
			local blockEnabled = blockCvar and blockCvar:GetBool()
			if blockCvar == nil then blockEnabled = true end

			if blockEnabled and IsValid(self) and (self:GetNWBool("zcjam_clearing", false) or self:GetNWBool("zcjam_jammed", false)) then
				return
			end

			return orig_CreateMag(self, ...)
		end
	end

	hook.Add("PostGamemodeLoaded", "zcity_weaponjam_patch_createmag", PatchCreateMag)

	net.Receive(ADDON_PREFIX .. "_jam", function()
		local ent = net.ReadEntity()
		if not IsValid(ent) then return end
		hook.Run("ZCJam_WeaponJammed", ent)
	end)

	net.Receive(ADDON_PREFIX .. "_done", function()
		local ent = net.ReadEntity()
		local clip = net.ReadInt(10)
		local chambered = net.ReadBool()
		local rack = net.ReadBool()
		if not IsValid(ent) then return end

		ent.reload = nil
		ent.countevent = nil
		ent:SetClip1(clip)
		ent.drawBullet = chambered and true or nil

		if rack and ent.Primary then
			ent.AnimStart_Draw = CurTime()
			ent.Primary.Next = CurTime() + (ent.AnimDraw or 0) + (ent.Primary.Wait or 0)
		end
	end)

	net.Receive(ADDON_PREFIX .. "_clear", function()
		local ent = net.ReadEntity()
		local time = net.ReadFloat()
		if not IsValid(ent) then return end
		hook.Run("ZCJam_WeaponClearing", ent, time)
	end)
end

hook.Add("PopulateToolMenu", "ZCityJam", function()
        spawnmenu.AddToolMenuOption("Utilities", "ZCityJamming", "ZCityJam", "ZCityJamming", "", "", function(panel)
            panel:ClearControls()

            panel:Help("jamming")

            panel:CheckBox("mod enable", "zc_jam_enabled")
            panel:NumSlider("chance of jam", "zc_jam_basechance", 0, 1, 3)
            panel:NumSlider("chance of jam on heat", "zc_jam_heatmax", 0, 1, 3)
            panel:ControlHelp("extra jam chance added when the weapon is hot from sustained fire")
            panel:CheckBox("lose round", "zc_jam_loses_round")
            panel:CheckBox("notify", "zc_jam_notify")
            panel:NumSlider("speed of unjamming", "zc_jam_clearspeed", 0.1, 10, 1)
            panel:CheckBox("block mag dropping", "zc_jam_blockmagdrop")

            panel:ControlHelp("\n")
            local resetBtn = panel:Button("Reset to Default")
            resetBtn.DoClick = function()
                RunConsoleCommand("zc_jam_enabled", "1")
                RunConsoleCommand("zc_jam_basechance", "0.005")
                RunConsoleCommand("zc_jam_heatmax", "0.002")
                RunConsoleCommand("zc_jam_loses_round", "1")
                RunConsoleCommand("zc_jam_notify", "1")
                RunConsoleCommand("zc_jam_clearspeed", "1.0")
                RunConsoleCommand("zc_jam_blockmagdrop", "1")
                surface.PlaySound("buttons/button14.wav")
        end
    end)
end)
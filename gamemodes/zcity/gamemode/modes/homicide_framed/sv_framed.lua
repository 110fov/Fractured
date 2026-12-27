local MODE = MODE

if resource and resource.AddFile then
	resource.AddFile("sound/framed.mp3")
end

util.AddNetworkString("HG_FramedTargets")
util.AddNetworkString("HG_FramedClear")

local INTERVAL = MODE.HintInterval or 60

-- ============================================================================
-- Clues
-- ============================================================================

local COLOR_NAMES = {
	{"Red", 200, 30, 30}, {"Dark red", 110, 15, 15}, {"Orange", 230, 120, 20}, {"Yellow", 230, 210, 40},
	{"Lime", 140, 220, 40}, {"Green", 30, 160, 40}, {"Dark green", 20, 80, 25}, {"Teal", 20, 150, 140},
	{"Cyan", 40, 210, 230}, {"Light blue", 110, 170, 240}, {"Blue", 30, 60, 210}, {"Navy", 15, 25, 100},
	{"Purple", 120, 40, 180}, {"Pink", 240, 110, 180}, {"Magenta", 210, 30, 190}, {"Brown", 110, 65, 30},
	{"Tan", 200, 170, 120}, {"White", 235, 235, 235}, {"Light gray", 170, 170, 170}, {"Gray", 110, 110, 110},
	{"Dark gray", 55, 55, 55}, {"Black", 15, 15, 15},
}

local function NearestColorName(r, g, b)
	local best, bestDist
	for _, c in ipairs(COLOR_NAMES) do
		local d = (r - c[2]) ^ 2 + (g - c[3]) ^ 2 + (b - c[4]) ^ 2
		if not bestDist or d < bestDist then best, bestDist = c[1], d end
	end
	return best
end

local function TargetModelInfo(ply)
	local app = ply.CurAppearance
	local models = hg.Appearance and hg.Appearance.PlayerModels
	if not app or not app.AModel or not models then return end
	return models[1][app.AModel] or models[2][app.AModel]
end

local function IsFemaleTarget(ply)
	local info = TargetModelInfo(ply)
	if info and info.sex ~= nil then return info.sex end
	if ThatPlyIsFemale then return ThatPlyIsFemale(ply) end
end

-- Turn a facemap material path such as
-- models/.../facemaps/van_facemap1 into a readable face-model clue.
local function FaceLabel(ply)
	local app = ply.CurAppearance
	if not app then return nil end

	local face = tostring(app.AFacemap or "")
	local base = hg.Appearance and hg.Appearance.FacemapsModels
		and hg.Appearance.FacemapsModels[ply:GetModel()]
	local slots = base and hg.Appearance.FacemapsSlots
		and hg.Appearance.FacemapsSlots[base]
	local material = slots and face ~= "" and slots[face]

	local path = isstring(material) and material ~= "" and material or base
	if not isstring(path) or path == "" then
		if face ~= "" and face ~= "Default" then return "Face: " .. face end
		return nil
	end

	local name = string.GetFileFromFilename(path)
	name = string.gsub(name or "", "%.vmt$", "")
	name = string.gsub(name, "_facemap", "")
	name = string.gsub(name, "_cylmap", "")
	name = string.gsub(name, "^%l", string.upper)
	if name == "" then name = face ~= "" and face or "Unknown" end

	if face ~= "" and face ~= "Default" then
		return "Face: " .. name .. " (" .. face .. ")"
	end
	return "Face: " .. name
end

local Clue = {}

function Clue.gender(ply)
	local female = IsFemaleTarget(ply)
	if female == nil then return nil end
	return female and "Gender: Female" or "Gender: Male"
end

function Clue.face(ply)
	return FaceLabel(ply)
end

function Clue.clothes(ply)
	local c = ply.CurAppearance and ply.CurAppearance.AColor
	if IsColor(c) or istable(c) and c.r then
		return "Clothes: " .. NearestColorName(c.r, c.g, c.b)
	end

	local v = ply:GetPlayerColor()
	if not v then return nil end
	return "Clothes: " .. NearestColorName(v.x * 255, v.y * 255, v.z * 255)
end

function Clue.accessory(ply)
	local app = ply.CurAppearance
	if not app or not istable(app.AAttachments) or not hg.Accessories then return nil end

	local names = {}
	for _, uid in pairs(app.AAttachments) do
		local acc = isstring(uid) and uid ~= "none" and hg.Accessories[uid]
		if acc and acc.name then names[#names + 1] = acc.name end
	end

	if #names == 0 then return nil end
	return "Wearing: " .. names[math.random(#names)]
end

function Clue.letter(ply)
	local name = ply.CurAppearance and ply.CurAppearance.AName or ply:Name()
	name = string.Trim(name or "")
	if name == "" then return nil end
	return "Name starts with: " .. utf8.char(utf8.codepoint(name, 1)):upper()
end

local CLUE_KINDS = {"gender", "face", "clothes", "accessory", "letter"}

-- a new clue of a different kind than the current one (only kinds this target actually has)
local function RollClue(target, exclude)
	local options = {}
	for _, kind in ipairs(CLUE_KINDS) do
		if kind ~= exclude then
			local ok, text = pcall(Clue[kind], target.ply)
			if ok and text then options[#options + 1] = {kind, text} end
		end
	end

	if #options == 0 then
		-- nothing else to say: keep (and refresh) the current clue
		local ok, text = pcall(Clue[exclude or "clothes"], target.ply)
		return exclude or "clothes", ok and text or "No clue"
	end

	local pick = options[math.random(#options)]
	return pick[1], pick[2]
end

-- ============================================================================
-- Round state
-- ============================================================================

MODE.FramedTargets = {}
MODE.FramedNextHint = 0
MODE.FramedDone = false

local function IsFramedRound()
	local round = CurrentRound()
	return round and round.name == "framed" and zb.ROUND_STATE == 1
end

local function Traitors()
	local list = {}
	for _, ply in player.Iterator() do
		if ply.isTraitor and ply:Team() ~= TEAM_SPECTATOR then list[#list + 1] = ply end
	end
	return list
end

-- only the traitors learn about the targets, and only the clue text: never who they are
local function SendTargets(recipients)
	recipients = recipients or Traitors()
	if #recipients == 0 then return end

	net.Start("HG_FramedTargets")
		net.WriteFloat(MODE.FramedNextHint or 0)
		net.WriteUInt(#MODE.FramedTargets, 4)
		for _, t in ipairs(MODE.FramedTargets) do
			net.WriteString(t.text or "")
			net.WriteBool(t.dead and true or false)
		end
	net.Send(recipients)
end
MODE.SendFramedTargets = SendTargets

local function Clear()
	timer.Remove("HG_FramedHints")
	timer.Remove("HG_FramedSetup")
	MODE.FramedTargets = {}
	MODE.FramedNextHint = 0
	MODE.FramedDone = false

	net.Start("HG_FramedClear")
	net.Broadcast()
end

local function CheckAllDead()
	if #MODE.FramedTargets == 0 then return end
	for _, t in ipairs(MODE.FramedTargets) do
		if not t.dead then return end
	end
	MODE.FramedDone = true
end

local function RotateHints()
	if not IsFramedRound() then return end

	for _, t in ipairs(MODE.FramedTargets) do
		if not t.dead and IsValid(t.ply) then
			t.kind, t.text = RollClue(t, t.kind)
		end
	end

	MODE.FramedNextHint = CurTime() + INTERVAL
	SendTargets()

	for _, ply in ipairs(Traitors()) do
		if ply:Alive() then ply:ChatPrint("Your target clues have changed. (F4)") end
	end
end

-- police at once: a few innocents start the round as officers
local function DeployPolice(self, innocents)
	local total = 0
	for _, ply in player.Iterator() do
		if ply:Team() ~= TEAM_SPECTATOR then total = total + 1 end
	end

	local count = math.Clamp(math.floor(total / 5), 1, 4)
	count = math.min(count, #innocents - 1) -- always leave someone to be a target
	if count <= 0 then return {} end

	local police = {}
	local equip = self.Types and self.Types.framed and self.Types.framed.PoliceEquipment
	for i = 1, count do
		local ply = table.remove(innocents, math.random(#innocents))
		ply.isPolice = true
		ply.isGunner = false
		ply.SubRole = nil
		ply.Profession = nil
		ply:StripWeapons()
		if equip then
			local ok, err = pcall(equip, ply)
			if not ok then ErrorNoHalt("[framed] police equipment failed: " .. tostring(err) .. "\n") end
		end
		police[#police + 1] = ply
	end

	PrintMessage(HUD_PRINTTALK, "The police are already on patrol.")
	return police
end

local function SetupRound(self, tries)
	if not IsFramedRound() then return end

	local traitors, innocents = 0, {}
	for _, ply in player.Iterator() do
		if ply:Team() == TEAM_SPECTATOR or not ply:Alive() then continue end
		if ply.isTraitor then
			traitors = traitors + 1
		elseif not ply.isPolice then
			innocents[#innocents + 1] = ply
		end
	end

	-- the base round may still be spawning people (role selection round): try again shortly
	if (traitors == 0 or #innocents == 0) and tries < 40 then
		timer.Create("HG_FramedSetup", 1, 1, function() SetupRound(self, tries + 1) end)
		return
	end
	if traitors == 0 or #innocents == 0 then return end

	DeployPolice(self, innocents)

	-- 1 target per 3 non-traitors (police excluded), at least 1, at most 6
	local amount = math.Clamp(math.ceil(#innocents / 3), 1, math.min(6, #innocents))
	MODE.FramedTargets = {}
	for i = 1, amount do
		local ply = table.remove(innocents, math.random(#innocents))
		local t = {ply = ply, dead = false}
		t.kind, t.text = RollClue(t, nil)
		MODE.FramedTargets[#MODE.FramedTargets + 1] = t
	end

	MODE.FramedNextHint = CurTime() + INTERVAL
	timer.Create("HG_FramedHints", INTERVAL, 0, RotateHints)
	SendTargets()

	for _, ply in ipairs(Traitors()) do
		ply:ChatPrint("You have " .. amount .. " target" .. (amount == 1 and "" or "s") .. " to eliminate. Press F4 for their clues.")
	end
end

-- ============================================================================
-- Mode functions
-- ============================================================================

function MODE:RoundStart()
	Clear()

	if self.BaseClass and self.BaseClass.RoundStart then
		local ok, err = pcall(self.BaseClass.RoundStart, self)
		if not ok then
			ErrorNoHalt("[framed] base RoundStart failed: " .. tostring(err) .. "\n")
		end
	end

	timer.Create("HG_FramedSetup", 1.5, 1, function() SetupRound(self, 0) end)
end

function MODE:ShouldRoundEnd()
	if MODE.FramedDone then return true end
	return self.BaseClass.ShouldRoundEnd(self)
end

function MODE:EndRound()
	if MODE.FramedDone then
		local traitors = Traitors()
		PrintMessage(HUD_PRINTTALK, "Every target was eliminated. The killer got away with it.")
		for _, ply in ipairs(traitors) do
			ply:GiveExp(math.random(25, 40))
			ply:GiveSkill(math.Rand(0.1, 0.3))
			ply:SetPData("zb_hmcd_t_wins", ply:GetPData("zb_hmcd_t_wins", 0) + 1)
		end
	end

	local ok, err = pcall(self.BaseClass.EndRound, self)
	Clear()
	if not ok then error(err) end
end

-- ============================================================================
-- Hooks
-- ============================================================================

local function MarkTarget(victim)
	if not IsFramedRound() then return end

	for _, t in ipairs(MODE.FramedTargets) do
		if t.ply == victim and not t.dead then
			t.dead = true
			CheckAllDead()
			SendTargets()

			for _, ply in ipairs(Traitors()) do
				if ply:Alive() then ply:ChatPrint("A target was eliminated.") end
			end
			return
		end
	end
end

hook.Add("PlayerDeath", "HG_FramedTargetDeath", function(victim)
	MarkTarget(victim)
end)

hook.Add("PlayerDisconnected", "HG_FramedTargetLeft", function(ply)
	MarkTarget(ply)
end)

-- a traitor who reconnects or gets their panel reset still needs the list
hook.Add("PlayerSpawn", "HG_FramedResync", function(ply)
	if not IsFramedRound() or #MODE.FramedTargets == 0 then return end
	timer.Simple(1, function()
		if IsValid(ply) and ply.isTraitor then SendTargets({ply}) end
	end)
end)

hook.Add("ZB_PreRoundStart", "HG_FramedClear", function()
	Clear()
end)

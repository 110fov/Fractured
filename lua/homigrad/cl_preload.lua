-- The first headshot of a round used to stop the picture for a quarter of a second: the shell that
-- flew out, the hat that came off, the crack of the bullet, the shot itself and the pictures of the
-- wound were all read from the disk at that moment. They are read on the loading screen now, and
-- what there was no time for one by one afterwards, while you are dead if possible.
if SERVER then return end

local cvTime = CreateClientConVar("hg_perf_load_ahead", "25", true, false, "Seconds on the loading screen for things that would stop the picture in a fight (0 = off)", 0, 60)

local queue, first, done = {}, {}, {}
hg.Preload = { queue = queue, first = first }

local function Model(mdl)
	local e = ClientsideModel(mdl, RENDERGROUP_OTHER)
	if IsValid(e) then e:SetNoDraw(true) e:Remove() end
end
-- (util.PrecacheSound does nothing here: it has to be played, at no volume, to be read)
local function Snd(name)
	local s = CreateSound(LocalPlayer(), name)
	if s then s:PlayEx(0, 100) s:Stop() end
end
local function Add(list, fn, what)
	if not isstring(what) or what == "" or done[what] then return end
	done[what] = true
	list[#list + 1] = { fn, what }
end
local function Sounds(list, s)
	if isstring(s) then Add(list, Snd, s) return end
	if not istable(s) then return end
	if isstring(s[1]) then Add(list, Snd, s[1]) end
end
local function Gun(list, wep)
	local p = wep.Primary
	if not istable(p) then return end
	Sounds(list, p.Sound) Sounds(list, p.SoundFP) Sounds(list, wep.DistSound)
end

local function Fill()
	-- what flies out of guns
	for _, s in pairs(hg.ShellModels or {}) do Add(queue, Model, s.m) end
	-- what bullets sound like going past, and what every shot is made of
	for i = 1, 9 do
		for _, k in ipairs({ "light/light", "medium/med", "heavy/heav" }) do Add(queue, Snd, "cracks/" .. k .. "_crack_0" .. i .. ".ogg") end
		Add(queue, Snd, "weapons/bullets/fx/subsonic_0" .. i .. ".wav")
	end
	for _, s in ipairs({ "rifle_win1892/win1892_fire_01.wav", "zcitysnd/sound/weapons/firearms/hndg_colt1911/colt_1911_fire1.wav", "weapons/shoot/shot1.wav", "peepsnd" }) do Add(queue, Snd, s) end
	-- the pictures of wounds
	local W = ABL and ABL.WoundFX
	if W and W.WantForms then W.WantForms() end
	if W and W.WarmList then for _, w in ipairs(W.WarmList()) do queue[#queue + 1] = w end end
	Add(queue, Model, "models/player/charple.mdl") -- (organism/tier_1/modules/cl_emotion.lua)
	-- what people wear
	for _, a in pairs(hg.Accessories or {}) do
		if istable(a) then Add(queue, Model, a.model) Add(queue, Model, a.femmodel) end
	end
	-- and the guns
	for _, wep in ipairs(weapons.GetList()) do
		if wep.Primary and (wep.DistSound or wep.Primary.SoundFP) then Gun(queue, wep) end
	end
	for i = 1, 17 do Add(queue, Snd, string.format("cracks/distant/dist_crack_%02d.ogg", i)) end
	-- what can lie around: boxes, props, loot (sh_loot_ahead.lua)
	for _, mdl in ipairs(util.JSONToTable(file.Read("fractured_loot_ahead.json", "DATA") or "") or {}) do Add(queue, Model, mdl) end
end

local function One(list)
	local job = table.remove(list, 1)
	if not job then return false end
	local ok, err = pcall(job[1], job[2], job[3])
	if not ok then print("[Fractured] preload " .. tostring(job[2]) .. ": " .. tostring(err)) end
	return true
end

hook.Add("InitPostEntity", "hg_preload", function()
	local secs = cvTime:GetFloat()
	if secs <= 0 then return end
	Fill()
	local all, t0 = #queue, SysTime()
	while SysTime() - t0 < secs and One(queue) do end
	print(string.format("[Fractured] loaded %d of %d things beforehand in %.1f s", all - #queue, all, SysTime() - t0))
end)

-- a gun of a kind nobody had yet: its sounds before its first shot
hook.Add("OnEntityCreated", "hg_preload", function(ent)
	if cvTime:GetFloat() <= 0 or not IsValid(ent) or not ent:IsWeapon() then return end
	timer.Simple(0.2, function() if IsValid(ent) then Gun(first, ent) end end)
end)
timer.Create("hg_preload", 0.25, 0, function()
	if One(first) or not queue[1] then return end
	local lp = LocalPlayer()
	-- (not while you play: one of them can stop the picture for a moment)
	if IsValid(lp) and lp:Alive() and not gui.IsGameUIVisible() and not IsValid(MainMenu) then return end
	One(queue)
end)
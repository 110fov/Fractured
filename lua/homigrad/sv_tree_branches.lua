--[[ Branches under the trees: some way into a Homicide round a few of them lie on the grass
	near the trees of the map. Nobody sees them appear. The trees are part of the map itself
	(static props, which the game does not hand to Lua), so their places are read out of the
	map's file, once. hg_tree_branches 0 turns it off; hg_tree_branches_now drops them at once. ]]

local cv = CreateConVar("hg_tree_branches", "1", FCVAR_ARCHIVE, "Branches on the grass near trees, partway through Homicide rounds", 0, 1)

local function IsTree(model)
	model = string.lower(model):gsub("street", "")
	if model:find("models/fractured/", 1, true) or model:find("stump", 1, true) or model:find("branch", 1, true) or model:find("treelight", 1, true) or model:find("sticker", 1, true) or model:find("skybox", 1, true) then return false end
	return (model:find("tree", 1, true) or model:find("birch", 1, true) or model:find("/oak", 1, true) or model:find("pine0", 1, true) or model:find("_pine", 1, true) or model:find("spruce", 1, true) or model:find("willow", 1, true) or model:find("poplar", 1, true)) and true or false
end

-- the static props in the map's file: lump 35 ("game lump"), its part "sprp"
local function MapTrees(map)
	local out = {}
	local f = file.Open("maps/" .. (map or game.GetMap()) .. ".bsp", "rb", "GAME")
	if not f then return out end
	f:Seek(8 + 35 * 16)
	local start = f:ReadLong()
	f:Seek(start)
	local parts, sprp = f:ReadLong(), nil
	local list = {}
	for i = 1, math.Clamp(parts or 0, 0, 64) do
		list[i] = { id = f:ReadULong(), flags = f:ReadUShort(), ver = f:ReadUShort(), at = f:ReadLong(), len = f:ReadLong() }
		if list[i].id == 1936749168 then sprp = list[i] end
	end
	if not sprp or sprp.len <= 0 then f:Close() return out end
	f:Seek(sprp.at)
	local data
	if bit.band(sprp.flags, 1) ~= 0 then
		-- packed the way Source does it: its header turned into the one util.Decompress knows
		if f:Read(4) == "LZMA" then
			local size, packed = f:Read(4), f:ReadULong()
			data = util.Decompress(f:Read(5) .. size .. "\0\0\0\0" .. (f:Read(packed) or ""))
		end
	else
		data = f:Read(sprp.len)
	end
	f:Close()
	if not data then return out end

	local pos = 1
	local function U32() local a, b, c, d = data:byte(pos, pos + 3) pos = pos + 4 return (a or 0) + (b or 0) * 256 + (c or 0) * 65536 + (d or 0) * 16777216 end
	local function Float(at)
		local a, b, c, d = data:byte(at, at + 3)
		if not d then return 0 end
		local e = (d % 128) * 2 + math.floor(c / 128)
		if e == 0 then return 0 end
		return (d > 127 and -1 or 1) * (1 + ((c % 128) * 65536 + b * 256 + a) / 8388608) * 2 ^ (e - 127)
	end
	local names, any = {}, false
	for i = 1, math.min(U32(), 8192) do
		local s = data:sub(pos, pos + 127)
		s = s:sub(1, (s:find("\0", 1, true) or 129) - 1)
		pos = pos + 128
		names[i - 1] = IsTree(s)
		any = any or names[i - 1]
	end
	if not any then return out end
	pos = pos + U32() * 2
	local count = U32()
	if count <= 0 then return out end
	local size = (#data - pos + 1) / count
	if size < 26 or size ~= math.floor(size) then return out end
	for i = 0, count - 1 do
		local at = pos + i * size
		local lo, hi = data:byte(at + 24, at + 25)
		if lo and names[lo + hi * 256] then out[#out + 1] = Vector(Float(at), Float(at + 4), Float(at + 8)) end
	end
	return out
end

local trees
function hg.MapTrees()
	if not trees then
		local ok, got = pcall(MapTrees)
		trees = ok and got or {}
		if not ok then ErrorNoHalt("[tree branches] " .. tostring(got) .. "\n") end
	end
	local all = { unpack(trees) }
	for _, e in ipairs(ents.FindByClass("prop_*")) do
		if IsTree(e:GetModel() or "") then all[#all + 1] = e:GetPos() end
	end
	return all
end

local SOFT = { [MAT_GRASS] = true, [MAT_DIRT] = true, [MAT_FOLIAGE] = true, [MAT_SNOW] = true }

local function Seen(pos)
	for _, ply in player.Iterator() do
		if ply:Alive() then
			local eye = ply:EyePos()
			if eye:DistToSqr(pos) < 250 * 250 then return true end
			if eye:DistToSqr(pos) < 2500 * 2500 and (pos - eye):GetNormalized():Dot(ply:GetAimVector()) > 0.35 and not util.TraceLine({ start = eye, endpos = pos + vector_up * 6, mask = MASK_OPAQUE }).Hit then return true end
		end
	end
	return false
end

-- a place on the grass by a tree, or nothing
local function Place(all, taken, unseen)
	for _ = 1, 60 do
		local tree = all[math.random(#all)]
		local out = Angle(0, math.Rand(0, 360), 0):Forward() * math.Rand(45, 190)
		local tr = util.TraceLine({ start = tree + out + vector_up * 90, endpos = tree + out - vector_up * 260, mask = MASK_SOLID })
		if tr.Hit and not tr.StartSolid and tr.HitWorld and not tr.HitSky and tr.HitTexture ~= "**studio**" and tr.HitNormal.z > 0.78 and SOFT[tr.MatType] and bit.band(util.PointContents(tr.HitPos + vector_up * 4), CONTENTS_WATER) == 0 then
			local free = true
			for _, p in ipairs(taken) do if p:DistToSqr(tr.HitPos) < 400 * 400 then free = false break end end
			if free and not (unseen and Seen(tr.HitPos)) then return tr end
		end
	end
end

function hg.DropTreeBranches(most, unseen)
	local all = hg.MapTrees()
	if #all == 0 then return 0, 0 end
	local taken = {}
	for _, e in ipairs(ents.FindByClass("weapon_hg_treebranch")) do if not IsValid(e:GetOwner()) then taken[#taken + 1] = e:GetPos() end end
	local n = 0
	for _ = #taken + 1, most do
		local tr = Place(all, taken, unseen)
		if tr then
			local b = ents.Create("weapon_hg_treebranch")
			if IsValid(b) then
				-- lying down, any way round
				local ang = tr.HitNormal:Angle()
				ang:RotateAroundAxis(tr.HitNormal, math.Rand(0, 360))
				ang:RotateAroundAxis(ang:Up(), 0)
				b:SetPos(tr.HitPos + tr.HitNormal * 5)
				local flat = Angle(90, math.Rand(0, 360), 0)
				b:SetAngles(flat)
				b:Spawn()
				b.IsSpawned = true
				b.init = true
				b.treeBranch = true
				taken[#taken + 1] = tr.HitPos
				n = n + 1
			end
		end
	end
	return n, #all
end

local round
timer.Create("hg_tree_branches", 4, 0, function()
	if not cv:GetBool() or not zb or zb.CROUND ~= "hmcd" or zb.ROUND_STATE ~= 1 then round = nil return end
	local now = CurTime()
	if not round then round = { at = now + math.Rand(70, 130), left = 2 } end
	if round.left <= 0 or now < round.at then return end
	-- in two goes, so that they are not all found at the same moment
	round.left = round.left - 1
	round.at = now + math.Rand(60, 100)
	local want = math.Clamp(math.ceil(player.GetCount() / 4), 2, 5)
	hg.DropTreeBranches(round.left == 1 and math.ceil(want / 2) or want, true)
end)

concommand.Add("hg_tree_branches_now", function(ply)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local n, all = hg.DropTreeBranches(5, false)
	print("[tree branches] " .. n .. " put down, " .. all .. " trees on this map")
end)
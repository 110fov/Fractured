$sp='C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad'; . "$sp\boot.ps1"
$f='lua\autorun\client\hg_pain_face_cl.lua'; $b='lua\autorun\client\cl_teeth_bloodcloud.lua'
E $f 'local JAW_SKEW = { mouth_drop = 0.8, part = 0.5, corner_depressor = 0.85, stretcher = 0.5, lower_lip = 0.55, funneler = 0.2 }' 'local JAW_SKEW = { mouth_drop = 0.3, part = 0.18, corner_depressor = 0.3, stretcher = 0.16, lower_lip = 0.1 }
-- the faces barely open their mouths however far they are told to: for a jaw off its
-- hinge the whole face is worked harder, and everything but the jaw that much less
local JAW_SCALE = 2.2'
E $f 'local function JawBrokenOf(ply)' '-- ent: whose face, on: hanging or not. Before the targets are written
local function JawHang(ent, fs, info, on)
	local cur = ent:GetFlexScale() or 1
	if not on then
		if fs.scaled then
			if math.abs(cur - fs.scaled) < 0.01 then ent:SetFlexScale(fs.scaleWas or 1) end
			fs.scaled, fs.scaleWas = nil, nil
		end
		return
	end
	-- somebody else set it since (a class with its own face): theirs is what it goes back to
	if not fs.scaled or math.abs(cur - fs.scaled) > 0.01 then fs.scaleWas = cur end
	fs.scaled = math.max(JAW_SCALE, fs.scaleWas or 1)
	if cur ~= fs.scaled then ent:SetFlexScale(fs.scaled) end
	for id, v in pairs(tgt) do
		if not info.mouth[id] then tgt[id] = v / fs.scaled end
	end
end

local function JawBrokenOf(ply)'
E $f 'local JAW = { jaw_drop = 1, part = 0.5, mouth_drop = 0.45, lower_lip = 0.3 }' 'local JAW = { jaw_drop = 1, part = 0.5, mouth_drop = 0.45, lower_lip = 0.3 }
local MOUTH = { jaw_drop = 1, mouth_drop = 1, jaw_sideways = 1 }'
E $f 'info = { expr = {}, jaw = resolve(JAW), ' 'info = { expr = {}, jaw = resolve(JAW), mouth = resolve(MOUTH), '
E $f '		jaw = 0.72 + sag + jaw * 0.28' '		jaw = 0.74 + sag + jaw * 0.26'
E $f '	if broken then JawSkew(info, ply:EntIndex() % 2 + 1, 1.25, now, seed) end' '	if broken then
		-- both sides come down with it or the lip is pinched to a point; one hangs lower
		for id in pairs(info.mouth) do tgt[id] = math.max(tgt[id] or 0, jaw * 0.86) end
		JawSkew(info, ply:EntIndex() % 2 + 1, 1.25, now, seed)
	end
	JawHang(ent, fs, info, broken)'
$t=L $f
$t=$t.Replace("			if d.jawSide then JawSkew(info, d.jawSide, 1, 0, d.seed) end`n","			if d.jawSide then DeadJaw(info, d, d.deadJaw, 0) end`n			JawHang(corpse, fs, info, d.jawSide)`n").Replace("	if d.jawSide then JawSkew(info, d.jawSide, 1, now, d.seed) end`n","	if d.jawSide then DeadJaw(info, d, jaw, now) end`n	JawHang(corpse, fs, info, d.jawSide)`n")
[IO.File]::WriteAllText("$g\$f",$t)
E $f 'local function AnimateDeath(corpse, d, now)' 'local function DeadJaw(info, d, jaw, now)
	jaw = math.max(jaw, 0.6)
	for id in pairs(info.mouth) do tgt[id] = math.max(tgt[id] or 0, jaw * 0.86) end
	JawSkew(info, d.jawSide, 1, now, d.seed)
end

local function AnimateDeath(corpse, d, now)'
"skew slide:"; E $f 'info.skew[i][slide] = i == 1 and 0 or 1 end' 'info.skew[i][slide] = i == 1 and -0.7 or 0.7 end
		info.slide = slide'
E $f '		local t = math.Clamp(tgt[id] or 0, 0, 1)' '		local t = math.Clamp(tgt[id] or 0, id == info.slide and -1 or 0, 1)'
E $b 'timer.Create("hg_mouthblood", 0.3, 0, function()' '-- a broken jaw: swollen and discoloured on the side it gave way, and blood that ran
-- from the corner of the mouth down the chin. Same side as the face hangs to
-- (hg_pain_face_cl.lua)
local jawed = setmetatable({}, { __mode = "k" }) -- body -> marks on it
local bruises = {}
local function BruiseMat(i)
	if bruises[i] == nil then
		local m = Material("advancedblood/wounds/bruise" .. i)
		bruises[i] = m and not m:IsError() and m or false
	end
	return bruises[i]
end
local function PaintJaw(ply, body, i)
	local decalEx = util.HG_RawDecalEx or util.DecalEx
	local pos, face = MouthPos(body)
	if not (decalEx and pos and face) then return false end
	local side = face:Cross(vector_up)
	if side:LengthSqr() < 0.01 then side = Vector(0, 1, 0) end
	side:Normalize()
	local down = face:Cross(side)
	if down.z > 0 then down = -down end
	-- (EntIndex % 2 == 0 is the left of the face: with the face towards us, -right)
	if ply:EntIndex() % 2 == 0 then side = -side end
	local mat, from, at, s, col
	if i <= 2 then
		mat = BruiseMat(i)
		at = pos - face * (i == 1 and 1.6 or 2.6) + side * 2.2 + down * (i == 1 and 0.7 or 0)
		from = (side + face * 0.35 + down * 0.2):GetNormalized()
		s, col = i == 1 and 0.3 or 0.22, Color(118, 60, 92, 235)
	else
		mat = DecalMat()
		at = pos + side * 0.9 + down * (0.7 + (i - 3) * 0.9)
		from = (face + side * 0.4):GetNormalized()
		s, col = 0.12, Color(120, 10, 10, 255)
	end
	if not mat then return true end
	local tr = util.TraceLine({ start = at + from * 7, endpos = at - from * 4, mask = MASK_SHOT, ignoreworld = true, filter = function(e) return e == body end })
	local hit = tr.Hit and tr.Entity == body
	decalEx(mat, body, hit and tr.HitPos + tr.HitNormal or at + from, hit and tr.HitNormal or from, col, s, s)
	return true
end
hook.Add("Think", "hg_jawmarks", function()
	if (jawed.next or 0) > RealTime() then return end
	jawed.next = RealTime() + 0.35
	for _, ply in player.Iterator() do
		if ply:GetNWBool("HG_JawBroken", false) then
			local body = FaceBody(ply)
			local n = IsValid(body) and (jawed[body] or 0) or 4
			if n < 4 and not body:IsDormant() then
				local ok, done = pcall(PaintJaw, ply, body, n + 1)
				if ok and done then jawed[body] = n + 1 end
			end
		elseif jawed[ply] then
			jawed[ply] = nil
			-- healed, or up again after dying: the teeth marks come back by themselves
			if ply:Alive() then painted[ply] = nil ply:RemoveAllDecals() end
		end
	end
end)

timer.Create("hg_mouthblood", 0.3, 0, function()'
M $f; M $b; Ship | ?{ $_ -notmatch 'match=True' }; Reload-Cl 'autorun/client/hg_pain_face_cl.lua','autorun/client/cl_teeth_bloodcloud.lua'
Clear-Shots 'jy'
[void](Invoke-Game sv "local b=CT.Bot(1) b.organism.jaw=0" 1.2)
[void](Invoke-Game cl "CT.fw=nil CT.lb:RemoveAllDecals() for i,y in ipairs({0,-45,45}) do timer.Simple(i*0.15,function() CT.Head('jy_'..i,CT.lb,y,26) end) end" 0.8)
[void](Invoke-Game sv "local b=CT.Bot(1) b.organism.jaw=1" 3)
[void](Invoke-Game cl "for i,y in ipairs({0,-45,45}) do timer.Simple(i*0.15,function() CT.Head('jy_'..(i+3),CT.lb,y,26) end) end" 0.8)
Shots 'jy' 3 560; gc "$gd\out_cl.txt" -Tail 3
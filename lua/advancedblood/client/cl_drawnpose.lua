-- Where the bones of a body really are on the screen.
--
-- Fractured (Z-City) bends bodies by hand as it draws them: arms on a weapon, a hand on a wound, a
-- step, a stagger, a kick. The engine knows nothing of that: asked before the drawing it gives the
-- bones of the animation alone. Measured with somebody holding an opened wrist: 7 to 9 units beside
-- the hand that is seen, up to 19 while the arm moves. The blood came out of the air next to the
-- arm, ran down a sleeve that was not there and stayed behind when a limb moved.
--
-- So the bones are written down at the moment the body is drawn, with everything done to them, and
-- whatever reads a bone for blood asks here. Before the drawing of a frame they are those of the
-- last one, carried along with the body.

local FrameNumber, setmetatable = FrameNumber, setmetatable
local kept = setmetatable({}, { __mode = "k" })
local Copy = FindMetaTable("Entity").CopyBoneMatrix
local HAS_COPY = Copy ~= nil
local GetBone = FindMetaTable("Entity").GetBoneMatrix
local FAR = 1700 * 1700

function ABL.KeepPose(ent)
	if not ABL.Enabled or not ABL.Enabled() or not IsValid(ent) then return end
	-- (a mirror, a shadow or a camera screen may draw it differently: the head is put back)
	if render.GetRenderTarget() ~= nil then return end
	local frame = FrameNumber()
	local k = kept[ent]
	if k and k.frame == frame then return end
	local src = ABL.Sources and ABL.Sources.byBody and ABL.Sources.byBody[ent]
	local pos = ent:GetPos()
	-- (one that does not bleed is only needed for the first hit: a few times a second will do)
	if not src and k and k.mdl == ent:GetModel() and frame - k.frame < 5 then return end
	if pos:DistToSqr(EyePos()) > FAR then return end
	local n = ent:GetBoneCount() or 0
	if n <= 0 then return end
	if not k or k.n ~= n then k = { n = n, m = {}, s = {}, sf = {} } kept[ent] = k end
	local m = k.m
	if HAS_COPY then
		for i = 0, n - 1 do
			local t = m[i]
			if not t then t = Matrix() m[i] = t end
			Copy(ent, i, t)
		end
	else
		for i = 0, n - 1 do m[i] = GetBone(ent, i) end
	end
	k.frame, k.pos, k.mdl = frame, pos, ent:GetModel()
end
hook.Add("CoolPostDrawAppearance", "ABL_DrawnPose", function(ent) ABL.KeepPose(ent) end)

-- instead of ent:GetBoneMatrix(bone). (The matrix belongs to this table: read it, do not change it.)
function ABL.BoneMatrix(ent, bone)
	local k = kept[ent]
	if not k then return GetBone(ent, bone) end
	local frame = FrameNumber()
	local ago = frame - k.frame
	if ago == 0 then return k.m[bone] or GetBone(ent, bone) end
	-- (not drawn for a while: it is out of sight, and the engine's own will do)
	if ago > 6 then return GetBone(ent, bone) end
	local m = k.m[bone]
	if not m then return GetBone(ent, bone) end
	if k.sf[bone] == frame then return k.s[bone] end
	if k.df ~= frame then
		local d = ent:GetPos() - k.pos
		-- (put somewhere else altogether)
		if d:LengthSqr() > 90 * 90 then kept[ent] = nil return GetBone(ent, bone) end
		k.df, k.d = frame, d
	end
	local s = k.s[bone]
	if not s then s = Matrix() k.s[bone] = s end
	s:Set(m)
	s:SetTranslation(m:GetTranslation() + k.d)
	k.sf[bone] = frame
	return s
end

function ABL.ForgetPose(ent) kept[ent] = nil end
-- Fractured: Entity:TranslateBoneToPhysBone, corrected.
--
-- The ZCity player models carry a table that is out of step with their own
-- ragdoll: asked for the head it named a foot, asked for a thigh it named the
-- chest (13 or 14 of 15 parts wrong). Stumbling threw such a body away as
-- "no hips, chest or legs", the neck slash pushed the wrong limbs, and so on.
-- The other direction, TranslatePhysBoneToBone, is right on every model, so
-- the answer is read from there, once per model.

if SERVER then AddCSLuaFile() end

local ENT = FindMetaTable("Entity")
hg_TranslateBoneToPhysBone = hg_TranslateBoneToPhysBone or ENT.TranslateBoneToPhysBone

local engine = hg_TranslateBoneToPhysBone
local toBone, getModel, parentOf, boneCount = ENT.TranslatePhysBoneToBone, ENT.GetModel, ENT.GetBoneParent, ENT.GetBoneCount
local MAX_PARTS = 64
local maps = {}

local function Build(ent, model)
	local bones = boneCount(ent) or 0
	if bones < 1 then return end -- not set up yet: ask again later
	local own, any = {}, false
	for i = 0, MAX_PARTS - 1 do
		local bone = toBone(ent, i)
		if not bone or bone < 0 or bone >= bones then break end
		if own[bone] == nil then own[bone] = i any = true end
	end
	-- a bone with no part of its own moves with the nearest one above it
	local map = {}
	if any then
		for bone = 0, bones - 1 do
			local walk, steps = bone, 0
			while walk and walk >= 0 and own[walk] == nil and steps < 128 do
				walk, steps = parentOf(ent, walk), steps + 1
			end
			map[bone] = walk and own[walk] or nil
		end
	end
	maps[model] = map
	return map
end

function ENT:TranslateBoneToPhysBone(bone)
	local model = bone and getModel(self)
	if model then
		local map = maps[model] or Build(self, model)
		local part = map and map[bone]
		if part then return part end
	end
	return engine(self, bone)
end
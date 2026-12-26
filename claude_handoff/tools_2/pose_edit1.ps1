Go 'lua\autorun\advancedblood.lua' { Sub-F '	"client/cl_lod.lua",
' '	"client/cl_lod.lua",
	"client/cl_drawnpose.lua",
' }
Go 'lua\advancedblood\client\cl_drawnpose.lua' {
Sub-F 'hook.Add("CoolPostDrawAppearance", "ABL_DrawnPose", function(ent)
' 'function ABL.KeepPose(ent)
'
Sub-F '	k.frame, k.pos, k.mdl = frame, pos, ent:GetModel()
end)' '	k.frame, k.pos, k.mdl = frame, pos, ent:GetModel()
end
hook.Add("CoolPostDrawAppearance", "ABL_DrawnPose", function(ent) ABL.KeepPose(ent) end)'
}
Go 'lua\advancedblood\client\cl_emission.lua' {
Sub-F 'local m = bone and body:GetBoneMatrix(bone) or nil' 'local m = bone and ABL.BoneMatrix(body, bone) or nil'
Sub-F '	local m = body:GetBoneMatrix(bone)
	if not m then return nil end
	return LocalToWorld(lp' '	local m = ABL.BoneMatrix(body, bone)
	if not m then return nil end
	return LocalToWorld(lp'
}
Go 'lua\advancedblood\client\cl_bodymesh.lua' { Sub-F 'local M = ent:GetBoneMatrix(b)' 'local M = ABL.BoneMatrix(ent, b)' }
Go 'lua\advancedblood\client\cl_bodyflow.lua' { Sub-F '					local ok
					if body.CopyBoneMatrix then
						body:CopyBoneMatrix(bone, boneMat)
						ok = true
					else
						local bm = body:GetBoneMatrix(bone)
						if bm then boneMat = bm ok = true end
					end' '					local boneMat = ABL.BoneMatrix(body, bone)
					local ok = boneMat ~= nil' }
Go 'lua\advancedblood\client\cl_flowdraw.lua' { Sub-F 'mat = body:GetBoneMatrix(run.bone)' 'mat = ABL.BoneMatrix(body, run.bone)' }
Go 'lua\advancedblood\client\cl_filmdraw.lua' {
Sub-F '	for i = 0, n - 1 do h[i] = ent:GetBoneMatrix(i) end
	h.n, h.frame = n, FrameNumber()' '	-- (written down for everybody: cl_drawnpose.lua)
	ABL.KeepPose(ent)
	for i = 0, n - 1 do h[i] = ABL.BoneMatrix(ent, i) end
	h.n, h.frame = n, FrameNumber()'
}
Go 'lua\advancedblood\client\cl_pools.lua' {
Sub-F 'local m = b:GetBoneMatrix(0)' 'local m = ABL.BoneMatrix(b, 0)'
Sub-F 'local M = body:GetBoneMatrix(hb.bone)' 'local M = ABL.BoneMatrix(body, hb.bone)'
}
Go 'lua\advancedblood\client\cl_stains.lua' {
Sub-F '		local m = ent:GetBoneMatrix(b)
' '		local m = ABL.BoneMatrix(ent, b)
'
Sub-F '	Decal(mat, ent, pos, normal, colTmp, w, h)
	local bone = NearestBone(ent, pos)
	local m = bone and ent:GetBoneMatrix(bone)
	if not m then return end
	local ang = m:GetAngles()' '	local bone = NearestBone(ent, pos)
	local m = bone and ABL.BoneMatrix(ent, bone)
	if not m then Decal(mat, ent, pos, normal, colTmp, w, h) return end
	local ang = m:GetAngles()
	-- (the engine puts it on the bones of the animation, not on the arm that is seen: over there)
	ent:SetupBones()
	local e = ent:GetBoneMatrix(bone)
	if e then
		local lp, ln = WorldToLocal(pos, angle_zero, m:GetTranslation(), ang), WorldToLocal(normal, angle_zero, vector_origin, ang)
		local ea = e:GetAngles()
		Decal(mat, ent, (LocalToWorld(lp, angle_zero, e:GetTranslation(), ea)), (LocalToWorld(ln, angle_zero, vector_origin, ea)), colTmp, w, h)
	else Decal(mat, ent, pos, normal, colTmp, w, h) end'
}
Go 'lua\advancedblood\client\cl_woundfx.lua' {
Sub-F '	local M = body:GetBoneMatrix(bone)
	if not M then return end
	local ldir' '	local M = ABL.BoneMatrix(body, bone)
	if not M then return end
	local ldir'
Sub-F '						local ok = ms ~= nil
						if ok then
							if body.CopyBoneMatrix then
								body:CopyBoneMatrix(mk.bone, boneMat)
							else
								local bm = body:GetBoneMatrix(mk.bone)
								if bm then boneMat = bm else ok = false end
							end
						end' '						local ok = ms ~= nil
						local boneMat = ok and ABL.BoneMatrix(body, mk.bone) or boneMat
						if ok and not boneMat then ok = false end'
Sub-F 'local bm = bone and ent:GetBoneMatrix(bone)' 'local bm = bone and ABL.BoneMatrix(ent, bone)'
}
Go 'lua\advancedblood\client\cl_wounds.lua' { Sub-F 'local M = body:GetBoneMatrix(ev.bone)' 'local M = ABL.BoneMatrix(body, ev.bone)' }
Go 'lua\autorun\client\hg_pain_face_cl.lua' {
Sub-F 'or ply.hgGive and hg.Give)' 'or ply.hgGive and hg.Give or (ply.ZC_AA_Ease or 0) > 0.01 and hg.WristFace and WRIST)'
Sub-F 'hg.Face = hg.Face or {}' 'hg.Face = hg.Face or {}
local WRIST = { Face = function(ply) return hg.WristFace(ply) end } -- (homigrad/cl_frac_hands.lua)'
}
Go 'lua\homigrad\cl_max_blood.lua' {
Sub-F 'local WRISTS = { lwristartery' 'ABL = ABL or {}
local WRISTS = { lwristartery'
}
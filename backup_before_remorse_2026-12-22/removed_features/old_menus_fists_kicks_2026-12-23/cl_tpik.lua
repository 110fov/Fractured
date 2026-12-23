-- uzelezz smart UwU
local TPIKBones = {
    "ValveBiped.Bip01_L_Wrist",
    "ValveBiped.Bip01_L_Ulna",
    "ValveBiped.Bip01_L_Hand",
    "ValveBiped.Bip01_L_Finger4",
    "ValveBiped.Bip01_L_Finger41",
    "ValveBiped.Bip01_L_Finger42",
    "ValveBiped.Bip01_L_Finger3",
    "ValveBiped.Bip01_L_Finger31",
    "ValveBiped.Bip01_L_Finger32",
    "ValveBiped.Bip01_L_Finger2",
    "ValveBiped.Bip01_L_Finger21",
    "ValveBiped.Bip01_L_Finger22",
    "ValveBiped.Bip01_L_Finger1",
    "ValveBiped.Bip01_L_Finger11",
    "ValveBiped.Bip01_L_Finger12",
    "ValveBiped.Bip01_L_Finger0",
    "ValveBiped.Bip01_L_Finger01",
    "ValveBiped.Bip01_L_Finger02",
    "ValveBiped.Bip01_R_Wrist",
    "ValveBiped.Bip01_R_Ulna",
    "ValveBiped.Bip01_R_Hand",
    "ValveBiped.Bip01_R_Finger4",
    "ValveBiped.Bip01_R_Finger41",
    "ValveBiped.Bip01_R_Finger42",
    "ValveBiped.Bip01_R_Finger3",
    "ValveBiped.Bip01_R_Finger31",
    "ValveBiped.Bip01_R_Finger32",
    "ValveBiped.Bip01_R_Finger2",
    "ValveBiped.Bip01_R_Finger21",
    "ValveBiped.Bip01_R_Finger22",
    "ValveBiped.Bip01_R_Finger1",
    "ValveBiped.Bip01_R_Finger11",
    "ValveBiped.Bip01_R_Finger12",
    "ValveBiped.Bip01_R_Finger0",
    "ValveBiped.Bip01_R_Finger01",
    "ValveBiped.Bip01_R_Finger02",
}

local TPIKBonesTranslate = {
    --["ValveBiped.Bip01_L_UpperArm"] = "ValveBiped.Bip01_L_UpperArm",
    --["ValveBiped.Bip01_L_Forearm"] = "ValveBiped.Bip01_L_Forearm",
    --["ValveBiped.Bip01_L_Ulna"] = "ValveBiped.Bip01_L_Ulna",
    --["ValveBiped.Bip01_L_Wrist"] = "ValveBiped.Bip01_L_Wrist",
    ["ValveBiped.Bip01_L_Hand"] = "ValveBiped.Bip01_L_Hand",
    ["ValveBiped.Bip01_L_Finger4"] = "ValveBiped.Bip01_L_Finger4",
    ["ValveBiped.Bip01_L_Finger41"] = "ValveBiped.Bip01_L_Finger41",
    ["ValveBiped.Bip01_L_Finger42"] = "ValveBiped.Bip01_L_Finger42",
    ["ValveBiped.Bip01_L_Finger3"] = "ValveBiped.Bip01_L_Finger3",
    ["ValveBiped.Bip01_L_Finger31"] = "ValveBiped.Bip01_L_Finger31",
    ["ValveBiped.Bip01_L_Finger32"] = "ValveBiped.Bip01_L_Finger32",
    ["ValveBiped.Bip01_L_Finger2"] = "ValveBiped.Bip01_L_Finger2",
    ["ValveBiped.Bip01_L_Finger21"] = "ValveBiped.Bip01_L_Finger21",
    ["ValveBiped.Bip01_L_Finger22"] = "ValveBiped.Bip01_L_Finger22",
    ["ValveBiped.Bip01_L_Finger1"] = "ValveBiped.Bip01_L_Finger1",
    ["ValveBiped.Bip01_L_Finger11"] = "ValveBiped.Bip01_L_Finger11",
    ["ValveBiped.Bip01_L_Finger12"] = "ValveBiped.Bip01_L_Finger12",
    ["ValveBiped.Bip01_L_Finger0"] = "ValveBiped.Bip01_L_Finger0",
    ["ValveBiped.Bip01_L_Finger01"] = "ValveBiped.Bip01_L_Finger01",
    ["ValveBiped.Bip01_L_Finger02"] = "ValveBiped.Bip01_L_Finger02",

    --["ValveBiped.Bip01_R_UpperArm"] = "ValveBiped.Bip01_R_UpperArm",
    --["ValveBiped.Bip01_R_Forearm"] = "ValveBiped.Bip01_R_Forearm",
    --["ValveBiped.Bip01_R_Ulna"] = "ValveBiped.Bip01_R_Ulna",
    --["ValveBiped.Bip01_R_Wrist"] = "ValveBiped.Bip01_R_Wrist",
    ["ValveBiped.Bip01_R_Hand"] = "ValveBiped.Bip01_R_Hand",
    ["ValveBiped.Bip01_R_Finger4"] = "ValveBiped.Bip01_R_Finger4",
    ["ValveBiped.Bip01_R_Finger41"] = "ValveBiped.Bip01_R_Finger41",
    ["ValveBiped.Bip01_R_Finger42"] = "ValveBiped.Bip01_R_Finger42",
    ["ValveBiped.Bip01_R_Finger3"] = "ValveBiped.Bip01_R_Finger3",
    ["ValveBiped.Bip01_R_Finger31"] = "ValveBiped.Bip01_R_Finger31",
    ["ValveBiped.Bip01_R_Finger32"] = "ValveBiped.Bip01_R_Finger32",
    ["ValveBiped.Bip01_R_Finger2"] = "ValveBiped.Bip01_R_Finger2",
    ["ValveBiped.Bip01_R_Finger21"] = "ValveBiped.Bip01_R_Finger21",
    ["ValveBiped.Bip01_R_Finger22"] = "ValveBiped.Bip01_R_Finger22",
    ["ValveBiped.Bip01_R_Finger1"] = "ValveBiped.Bip01_R_Finger1",
    ["ValveBiped.Bip01_R_Finger11"] = "ValveBiped.Bip01_R_Finger11",
    ["ValveBiped.Bip01_R_Finger12"] = "ValveBiped.Bip01_R_Finger12",
    ["ValveBiped.Bip01_R_Finger0"] = "ValveBiped.Bip01_R_Finger0",
    ["ValveBiped.Bip01_R_Finger01"] = "ValveBiped.Bip01_R_Finger01",
    ["ValveBiped.Bip01_R_Finger02"] = "ValveBiped.Bip01_R_Finger02",
}

local TPIKBonesRHDict = {
    ["ValveBiped.Bip01_R_Hand"] = "ValveBiped.Bip01_R_Hand",
    ["ValveBiped.Bip01_R_Finger4"] = "ValveBiped.Bip01_R_Finger4",
    ["ValveBiped.Bip01_R_Finger41"] = "ValveBiped.Bip01_R_Finger41",
    ["ValveBiped.Bip01_R_Finger42"] = "ValveBiped.Bip01_R_Finger42",
    ["ValveBiped.Bip01_R_Finger3"] = "ValveBiped.Bip01_R_Finger3",
    ["ValveBiped.Bip01_R_Finger31"] = "ValveBiped.Bip01_R_Finger31",
    ["ValveBiped.Bip01_R_Finger32"] = "ValveBiped.Bip01_R_Finger32",
    ["ValveBiped.Bip01_R_Finger2"] = "ValveBiped.Bip01_R_Finger2",
    ["ValveBiped.Bip01_R_Finger21"] = "ValveBiped.Bip01_R_Finger21",
    ["ValveBiped.Bip01_R_Finger22"] = "ValveBiped.Bip01_R_Finger22",
    ["ValveBiped.Bip01_R_Finger1"] = "ValveBiped.Bip01_R_Finger1",
    ["ValveBiped.Bip01_R_Finger11"] = "ValveBiped.Bip01_R_Finger11",
    ["ValveBiped.Bip01_R_Finger12"] = "ValveBiped.Bip01_R_Finger12",
    ["ValveBiped.Bip01_R_Finger0"] = "ValveBiped.Bip01_R_Finger0",
    ["ValveBiped.Bip01_R_Finger01"] = "ValveBiped.Bip01_R_Finger01",
    ["ValveBiped.Bip01_R_Finger02"] = "ValveBiped.Bip01_R_Finger02",
    ["R Hand"] = "ValveBiped.Bip01_R_Hand",
    ["R Finger0"] = "ValveBiped.Bip01_R_Finger0",
    ["R Finger01"] = "ValveBiped.Bip01_R_Finger01",
    ["R Finger02"] = "ValveBiped.Bip01_R_Finger02",
    ["R Finger1"] = "ValveBiped.Bip01_R_Finger1",
    ["R Finger11"] = "ValveBiped.Bip01_R_Finger11",
    ["R Finger12"] = "ValveBiped.Bip01_R_Finger12",
    ["R Finger2"] = "ValveBiped.Bip01_R_Finger2",
    ["R Finger21"] = "ValveBiped.Bip01_R_Finger21",
    ["R Finger22"] = "ValveBiped.Bip01_R_Finger22",
    ["R Finger3"] = "ValveBiped.Bip01_R_Finger3",
    ["R Finger31"] = "ValveBiped.Bip01_R_Finger31",
    ["R Finger32"] = "ValveBiped.Bip01_R_Finger32",
    ["R Finger4"] = "ValveBiped.Bip01_R_Finger4",
    ["R Finger41"] = "ValveBiped.Bip01_R_Finger41",
    ["R Finger42"] = "ValveBiped.Bip01_R_Finger42",
    ["Bip01 R Hand"] = "ValveBiped.Bip01_R_Hand",
    ["Bip01 R Finger0"] = "ValveBiped.Bip01_R_Finger0",
    ["Bip01 R Finger01"] = "ValveBiped.Bip01_R_Finger01",
    ["Bip01 R Finger02"] = "ValveBiped.Bip01_R_Finger02",
    ["Bip01 R Finger1"] = "ValveBiped.Bip01_R_Finger1",
    ["Bip01 R Finger11"] = "ValveBiped.Bip01_R_Finger11",
    ["Bip01 R Finger12"] = "ValveBiped.Bip01_R_Finger12",
    ["Bip01 R Finger2"] = "ValveBiped.Bip01_R_Finger2",
    ["Bip01 R Finger21"] = "ValveBiped.Bip01_R_Finger21",
    ["Bip01 R Finger22"] = "ValveBiped.Bip01_R_Finger22",
    ["Bip01 R Finger3"] = "ValveBiped.Bip01_R_Finger3",
    ["Bip01 R Finger31"] = "ValveBiped.Bip01_R_Finger31",
    ["Bip01 R Finger32"] = "ValveBiped.Bip01_R_Finger32",
    ["Bip01 R Finger4"] = "ValveBiped.Bip01_R_Finger4",
    ["Bip01 R Finger41"] = "ValveBiped.Bip01_R_Finger41",
    ["Bip01 R Finger42"] = "ValveBiped.Bip01_R_Finger42",
}

local TPIKBonesLHDict = {
    ["ValveBiped.Bip01_L_Hand"] = "ValveBiped.Bip01_L_Hand",
    ["ValveBiped.Bip01_L_Finger4"] = "ValveBiped.Bip01_L_Finger4",
    ["ValveBiped.Bip01_L_Finger41"] = "ValveBiped.Bip01_L_Finger41",
    ["ValveBiped.Bip01_L_Finger42"] = "ValveBiped.Bip01_L_Finger42",
    ["ValveBiped.Bip01_L_Finger3"] = "ValveBiped.Bip01_L_Finger3",
    ["ValveBiped.Bip01_L_Finger31"] = "ValveBiped.Bip01_L_Finger31",
    ["ValveBiped.Bip01_L_Finger32"] = "ValveBiped.Bip01_L_Finger32",
    ["ValveBiped.Bip01_L_Finger2"] = "ValveBiped.Bip01_L_Finger2",
    ["ValveBiped.Bip01_L_Finger21"] = "ValveBiped.Bip01_L_Finger21",
    ["ValveBiped.Bip01_L_Finger22"] = "ValveBiped.Bip01_L_Finger22",
    ["ValveBiped.Bip01_L_Finger1"] = "ValveBiped.Bip01_L_Finger1",
    ["ValveBiped.Bip01_L_Finger11"] = "ValveBiped.Bip01_L_Finger11",
    ["ValveBiped.Bip01_L_Finger12"] = "ValveBiped.Bip01_L_Finger12",
    ["ValveBiped.Bip01_L_Finger0"] = "ValveBiped.Bip01_L_Finger0",
    ["ValveBiped.Bip01_L_Finger01"] = "ValveBiped.Bip01_L_Finger01",
    ["ValveBiped.Bip01_L_Finger02"] = "ValveBiped.Bip01_L_Finger02",
    ["L Hand"] = "ValveBiped.Bip01_L_Hand",
    ["L Finger0"] = "ValveBiped.Bip01_L_Finger0",
    ["L Finger01"] = "ValveBiped.Bip01_L_Finger01",
    ["L Finger02"] = "ValveBiped.Bip01_L_Finger02",
    ["L Finger1"] = "ValveBiped.Bip01_L_Finger1",
    ["L Finger11"] = "ValveBiped.Bip01_L_Finger11",
    ["L Finger12"] = "ValveBiped.Bip01_L_Finger12",
    ["L Finger2"] = "ValveBiped.Bip01_L_Finger2",
    ["L Finger21"] = "ValveBiped.Bip01_L_Finger21",
    ["L Finger22"] = "ValveBiped.Bip01_L_Finger22",
    ["L Finger3"] = "ValveBiped.Bip01_L_Finger3",
    ["L Finger31"] = "ValveBiped.Bip01_L_Finger31",
    ["L Finger32"] = "ValveBiped.Bip01_L_Finger32",
    ["L Finger4"] = "ValveBiped.Bip01_L_Finger4",
    ["L Finger41"] = "ValveBiped.Bip01_L_Finger41",
    ["L Finger42"] = "ValveBiped.Bip01_L_Finger42",
    ["Bip01 L Hand"] = "ValveBiped.Bip01_L_Hand",
    ["Bip01 L Finger0"] = "ValveBiped.Bip01_L_Finger0",
    ["Bip01 L Finger01"] = "ValveBiped.Bip01_L_Finger01",
    ["Bip01 L Finger02"] = "ValveBiped.Bip01_L_Finger02",
    ["Bip01 L Finger1"] = "ValveBiped.Bip01_L_Finger1",
    ["Bip01 L Finger11"] = "ValveBiped.Bip01_L_Finger11",
    ["Bip01 L Finger12"] = "ValveBiped.Bip01_L_Finger12",
    ["Bip01 L Finger2"] = "ValveBiped.Bip01_L_Finger2",
    ["Bip01 L Finger21"] = "ValveBiped.Bip01_L_Finger21",
    ["Bip01 L Finger22"] = "ValveBiped.Bip01_L_Finger22",
    ["Bip01 L Finger3"] = "ValveBiped.Bip01_L_Finger3",
    ["Bip01 L Finger31"] = "ValveBiped.Bip01_L_Finger31",
    ["Bip01 L Finger32"] = "ValveBiped.Bip01_L_Finger32",
    ["Bip01 L Finger4"] = "ValveBiped.Bip01_L_Finger4",
    ["Bip01 L Finger41"] = "ValveBiped.Bip01_L_Finger41",
    ["Bip01 L Finger42"] = "ValveBiped.Bip01_L_Finger42",
}

local TPIKBonesRHDictTranslate = {
    ["ValveBiped.Bip01_R_Hand"] = "ValveBiped.Bip01_L_Hand",
    ["ValveBiped.Bip01_R_Finger4"] = "ValveBiped.Bip01_L_Finger4",
    ["ValveBiped.Bip01_R_Finger41"] = "ValveBiped.Bip01_L_Finger41",
    ["ValveBiped.Bip01_R_Finger42"] = "ValveBiped.Bip01_L_Finger42",
    ["ValveBiped.Bip01_R_Finger3"] = "ValveBiped.Bip01_L_Finger3",
    ["ValveBiped.Bip01_R_Finger31"] = "ValveBiped.Bip01_L_Finger31",
    ["ValveBiped.Bip01_R_Finger32"] = "ValveBiped.Bip01_L_Finger32",
    ["ValveBiped.Bip01_R_Finger2"] = "ValveBiped.Bip01_L_Finger2",
    ["ValveBiped.Bip01_R_Finger21"] = "ValveBiped.Bip01_L_Finger21",
    ["ValveBiped.Bip01_R_Finger22"] = "ValveBiped.Bip01_L_Finger22",
    ["ValveBiped.Bip01_R_Finger1"] = "ValveBiped.Bip01_L_Finger1",
    ["ValveBiped.Bip01_R_Finger11"] = "ValveBiped.Bip01_L_Finger11",
    ["ValveBiped.Bip01_R_Finger12"] = "ValveBiped.Bip01_L_Finger12",
    ["ValveBiped.Bip01_R_Finger0"] = "ValveBiped.Bip01_L_Finger0",
    ["ValveBiped.Bip01_R_Finger01"] = "ValveBiped.Bip01_L_Finger01",
    ["ValveBiped.Bip01_R_Finger02"] = "ValveBiped.Bip01_L_Finger02",
    ["R Hand"] = "ValveBiped.Bip01_L_Hand",
    ["R Finger0"] = "ValveBiped.Bip01_L_Finger0",
    ["R Finger01"] = "ValveBiped.Bip01_L_Finger01",
    ["R Finger02"] = "ValveBiped.Bip01_L_Finger02",
    ["R Finger1"] = "ValveBiped.Bip01_L_Finger1",
    ["R Finger11"] = "ValveBiped.Bip01_L_Finger11",
    ["R Finger12"] = "ValveBiped.Bip01_L_Finger12",
    ["R Finger2"] = "ValveBiped.Bip01_L_Finger2",
    ["R Finger21"] = "ValveBiped.Bip01_L_Finger21",
    ["R Finger22"] = "ValveBiped.Bip01_L_Finger22",
    ["R Finger3"] = "ValveBiped.Bip01_L_Finger3",
    ["R Finger31"] = "ValveBiped.Bip01_L_Finger31",
    ["R Finger32"] = "ValveBiped.Bip01_L_Finger32",
    ["R Finger4"] = "ValveBiped.Bip01_L_Finger4",
    ["R Finger41"] = "ValveBiped.Bip01_L_Finger41",
    ["R Finger42"] = "ValveBiped.Bip01_L_Finger42",
    ["Bip01 R Hand"] = "ValveBiped.Bip01_L_Hand",
    ["Bip01 R Finger0"] = "ValveBiped.Bip01_L_Finger0",
    ["Bip01 R Finger01"] = "ValveBiped.Bip01_L_Finger01",
    ["Bip01 R Finger02"] = "ValveBiped.Bip01_L_Finger02",
    ["Bip01 R Finger1"] = "ValveBiped.Bip01_L_Finger1",
    ["Bip01 R Finger11"] = "ValveBiped.Bip01_L_Finger11",
    ["Bip01 R Finger12"] = "ValveBiped.Bip01_L_Finger12",
    ["Bip01 R Finger2"] = "ValveBiped.Bip01_L_Finger2",
    ["Bip01 R Finger21"] = "ValveBiped.Bip01_L_Finger21",
    ["Bip01 R Finger22"] = "ValveBiped.Bip01_L_Finger22",
    ["Bip01 R Finger3"] = "ValveBiped.Bip01_L_Finger3",
    ["Bip01 R Finger31"] = "ValveBiped.Bip01_L_Finger31",
    ["Bip01 R Finger32"] = "ValveBiped.Bip01_L_Finger32",
    ["Bip01 R Finger4"] = "ValveBiped.Bip01_L_Finger4",
    ["Bip01 R Finger41"] = "ValveBiped.Bip01_L_Finger41",
    ["Bip01 R Finger42"] = "ValveBiped.Bip01_L_Finger42",
}

hg.TPIKBonesRHDict = TPIKBonesRHDict
hg.TPIKBonesLHDict = TPIKBonesLHDict
hg.TPIKBonesRHDictTranslate = TPIKBonesRHDictTranslate

hg.TPIKBones = TPIKBones
hg.TPIKBonesTranslate = TPIKBonesTranslate

hg.TPIKBonesOther = {
    "ValveBiped.Bip01_R_Clavicle",
    "ValveBiped.Bip01_R_UpperArm",
    "ValveBiped.Bip01_R_Forearm",
    "ValveBiped.Bip01_L_Clavicle",
    "ValveBiped.Bip01_L_UpperArm",
    "ValveBiped.Bip01_L_Forearm"
}

local TPIKBonesRH = {
    "ValveBiped.Bip01_R_Hand",
    "ValveBiped.Bip01_R_Finger4",
    "ValveBiped.Bip01_R_Finger41",
    "ValveBiped.Bip01_R_Finger42",
    "ValveBiped.Bip01_R_Finger3",
    "ValveBiped.Bip01_R_Finger31",
    "ValveBiped.Bip01_R_Finger32",
    "ValveBiped.Bip01_R_Finger2",
    "ValveBiped.Bip01_R_Finger21",
    "ValveBiped.Bip01_R_Finger22",
    "ValveBiped.Bip01_R_Finger1",
    "ValveBiped.Bip01_R_Finger11",
    "ValveBiped.Bip01_R_Finger12",
    "ValveBiped.Bip01_R_Finger0",
    "ValveBiped.Bip01_R_Finger01",
    "ValveBiped.Bip01_R_Finger02",
}

hg.TPIKBonesRH = TPIKBonesRH

local TPIKBonesLH = {
    "ValveBiped.Bip01_L_Hand",
    "ValveBiped.Bip01_L_Finger4",
    "ValveBiped.Bip01_L_Finger41",
    "ValveBiped.Bip01_L_Finger42",
    "ValveBiped.Bip01_L_Finger3",
    "ValveBiped.Bip01_L_Finger31",
    "ValveBiped.Bip01_L_Finger32",
    "ValveBiped.Bip01_L_Finger2",
    "ValveBiped.Bip01_L_Finger21",
    "ValveBiped.Bip01_L_Finger22",
    "ValveBiped.Bip01_L_Finger1",
    "ValveBiped.Bip01_L_Finger11",
    "ValveBiped.Bip01_L_Finger12",
    "ValveBiped.Bip01_L_Finger0",
    "ValveBiped.Bip01_L_Finger01",
    "ValveBiped.Bip01_L_Finger02",
}

hg.TPIKBonesLH = TPIKBonesLH

local math, Vector, Angle, util, IsValid, CurTime, game, FrameTime, LerpAngle = math, Vector, Angle, util, IsValid, CurTime, game, FrameTime, LerpAngle
local math_Clamp = math.Clamp

local developer = GetConVar("developer")

local PrikolModel = {
    ["models/male_09.mdl"] = true,
    ["models/player/zcity/male_04.mdl"] = true
}

local vecUpX, vecUpZ, vecUpY, vecZero, angZero = Vector(1, 0, 0), Vector(0, 0, 1), Vector(0, 1, 0), Vector(0, 0, 0), Angle(0, 0, 0)
function hg._DeprecatedDoTPIK(ply, ent, rhmat, lhmat)
    local ent = IsValid(ent) and ent or ply
    ply.lastTPIK = ply.lastTPIK or SysTime()
    local dt = SysTime() - ply.lastTPIK
    
    local shouldfullupdate = true
    if dt > 0.01 then
        ply.lastTPIK = SysTime()

        shouldfullupdate = true
    end

    local ply_spine_index = ply:LookupBone("ValveBiped.Bip01_Spine4")
    if !ply_spine_index then return end
    local ply_spine_matrix = ent:GetBoneMatrix(ply_spine_index)

    local ply_head_index = ply:LookupBone("ValveBiped.Bip01_Head1")
    if !ply_head_index then return end
    local ply_head_matrix = ent:GetBoneMatrix(ply_head_index)

	local self = ply:GetActiveWeapon()
    local lhik2 = ((IsValid(self) and self.lhandik) or ply:InVehicle()) and hg.CanUseLeftHand(ply)
    local rhik2 = ((IsValid(self) and self.rhandik) or ply:InVehicle()) and hg.CanUseRightHand(ply)
    
    ply.lerp_lh = LerpFT(0.1, ply.lerp_lh or 1, lhik2 and 1 or 0.001)
    ply.lerp_rh = LerpFT(0.1, ply.lerp_rh or 1, rhik2 and 1 or 0.001)
    
    local rhik = ply.lerp_rh > 0.01
    local lhik = ply.lerp_lh > 0.01
    
    if not rhik and not lhik then return end

    local ply_l_upperarm_index = ply:LookupBone("ValveBiped.Bip01_L_UpperArm")
    local ply_r_upperarm_index = ply:LookupBone("ValveBiped.Bip01_R_UpperArm")
    local ply_l_forearm_index = ply:LookupBone("ValveBiped.Bip01_L_Forearm")
    local ply_r_forearm_index = ply:LookupBone("ValveBiped.Bip01_R_Forearm")
    local ply_l_hand_index = ply:LookupBone("ValveBiped.Bip01_L_Hand")
    local ply_r_hand_index = ply:LookupBone("ValveBiped.Bip01_R_Hand")

    if !ply_l_upperarm_index then return end
    if !ply_r_upperarm_index then return end
    if !ply_l_forearm_index then return end
    if !ply_r_forearm_index then return end
    if !ply_l_hand_index then return end
    if !ply_r_hand_index then return end

    local eyepos, eyeang = ply:EyePos(), ply:GetAimVector():Angle()
    local headpos = ply_head_matrix:GetTranslation()

    local ply_r_upperarm_matrix = ent:GetBoneMatrix(ply_r_upperarm_index)
    local ply_r_forearm_matrix = ent:GetBoneMatrix(ply_r_forearm_index)
    local ply_r_hand_matrix = ent:GetBoneMatrix(ply_r_hand_index)
    
    local ply_l_upperarm_matrix = ent:GetBoneMatrix(ply_l_upperarm_index)
    local ply_l_forearm_matrix = ent:GetBoneMatrix(ply_l_forearm_index)
    local ply_l_hand_matrix = ent:GetBoneMatrix(ply_l_hand_index)

    if not ply_r_hand_matrix or not ply_l_hand_matrix then return end

    local limblength = ply:BoneLength(ply_l_forearm_index)
    local limblength2 = ply:BoneLength(ply_l_upperarm_index)
    if !limblength or limblength == 0 then limblength = 12 end

    local r_upperarm_length = limblength
    local r_forearm_length = limblength
    local l_upperarm_length = limblength
    local l_forearm_length = limblength

    local ply_r_upperarm_pos, ply_r_forearm_pos, ply_r_upperarm_angle, ply_r_forearm_angle

    if not rhik2 then
        local lpos, _ = WorldToLocal(ply_r_hand_matrix:GetTranslation(), angle_zero, eyepos, eyeang)
        ply.last_rh_pos = lpos

        if ply.last_rh_pos2 then
            local pos, _ = LocalToWorld(ply.last_rh_pos2, angle_zero, eyepos, eyeang)
            ply_r_hand_matrix:SetTranslation(Lerp(ply.lerp_rh, ply_r_hand_matrix:GetTranslation(), pos))
        end
    else
        local lpos, _ = WorldToLocal(ply_r_hand_matrix:GetTranslation(), angle_zero, eyepos, eyeang)
        ply.last_rh_pos2 = lpos
        
        if ply.last_rh_pos then
            local pos, _ = LocalToWorld(ply.last_rh_pos, angle_zero, eyepos, eyeang)
            ply_r_hand_matrix:SetTranslation(Lerp(ply.lerp_rh, pos, ply_r_hand_matrix:GetTranslation()))
        end
    end

    local r_arm_startingpos = ply_r_upperarm_matrix:GetTranslation()
    local offset = vector_origin
    local r_arm_endpos = ply_r_hand_matrix:GetTranslation() + offset
    
    local angasd = ent:GetBoneMatrix(ent:LookupBone("ValveBiped.Bip01_Head1")):GetAngles()
    angasd:RotateAroundAxis(angasd:Up(), -90)
    angasd:RotateAroundAxis(angasd:Forward(), -90)
    --debugoverlay.Line(r_arm_startingpos + vector_up * 10, r_arm_startingpos + vector_up * 10 + angasd:Right() * 10, 1, color_white)
    //local _, angasd = LocalToWorld(vector_origin, Angle(180, 90, 90), vector_origin, angasd)
    if shouldfullupdate or !ply.ply_r_upperarm_pos then
        ply_r_upperarm_pos, ply_r_forearm_pos, ply_r_upperarm_angle, ply_r_forearm_angle = hg.Solve2PartIK(r_arm_startingpos, r_arm_endpos, r_upperarm_length, r_forearm_length, ply_r_upperarm_matrix, ply_r_hand_matrix, -1, ply_spine_matrix, angasd, ply_r_hand_matrix:GetAngles())

        ply.ply_r_upperarm_pos, ply.ply_r_upperarm_angle = WorldToLocal(ply_r_upperarm_pos, ply_r_upperarm_angle, headpos, eyeang)
        ply.ply_r_forearm_pos, ply.ply_r_forearm_angle = WorldToLocal(ply_r_forearm_pos, ply_r_forearm_angle, headpos, eyeang)
    else
        ply_r_upperarm_pos, ply_r_upperarm_angle = LocalToWorld(ply.ply_r_upperarm_pos, ply.ply_r_upperarm_angle, headpos, eyeang)
        ply_r_forearm_pos, ply_r_forearm_angle = LocalToWorld(ply.ply_r_forearm_pos, ply.ply_r_forearm_angle, headpos, eyeang)
    end
    ply_r_forearm_angle:RotateAroundAxis(ply_r_forearm_angle:Forward(), -45)

    ply_r_upperarm_matrix:SetAngles(LerpAngle(ply.lerp_rh, ply_r_upperarm_matrix:GetAngles(), ply_r_upperarm_angle))
    ply_r_forearm_matrix:SetAngles(LerpAngle(ply.lerp_rh, ply_r_forearm_matrix:GetAngles(), ply_r_forearm_angle))
    ply_r_forearm_matrix:SetTranslation(LerpVector(ply.lerp_rh, ply_r_forearm_matrix:GetTranslation(), ply_r_upperarm_pos))

    if rhik then
        hg.bone_apply_matrix(ent, ply_r_upperarm_index, ply_r_upperarm_matrix, ply_r_forearm_index)
        hg.bone_apply_matrix(ent, ply_r_forearm_index, ply_r_forearm_matrix, ply_r_hand_index)
        ply_r_hand_matrix:SetTranslation(ply_r_forearm_pos - offset)
        hg.bone_apply_matrix(ent, ply_r_hand_index, ply_r_hand_matrix)

        if IsValid(ply.OldRagdoll) then
            hg.bone_apply_matrix(ply, ply_r_upperarm_index, ply_r_upperarm_matrix, ply_r_forearm_index)
            hg.bone_apply_matrix(ply, ply_r_forearm_index, ply_r_forearm_matrix, ply_r_hand_index)
            hg.bone_apply_matrix(ply, ply_r_hand_index, ply_r_hand_matrix)
        end

        local wrst = ent:LookupBone("ValveBiped.Bip01_R_Wrist")
        local wmat = wrst and ent:GetBoneMatrix(wrst)
        if wrst and wmat then
            wmat:SetAngles(ply_r_forearm_angle)
            ent:SetBoneMatrix(wrst, wmat)
        end
 
        local wrst = ent:LookupBone("ValveBiped.Bip01_R_Ulna")
        local wmat = wrst and ent:GetBoneMatrix(wrst)
        if wrst and wmat then
            wmat:SetAngles(ply_r_forearm_angle)
            ent:SetBoneMatrix(wrst, wmat)
        end
    end

    local ply_l_upperarm_pos, ply_l_forearm_pos, ply_l_upperarm_angle, ply_l_forearm_angle

    if not lhik2 or ply.pullingTowards then
        local lpos, _ = WorldToLocal(ply_l_hand_matrix:GetTranslation(), angle_zero, eyepos, eyeang)
        ply.last_lh_pos = lpos
        
        if ply.last_lh_pos2 then
            local pos, _ = LocalToWorld(ply.last_lh_pos2, angle_zero, eyepos, eyeang)
            
            local lerp = ply.lerp_lh
            
            if ply.pullingTowards then
                if not IsValid(self) or not self.GetWM or not IsValid(self:GetWM()) || self != ply.pullingTowardsWeapon || (ply.pullingTowardsStart and ((ply.pullingTowardsStart + ply.pullingTowardsTime) < CurTime())) then
                    if ply.pullingTowardsCallback and IsValid(self) and self.GetWM and IsValid(self:GetWM()) and self == ply.pullingTowardsWeapon then
                        ply.pullingTowardsCallback(self)
                        ply.pullingTowardsCallback = nil
                    end

                    ply.pullingTowards = nil
                    ply.pullingTowardsStart = nil
                    ply.pullingTowardsTime = nil
                    ply.pullingTowardsWeapon = nil

                    if IsValid(ply.pullingTowardsModel) then
                        ply.pullingTowardsModel:Remove()
                    end

                    ply.pullingTowardsModel = nil
                    ply.pullingTowardsOffsets = nil
                else
                    lerp = math.ease.InOutSine(1 - math.abs(((ply.pullingTowardsStart + ply.pullingTowardsTime - CurTime()) / ply.pullingTowardsTime) * 2 - 1))
                    
                    local ang = ent:GetBoneMatrix(ent:LookupBone("ValveBiped.Bip01_Spine2")):GetAngles()
                    ang:RotateAroundAxis(ang:Right(), -90)
                    ang:RotateAroundAxis(ang:Up(), 90)
                    ang:RotateAroundAxis(ang:Right(), -30)

                    ply_l_hand_matrix:SetTranslation(LerpVector(lerp, ply_l_hand_matrix:GetTranslation(), (ent:GetBoneMatrix(ent:LookupBone(ply.pullingTowards)):GetTranslation() + ent:GetBoneMatrix(ent:LookupBone(ply.pullingTowards)):GetAngles():Right() * -4 + ent:GetBoneMatrix(ent:LookupBone(ply.pullingTowards)):GetAngles():Up() * 5) or pos))
                    ply_l_hand_matrix:SetAngles(LerpAngle(math.min(lerp * 2,1), ply_l_hand_matrix:GetAngles(), ang))

                    if ((((ply.pullingTowardsStart + ply.pullingTowardsTime - CurTime()) / ply.pullingTowardsTime) * 2 - 1) < 0) then// || ply.pullingMagNow then
                        if IsValid(ply.pullingTowardsModel) and ply.pullingTowardsOffsets then
                            local pos2, ang2 = LocalToWorld(ply.pullingTowardsOffsets[1], ply.pullingTowardsOffsets[2], ply_l_hand_matrix:GetTranslation(), ply_l_hand_matrix:GetAngles())
                            local lerp = math.max(((((1 - (ply.pullingTowardsStart + ply.pullingTowardsTime - CurTime()) / ply.pullingTowardsTime)) - 0.5) * 2 - 0.6) / 0.4,0)
                            
                            local pos1, ang1 = LocalToWorld(ply.pullingTowardsOffsets[4], ply.pullingTowardsOffsets[5], self:GetWM():GetBoneMatrix(ply.pullingTowardsOffsets[3]):GetTranslation(), self:GetWM():GetBoneMatrix(ply.pullingTowardsOffsets[3]):GetAngles())
                            ang1:RotateAroundAxis(ang1:Up(),-90)
                            
                            local pos = LerpVector(lerp, pos2, pos1)
                            local ang = LerpAngle(lerp, ang2, ang1)
                            
                            ply.pullingTowardsModel:SetPos(pos)
                            ply.pullingTowardsModel:SetAngles(ang)
                            ply.pullingTowardsModel:DrawModel()
                        end
                    end
                end
            else
                local pos, _ = LocalToWorld(ply.last_lh_pos2, angle_zero, eyepos, eyeang)
                ply_l_hand_matrix:SetTranslation(Lerp(ply.lerp_lh, ply_l_hand_matrix:GetTranslation(), pos))
            end
        end
    else
        local lpos, _ = WorldToLocal(ply_l_hand_matrix:GetTranslation(), angle_zero, eyepos, eyeang)
        ply.last_lh_pos2 = lpos
        
        if ply.last_lh_pos then
            local pos, _ = LocalToWorld(ply.last_lh_pos, angle_zero, eyepos, eyeang)
            ply_l_hand_matrix:SetTranslation(LerpVector(ply.lerp_lh, pos, ply_l_hand_matrix:GetTranslation()))
        end
    end

    if IsValid(self.OwOmodel) and developer:GetBool() and lply:IsSuperAdmin() and self.lmagpos3 then
        local hand = ply_l_hand_matrix
        local pos, ang = LocalToWorld(self.lmagpos3, self.lmagang3, hand:GetTranslation(), hand:GetAngles())
        self.OwOmodel:SetPos(pos)
        self.OwOmodel:SetAngles(ang)
        self.OwOmodel:SetupBones()
        self.OwOmodel:DrawModel()
    end

    local l_arm_startingpos = ply_l_upperarm_matrix:GetTranslation()
    
    local offset = vector_origin
    local l_arm_endpos = ply_l_hand_matrix:GetTranslation() + offset
    
    if shouldfullupdate or !ply.ply_l_upperarm_pos then
        ply_l_upperarm_pos, ply_l_forearm_pos, ply_l_upperarm_angle, ply_l_forearm_angle = hg.Solve2PartIK(l_arm_startingpos, l_arm_endpos, l_upperarm_length, l_forearm_length, ply_l_upperarm_matrix, ply_l_hand_matrix, 1, ply_spine_matrix, angasd, ply_l_hand_matrix:GetAngles())

        ply.ply_l_upperarm_pos, ply.ply_l_upperarm_angle = WorldToLocal(ply_l_upperarm_pos, ply_l_upperarm_angle, headpos, eyeang)
        ply.ply_l_forearm_pos, ply.ply_l_forearm_angle = WorldToLocal(ply_l_forearm_pos, ply_l_forearm_angle, headpos, eyeang)
    else
        ply_l_upperarm_pos, ply_l_upperarm_angle = LocalToWorld(ply.ply_l_upperarm_pos, ply.ply_l_upperarm_angle, headpos, eyeang)
        ply_l_forearm_pos, ply_l_forearm_angle = LocalToWorld(ply.ply_l_forearm_pos, ply.ply_l_forearm_angle, headpos, eyeang)
    end
    ply_l_forearm_angle:RotateAroundAxis(ply_l_forearm_angle:Forward(), -45)
    if PrikolModel[ply:GetModel()] and ply:GetBodygroup(4) == 1 then
        local prikolAng = ply_l_hand_matrix:GetAngles()
        prikolAng[1] = 0
        prikolAng[2] = 0
        prikolAng[3] =  math.max(prikolAng[3],0)  
        ply_l_forearm_angle = ply_l_forearm_angle + prikolAng * 1.5
        ply_l_upperarm_angle = ply_l_upperarm_angle + prikolAng * 1
    end
    
    ply_l_upperarm_matrix:SetAngles(LerpAngle(ply.lerp_lh, ply_l_upperarm_matrix:GetAngles(), ply_l_upperarm_angle))
    ply_l_forearm_matrix:SetAngles(LerpAngle(ply.lerp_lh, ply_l_forearm_matrix:GetAngles(), ply_l_forearm_angle))
    ply_l_forearm_matrix:SetTranslation(LerpVector(ply.lerp_lh, ply_l_forearm_matrix:GetTranslation(), ply_l_upperarm_pos))

    //debugoverlay.Line(l_arm_startingpos, ply_l_upperarm_pos, 1, color_white)
    //debugoverlay.Line(ply_l_upperarm_pos, ply_l_forearm_pos, 1, color_white)

    if lhik then
        hg.bone_apply_matrix(ent, ply_l_upperarm_index, ply_l_upperarm_matrix, ply_l_forearm_index)
        hg.bone_apply_matrix(ent, ply_l_forearm_index, ply_l_forearm_matrix, ply_l_hand_index)
        ply_l_hand_matrix:SetTranslation(ply_l_forearm_pos - offset)
        hg.bone_apply_matrix(ent, ply_l_hand_index, ply_l_hand_matrix)
        
        if IsValid(ply.OldRagdoll) then
            hg.bone_apply_matrix(ply, ply_l_upperarm_index, ply_l_upperarm_matrix, ply_l_forearm_index)
            hg.bone_apply_matrix(ply, ply_l_forearm_index, ply_l_forearm_matrix, ply_l_hand_index)
            hg.bone_apply_matrix(ply, ply_l_hand_index, ply_l_hand_matrix)
        end

        local wrst = ent:LookupBone("ValveBiped.Bip01_L_Wrist")
        local wmat = wrst and ent:GetBoneMatrix(wrst)
        if wrst and wmat then
            wmat:SetAngles(ply_l_forearm_angle)
            ent:SetBoneMatrix(wrst, wmat)
        end

        local wrst = ent:LookupBone("ValveBiped.Bip01_L_Ulna")
        local wmat = wrst and ent:GetBoneMatrix(wrst)
        if wrst and wmat then
           wmat:SetAngles(ply_l_forearm_angle)
           ent:SetBoneMatrix(wrst, wmat)
        end
    end

    self.lhandik = false
    self.rhandik = false
end

local cached_huy = {}

--local hg_coolgloves = ConVarExists("hg_coolgloves") and GetConVar("hg_coolgloves") or CreateClientConVar("hg_coolgloves", 0, true, false, "Enable cool gloves (only firstperson) (laggy)", 0, 1)
--local hg_change_gloves = ConVarExists("hg_change_gloves") and GetConVar("hg_change_gloves") or CreateClientConVar("hg_change_gloves", 1, true, false, "Change cool gloves model (only with hg_coolgloves enabled)", 0, 5)

local vector_small = Vector(0,0,0)
local vector_small2 = Vector(0.001,0.001,0.001)

--[[local gloves = {
	[0] = Model("models/weapons/c_arms_citizen.mdl"),
	[1] = Model("models/weapons/c_arms_combine.mdl"),
	[2] = Model("models/epangelmatikes/e3_elite_suit.mdl"),
	[3] = Model("models/pms/quantum_break/characters/operators/monarchoperator01playermodel.mdl"),
	[4] = Model("models/kuma96/gta5_splintercell/gta5_splintercell_pm.mdl"),
	[5] = Model("models/blacklist/spy1.mdl"),
}

for k, v in ipairs(gloves) do
	util.PrecacheModel(v)
end

local blackmans = {
	["models/player/corpse1.mdl"] = true,
	["models/player/group01/female_03.mdl"] = true,
	["models/player/group01/male_01.mdl"] = true,
	["models/player/group01/male_03.mdl"] = true,
	["models/player/group03/male_01.mdl"] = true,
	["models/player/group03/male_03.mdl"] = true,
	["models/player/group03m/male_01.mdl"] = true,
	["models/player/group03m/male_03.mdl"] = true,
	["models/monolithservers/mpd/male_01.mdl"] = true,
	["models/monolithservers/mpd/male_03.mdl"] = true,
	["models/monolithservers/mpd/female_03.mdl"] = true,
}]]

local hg, LocalToWorld = hg, LocalToWorld
local durachok = "models/epangelmatikes/e3_elite_suit.mdl"

--hook.Add("PostDrawPlayerRagdoll", "!!!!!!!zcity_PostDrawPlayerRagdollmain", function(ent, ply)
local ang_head1, ang_head2 = Angle(-90, 0, 220), Angle(-90, 0, -30)
-- True while a player is in the stuck-weapon pull minigame. The pull owns the
-- arm pose (the late attack gesture), so the normal weapon hand IK must not run
-- on top of it and drag the arms back to the idle hold.
local function IsStuckPulling(ply)
    return IsValid(ply) and ply.GetNWFloat
        and (ply:GetNWFloat("HG_StuckPullUntil", 0) or 0) > CurTime()
end

function hg.MainTPIKFunction(ent, ply, wpn)
    if not IsValid(ply) then return end
    if not ply:IsPlayer() then return end
    if not ply.InVehicle then return end
    -- getting up: the animation has the arms, unless E is held to use the gun
    if ply:GetNWFloat("InGetup", 0) > CurTime() and not ply:GetNWBool("GetupAim", false) then return end
    if ply:GetNWFloat("WWE_AnimUntil", 0) > CurTime() then return end
    -- The pull pose owns the arms; applying weapon hand IK here would snap
    -- them back to the idle hold and hide the frozen attack gesture.
    if IsStuckPulling(ply) then return end
    
    //local systime = SysTime()
    local should = hg.ShouldTPIK(ply)
    //print("shouldtpik func: ", SysTime() - systime)

    if should then
        if ent != ply then
            //ent:SetupBones()
        end
        
        //local systime = SysTime()
        if wpn.SetHandPos then
            wpn:SetHandPos()
        end

        -- While faked and holding Ctrl the legs own the input. The fake-fist
        -- target sits at the eye and stretches the arms, so leave those to
        -- physics; a real weapon must still get its hand IK or the first-person
        -- arms disappear when Ctrl is held.
        if IsValid(wpn) and IsValid(ply.FakeRagdoll) and ply:KeyDown(IN_DUCK)
            and (wpn.GetFists and wpn:GetFists()) then
            wpn.rhandik = false
            wpn.lhandik = false
        end

        -- bending down to something, or giving at the knees (cl_item_hands.lua)
        if hg.BodyDip then hg.BodyDip(ply, ent, wpn) end

        //print("sethandpos: ", SysTime() - systime)
        
        if ply:InVehicle() then
            --print(ply:IsDrivingSimfphys())
            local Car = ply.IsDrivingSimfphys and ply.GetSimfphys and ply:IsDrivingSimfphys() and IsValid(ply:GetSimfphys()) and ply:GetSimfphys() or (ply.GlideGetVehicle and IsValid(ply:GlideGetVehicle()) and ply:GlideGetSeatIndex() == 1 and ply:GlideGetVehicle() ) or ply:GetVehicle()
            if(IsValid(Car))then
                Car:SetupBones()
                local bone,adjust = hg.GetCarSteering(Car)
                --print(adjust)
                
                if bone and Car:GetBoneMatrix(bone) and wpn and not wpn.reload then
                    local pos, ang = Car:GetBoneMatrix(bone):GetTranslation(), Car:GetBoneMatrix(bone):GetAngles()

                    pos, ang = LocalToWorld(adjust[1], adjust[2], pos, ang)

                    wpn.lhandik = true

                    hg.DragLeftHand_Ex(ent,wpn,pos,ang)
                    if not IsValid(wpn) and adjust[3] then
                        pos, ang = Car:GetBoneMatrix(bone):GetTranslation(), Car:GetBoneMatrix(bone):GetAngles()
                        pos, ang = LocalToWorld(adjust[3], adjust[4], pos, ang)
                        ply.lerp_rh = 1
                        wpn.rhandik = true
                        hg.DragRightHand_Ex(ent,wpn,pos,ang)
                    end
                end
            end
            
            --hg.DragHandsToPos(ent,self,ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_L_Hand")):GetTranslation(),false,0,vector_up,angle_zero,ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_L_Hand")):GetAngles())
        end

        //local systime = SysTime()
        hg.FlashlightPos(ply)
        //print("FlashlightPos: ", SysTime() - systime)

        //local systime = SysTime()
        if IsValid(wpn) and (wpn:GetClass() ~= "weapon_hands_sh") and IsValid(ply:GetNetVar("carryent2")) then
            hg.DragHands(ply,wpn)
        end
		
		if IsValid(wpn) and wpn:GetClass() == "weapon_hands_sh" and ply:GetNetVar("headcrab") then
			local bone_matrix = ent:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_Head1"))
			local pos, ang = bone_matrix:GetTranslation(), bone_matrix:GetAngles()
			hg.DragHandsToPos(ply, ply:GetActiveWeapon(), pos + ang:Right() * 7 - ang:Forward() * 5, true, 5.5, ang:Right(), ang_head1, ang_head2)
		end

		-- holding a caught kick: both hands on the kicker's leg (melee_combat/cl_melee_combat.lua)
		if hg.KickCatchHands then
			hg.KickCatchHands(ply, ent, wpn)
		end

		-- looting: one hand holds the body / box, the other digs in and pulls
		-- things out (cl_frac_loot_menu.lua)
		if hg.LootHands then
			hg.LootHands(ply, ent, wpn)
		end

		-- Evaluate: looking over the palms (cl_evaluate.lua)
		if hg.EvalHands then
			hg.EvalHands(ply, ent, wpn)
		end

		-- clutching an opened wrist / a slit throat (cl_frac_hands.lua)
		if hg.WristHands then
			hg.WristHands(ply, ent, wpn)
			hg.NeckHands(ply, ent, wpn)
		end

		-- an arm round someone's neck (fake/cl_chokehold.lua)
		if hg.ChokeHands then
			hg.ChokeHands(ply, ent, wpn)
		end

		-- wiping a bloody nose (autorun/sh_nosebleed.lua)
		if hg.NoseHands then
			hg.NoseHands(ply, ent, wpn)
		end

		-- picking something up, letting something go (cl_item_hands.lua)
		if hg.ItemHands then
			hg.ItemHands(ply, ent, wpn)
		end
        
        //print("DragHands: ", SysTime() - systime)
        hg.DoZManip(ent, ply)
        //local systime = SysTime()
        hg.DoTPIK(ply, ent)
        if hg.EvalFingers then hg.EvalFingers(ply, ent) end
        if hg.FracHands then hg.FracHands.AfterIK(ply, ent) end
        --hg._DeprecatedDoTPIK(ply, ent)
        //print("DoTPIK: ", SysTime() - systime)
    end

    if ent ~= ply and ent.organism and ent.organism.stamina and ent.organism.stamina[1] then
        local stammul = math_Clamp(1 - ent.organism.stamina[1] / 90, 0, 1)

        local holdingrh = ent:GetManipulateBoneAngles(ent:LookupBone("ValveBiped.Bip01_R_Finger11"))[2] < 0
        if holdingrh then
            local rh = ent:LookupBone("ValveBiped.Bip01_R_Hand")
            local rhmat = ent:GetBoneMatrix(rh)

            rhmat:SetTranslation(rhmat:GetTranslation() + VectorRand(-0.2, 0.2) * stammul)

            hg.bone_apply_matrix(ent, rh, rhmat)
        end
        
        local holdinglh = ent:GetManipulateBoneAngles(ent:LookupBone("ValveBiped.Bip01_L_Finger11"))[2] < 0
        if holdinglh then
            local lh = ent:LookupBone("ValveBiped.Bip01_L_Hand")
            local lhmat = ent:GetBoneMatrix(lh)

            lhmat:SetTranslation(lhmat:GetTranslation() + VectorRand(-0.2, 0.2) * stammul)

            hg.bone_apply_matrix(ent, lh, lhmat)
        end
    end
end

--[[hook.Add("IKPoleLeftArm", "asdasdr", function(ply, ent, pos, segments)
    return vector_origin
end)--]]

function hg.CoolGloves(ent, ply)
    if not hg_coolgloves:GetBool() then return end

    local huy = (GetViewEntity() == ply) or (not lply:Alive() and lply:GetNWEntity("spect") == ply and lply:GetNWInt("viewmode",0) == 1)
    
    if ply.GetPlayerClass and ply:GetPlayerClass() and ply:GetPlayerClass().NoGloves or ThatPlyIsFemale(ply) then return end

    if not huy then return end

    if not IsValid(ply.c_hands) then
        ply.c_hands = ClientsideModel(gloves[hg_change_gloves:GetInt()])
        ply.c_hands:SetNoDraw(true)
        ply.c_hands:SetPos(ply:EyePos())
        ply.c_hands:SetParent(ply)
        ply.c_hands.GetPlayerColor = function()
            return ply:GetPlayerColor()
        end
    end
	--ply.c_hands:Remove()
    local mdl = ply.c_hands
    mdl:SetSequence(2)
    mdl:SetCycle(1)--TRI TOPORA
    mdl:SetModel(gloves[hg_change_gloves:GetInt()])
	if (mdl:GetModel() == durachok and mdl:GetBodygroup(1) ~= 1) then
		mdl:SetBodygroup(1, 1)
		mdl:SetBodygroup(2, 1)
	elseif mdl:GetModel() ~= durachok then
		mdl:SetBodygroup(1, 0)
		mdl:SetBodygroup(2, 0)
		mdl:SetSkin(blackmans[lply:GetModel()] and 1 or 0)
	end
    mdl:SetPos(ent:GetPos())
    mdl:SetAngles(ent:GetAngles())
    mdl:SetupBones()

    --local ent2 = wpn.GetWM and IsValid(wpn:GetWM()) and (!wpn.GetFists or wpn:GetFists()) and wpn:GetWM() or ent
    --ply.c_hands:SetParent(ent2)
    
    local mdlmodel = mdl:GetModel()
    cached_huy[mdlmodel] = cached_huy[mdlmodel] or {}
    
    --mdl:RemoveEffects(EF_BONEMERGE)
    --mdl:AddEffects(EF_BONEMERGE)
    
    for bone1 = 0, mdl:GetBoneCount() - 1 do
        if not cached_huy[mdlmodel][bone1] then cached_huy[mdlmodel][bone1] = mdl:GetBoneName(bone1) end
        local bone = cached_huy[mdlmodel][bone1]
        
        local wm_boneindex = mdl:LookupBone(bone)
        if !wm_boneindex then continue end
        local wm_bonematrix = mdl:GetBoneMatrix(wm_boneindex)
        if !wm_bonematrix then continue end
        
        local ply_boneindex = ent:LookupBone(bone) or TPIKBonesTranslate[bone] and ent:LookupBone(TPIKBonesTranslate[bone])
        if !ply_boneindex then continue end
        local ply_bonematrix = ent:GetBoneMatrix(ply_boneindex) or TPIKBonesTranslate[bone] and ent:GetBoneMatrix(ent:LookupBone(TPIKBonesTranslate[bone]))
        if !ply_bonematrix then continue end

        local bonepos = ply_bonematrix:GetTranslation()
        local boneang = ply_bonematrix:GetAngles()
        local scl = ply_bonematrix:GetScale()
        
        if TPIKBonesTranslate[bone] == bone then
            ply_bonematrix:SetScale(vector_small2)
            //ply_bonematrix:SetTranslation(ent:GetBoneMatrix(ent:GetBoneParent(ply_boneindex)):GetTranslation())
            ent:SetBoneMatrix(ent:LookupBone(bone), ply_bonematrix)
            ply_bonematrix:SetScale(scl)
        end
        
        wm_bonematrix:SetTranslation(bonepos)
        wm_bonematrix:SetAngles(boneang)
        wm_bonematrix:SetScale(scl)
        
        --mdl:SetBoneMatrix(wm_boneindex, wm_bonematrix)
        hg.bone_apply_matrix(mdl, wm_boneindex, wm_bonematrix)

        --ent:SetBoneMatrix(ply_boneindex, localmats[bone])

        if !TPIKBonesTranslate[bone] then
            wm_bonematrix:SetScale(vector_small)
            mdl:SetBoneMatrix(wm_boneindex, wm_bonematrix)
		else
			mdl:SetBoneMatrix(wm_boneindex, wm_bonematrix)
		end
    end

    mdl:DrawModel()
end

local function backward(final, segments)
    local inverse = {}

    for i = #final, 1, -1 do
        if i == #final then
            inverse[i] = segments[i]
        else
            local nextpos = inverse[i + 1].Pos
            inverse[i] = {Pos = nextpos + ((final[i].Pos - nextpos):GetNormalized() * final[i].Len), Len = segments[i].Len}
        end
    end
    
    return inverse
end

local function forward(inverse, segments)
    local forward = {}

    for i = 1, #inverse do
        if i == 1 then
            forward[i] = segments[i]
        else
            local prev = forward[i - 1].Pos
            forward[i] = {Pos = prev + ((inverse[i].Pos - prev):GetNormalized() * segments[i - 1].Len), Len = segments[i].Len}
        end
    end

    return forward
end

local function solve(segments, iter, turn)
    local final = {}

    for i = 1, #segments do
        final[i] = segments[i]
    end

    for i = 1, iter do
        final = backward(final, segments)
        final = forward(final, segments)
    end
    
    if segments[1].Pos:DistToSqr(segments[#segments].Pos) < 225 then
        final = backward(final, segments)
    end

    return final
end

-- fractured: the elbow only needs to know about walls near it. For other
-- players that is looked up 10 times a second instead of every frame (the
-- result was already smoothed); your own arms still check every frame.
local cvDeveloper = GetConVar("developer")
local function ElbowTrace(ply, ent, key, from, to)
    local now = CurTime()
    local store = ply.hgElbowTrace
    if not store then store = {} ply.hgElbowTrace = store end
    local c = store[key]
    if c and ply ~= lply and c.untilT > now and c.untilT - now < 1 then return c.tr end
    local tr = util.TraceLine({
        start = from,
        endpos = to,
        filter = {ent, ply},
        mask = MASK_SOLID_BRUSHONLY,
    })
    store[key] = { tr = tr, untilT = now + 0.08 + math.random() * 0.04 }
    return tr
end

function hg.DoTPIK(ply, ent)
    local ply_spine_index = ent:LookupBone("ValveBiped.Bip01_Head1")
    if !ply_spine_index then return end
    local ply_spine_matrix = ent:GetBoneMatrix(ply_spine_index)

    local ply_pelvis_index = ent:LookupBone("ValveBiped.Bip01_Pelvis")
    if !ply_pelvis_index then return end
    local ply_pelvis_matrix = ent:GetBoneMatrix(ply_pelvis_index)

    local ply_head_index = ent:LookupBone("ValveBiped.Bip01_Head1")
    if !ply_head_index then return end
    local ply_head_matrix = ent:GetBoneMatrix(ply_head_index)

    local ply_l_clavicle_index = ent:LookupBone("ValveBiped.Bip01_L_Clavicle")
    local ply_r_clavicle_index = ent:LookupBone("ValveBiped.Bip01_R_Clavicle")
    local ply_l_upperarm_index = ent:LookupBone("ValveBiped.Bip01_L_UpperArm")
    local ply_r_upperarm_index = ent:LookupBone("ValveBiped.Bip01_R_UpperArm")
    local ply_l_forearm_index = ent:LookupBone("ValveBiped.Bip01_L_Forearm")
    local ply_r_forearm_index = ent:LookupBone("ValveBiped.Bip01_R_Forearm")
    local ply_l_hand_index = ent:LookupBone("ValveBiped.Bip01_L_Hand")
    local ply_r_hand_index = ent:LookupBone("ValveBiped.Bip01_R_Hand")
    local ply_l_ulna_index = ent:LookupBone("ValveBiped.Bip01_L_Ulna")
    local ply_r_ulna_index = ent:LookupBone("ValveBiped.Bip01_R_Ulna")
    local ply_l_wrist_index = ent:LookupBone("ValveBiped.Bip01_L_Wrist")
    local ply_r_wrist_index = ent:LookupBone("ValveBiped.Bip01_R_Wrist")

    if !ply_l_upperarm_index then return end
    if !ply_r_upperarm_index then return end
    if !ply_l_forearm_index then return end
    if !ply_r_forearm_index then return end
    if !ply_l_hand_index then return end
    if !ply_r_hand_index then return end

    local _, angarrws = LocalToWorld(vector_origin, ply:InVehicle() and LerpAngle(0.5, ply:EyeAngles(), angle_zero) or ply:EyeAngles(), vector_origin, (IsValid(ply:GetVehicle()) and hg.IsLocal(ply) and ply:GetVehicle():GetAngles() or angle_zero))
    local eyepos, eyeang = ply:EyePos(), angarrws//ply:GetAimVector():Angle()
    local headpos = ply_head_matrix:GetTranslation()

    local ply_r_upperarm_matrix = ent:GetBoneMatrix(ply_r_upperarm_index)
    local ply_r_forearm_matrix = ent:GetBoneMatrix(ply_r_forearm_index)
    local ply_r_hand_matrix = ent:GetBoneMatrix(ply_r_hand_index)
    local ply_r_hand_matrix_old = ply.rhold
    local ply_r_clavicle_matrix = ent:GetBoneMatrix(ply_r_clavicle_index)
    local ply_r_ulna_matrix 
    local ply_r_wrist_matrix
    if ply_l_ulna_index and ply_r_wrist_matrixthen then
        ply_r_ulna_matrix = ent:GetBoneMatrix(ply_l_ulna_index)
        ply_r_wrist_matrix = ent:GetBoneMatrix(ply_r_wrist_index)
    end

    local ply_l_upperarm_matrix = ent:GetBoneMatrix(ply_l_upperarm_index)
    local ply_l_forearm_matrix = ent:GetBoneMatrix(ply_l_forearm_index)
    local ply_l_hand_matrix = ent:GetBoneMatrix(ply_l_hand_index)
    local ply_l_hand_matrix_old = ply.lhold
    local ply_l_clavicle_matrix = ent:GetBoneMatrix(ply_l_clavicle_index)
    local ply_l_ulna_matrix 
    local ply_l_wrist_matrix
    if ply_l_ulna_index and ply_l_wrist_matrix then
        ply_l_ulna_matrix = ent:GetBoneMatrix(ply_l_ulna_index)
        ply_l_wrist_matrix = ent:GetBoneMatrix(ply_l_wrist_index)
    end

    ply.lhold = nil 
    ply.rhold = nil
    if not ply_r_hand_matrix or not ply_l_hand_matrix then return end

	local self = ply:GetActiveWeapon()

    local lhik2 = ((IsValid(self) and self.lhandik) or ply:InVehicle()) and hg.CanUseLeftHand(ply)
    local rhik2 = ((IsValid(self) and self.rhandik) or ply:InVehicle()) and hg.CanUseRightHand(ply)
    
    local shouldrebuild = false
    if (ply.nextrebuild or 0) < CurTime() then
        ply.nextrebuild = CurTime() + 0.0

        shouldrebuild = true
    end

    if rhik2 then
        ply.last_rh = ply_r_hand_matrix
    end

    if lhik2 then
        ply.last_lh = ply_l_hand_matrix
    end

    /*if !lhik2 then
        ply.last_lh = ply_l_hand_matrix

        ent.dirtymatrixlh = nil
    end

    if !lhik2 then
        ply.last_rh = ply_r_hand_matrix

        ent.dirtymatrixrh = nil
    end*/

    ply.lerp_lh = math.Approach(ply.lerp_lh or 0, lhik2 and 1 or 0, FrameTime() * 2.0 * game.GetTimeScale())//LerpFT(0.1, ply.lerp_lh or 1, lhik2 and 1 or 0)
    ply.lerp_rh = math.Approach(ply.lerp_rh or 0, rhik2 and 1 or 0, FrameTime() * 2.0 * game.GetTimeScale())//LerpFT(0.1, ply.lerp_rh or 1, rhik2 and 1 or 0)

    local lerp_lh = math.ease.InOutSine(ply.lerp_lh)
    local lerp_rh = math.ease.InOutSine(ply.lerp_rh)

    //if lerp_rh == 0 and lerp_lh == 0 then return end

    local limblength = ply:BoneLength(ply_l_forearm_index) - 0

    if !limblength or limblength == 0 then limblength = 12 end

    //local r_upperarm_length = limblength
    //local r_forearm_length = limblength
    //local l_upperarm_length = limblength
    //local l_forearm_length = limblength

    ply.segmentsr = ply.segmentsr or {}
    ply.segmentsr[1] = ply.segmentsr[1] or {Pos = Vector(), Len = 0}
    ply.segmentsr[2] = ply.segmentsr[2] or {Pos = Vector(), Len = 0}

    ply.segmentsl = ply.segmentsl or {}
    ply.segmentsl[1] = ply.segmentsl[1] or {Pos = Vector(), Len = 0}
    ply.segmentsl[2] = ply.segmentsl[2] or {Pos = Vector(), Len = 0}
    
    if not ply.BonesLength then
        ply.BonesLength = {}

        for i = 0, ent:GetBoneCount() - 1 do
            ply.BonesLength[i] = ply:BoneLength(i)
        end
    end

    local spinepos = ply_spine_matrix:GetTranslation()
    local spineang = ply_spine_matrix:GetAngles()

    local up = spineang:Up()
    local spinetan = -math.deg(math.atan2(up.x, up.y)) + 180
    
    if lerp_rh != 0 then
        local segments = ply.segmentsr

        if shouldrebuild or not segments[3] then -- (the arm can start being posed between rebuilds)
            local old = segments[2] and ((segments[2].Pos - segments[1].Pos):GetNormalized() * 2) or vector_origin

            local eyeang = -(-eyeang)
            eyeang.p = math.NormalizeAngle(eyeang.p) * 0.5
            segments[1].Pos = ply_r_upperarm_matrix:GetTranslation()
            segments[1].Len = limblength
            segments[2].Pos = spinepos + eyeang:Right() * 25 - eyeang:Up() * 20 - eyeang:Forward() * 20
            segments[2].Len = limblength

            local tr = ElbowTrace(ply, ent, "R", segments[1].Pos, segments[2].Pos)
            
            ply.lerpedsegmenthit = LerpFT(0.1, ply.lerpedsegmenthit or 0, (1 - tr.Fraction))
            ply.oldhitnormal = LerpAngleFT(0.1, ply.oldhitnormal or tr.HitNormal:Angle(), tr.Hit and tr.HitNormal:Angle() or ply.oldhitnormal or Angle())
            
            if ply.lerpedsegmenthit > 0.01 and ply.oldhitnormal then
                local hitnormal = ply.oldhitnormal:Forward()
                local dist = 20--ply.segmentsl[2].Pos:Distance(ply.segmentsl[1].Pos)
                local new = hitnormal * dist * ply.lerpedsegmenthit * (math.sin(math.acos(hitnormal:Dot(tr.Normal)))) + segments[2].Pos

                segments[2].Pos = new
            end

            local newpos = hook.Run("IKPoleRightArm", ply, ent, segments[2].Pos, segments)

            if newpos then
                segments[2].Pos = newpos
            end

            ply.leftClicking = LerpFT(0.05, ply.leftClicking or 0, (ishgweapon(self) and hg.KeyDown(ply, IN_ATTACK)) and 1 or 0.05)

            local hand = ply_r_hand_matrix:GetTranslation()

            if false and !ishgweapon(self) and ply.organism and ply.organism.rarm and ply.organism.rarm > 0.99 then
                segments[3] = segments[3] or {Pos = hand, Len = limblength}
                segments[3].Pos = LerpVector(ply.leftClicking, segments[3].Pos + (-vector_up * 0.8 + eyeang:Forward() * 0.4 + ent:GetVelocity() / 400) * 0.5, hand)
            else
                segments[3] = {Pos = Lerp(1 - lerp_rh, ply.last_rh and ply.last_rh:GetTranslation() or segments[3].Pos, ply_r_hand_matrix_old and ply_r_hand_matrix_old:GetTranslation() or hand), Len = 12}
            end

            if cvDeveloper:GetBool() and lply:IsSuperAdmin() then
                for i = 2, #segments do
                    debugoverlay.Line(segments[i - 1].Pos, segments[i].Pos, 0, color_white, true)
                end
            end

            segments = solve(segments, 4)

            --[[if lply:IsSuperAdmin() then
                for i = 2, #segments do
                    debugoverlay.Line(segments[i - 1].Pos, segments[i].Pos, 0, color_white, true)
                end
            end--]]

            ply.segmentsr = segments
        end

        local new = -(-segments[3].Pos)

        ply_r_upperarm_matrix:SetTranslation(segments[1].Pos)
        ply_r_forearm_matrix:SetTranslation(segments[2].Pos)
        ply_r_hand_matrix:SetTranslation(new)


        local diff = (segments[2].Pos - segments[1].Pos):GetNormalized()
        local angrr = diff:Angle()
        local angle2 = math.deg(math.atan2(-math.sqrt(diff.x * diff.x + diff.y * diff.y), diff.z)) - 90
        local angle3 = -math.deg(math.atan2(diff.x, diff.y)) - 90
        angle3 = math.NormalizeAngle(angle3)
        local torsoright = eyeang.y + 120
    
        local q = Quaternion()
        q = q * Quaternion():SetAngleAxis(angrr.y, vecUpZ)
        q = q * Quaternion():SetAngleAxis(angrr.p, vecUpY)
        q = q * Quaternion():SetAngleAxis(-120 + angrr.y - eyeang.y + eyeang.r, vecUpX)

        local ang = q:Angle()

        ply_r_upperarm_matrix:SetAngles(ang)

        local diff = (segments[3].Pos - segments[2].Pos):GetNormalized()
        local angrr = diff:Angle()
        local angle2 = math.deg(math.atan2(-math.sqrt(diff.x * diff.x + diff.y * diff.y), diff.z)) - 90
        local angle3 = -math.deg(math.atan2(diff.x, diff.y)) - 90
        angle3 = math.NormalizeAngle(angle3)
        local torsoright = eyeang.y + 120
    
        local q = Quaternion()
        q = q * Quaternion():SetAngleAxis(angrr.y, vecUpZ)
        q = q * Quaternion():SetAngleAxis(angrr.p, vecUpY)
        q = q * Quaternion():SetAngleAxis(-120 - angrr.r + eyeang.r - math.NormalizeAngle((eyeang.y - angrr.y)) * (math.NormalizeAngle(angrr.p)) / 90, vecUpX)

        local ang = q:Angle()
        ply_r_forearm_matrix:SetAngles(ang)

        if false and ply.organism and ply.organism.rarm and ply.organism.rarm > 0.99 then
            local ang = ang//qt:Angle()
            ang:RotateAroundAxis(ang:Forward(), -95)
            ply_r_hand_matrix:SetAngles(LerpAngle(math_Clamp(ply.leftClicking * 2, 0, 1), ang, ply_r_hand_matrix:GetAngles()))
        end

        hg.bone_apply_matrix(ent, ply_r_upperarm_index, ply_r_upperarm_matrix, ply_r_forearm_index)
        hg.bone_apply_matrix(ent, ply_r_forearm_index, ply_r_forearm_matrix, ply_r_hand_index)
        hg.bone_apply_matrix(ent, ply_r_hand_index, ply_r_hand_matrix)

        -- the getup sync only makes sense while the getup blend is running, and
        -- the bones must be resolved on ply: ent (the fake or old ragdoll) can
        -- have a different bone layout (model changed while the old ragdoll
        -- still exists), and ent indices applied to ply landed on the wrong
        -- bones, shifting the head/neck chains
        if ent == ply.OldRagdoll and IsValid(ply.OldRagdoll) and ply.gettingup and (ply.gettingup + 1 - CurTime()) > 0 then
            local p_up = ply:LookupBone("ValveBiped.Bip01_R_UpperArm")
            local p_fore = ply:LookupBone("ValveBiped.Bip01_R_Forearm")
            local p_hand = ply:LookupBone("ValveBiped.Bip01_R_Hand")
            if p_up and p_fore and p_hand then
                local m_up = ent:GetBoneMatrix(p_up)
                local m_fore = ent:GetBoneMatrix(p_fore)
                local m_hand = ent:GetBoneMatrix(p_hand)
                if m_up then hg.bone_apply_matrix(ply, p_up, m_up, p_fore) end
                if m_fore then hg.bone_apply_matrix(ply, p_fore, m_fore, p_hand) end
                if m_hand then hg.bone_apply_matrix(ply, p_hand, m_hand) end
            end
        end

        local angrotate = math.NormalizeAngle(-eyeang.r + ply_r_hand_matrix:GetAngles().r + math.NormalizeAngle((eyeang.y - ply_r_hand_matrix:GetAngles().y)) * (math.NormalizeAngle(ply_r_hand_matrix:GetAngles().p)) / 90 + -90)
        
        local wrst = ent:LookupBone("ValveBiped.Bip01_R_Ulna")
        local wmat = wrst and ent:GetBoneMatrix(wrst)
        if wrst and wmat then
            ang:RotateAroundAxis(ang:Forward(), angrotate * 0.5 + -30)
            wmat:SetAngles(ang)
            ent:SetBoneMatrix(wrst, wmat)
        end

        local wrst = ent:LookupBone("ValveBiped.Bip01_R_Wrist")
        local wmat = wrst and ent:GetBoneMatrix(wrst)
        if wrst and wmat then
            ang:RotateAroundAxis(ang:Forward(), angrotate * 0.5 - 30)
            wmat:SetAngles(ang)
            ent:SetBoneMatrix(wrst, wmat)
        end
    end
    
    if lerp_lh != 0 then
        local segments = ply.segmentsl
        
        if shouldrebuild or not segments[3] then -- (the arm can start being posed between rebuilds)
            local old = segments[2] and ((segments[2].Pos - segments[1].Pos):GetNormalized() * 2) or vector_origin
            local eyeang = -(-eyeang)
            eyeang.p = math.NormalizeAngle(eyeang.p) * 0.5
            segments[1].Pos = ply_l_upperarm_matrix:GetTranslation()
            segments[1].Len = limblength
            segments[2].Pos = spinepos + eyeang:Right() * -25 - eyeang:Up() * 20
            segments[2].Len = limblength
            
            local tr = ElbowTrace(ply, ent, "L", segments[1].Pos, segments[2].Pos)

            ply.lerpedsegmenthit2 = LerpFT(0.1, ply.lerpedsegmenthit2 or 0, (1 - tr.Fraction))
            
            ply.oldhitnormal2 = LerpAngleFT(0.1, ply.oldhitnormal2 or tr.HitNormal:Angle(), tr.Hit and tr.HitNormal:Angle() or ply.oldhitnormal2 or Angle())
            if ply.lerpedsegmenthit2 > 0.01 and ply.oldhitnormal2 then
                local hitnormal = ply.oldhitnormal2:Forward()
                local dist = 20--segments[2].Pos:Distance(segments[1].Pos)
                local new = hitnormal * dist * ply.lerpedsegmenthit2 * (math.sin(math.acos(hitnormal:Dot(tr.Normal)))) + segments[2].Pos

                segments[2].Pos = new
            end

            local newpos = hook.Run("IKPoleLeftArm", ply, ent, segments[2].Pos, segments)

            if newpos then
                segments[2].Pos = newpos
            end

            local hand = ply_l_hand_matrix:GetTranslation()
            local add = (hand - segments[1].Pos):GetNormalized() * 5 + eyeang:Right() * -5 + eyeang:Forward() * ((ply.lerp_hand or 0) - 0.5) * 10

            if ply.organism and ply.organism.larm and ply.organism.larm > 0.99 and ishgweapon(self) and !self.reload and ishgweapon(self) then
                segments[3] = segments[3] or {Pos = hand, Len = limblength}
                segments[3].Pos = LerpVector(!(ishgweapon(self) and self:IsPistolHoldType()) and 0.05 or 0.01, segments[3].Pos + (-vector_up * 0.6 + eyeang:Forward() * 0.4 + ((ishgweapon(self) and !self:IsPistolHoldType()) and eyeang:Right() * 0.7 or vector_origin) + ent:GetVelocity() / 400) * 0.5, hand)
            else
                segments[3] = {Pos = Lerp(1 - lerp_lh, ply.last_lh and ply.last_lh:GetTranslation() or segments[3].Pos, ply_l_hand_matrix_old and ply_l_hand_matrix_old:GetTranslation() or hand), Len = 12}
            end

            if cvDeveloper:GetBool() and lply:IsSuperAdmin() then
                for i = 2, #segments do
                    debugoverlay.Line(segments[i - 1].Pos, segments[i].Pos, 0, color_white, true)
                end
            end

            segments = solve(segments, 4)

            --[[if lply:IsSuperAdmin() then
                for i = 2, #segments do
                    debugoverlay.Line(segments[i - 1].Pos, segments[i].Pos, 0, color_white, true)
                end
            end]]
            
            ply.segmentsl = segments
        end

        local new = -(-segments[3].Pos)

        ply_l_upperarm_matrix:SetTranslation(segments[1].Pos)
        ply_l_forearm_matrix:SetTranslation(segments[2].Pos)
        ply_l_hand_matrix:SetTranslation(new)

        local diff = (segments[2].Pos - segments[1].Pos):GetNormalized()
        local angrr = diff:Angle()
        local angle2 = math.deg(math.atan2(-math.sqrt(diff.x * diff.x + diff.y * diff.y), diff.z)) - 90
        local angle3 = -math.deg(math.atan2(diff.x, diff.y)) - 90
        angle3 = math.NormalizeAngle(angle3)
        local torsoright = eyeang.y + 90
    
        local q = Quaternion()
        q = q * Quaternion():SetAngleAxis(angrr.y, vecUpZ)
        q = q * Quaternion():SetAngleAxis(angrr.p, vecUpY)
        q = q * Quaternion():SetAngleAxis(-30 + angrr.y - eyeang.y + eyeang.r, Vector(1, 0, 0))
        
        local ang = q:Angle()
        ply_l_upperarm_matrix:SetAngles(ang)

        local diff = (segments[3].Pos - segments[2].Pos):GetNormalized()
        local angrr = diff:Angle()
        local angle2 = math.deg(math.atan2(-math.sqrt(diff.x * diff.x + diff.y * diff.y), diff.z)) - 90
        local angle3 = -math.deg(math.atan2(diff.x, diff.y)) - 90
        angle3 = math.NormalizeAngle(angle3)
        local torsoright = eyeang.y + 180
    
        local q = Quaternion()
        q = q * Quaternion():SetAngleAxis(angrr.y, vecUpZ)
        q = q * Quaternion():SetAngleAxis(angrr.p, vecUpY)
        q = q * Quaternion():SetAngleAxis(-60 - angrr.r + eyeang.r - math.NormalizeAngle((eyeang.y - angrr.y)) * (math.NormalizeAngle(angrr.p)) / 90, Vector(1, 0, 0))

        local ang = q:Angle()

        ply_l_forearm_matrix:SetAngles(ang)

        if ply.organism and ply.organism.larm and ply.organism.larm > 0.99 and ishgweapon(self) and !self.reload and ishgweapon(self) then
            local ang = ang//qt:Angle()
            ang:RotateAroundAxis(ang:Forward(), 95)
            ply_l_hand_matrix:SetAngles(LerpAngle(0.5, ply_l_hand_matrix:GetAngles(), ang))
        end

        hg.bone_apply_matrix(ent, ply_l_upperarm_index, ply_l_upperarm_matrix, ply_l_forearm_index)
        hg.bone_apply_matrix(ent, ply_l_forearm_index, ply_l_forearm_matrix, ply_l_hand_index)
        hg.bone_apply_matrix(ent, ply_l_hand_index, ply_l_hand_matrix)

        -- same as the right arm: resolve on ply and only sync during the getup
        -- blend, so a stale or differently-laid-out ragdoll can never shift the
        -- player's head/neck chains through arm indices
        if ent == ply.OldRagdoll and IsValid(ply.OldRagdoll) and ply.gettingup and (ply.gettingup + 1 - CurTime()) > 0 then
            local p_up = ply:LookupBone("ValveBiped.Bip01_L_UpperArm")
            local p_fore = ply:LookupBone("ValveBiped.Bip01_L_Forearm")
            local p_hand = ply:LookupBone("ValveBiped.Bip01_L_Hand")
            if p_up and p_fore and p_hand then
                local m_up = ent:GetBoneMatrix(p_up)
                local m_fore = ent:GetBoneMatrix(p_fore)
                local m_hand = ent:GetBoneMatrix(p_hand)
                if m_up then hg.bone_apply_matrix(ply, p_up, m_up, p_fore) end
                if m_fore then hg.bone_apply_matrix(ply, p_fore, m_fore, p_hand) end
                if m_hand then hg.bone_apply_matrix(ply, p_hand, m_hand) end
            end
        end

        local angrotate = math.NormalizeAngle(-eyeang.r + ply_l_hand_matrix:GetAngles().r + math.NormalizeAngle((eyeang.y - ply_l_hand_matrix:GetAngles().y)) * (math.NormalizeAngle(ply_l_hand_matrix:GetAngles().p)) / 90 - 45)

        local wrst = ent:LookupBone("ValveBiped.Bip01_L_Ulna")
        local wmat = wrst and ent:GetBoneMatrix(wrst)
        if wrst and wmat then
            ang:RotateAroundAxis(ang:Forward(), angrotate * 0.5 + 00)
            wmat:SetAngles(ang)
            ent:SetBoneMatrix(wrst, wmat)
        end

        local wrst = ent:LookupBone("ValveBiped.Bip01_L_Wrist")
        local wmat = wrst and ent:GetBoneMatrix(wrst)
        if wrst and wmat then
            ang:RotateAroundAxis(ang:Forward(), angrotate * 0.5 + 00)
            wmat:SetAngles(ang)
            ent:SetBoneMatrix(wrst, wmat)
        end
    end
    
    self.lhandik = false
    self.rhandik = false
end

hg.IKSolve = solve

function hg.Solve2PartIK(start_p, end_p, length0, length1, mat0, mat1, sign, torsomat, angs, ang)
    local length2 = (start_p - end_p):Length()

    if length0 + length1 < length2 then
        local add = length2 - length1 - length0
        --length0 = length0 + add * length0 / (length2 - add)
        --length1 = length1 + add * length1 / (length2 - add)
    end

    local prev_ang0 = Quaternion():SetMatrix(mat0)
    local prev_ang1 = Quaternion():SetMatrix(mat1)
    local angar = prev_ang1:Angle()

    local cosAngle0 = math_Clamp(((length2 * length2) + (length0 * length0) - (length1 * length1)) / (2 * length2 * length0), -1, 1)
    local angle0 = -math.deg(math.acos(cosAngle0))
    local cosAngle1 = math_Clamp(((length1 * length1) + (length0 * length0) - (length2 * length2)) / (2 * length1 * length0), -1, 1)
    local angle1 = -math.deg(math.acos(cosAngle1))
    local diff = end_p - start_p-- + lply:EyeAngles():Forward() * 555
    diff:Normalize()
    local angle2 = math.deg(math.atan2(-math.sqrt(diff.x * diff.x + diff.y * diff.y), diff.z)) - 90
    local angle3 = -math.deg(math.atan2(diff.x, diff.y)) - 90
    angle3 = math.NormalizeAngle(angle3)
    
    local diff2 = -torsomat:GetAngles():Forward()
    --debugoverlay.Line(start_p,start_p + diff2 * 10,0.1,color_white,true)
    --debugoverlay.Line(start_p,start_p + diff * 10,0.1,color_red,true)
    local axis = diff * 1
    axis:Normalize()
    
    local torsoang = torsomat:GetAngles()

    local Joint0 = Angle(angle0 + angle2, angle3, 0)

    local asdot = -vector_up:Dot(torsoang:Up())
    local diffa = math.deg(math.acos(asdot)) + (sign < 0 and -0 or 0)
    local diffa2 = 90 + (sign > 0 and -30 or 30)--math.deg(math.acos(asdot))
    
    local tors = torsoang:Up()
    local torsoright = -math.deg(math.atan2(tors.x, tors.y)) - 180 - 60 * sign
    
    torsoright = angs.y - angs.r + 120 * sign-- + (math.NormalizeAngle(angs.p) < 0 and math.NormalizeAngle(angs.p) or 0) * 1 * (sign < 0 and -0.5 or 0.5)// + 90// + -math.abs(math.NormalizeAngle(angs.p)) * sign * (angs.r - 90) / 90 * -2 + angs.r
    
    Joint0:RotateAroundAxis(Joint0:Forward(), diffa2 + 15)
    Joint0:RotateAroundAxis(axis, angle3 - torsoright)
    prev_ang0:SetAngle(Joint0)

    --debugoverlay.Line(start_p,start_p + -diff:Angle():Up() * 10,0.1,color_black,true)
    --debugoverlay.Line(start_p,start_p + torsoang:Up() * sign * 10,0.1,color_red,true)
    
    --render.DrawLine(start_p,start_p + -diff:Angle():Up() * 10,color_black, true)
    --render.DrawLine(start_p,start_p + torsoang:Up() * sign * 10,color_red, true)

    local Joint0 = prev_ang0:Angle():Forward() * length0
    //local diffa2 = ang[3] + 90

    local Joint1 = Angle(angle0 + angle2 + 180 + angle1, angle3, 0)
    Joint1:RotateAroundAxis(Joint1:Forward(), diffa2 + 30)// + angar[3] * (sign > 0 and 1 or 0) * (1 - math.abs(angar[1] / 90)))//+ ang[3] / 4 + 60)
    Joint1:RotateAroundAxis(axis, angle3 - torsoright)
    prev_ang1:SetAngle(Joint1)
    --prev_ang1:SetDirection(Joint1:Forward(), torsomat:GetAngles():Up() * 1)
    
    local Joint1 = prev_ang1:Angle():Forward() * length1

    local Joint0_F = start_p + Joint0
    local Joint1_F = Joint0_F + Joint1

    return Joint0_F, Joint1_F, prev_ang0:Angle(), prev_ang1:Angle()
end

function hg.FlashlightPos(ply)    
    if not ply:GetNetVar("flashlight", false) then
        if IsValid(ply.flashlight) then
            ply.flashlight:Remove()
        end

        return
    end

    if not ply:GetNetVar("Inventory") or not ply:GetNetVar("Inventory")["Weapons"] or not ply:GetNetVar("Inventory")["Weapons"]["hg_flashlight"] or ply.organism and ply.organism.larmamputated then
        if IsValid(ply.flashlight) then
            ply.flashlight:Remove()
        end
        
        if IsValid(ply.flmodel) then
            ply.flmodel:SetNoDraw(true)
        end

        return
    end
    
    local wep = ply:GetActiveWeapon()
    local flashlightwep

    if IsValid(wep) then
        local laser = wep.attachments and wep.attachments.underbarrel
        local attachmentData
        if (laser and not table.IsEmpty(laser)) or wep.laser then
            if laser and not table.IsEmpty(laser) then
                attachmentData = hg.attachments.underbarrel[laser[1]]
            else
                attachmentData = wep.laserData
            end
        end
        
        if attachmentData then flashlightwep = attachmentData.supportFlashlight end
    end

    if flashlightwep then if IsValid(ply.flashlight) then ply.flashlight:Remove() end return end -- ð╝ð¥ðÂðÁÐé ÐàÐâð║ð© ð┤ð¥ð▒ð░ð▓ð©ÐéÐî ð┤ð╗ÐÅ ð┐ð¥ð┤ð¥ð▒ð¢ð¥ð╣ ÐàÐÇðÁð¢ð©
    
    local ent = ply.FakeRagdoll
	local rh,lh = ply:LookupBone("ValveBiped.Bip01_R_Hand"), ply:LookupBone("ValveBiped.Bip01_L_Hand")

	local rhmat = ply:GetBoneMatrix(rh)
	local lhmat = ply:GetBoneMatrix(lh)

    local headmat = ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_Head1"))
	
    local veclh,lang
    if ply == lply and ply == GetViewEntity() then
        veclh,lang = hg.FlashlightTransform(ply)
    else
        veclh,lang = hg.FlashlightTransform(ply,false)
    end

	local rhmat,lhmat = ply:GetBoneMatrix(rh),ply:GetBoneMatrix(lh)

    if IsValid(ply.FakeRagdoll) then return end
    if not rhmat or not lhmat then return end
    if not ishgweapon(wep) or wep.reload then return end
	if ply.organism and ply.organism.larmamputated then return end

    if veclh and lang then
	    lhmat:SetTranslation(veclh)
	    lhmat:SetAngles(lang)
    end
    
	--hg.bone_apply_matrix(ply,rh,rhmat)
	--hg.bone_apply_matrix(ply,lh,lhmat)
end

local vec1 = Vector(0, 2, 0)
local vec2 = Vector(0, -2, 0)
local ang1 = Angle(-30,5,70)
local ang2 = Angle(-30,-5,110)
-- During the stuck-weapon pull, ApplyStuckPullPose keeps the body on the
-- frozen attack gesture. The weapon/fist/carry IK paths bail out (see
-- IsStuckPulling above) so nothing drags the arms away from it.

function hg.DragHands(ply,self)
    if not IsValid(ply) then return end
    if IsStuckPulling(ply) then return end
    	
    local ply_spine_index = ply:LookupBone("ValveBiped.Bip01_Spine4")
        or ply:LookupBone("ValveBiped.Bip01_Spine2")
        or ply:LookupBone("ValveBiped.Bip01_Spine")
    if !ply_spine_index then return end
    local ply_spine_matrix = ply:GetBoneMatrix(ply_spine_index)
    local wmpos = ply_spine_matrix:GetTranslation()

    local eyetr = hg.eyeTrace(ply)

	local ent = IsValid(ply:GetNetVar("carryent")) and ply:GetNetVar("carryent") or IsValid(ply:GetNetVar("carryent2")) and ply:GetNetVar("carryent2")
	local pos = IsValid(ent) and ent:GetPos() or false
	local bon = ply:GetNetVar("carrybone",0) ~= 0 and ply:GetNetVar("carrybone",0) or ply:GetNetVar("carrybone2",0)
	local lpos = IsValid(ent) and ply:GetNetVar("carrypos",nil) or ply:GetNetVar("carrypos2",nil)
	--local twohands = (ply:GetNetVar("carrymass",0) ~= 0 and ply:GetNetVar("carrymass",0) or ply:GetNetVar("carrymass2",0)) > 15
	local wep = IsValid(ply:GetActiveWeapon()) and ply:GetActiveWeapon()
	local twohands = ply:GetNetVar("carrymass",0) > 15 or (!hg.CanUseLeftHand(ply) and wep and wep:GetClass() == "weapon_hands_sh")

	local norm
    local dist

    local TraceResult
    if IsValid(ent) then
		local bone = ent:TranslatePhysBoneToBone(bon)
		local wanted_pos = bone and ent:GetBoneMatrix(bone) or ent:GetPos()

        if lpos then
            if not ent:IsRagdoll()then
                wanted_pos = ent:LocalToWorld(lpos)
            elseif ismatrix(wanted_pos) then
                wanted_pos = LocalToWorld(lpos, angle_zero, wanted_pos:GetTranslation(), wanted_pos:GetAngles())
            end
        end
        dist = wanted_pos:Distance(ply_spine_matrix:GetTranslation())

		local start = ply_spine_matrix:GetTranslation()
		local len = (wanted_pos - start):Length()
		len = math.min(len,40)
        local tr = {}

		tr.start = start
		tr.endpos = start + (wanted_pos - start):GetNormalized() * len
		tr.filter = ply
		TraceResult = util.TraceLine(tr)
		pos = TraceResult.HitPos - TraceResult.Normal * 4
		norm = wanted_pos - ply:EyePos()
	end

	local rh,lh = ply:LookupBone("ValveBiped.Bip01_R_Hand"), ply:LookupBone("ValveBiped.Bip01_L_Hand")
	local rhmat,lhmat = ply:GetBoneMatrix(rh), ply:GetBoneMatrix(lh)
    
	if pos then
        local dot = (pos - ply_spine_matrix:GetTranslation()):GetNormalized():Dot(eyetr.Normal:Angle():Right())

		if wep and not ishgweapon(wep) then -- ð«ðùðøðòðíðí ðƒðáðÉðóðíðÿðÿðÿðÿ ðƒðáðÉðíðóðÿðÿðÿðÿðÿðÿðÿðÿ
			hg.bone.Set(ply, "spine", vector_origin, Angle(0, 0, -dot * 20), "holding")
			hg.bone.Set(ply, "spine2", vector_origin, Angle(0, 0, -dot * 25), "holding2")
			hg.bone.Set(ply, "head", vector_origin, -Angle(0, 0, -dot * 30), "holding3")
		end
        --ð¢ð░ð┤ð¥ Ðéð¥ð│ð┤ð░ ð© ð¢ð░ ÐüðÁÐÇð▓ðÁÐÇðÁ ð┤ðÁð╗ð░ÐéÐî, ð░ Ðéð¥ ð▒Ðâð┤ðÁÐé ÐÇð░ðÀð╗ð©Ðçð░ÐéÐîÐüÐÅ --!! ð¢ðÁ Ðéð░ð║ ÐâðÂ ð© Ðüð©ð╗Ðîð¢ð¥ ÐÇð░ðÀð╗ð©Ðçð░ðÁÐéÐüÐÅ

		--!! ð╗ð¥ð╝ð░ðÁÐé ð░ð║ÐüðÁÐüÐâð░ÐÇÐï
        --local matang = ply_spine_matrix:GetAngles()
        --matang[2] = matang[2] - dot * 40
        --ply_spine_matrix:SetAngles(matang)
        --hg.bone_apply_matrix(ply, ply_spine_index, ply_spine_matrix)

		local amputee = ply.organism and ply.organism.larmamputated

		local posDot = (pos - ply_spine_matrix:GetTranslation()):GetNormalized():Dot(ply_spine_matrix:GetAngles():Forward()) * -50
		local posMul = math_Clamp(-(-posDot / 20), 0.1, 1.5)
		local posMul2 = math_Clamp(-posDot / 20, -1, 1)
		local posMul3 = math_Clamp((-posDot + 30) / 20, 1, 2)

		ang1 = Angle(-30 * posMul,5,70 * -posMul2)
		ang2 = Angle(-30 * posMul,-5,-120 * -posMul3)

        if twohands or amputee then

            local oldpos = rhmat:GetTranslation()
            --pos = pos + LerpFT(0.01,ply.oldposrh or (pos - oldpos),pos - oldpos)
            pos.x = math_Clamp(pos.x, oldpos.x - 38, oldpos.x + 38)
            pos.y = math_Clamp(pos.y, oldpos.y - 38, oldpos.y + 38)
            pos.z = math_Clamp(pos.z, oldpos.z - 38, oldpos.z + 38)

            rhmat:SetTranslation(pos)

            if norm then
                --local min, max = ent:GetModelBounds()
                --local len = max:Distance(min)
                --local tr = util.TraceLine({start = ent:GetPos() + -TraceResult.HitNormal:Angle():Right() * (len), endpos = ent:GetPos() + -TraceResult.HitNormal:Angle():Right() * (len) + TraceResult.HitNormal:Angle():Right() * len, filter = {ply, Entity(0)}})
                --local pos = tr.HitPos
                local pos,newang = LocalToWorld(vec2,ang2,pos,norm:Angle())
                rhmat:SetTranslation(pos)
                rhmat:SetAngles(newang)
            end

            hg.bone_apply_matrix(ply,rh,rhmat)
            
            ply.oldposrh = pos - oldpos
            self.rhandik = true
        end

        if amputee then return end

        local oldpos = lhmat:GetTranslation()
        pos.x = math_Clamp(pos.x, oldpos.x - 38, oldpos.x + 38)
        pos.y = math_Clamp(pos.y, oldpos.y - 38, oldpos.y + 38)
        pos.z = math_Clamp(pos.z, oldpos.z - 38, oldpos.z + 38)

        if norm then
            local pos,newang = LocalToWorld(twohands and vec1 or vector_origin,ang1,pos,norm:Angle())
            lhmat:SetTranslation(pos)
            lhmat:SetAngles(newang)
        end
        
        if hg.CanUseLeftHand(ply) then
            hg.bone_apply_matrix(ply,lh,lhmat)
        end
        ply.oldposlh = pos - oldpos
        
        self.lhandik = true
    end
end

function hg.DragRightHand(ply,self,pos,norm,anglh)
    if not IsValid(ply) then return end
    if IsStuckPulling(ply) then return end

	local ply_spine_index = ply:LookupBone("ValveBiped.Bip01_Spine4")
	if !ply_spine_index then return end
	local ply_spine_matrix = ply:GetBoneMatrix(ply_spine_index)
	local wmpos = ply_spine_matrix:GetTranslation()

	--local ent = IsValid(ply:GetNetVar("carryent")) and ply:GetNetVar("carryent") or IsValid(ply:GetNetVar("carryent2")) and ply:GetNetVar("carryent2")
	--local pos = IsValid(ent) and ent:GetPos() or false
	--local bon = ply:GetNetVar("carrybone",0) ~= 0 and ply:GetNetVar("carrybone",0) or ply:GetNetVar("carrybone2",0)
	--local lpos = IsValid(ent) and (ply:GetNetVar("carrypos",nil) and ent:LocalToWorld(ply:GetNetVar("carrypos",nil)) or ply:GetNetVar("carrypos2",nil) and ent:LocalToWorld(ply:GetNetVar("carrypos2",nil)))
	--local twohands = (ply:GetNetVar("carrymass",0) ~= 0 and ply:GetNetVar("carrymass",0) or ply:GetNetVar("carrymass2",0)) > 15
	
	local norm = norm

	local rh = ply:LookupBone("ValveBiped.Bip01_R_Hand")
	local rhmat = ply:GetBoneMatrix(rh)
    
    self.rhandik = true
    
	if pos then
        local oldpos = rhmat:GetTranslation()
        pos.x = math_Clamp(pos.x, oldpos.x - 38, oldpos.x + 38)
        pos.y = math_Clamp(pos.y, oldpos.y - 38, oldpos.y + 38)
        pos.z = math_Clamp(pos.z, oldpos.z - 38, oldpos.z + 38)

        if norm then
            local pos,newang = LocalToWorld(vecZero, anglh or angZero,pos,norm:Angle())
            rhmat:SetTranslation(pos)
            rhmat:SetAngles(newang)
        end

        hg.bone_apply_matrix(ply,rh,rhmat)
        ply.oldposrh = pos - oldpos
    end
end

function hg.DragLeftHand(ply, self, pos, norm, anglh, force)
    if not IsValid(ply) then return end
    if not force and IsStuckPulling(ply) then return end

	local ply_spine_index = ply:LookupBone("ValveBiped.Bip01_Spine4")
	if !ply_spine_index then return end
	local ply_spine_matrix = ply:GetBoneMatrix(ply_spine_index)
	local wmpos = ply_spine_matrix:GetTranslation()

	--local ent = IsValid(ply:GetNetVar("carryent")) and ply:GetNetVar("carryent") or IsValid(ply:GetNetVar("carryent2")) and ply:GetNetVar("carryent2")
	--local pos = IsValid(ent) and ent:GetPos() or false
	--local bon = ply:GetNetVar("carrybone",0) ~= 0 and ply:GetNetVar("carrybone",0) or ply:GetNetVar("carrybone2",0)
	--local lpos = IsValid(ent) and (ply:GetNetVar("carrypos",nil) and ent:LocalToWorld(ply:GetNetVar("carrypos",nil)) or ply:GetNetVar("carrypos2",nil) and ent:LocalToWorld(ply:GetNetVar("carrypos2",nil)))
	--local twohands = (ply:GetNetVar("carrymass",0) ~= 0 and ply:GetNetVar("carrymass",0) or ply:GetNetVar("carrymass2",0)) > 15
	
	local norm = norm

	local lh = ply:LookupBone("ValveBiped.Bip01_L_Hand")
	local lhmat = ply:GetBoneMatrix(lh)
    
    self.lhandik = true
    
	if pos then
        local oldpos = lhmat:GetTranslation()
        pos.x = math_Clamp(pos.x, oldpos.x - 38, oldpos.x + 38)
        pos.y = math_Clamp(pos.y, oldpos.y - 38, oldpos.y + 38)
        pos.z = math_Clamp(pos.z, oldpos.z - 38, oldpos.z + 38)

        if norm then
            local pos,newang = LocalToWorld(vecZero, anglh or angZero,pos,norm:Angle())
            lhmat:SetTranslation(pos)
            lhmat:SetAngles(newang)
        end

        hg.bone_apply_matrix(ply,lh,lhmat)
        ply.oldposlh = pos - oldpos
    end
end

function hg.DragLeftHand_Ex(ply, self, pos, ang, anglh)
    if not IsValid(ply) then return end
    if IsStuckPulling(ply) then return end

	local ply_spine_index = ply:LookupBone("ValveBiped.Bip01_Spine4")
	if !ply_spine_index then return end
	local ply_spine_matrix = ply:GetBoneMatrix(ply_spine_index)
	local wmpos = ply_spine_matrix:GetTranslation()

	local lh = ply:LookupBone("ValveBiped.Bip01_L_Hand")
	local lhmat = ply:GetBoneMatrix(lh)
    
    self.lhandik = true
    
	if pos then
        local oldpos = lhmat:GetTranslation()
        pos.x = math_Clamp(pos.x, oldpos.x - 38, oldpos.x + 38)
        pos.y = math_Clamp(pos.y, oldpos.y - 38, oldpos.y + 38)
        pos.z = math_Clamp(pos.z, oldpos.z - 38, oldpos.z + 38)

        if ang then
            local pos,newang = LocalToWorld(vecZero, anglh or angZero,pos,ang)
            lhmat:SetTranslation(pos)
            lhmat:SetAngles(newang)
        end

        hg.bone_apply_matrix(ply,lh,lhmat)
        ply.oldposlh = pos - oldpos
    end
end

function hg.DragRightHand_Ex(ply, self, pos, ang, angrh)
    if not IsValid(ply) then return end
    if IsStuckPulling(ply) then return end

	local ply_spine_index = ply:LookupBone("ValveBiped.Bip01_Spine4")
	if !ply_spine_index then return end
	local ply_spine_matrix = ply:GetBoneMatrix(ply_spine_index)
	local wmpos = ply_spine_matrix:GetTranslation()

	local rh = ply:LookupBone("ValveBiped.Bip01_R_Hand")
	local rhmat = ply:GetBoneMatrix(rh)
    
    self.rhandik = true
    
	if pos then
        local oldpos = rhmat:GetTranslation()
        pos.x = math_Clamp(pos.x, oldpos.x - 38, oldpos.x + 38)
        pos.y = math_Clamp(pos.y, oldpos.y - 38, oldpos.y + 38)
        pos.z = math_Clamp(pos.z, oldpos.z - 38, oldpos.z + 38)

        if ang then
            local pos,newang = LocalToWorld(vecZero, angrh or angZero,pos,ang)
            rhmat:SetTranslation(pos)
            rhmat:SetAngles(newang)
        end

        hg.bone_apply_matrix(ply,rh,rhmat)
        ply.oldposrh = pos - oldpos
    end
end

function hg.DragHandsToPos(ply,self,pos,twohanded,twohanddist,norm,angrh,anglh)
    if not IsValid(ply) then return end
    if IsStuckPulling(ply) then return end
    	
    local ply_spine_index = ply:LookupBone("ValveBiped.Bip01_Spine4")
    if !ply_spine_index then return end
    local ply_spine_matrix = ply:GetBoneMatrix(ply_spine_index)
    local wmpos = ply_spine_matrix:GetTranslation()

	local ply_spine_index = ply:LookupBone("ValveBiped.Bip01_Spine4")
	if !ply_spine_index then return end
	local ply_spine_matrix = ply:GetBoneMatrix(ply_spine_index)
	local wmpos = ply_spine_matrix:GetTranslation()

	--local ent = IsValid(ply:GetNetVar("carryent")) and ply:GetNetVar("carryent") or IsValid(ply:GetNetVar("carryent2")) and ply:GetNetVar("carryent2")
	--local pos = IsValid(ent) and ent:GetPos() or false
	--local bon = ply:GetNetVar("carrybone",0) ~= 0 and ply:GetNetVar("carrybone",0) or ply:GetNetVar("carrybone2",0)
	--local lpos = IsValid(ent) and (ply:GetNetVar("carrypos",nil) and ent:LocalToWorld(ply:GetNetVar("carrypos",nil)) or ply:GetNetVar("carrypos2",nil) and ent:LocalToWorld(ply:GetNetVar("carrypos2",nil)))
	--local twohands = (ply:GetNetVar("carrymass",0) ~= 0 and ply:GetNetVar("carrymass",0) or ply:GetNetVar("carrymass2",0)) > 15
	local twohands = twohanded
	
	local norm = norm

	local rh,lh = ply:LookupBone("ValveBiped.Bip01_R_Hand"), ply:LookupBone("ValveBiped.Bip01_L_Hand")
	local rhmat,lhmat = ply:GetBoneMatrix(rh),ply:GetBoneMatrix(lh)
    
    self.lhandik = true
    
	if pos then
        if twohanded then
            self.rhandik = true

            local oldpos = rhmat:GetTranslation()
            --pos = pos + LerpFT(0.01,ply.oldposrh or (pos - oldpos),pos - oldpos)
            pos.x = math_Clamp(pos.x, oldpos.x - 38, oldpos.x + 38)
            pos.y = math_Clamp(pos.y, oldpos.y - 38, oldpos.y + 38)
            pos.z = math_Clamp(pos.z, oldpos.z - 38, oldpos.z + 38)

            rhmat:SetTranslation(pos)

            if norm then
                local pos,newang = LocalToWorld(Vector(0, -twohanddist or -5,0),angrh or Angle(0,0,180),pos,norm:Angle())
                rhmat:SetTranslation(pos)
                rhmat:SetAngles(newang)
            end
            
            hg.bone_apply_matrix(ply,rh,rhmat)
            ply.oldposrh = pos - oldpos
        end


        local oldpos = lhmat:GetTranslation()
        pos.x = math_Clamp(pos.x, oldpos.x - 38, oldpos.x + 38)
        pos.y = math_Clamp(pos.y, oldpos.y - 38, oldpos.y + 38)
        pos.z = math_Clamp(pos.z, oldpos.z - 38, oldpos.z + 38)

        if norm then
            local pos,newang = LocalToWorld(Vector(0,twohands and twohanddist or 5 or 0,0), anglh or angZero,pos,norm:Angle())
            lhmat:SetTranslation(pos)
            lhmat:SetAngles(newang)
        end

        hg.bone_apply_matrix(ply,lh,lhmat)
        ply.oldposlh = pos - oldpos
    end
end

local meta = FindMetaTable("Entity")
function meta:PullLHTowards(towards, timetopull, mdl, offsets, callback)

    local ply = hg.RagdollOwner(self) or self

    timer.Simple(timetopull, function()
        if !IsValid(ply) or !IsValid(ply:GetActiveWeapon()) or !callback then return end
        callback(ply:GetActiveWeapon())
    end)

    do return end

    if towards == nil then
        ply.pullingTowards = nil
        ply.pullingTowardsStart = nil
        ply.pullingTowardsTime = nil
        ply.pullingTowardsWeapon = nil

        if IsValid(ply.pullingTowardsModel) then
            ply.pullingTowardsModel:Remove()
        end

        //ply.pullingMagNow = nil
        ply.pullingTowardsModel = nil
        ply.pullingTowardsOffsets = nil

        return
    end

    //ply.pullingMagNow = magNOW
    ply.pullingTowards = towards
    ply.pullingTowardsStart = CurTime()
    ply.pullingTowardsTime = timetopull
    ply.pullingTowardsWeapon = ply:GetActiveWeapon()
    ply.pullingTowardsCallback = callback
    if mdl then
        ply.pullingTowardsModel = ClientsideModel(mdl)
        ply.pullingTowardsModel:SetNoDraw(true)
        ply.pullingTowardsOffsets = offsets
        //ply.pullingTowardsModel:SetPos(self:GetPos())
    end
end

-- Stuck-pull animation: the whole minigame animation IS the attack
-- animation. The weapon keeps its normal held rendering with its attack clip
-- held at the late stage (weapon_melee ApplyPullTiming). While pulling,
-- MainTPIKFunction skips the weapon IK and only runs the hg_left carry IK for
-- the victim, so this gesture owns the right arm and the world model follows
-- the animated hand bone.
local function EnsurePullGesture(ply, act)
    local slot = GESTURE_SLOT_ATTACK_AND_RELOAD
    if ply.HG_PullGestureOn then return end
    ply.HG_PullGestureOn = true
    act = act or ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE

    if isfunction(ply.SetLayerCycle) then
        -- autokill off: the pull owns this gesture until it ends
        pcall(ply.AnimRestartGesture, ply, slot, act, false)
        pcall(ply.AnimSetGestureWeight, ply, slot, 1)
    else
        pcall(ply.AnimRestartGesture, ply, slot, act, true)
        ply.HG_PullGestureAct = act
        ply.HG_PullGestureRestart = CurTime() + 1.1
    end
end

local function DrivePullGesture(ply, tugActive, act, baseCycle)
    EnsurePullGesture(ply, act)
    local slot = GESTURE_SLOT_ATTACK_AND_RELOAD
    if isfunction(ply.SetLayerCycle) then
        pcall(ply.SetLayerCycle, ply, slot,
            math.Clamp((baseCycle or 0.9) + tugActive * 0.08, 0, 1))
    else
        act = ply.HG_PullGestureAct or act or ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
        if CurTime() >= (ply.HG_PullGestureRestart or 0) then
            pcall(ply.AnimRestartGesture, ply, slot, act, true)
            ply.HG_PullGestureRestart = CurTime() + 1.1
        end
    end
end

local function StopPullGesture(ply)
    if not ply.HG_PullGestureOn then return end
    ply.HG_PullGestureOn = nil
    pcall(ply.AnimResetGestureSlot, ply, GESTURE_SLOT_ATTACK_AND_RELOAD)
end

-- A pull can end on a frame where the body render pass never runs (weapon
-- switch, death, HUD-only update). Clear the gesture flag then too, otherwise
-- the next pull thinks its attack gesture is already running and reuses a
-- stale slot instead of restarting on the contact frame.
hook.Add("Think", "HG_StuckPullGestureReset", function()
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply.HG_PullGestureOn then return end
    if (ply.GetNWFloat and (ply:GetNWFloat("HG_StuckPullUntil", 0) or 0) or 0) > CurTime() then return end
    StopPullGesture(ply)
end)

-- Pin the right grip hand to the lodged weapon's world transform. Shared by the
-- body render pass and the local camera/weapon draw so the held weapon is at
-- the wound in both first and third person.
function hg.PinStuckPullHand(ent, ply, wpn)
    if not IsValid(ent) or not IsValid(ply) then return end
    if not IsValid(wpn) or not wpn.GetStuckPullTransform then return end

    local gripPos, gripAng = wpn:GetStuckPullTransform(ply)
    if not gripPos or not gripAng then return end

    local hand = ent:LookupBone("ValveBiped.Bip01_R_Hand")
    if hand then
        local mat = ent:GetBoneMatrix(hand)
        if mat then
            -- The pull no longer teleports the player next to the wound, so the
            -- grip can sit beyond the arm's physical reach and stretch the
            -- sleeve. Clamp the hand target to the arm length. The forearm
            -- length is cached on the first pull frame, before the hand is
            -- pinned, so a stretched pose cannot inflate the value later.
            local upper = ent:LookupBone("ValveBiped.Bip01_R_UpperArm")
            local fore = ent:LookupBone("ValveBiped.Bip01_R_Forearm")
            -- Custom playermodels sometimes rename the arm bones. Fall back
            -- to the actual bone hierarchy so the reach clamp still applies
            -- instead of stretching the whole sleeve across the room.
            if hand then
                if not fore or fore < 0 then fore = ent:GetBoneParent(hand) end
                if fore and fore >= 0 and (not upper or upper < 0) then
                    upper = ent:GetBoneParent(fore)
                end
            end
            if upper and fore and upper >= 0 and fore >= 0 then
                local upMat = ent:GetBoneMatrix(upper)
                local foreMat = ent:GetBoneMatrix(fore)
                if upMat and foreMat then
                    local shoulder = upMat:GetTranslation()
                    local elbow = foreMat:GetTranslation()
                    local foreLen = ply.HG_StuckPullForearmLen
                    if not foreLen then
                        foreLen = (mat:GetTranslation() - elbow):Length()
                        -- Player forearms are roughly 11-16 units. A value
                        -- outside that range means the pose was already
                        -- stretched, so fall back to the normal length.
                        if foreLen < 4 or foreLen > 18 then foreLen = 14 end
                        ply.HG_StuckPullForearmLen = foreLen
                    end

                    local maxReach = math.max((elbow - shoulder):Length() + foreLen, 1)
                    local diff = gripPos - shoulder
                    local len = diff:Length()
                    if len > maxReach then
                        gripPos = shoulder + diff * (maxReach / len)
                    end
                end
            end

            -- Last-resort clamp for models where the arm bones cannot be
            -- resolved at all: never draw the hand farther than a normal arm
            -- from the chest.
            if not (upper and fore and upper >= 0 and fore >= 0) then
                local chest = ent:LookupBone("ValveBiped.Bip01_Spine4")
                    or ent:LookupBone("ValveBiped.Bip01_Spine2")
                local chestPos = chest and ent:GetBonePosition(chest)
                if chestPos then
                    local diff = gripPos - chestPos
                    if diff:Length() > 32 then
                        gripPos = chestPos + diff:GetNormalized() * 32
                    end
                end
            end

            mat:SetTranslation(gripPos)
            mat:SetAngles(gripAng)
            -- Move the hand's child finger bones with it; a raw SetBoneMatrix
            -- leaves the fingers at the old position.
            if hg.bone_apply_matrix then
                hg.bone_apply_matrix(ent, hand, mat)
            else
                ent:SetBoneMatrix(hand, mat)
            end
        end
    end

    -- Keep the hand visibly wrapped around the handle instead of leaving the
    -- attack gesture's open fingers.
    if hg.ClenchHandC then
        pcall(hg.ClenchHandC, ent, "R", 1)
    end
end

-- Runs after every default/TPIK animation pass. While pulling this only holds
-- the weapon's real attack gesture on its contact frame; no arm/hand is pinned
-- and no extra pull animation is layered on top.
function hg.ApplyStuckPullPose(ent, ply, wpn)
    if not IsValid(ply) or not IsValid(ent) then return end

    local pulling = ply.GetNWFloat and (ply:GetNWFloat("HG_StuckPullUntil", 0) or 0) > CurTime()
    if not pulling then
        if ent.HG_PullPoseOn then
            ent.HG_PullPoseOn = nil
            StopPullGesture(ply)
        end
        return
    end

    ent.HG_PullPoseOn = true

    -- Knives use the dedicated knife range-attack gesture (the stab); other
    -- melee keeps the SLAM swing. Hold that gesture at the time offset where
    -- the hit landed - no extra pull pose and no hand pinning.
    local act = wpn and wpn.PullGestureAct
    if not act then
        if wpn and (wpn.HoldType == "knife"
            or (hg.IsPullKnife and hg.IsPullKnife(wpn:GetClass()))) then
            act = ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
        else
            act = ACT_HL2MP_GESTURE_RANGE_ATTACK_SLAM
        end
    end
    EnsurePullGesture(ply, act)
    local cycle = hg.StuckPullBodyCycle and hg.StuckPullBodyCycle(ply, wpn) or 0.33
    DrivePullGesture(ply, 0, act, math.Clamp(cycle, 0.02, 0.95))
end
-- Rotates a bone, with everything attached to it, so that direction "from" ends
-- up pointing along "to".
local function SwingBone(ent, bone, from, to)
    local mat = ent:GetBoneMatrix(bone)
    if not mat then return end
    from, to = from:GetNormalized(), to:GetNormalized()
    local axis = from:Cross(to)
    if axis:LengthSqr() < 0.000001 then return end
    local scale = mat:GetScale()
    local ang = mat:GetAngles()
    ang:RotateAroundAxis(axis:GetNormalized(), math.deg(math.acos(math.Clamp(from:Dot(to), -1, 1))))
    mat:SetAngles(ang)
    mat:SetScale(scale)
    hg.bone_apply_matrix(ent, bone, mat)
end

-- Bends a leg so the ankle ends up at target, the knee pointing along kneeDir.
local function ReachLeg(ent, side, target, kneeDir)
    local thigh = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_Thigh")
    local calf = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_Calf")
    local foot = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_Foot")
    local mt, mc, mf = thigh and ent:GetBoneMatrix(thigh), calf and ent:GetBoneMatrix(calf), foot and ent:GetBoneMatrix(foot)
    if not mt or not mc or not mf then return end
    local hip, knee, ankle = mt:GetTranslation(), mc:GetTranslation(), mf:GetTranslation()
    local l1, l2 = math.max((knee - hip):Length(), 1), math.max((ankle - knee):Length(), 1)
    local dir = target - hip
    local dist = dir:Length()
    if dist < 0.01 then return end
    dir = dir / dist
    dist = math.Clamp(dist, math.abs(l1 - l2) + 2, (l1 + l2) * 0.99)
    local a = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
    local bend = kneeDir - dir * kneeDir:Dot(dir)
    if bend:LengthSqr() < 0.0001 then return end
    bend:Normalize()
    local newKnee = hip + dir * a + bend * math.sqrt(math.max(l1 * l1 - a * a, 0))
    SwingBone(ent, thigh, knee - hip, newKnee - hip)
    mc, mf = ent:GetBoneMatrix(calf), ent:GetBoneMatrix(foot)
    if not mc or not mf then return end
    knee = mc:GetTranslation()
    SwingBone(ent, calf, mf:GetTranslation() - knee, hip + dir * dist - knee)
end

hg.ReachLeg = ReachLeg -- cl_item_hands.lua bends the knees with it

-- The kick's looks. Yaw is where the hips point (minus = to the right), lean is
-- back from the kick, in degrees; foot positions are in leg lengths from the
-- hip, forward / right / up. The leg always lands on the server's hit moment.
local KICKS = {
    [2] = { -- the hips wind up to the right and are thrown into it
        chamber = Vector(0.22, 0.2, -0.42), out = 0.97, knee = Vector(1, 0.35, 0.5),
        yawLoad = -38, yawHit = -14, lean = 15, thrust = 4.5, sink = 1.5,
    },
    [3] = { -- side on, the leg goes out from the hip
        chamber = Vector(0.3, 0.34, -0.3), out = 0.98, knee = Vector(0.4, 1, 0.5),
        yawLoad = 30, yawHit = 62, lean = 20, thrust = 2, sink = 1,
    },
    [4] = { -- the knee comes right up, then the sole pushes through
        chamber = Vector(0.42, 0.06, -0.12), out = 0.95, knee = Vector(1, 0.1, 0.8),
        yawLoad = -6, yawHit = 10, lean = 11, thrust = 5.5, sink = 0,
    },
}

local function KickSmooth(x)
    x = math.Clamp(x, 0, 1)
    return x * x * (3 - 2 * x)
end

local function StyledKick(ent, ply, wep, style)
    local start, len = ply:GetNWFloat("hg_CustomAnimStartTime", 0), ply:GetNWFloat("hg_CustomAnimDelay", 0)
    if len <= 0 then return end
    -- 1 is the moment it hits (cycle 0.33 on the server)
    local t = (CurTime() - start) / (len * 0.33)
    if t < 0 or t > 2.45 then return end

    local pelvis = ent:LookupBone("ValveBiped.Bip01_Pelvis")
    local thigh, calf = ent:LookupBone("ValveBiped.Bip01_R_Thigh"), ent:LookupBone("ValveBiped.Bip01_R_Calf")
    local rfoot, lfoot = ent:LookupBone("ValveBiped.Bip01_R_Foot"), ent:LookupBone("ValveBiped.Bip01_L_Foot")
    if not (pelvis and thigh and calf and rfoot and lfoot) then return end
    local mp, mr, ml = ent:GetBoneMatrix(pelvis), ent:GetBoneMatrix(rfoot), ent:GetBoneMatrix(lfoot)
    if not mp or not mr or not ml then return end
    local rest, planted = mr:GetTranslation(), ml:GetTranslation()

    -- load 0..0.62, strike 0.62..1, held to 1.22, back through the chamber
    local load = KickSmooth(t / 0.55)
    local strike = t < 0.62 and 0 or t < 1 and math.ease.InQuad((t - 0.62) / 0.38) or 1 - KickSmooth((t - 1.22) / 0.55)
    local weight = load * (1 - KickSmooth((t - 1.7) / 0.7))

    local look = ply:EyeAngles()
    local pitch = math.Clamp(look.p, -10, 45)
    local flat = Angle(0, look.y, 0)
    local f, r = flat:Forward(), flat:Right()
    local up = vector_up

    local yaw = Lerp(strike, style.yawLoad, style.yawHit) * weight
    local lean = style.lean * weight * Lerp(strike, 0.35, 1)
    local shift = f * (style.thrust * strike - 1.5 * (1 - strike)) * weight - up * style.sink * weight
    local pivot = mp:GetTranslation()

    local function Turn(mat, amount)
        local pos, ang, scale = mat:GetTranslation(), mat:GetAngles(), mat:GetScale()
        ang:RotateAroundAxis(up, yaw * amount)
        ang:RotateAroundAxis(r, lean * amount)
        local off = pos - pivot
        local turn = Angle(0, yaw * amount, 0)
        off:Rotate(turn)
        local a = Angle()
        a:RotateAroundAxis(r, lean * amount)
        off:Rotate(a)
        mat:SetTranslation(pivot + off + shift * amount)
        mat:SetAngles(ang)
        mat:SetScale(scale)
        return mat
    end

    -- Empty hands: the whole body goes with it. With something in them the
    -- chest has to stay where the weapon was put, so only the hips and the
    -- waist turn; your own camera sits on this body, so the same for you.
    local empty = not IsValid(wep) or (wep.GetFists and not wep:GetFists())
    if empty and ply ~= LocalPlayer() then
        hg.bone_apply_matrix(ent, pelvis, Turn(mp, 1))
    else
        for _, side in ipairs({ "R", "L" }) do
            local b = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_Thigh")
            local m = b and ent:GetBoneMatrix(b)
            if m then hg.bone_apply_matrix(ent, b, Turn(m, 0.8)) end
        end
        ent:SetBoneMatrix(pelvis, Turn(mp, 0.8))
        for name, amount in pairs({ ["ValveBiped.Bip01_Spine"] = 0.5, ["ValveBiped.Bip01_Spine1"] = 0.22 }) do
            local b = ent:LookupBone(name)
            local m = b and ent:GetBoneMatrix(b)
            if m then ent:SetBoneMatrix(b, Turn(m, amount)) end
        end
    end

    -- the standing leg stays where it stood
    ReachLeg(ent, "L", planted, f + r * -0.15)

    local mt, mc = ent:GetBoneMatrix(thigh), ent:GetBoneMatrix(calf)
    mr = ent:GetBoneMatrix(rfoot)
    if not mt or not mc or not mr then return end
    local hip, knee = mt:GetTranslation(), mc:GetTranslation()
    local legLen = (knee - hip):Length() + (mr:GetTranslation() - knee):Length()
    local c = style.chamber
    local chamber = (f * c.x + r * c.y + up * c.z) * legLen
    local aim = Angle(pitch, look.y, 0):Forward()
    local goal = LerpVector(strike, chamber, (aim * style.out + up * 0.03) * legLen)
    local k = style.knee
    ReachLeg(ent, "R", LerpVector(weight, rest, hip + goal), f * k.x + r * k.y + up * k.z)
end

-- Procedural right-leg kick for player models that do not own the extended
-- DynaBase kick sequences (the common case: models/player/group01/*.mdl).
-- The authored kick sequence is still preferred by MFPlayClientKick; this
-- fallback keeps the kick visible instead of silently playing nothing.
function hg.ApplyKickPose(ent, ply, wep)
    if not IsValid(ent) or not IsValid(ply) then return end
    if not ply:Alive() then
        ply.HG_KickFallback = nil
        return
    end
    -- The fake ragdoll is physics-driven; the procedural pose is a render-time
    -- override only (ragdoll-combat mode uses it for the living body).
    local fakeBody = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll
        or (ply.GetNWEntity and ply:GetNWEntity("FakeRagdoll"))
    local isOwnerBody = ent == ply or (IsValid(fakeBody) and ent == fakeBody)
    if not isOwnerBody then return end

    local endTime = ply:GetNWFloat("InLegKick", 0)
    if endTime <= CurTime() then
        ply.HG_KickFallback = nil
        return
    end

    local style = KICKS[ply:GetNWInt("hg_KickStyle", 1)]
    if style and ent == ply then return StyledKick(ent, ply, wep, style) end

    -- Prefer the authored DynaBase kick sequence when the client model has it.
    -- If the sequence is missing (custom player model / kick model not mounted),
    -- drive the right leg procedurally so hg_kick still visibly kicks.
    local anim = ply:GetNWString("hg_CustomAnim", "")
    if anim ~= "" then
        local seq, dur = ply:LookupSequence(anim)
        if seq and seq >= 0 and (not dur or dur > 0.05) then
            ply.HG_KickFallback = nil
            return
        end
    end

    local kick = ply.HG_KickFallback
    if not kick or kick.endTime ~= endTime then
        local delay = ply:GetNWFloat("hg_CustomAnimDelay", 0)
        if delay <= 0 then delay = 1.2 end
        kick = {
            start = endTime - delay,
            endTime = endTime,
            crouch = ply:Crouching(),
            air = not ply:OnGround(),
            stomp = ply:EyeAngles().p > 60,
        }
        ply.HG_KickFallback = kick
    end

    local thigh = ent:LookupBone("ValveBiped.Bip01_R_Thigh")
    local calf = ent:LookupBone("ValveBiped.Bip01_R_Calf")
    local foot = ent:LookupBone("ValveBiped.Bip01_R_Foot")
    if not thigh or not calf or not foot then return end

    local thighMat = ent:GetBoneMatrix(thigh)
    local calfMat = ent:GetBoneMatrix(calf)
    local footMat = ent:GetBoneMatrix(foot)
    if not thighMat or not calfMat or not footMat then return end

    local duration = math.max(kick.endTime - kick.start, 0.01)
    local now = CurTime()
    local t = math.Clamp((now - kick.start) / duration, 0, 1)

    -- Fast extension, brief full-extension hold, slower retraction. The hold
    -- covers the server's MFHit impact at 0.6s.
    local strike
    if t < 0.55 then
        local a = t / 0.55
        strike = a * a * (3 - 2 * a)
    elseif t < 0.80 then
        strike = 1
    else
        local a = (t - 0.80) / 0.20
        strike = 1 - a * a * (3 - 2 * a)
    end

    local hip = thighMat:GetTranslation()
    local kneeRest = calfMat:GetTranslation()
    local ankleRest = footMat:GetTranslation()
    local l1 = math.max((kneeRest - hip):Length(), 1)
    local l2 = math.max((ankleRest - kneeRest):Length(), 1)

    local aim = ply:EyeAngles()
    aim.p = 0
    aim.r = 0
    local flat = aim:Forward()
    local right = aim:Right()

    local crouch = kick.crouch and 1 or 0
    local air = kick.air and 1 or 0
    local stomp = kick.stomp and 1 or 0
    local reach = (air == 1 and 30 or 18) + (air == 1 and 42 or 46) * strike + stomp * 6 - crouch * 4
    local lift = -26 + (air == 1 and 40 or 34) * strike - crouch * 10 - stomp * 20

    local restTarget = ankleRest
    local kickTarget = hip + flat * reach + Vector(0, 0, 1) * lift + right * (5 + crouch * 4)
    local target = restTarget + (kickTarget - restTarget) * strike
    local delta = target - hip
    local dist = delta:Length()
    if dist < 0.01 then return end

    local dir = delta / dist
    local minLen = math.abs(l1 - l2) + 2
    local maxLen = (l1 + l2) * 0.985
    dist = math.Clamp(dist, minLen, maxLen)
    target = hip + dir * dist

    -- Two-bone IK. The knee bends toward the player's aim, which reads as a
    -- front kick instead of a sideways or backward knee pop.
    local a = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
    local h = math.sqrt(math.max(l1 * l1 - a * a, 1))
    local base = hip + dir * a
    local bend = flat - dir * flat:Dot(dir)
    if bend:LengthSqr() < 0.0001 then
        bend = Vector(0, 0, 1) - dir * dir.z
        if bend:LengthSqr() < 0.0001 then bend = right end
    end
    bend:Normalize()
    local knee = base + bend * h

    -- Turn the bones from where they point now instead of giving them fresh
    -- angles (that lost their roll and twisted the trousers), and carry every
    -- child bone along: the toe bone used to stay on the ground, which stretched
    -- the shoe from the raised foot down to the floor.
    SwingBone(ent, thigh, kneeRest - hip, knee - hip)
    local calfNow, footNow = ent:GetBoneMatrix(calf), ent:GetBoneMatrix(foot)
    if not calfNow or not footNow then return end
    knee = calfNow:GetTranslation()
    SwingBone(ent, calf, footNow:GetTranslation() - knee, target - knee)
end
-- Z-City Fedhoria: living players only.
-- Fedhoria is attached to Z-City's temporary FakeRagdoll, never RagdollDeath.
if not SERVER then return end

include("fedhoria/modules.lua")

local function StopFedhoriaOnRagdoll(ragdoll)
    if not IsValid(ragdoll) then return end
    ragdoll.ZCityFedhoriaDead = true

    for _, controller in ipairs(ents.FindByClass("active_ragdoll_controller")) do
        if IsValid(controller) and controller.GetTarget and controller:GetTarget() == ragdoll then
            controller:Remove()
        end
    end
end

hook.Add("Fake", "ZCityFedhoriaPlayers_AliveOnly", function(ply, ragdoll)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
    if not IsValid(ragdoll) or not ragdoll:IsRagdoll() then return end
    if ragdoll.ZCityFedhoriaStarted then return end

    ragdoll.ZCityFedhoriaStarted = true
    ragdoll.ZCityFedhoriaOwner = ply

    timer.Simple(0, function()
        if not IsValid(ply) or not ply:Alive() then return end
        if not IsValid(ragdoll) or ragdoll.ZCityFedhoriaDead then return end
        if not fedhoria or not fedhoria.StartModule then return end
        fedhoria.StartModule(ragdoll, "stumble_legs")
    end)
end)

hook.Add("PlayerDeath", "ZCityFedhoriaPlayers_StopOnDeath", function(ply)
    if not IsValid(ply) then return end

    local ragdoll = ply.FakeRagdoll
    if not IsValid(ragdoll) then ragdoll = ply:GetNWEntity("FakeRagdoll") end
    if IsValid(ragdoll) then StopFedhoriaOnRagdoll(ragdoll) end
end)

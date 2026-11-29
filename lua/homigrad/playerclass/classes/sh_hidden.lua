local CLASS = player.RegClass("hidden")

function CLASS.Off(self)
    if CLIENT then return end
end

-- The Hidden game mode handles invisibility and speed itself. Registering
-- the class keeps GetPlayerClass()/late-join class sync working and gives the
-- hidden player an appearance for their ragdoll and first-person arms.
function CLASS.On(self)
    if CLIENT then return end

    ApplyAppearance(self, nil, nil, nil, true)
    local Appearance = self.CurAppearance or hg.Appearance.GetRandomAppearance()
    Appearance.AAttachments = ""
    Appearance.AColthes = ""

    self:SetNetVar("Accessories", "")
    self:SetPlayerColor(Color(255, 30, 120):ToVector())
    self.CurAppearance = Appearance
end

return CLASS

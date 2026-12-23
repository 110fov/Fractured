local CLASS = player.RegClass("sc_guard")

function CLASS.Off(self)
    if CLIENT then return end
end

-- Sneaky Splinter guard. The mode handles equipment and stamina; the class
-- keeps the selected appearance and provides the guard colour.
function CLASS.On(self)
    if CLIENT then return end

    ApplyAppearance(self, nil, nil, nil, true)
    local Appearance = self.CurAppearance or hg.Appearance.GetRandomAppearance()
    Appearance.AAttachments = ""
    Appearance.AColthes = ""

    self:SetNetVar("Accessories", "")
    self:SetPlayerColor(Color(0, 0, 190):ToVector())
    self.CurAppearance = Appearance
end

return CLASS

local CLASS = player.RegClass("nato")

function CLASS.Off(self)
    if CLIENT then return end
end

-- Operation Flashpoint: NATO side. The mode owns the equipment; the class
-- supplies a stable faction colour and keeps the selected appearance.
function CLASS.On(self)
    if CLIENT then return end

    ApplyAppearance(self, nil, nil, nil, true)
    local Appearance = self.CurAppearance or hg.Appearance.GetRandomAppearance()
    Appearance.AAttachments = ""
    Appearance.AColthes = ""

    self:SetNetVar("Accessories", "")
    self:SetPlayerColor(Color(40, 90, 190):ToVector())
    self.CurAppearance = Appearance
end

return CLASS

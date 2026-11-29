local CLASS = player.RegClass("russia")

function CLASS.Off(self)
    if CLIENT then return end
end

-- Operation Flashpoint: Russian side. The mode owns the equipment; the class
-- supplies a stable faction colour and keeps the selected appearance.
function CLASS.On(self)
    if CLIENT then return end

    ApplyAppearance(self, nil, nil, nil, true)
    local Appearance = self.CurAppearance or hg.Appearance.GetRandomAppearance()
    Appearance.AAttachments = ""
    Appearance.AColthes = ""

    self:SetNetVar("Accessories", "")
    self:SetPlayerColor(Color(180, 35, 35):ToVector())
    self.CurAppearance = Appearance
end

return CLASS

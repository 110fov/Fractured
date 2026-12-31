-- The start of the mode Strange. What you see and hear later on: homigrad/cl_frac_mind.lua
local MODE = MODE
MODE.name = "strange"

local StrangeStart, StrangeCount = nil, 0
net.Receive("strange_start", function()
    StrangeStart = CurTime()
    StrangeCount = net.ReadUInt(7)
    surface.PlaySound("fractured/music/strangeround.wav")
    zb.RemoveFade()
end)

-- The start says Homicide, and everything it says is right. Only there is nobody on the right,
-- nothing moves, the letters are the plainest there are, and it counts one too many
local LAST = 8.5
local function Fonts()
    local function mk(n, s) surface.CreateFont(n, { font = "Arial", size = math.max(12, math.floor(s * ScrH() / 1080)), weight = 400, antialias = true, extended = true }) end
    mk("FracStrange_Head", 52) mk("FracStrange_Role", 34) mk("FracStrange_Text", 24)
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracStrange", Fonts)

function MODE:RenderScreenspaceEffects()
    if not StrangeStart then return end
    local t = CurTime() - StrangeStart
    if t > LAST + 1.5 then return end
    surface.SetDrawColor(0, 0, 0, 255 * math.Clamp((LAST + 1.5 - t) / 1.2, 0, 1))
    surface.DrawRect(-1, -1, ScrW() + 2, ScrH() + 2)
end

function MODE:HUDPaint()
    if not StrangeStart then return end
    local t = CurTime() - StrangeStart
    -- there, and then not there: no fading
    if t < 0.7 or t > LAST then return end
    local w, h = ScrW(), ScrH()
    local col = Color(168, 168, 168)
    draw.SimpleText("Homicide", "FracStrange_Head", w / 2, h * 0.16, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    if t < 1.9 then return end
    draw.SimpleText("You are a Bystander", "FracStrange_Role", w / 2, h * 0.46, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText("Stay with the others.", "FracStrange_Text", w / 2, h * 0.52, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    if t < 5 then return end
    draw.SimpleText("There are " .. StrangeCount .. " of you.", "FracStrange_Text", w / 2, h * 0.555, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

-- cl_fractured.lua
-- Client-side code for "Homicide Fractured": hallucination pulses and stray
-- thoughts. Mode functions are resolved per round by the mode hook system,
-- so everything here only runs while the fractured round is active.

local MODE = MODE

local HALLUCINATION_THOUGHTS = {
	"Someone...",
	"You are not alone here.",
	"Stop looking at me.",
	"Wake up. Wake up. WAKE UP.",
	"The sky is the wrong color today.",
	"I've seen this street before. Many times.",
	"Nobody else can see them.",
	"It's standing right behind you.",
}

local tab = {
	[ "$pp_colour_addr" ] = 0,
	[ "$pp_colour_addg" ] = 0,
	[ "$pp_colour_addb" ] = 0,
	[ "$pp_colour_brightness" ] = 0,
	[ "$pp_colour_contrast" ] = 1,
	[ "$pp_colour_colour" ] = 1,
	[ "$pp_colour_mulr" ] = 0,
	[ "$pp_colour_mulg" ] = 0,
	[ "$pp_colour_mulb" ] = 0,
}

local pulseEnd = 0
local nextPulse = 0
local nextThought = 0
local thoughtRoundBegin = nil

function MODE:RenderScreenspaceEffects()
	-- Keep the homicide screen effects (low health, etc.) running.
	if self.BaseClass and self.BaseClass.RenderScreenspaceEffects then
		self.BaseClass.RenderScreenspaceEffects(self)
	end

	local lply = LocalPlayer()
	if not IsValid(lply) or not lply:Alive() then
		pulseEnd = 0
		return
	end

	local now = CurTime()
	-- the longer the round has gone on, the more of all of it
	local decay = hg.FracDecay and hg.FracDecay() or 0

	-- Stray thoughts nobody sent you. Hold everything for the first minute of
	-- the round and re-arm the schedule whenever a new round starts.
	local roundBegin = zb.ROUND_BEGIN or 0
	if roundBegin ~= thoughtRoundBegin then
		thoughtRoundBegin = roundBegin
		nextThought = math.max(now, roundBegin + 60) + math.Rand(0, 50)
	end

	if now >= roundBegin + 60 and now > nextThought then
		nextThought = now + math.Rand(Lerp(decay, 50, 20), Lerp(decay, 110, 42))
		hg.CreateNotification(table.Random(HALLUCINATION_THOUGHTS))
	end

	-- The world bending for a second or two.
	if now > nextPulse then
		nextPulse = now + math.Rand(Lerp(decay, 28, 8), Lerp(decay, 75, 22))
		pulseEnd = now + math.Rand(1.4, 3 + 2 * decay)
	end

	if now < pulseEnd then
		local strength = math.Clamp(pulseEnd - now, 0, 1) * (1 + 0.8 * decay)
		local wob = math.sin(now * 9) * 0.5 + math.sin(now * 4.7) * 0.5

		tab[ "$pp_colour_brightness" ] = strength * 0.06
		tab[ "$pp_colour_contrast" ] = 1 + strength * 0.12
		tab[ "$pp_colour_colour" ] = 1 + strength * 0.25
		tab[ "$pp_colour_addr" ] = strength * (0.015 + wob * 0.01)

		DrawColorModify(tab)
		DrawMotionBlur(0.4, 0.55 + math.min(strength, 1.6) * 0.2, 0.01)
	end
end

-- Sounds follow the time scale: slow motion drops the pitch, fast forward
-- raises it (chipmunks at 2x, demons at 0.3x). Runs on both realms so sounds
-- played on either side get the same treatment. Music streams (sound.PlayFile)
-- aren't emitted sounds and are left alone.

hook.Add("EntityEmitSound", "HG_TimescalePitch", function(data)
	local ts = game.GetTimeScale()
	if math.abs(ts - 1) < 0.01 then return end
	data.Pitch = math.Clamp(math.floor((data.Pitch or 100) * ts + 0.5), 1, 255)
	return true
end)

-- Compatibility shim for the Fractured/local hg.PlaySound helper.
-- The GitHub build's gib/headgib files call hg.PlaySound, but the helper file
-- was never ported over. sound.Play has the same argument order, so use it.

hg = hg or {}

if not hg.PlaySound then
	function hg.PlaySound(name, pos, level, pitch, volume)
		if not isstring(name) or name == "" then return end
		sound.Play(name, pos, level or 75, pitch or 100, volume or 1)
	end
end

-- How long a sound is stands in its file, and SoundDuration opens it every time it is asked (20 ms
-- for the first scream of a voice). What was found out once is kept, also for the next time you play.
if hg.RealSoundDuration == nil then hg.RealSoundDuration = SoundDuration end
local real = hg.RealSoundDuration
if not real then return end

local FILE = SERVER and "fractured_soundlength_sv.json" or "fractured_soundlength_cl.json"
local kept, dirty = {}, false
local old = util.JSONToTable(file.Read(FILE, "DATA") or "", false, true)
-- (a fortnight, then they are measured again: files change)
if istable(old) and istable(old.len) and os.time() - (tonumber(old.at) or 0) < 14 * 86400 then kept = old.len else old = { at = os.time() } end

function SoundDuration(name)
	local d = kept[name]
	if d then return d end
	d = real(name)
	if isstring(name) and isnumber(d) and d > 0 then kept[name] = d dirty = true end
	return d
end

local function Save()
	if not dirty then return end
	dirty = false
	file.Write(FILE, util.TableToJSON({ at = old.at, len = kept }))
end
hook.Add("ShutDown", "hg_soundlength", Save)
hook.Add("PostCleanupMap", "hg_soundlength", Save)
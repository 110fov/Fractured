-- Choke escape system: send the victim soundtrack to clients so the
-- client-side CreateSound can play it.
if SERVER then
	resource.AddFile("sound/neckslash/victimmusic/selfstrangulation.mp3")
end

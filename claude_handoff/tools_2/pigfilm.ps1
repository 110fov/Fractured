function Pig-Film($tag,$times){
Clear-Shots $tag
$t=$times -join ','
Invoke-Game cl "local n=0 for i=1,8 do timer.Simple(i*0.05,function() RunConsoleCommand('hg_fpsboost_look','0.05') end) end for _,t in ipairs({$t}) do n=n+1 local i=n timer.Simple(0.7+i*0.16,function() RunConsoleCommand('hg_fpsboost_look',tostring(t)) end) timer.Simple(0.7+i*0.16+0.12,function() CT.Screen(string.format('${tag}_%02d',i)) end) end timer.Simple(0.9+$($times.Count)*0.16+0.2,function() RunConsoleCommand('hg_fpsboost_look','off') end)" $(1.5+$times.Count*0.16) | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" 480 5 | Out-Null }

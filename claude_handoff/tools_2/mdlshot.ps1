function Film-Mdl($tag,$list,$dist=30,$scale=1){
$i=0; Clear-Shots $tag
foreach($md in $list){
Invoke-Game cl "if IsValid(SHM) then SHM:Remove() end SHM=ClientsideModel('$md') SHM:SetModelScale($scale) SHM:SetPos(Vector(560,-120,-120)) CT.fov=40 CT.at=nil CT.Shot('${tag}_z',SHM,180,$dist,8) for i,y in ipairs({180,235,300,40}) do timer.Simple(0.25+i*0.1,function() CT.Shot('${tag}_${i}'..i,SHM,y,$dist,i==4 and 22 or 9) end) end" 1 | sls ERR
$i++ }
Invoke-Game cl "if IsValid(SHM) then SHM:Remove() end" 0.05 | Out-Null }

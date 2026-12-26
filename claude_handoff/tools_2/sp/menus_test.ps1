$tcl=@"
function CT.All(p, class, out) out = out or {} for _, c in ipairs(p:GetChildren()) do if c:GetClassName() == class or c.ClassName == class or class == "" then out[#out+1] = c end CT.All(c, class, out) end return out end
function CT.Host2() for _, c in ipairs(vgui.GetWorldPanel():GetChildren()) do if IsValid(c) and c:IsVisible() and c:GetWide() >= ScrW() and c.Closing ~= nil or (IsValid(c) and c.FracBackground) then return c end end end
function CT.Perf(name, sec) local n, t0 = 0, SysTime() hook.Add("Think", "ct_perf", function() n = n + 1 if SysTime() - t0 > sec then hook.Remove("Think", "ct_perf") CT.Log("PERF", name, string.format("%.2f ms", (SysTime() - t0) / n * 1000), n) end end) end
function CT.Role(i) local host = CT.Host2() local b = {} for _, c in ipairs(CT.All(host, "DButton")) do if c:GetWide() > ScrW() * 0.35 then b[#b+1] = c end end CT.Log("halves", #b) if b[i] then b[i]:DoClick() end end
CT.fps = GetConVar("fps_max"):GetString() CT.ns = GetConVar("engine_no_focus_sleep") and GetConVar("engine_no_focus_sleep"):GetString() CT.vs = GetConVar("mat_vsync"):GetString()
CT.Log("cv", CT.fps, CT.ns, CT.vs, GetConVar("hg_menu_skip_world"):GetString())
RunConsoleCommand("fps_max", "0") RunConsoleCommand("engine_no_focus_sleep", "0")
"@

$tcl2=@"
function CT.Bars() local host = CT.Host2() for i, s in ipairs(CT.All(host, "DScrollPanel")) do local v = s:GetVBar() CT.Log("scroll", i, s:GetWide(), s:GetTall(), "canvas", s:GetCanvas():GetTall(), "bar", v.Enabled, v:IsVisible(), v.CanvasSize, v:GetScroll(), "vis", s:IsVisible()) end end
function CT.Prev(what) local host = CT.Host2() local pm for _, c in ipairs(CT.All(host, "DModelPanel")) do if c.key ~= nil or c.LayoutEntity then pm = pm or c end end for _, b in ipairs(CT.All(host, "DButton")) do if b.OnCursorEntered then pcall(b.OnCursorEntered, b) if pm and pm.key and pm.key:find(what, 1, true) then CT.Log("preview", what, pm.key) for i, m in ipairs(pm.Entity:GetMaterials()) do CT.Log(i, m, pm.Entity:GetSubMaterial(i - 1)) end return end end end CT.Log("NOT FOUND", what) end
"@
# loadout, before and after
function Test-Loadout {
  Copy-Item "$sp\menus_traitor_before.lua" "$gd\menus_before.txt"
  Invoke-Game cl ($tcl+"`n"+$tcl2) 0.3
  Invoke-Game cl 'CT.Perf("closed", 2.5)' 2.8
  Invoke-Game cl 'RunConsoleCommand("hg_menu_skip_world","0") RunString(file.Read("claude_test/menus_before.txt","DATA"),"before") hg.OpenLoadoutMenu() timer.Simple(2,function() CT.Perf("OLD cards",2.5) end)' 4.8
  Invoke-Game cl 'CT.Role(2) timer.Simple(2,function() CT.Perf("OLD traitor editor",2.5) end)' 4.8
}
function Test-Loadout2 {
  Invoke-Game cl 'CT.Host2():Remove()' 0.3
  Reload-Cl 'initpost/menu-n-derma/derma/cl_menu_traitor.lua'
  Invoke-Game cl 'hg.OpenLoadoutMenu() CT.Role(2) timer.Simple(2,function() CT.Perf("NEW editor, world drawn",2.5) end) timer.Simple(4.7,function() RunConsoleCommand("hg_menu_skip_world","1") end) timer.Simple(5,function() CT.Perf("NEW editor, world skipped",2.5) end)' 7.8
  Invoke-Game cl 'CT.Bars() CT.Prev("kevlar") timer.Simple(0.9,function() CT.Screen("lo_1") end)' 1.3
  Invoke-Game cl 'CT.Prev("barney") timer.Simple(0.9,function() CT.Screen("lo_2") end)' 1.3
}

function Test-Motd {
  Invoke-Game cl 'RunConsoleCommand("mcity_motd_test") timer.Simple(2.5,function() CT.Screen("motd_00") MCityMOTDFrame:Close() end) for i=1,7 do timer.Simple(2.5+i*0.14,function() CT.Screen("motd_0"..i) end) end' 4.2
  Invoke-Game cl 'CT.Log("motd left", IsValid(MCityMOTDFrame)) CT.zm=vgui.Create("ZMainMenu") timer.Simple(2.5,function() CT.Screen("mm_1") end)' 3
  Invoke-Game cl 'if IsValid(CT.zm) then CT.zm:Remove() end' 0.2
}
function Test-App {
  Invoke-Game cl 'hg.OpenAppearanceMenu() CT.cur=nil for _,c in ipairs(vgui.GetWorldPanel():GetChildren()) do if IsValid(c) and c.Return and c.Content and not c.Closing then CT.cur=c end end CT.Log(CT.cur) timer.Simple(2.4,function() CT.Screen("ap_00") CT.rows={} for _,b in ipairs(CT.All(CT.Host2(),"DButton")) do local x=b:LocalToScreen(0,0) if b:GetWide()>120 and b:GetWide()<190 and x<90 then CT.rows[#CT.rows+1]=b end end CT.Log("rows",#CT.rows) end)' 2.8
  Invoke-Game cl 'CT.rows[3]:DoClick() timer.Simple(0.9,function() CT.tiles={} for _,b in ipairs(CT.All(CT.Host2(),"DButton")) do local x=b:LocalToScreen(0,0) if x>200 and x<560 and b:IsVisible() then CT.tiles[#CT.tiles+1]=b end end CT.Log("tiles",#CT.tiles) end)' 1.2
  Invoke-Game cl 'CT.tiles[3]:DoClick() for i=1,6 do timer.Simple(i*0.12,function() CT.Screen("ap_1"..i) end) end' 1.3
  Invoke-Game cl 'CT.tiles[1]:DoClick() for i=1,5 do timer.Simple(i*0.12,function() CT.Screen("ap_2"..i) end) end' 1.2
  Invoke-Game cl 'CT.rows[7]:DoClick() timer.Simple(0.9,function() local t={} for _,b in ipairs(CT.All(CT.Host2(),"DButton")) do local x=b:LocalToScreen(0,0) if x>200 and x<560 and b:IsVisible() then t[#t+1]=b end end CT.Log("tiles",#t) if t[4] then t[4]:DoClick() end for i=1,5 do timer.Simple(i*0.14,function() CT.Screen("ap_3"..i) end) end end)' 2.2
}
function Test-Skill {
  Invoke-Game cl 'hg.OpenSkillsMenu() timer.Simple(2.2,function() CT.Screen("sk_00") end)' 2.8
  Invoke-Game cl 'local O=hg.occs CT.O=O if not O then CT.Log("no O") return end CT.ns0,CT.ow0=O.NodeState,O.Owned O.NodeState=function(p,r,k,...) if r=="cook" and k=="base" then return "owned" end return CT.ns0(p,r,k,...) end O.Owned=function(p,r,k) if r=="cook" and k=="base" then return true end return CT.ow0(p,r,k) end for i=1,5 do timer.Simple(i*0.16,function() CT.Screen("sk_1"..i) end) end' 1.4
  Invoke-Game cl 'if CT.O then CT.O.NodeState,CT.O.Owned=CT.ns0,CT.ow0 end' 0.1
}
function Test-Record {
  Invoke-Game sv 'local h=player.GetHumans()[1] local D=XP.GetData(h) CT.old=D.more and util.TableToJSON(D.more) or false CT.Log("had",CT.old) local H=hook.GetTable() local st=zb.ROUND_STATE zb.ROUND_STATE=1 H.ZB_StartRound.hg_xp_record() local b=player.GetBots()[1] h.isTraitor=true for i=1,4 do H.HG_KillCredited.hg_xp_record(h,b,{melee=i>2}) end zb.ROUND_STATE=3 H.ZB_TraitorWinOrNot.hg_xp_record(h,1) H.ZB_EndRound.hg_xp_record() h.isTraitor=nil timer.Simple(0.3,function() zb.ROUND_STATE=st end) CT.Log(util.TableToJSON(D.more))' 0.8
  Invoke-Game cl 'local f for _,b in ipairs(CT.All(vgui.GetWorldPanel(),"DButton")) do local p=b:GetParent() if p.ShowRecord then f=p end end CT.sk=f CT.Log("frame",IsValid(f)) f:ShowRecord(true) timer.Simple(2.6,function() CT.Screen("re_1") end)' 3
  Invoke-Game cl 'local M=hg.settingsUI and hg.settingsUI.Music local s="" for k,v in pairs(M or {}) do if not isfunction(v) then s=s..k.."="..tostring(v).." " end end CT.Log("music",s) CT.sk:ShowRecord(false) timer.Simple(1.5,function() CT.Log("back",CT.sk.Record,CT.sk.Detail:IsVisible()) end)' 1.8
}
function Test-Worlditems {
  Invoke-Game cl 'if IsValid(CT.sk) then CT.sk:Remove() end' 0.1
  Invoke-Game sv 'local h=player.GetHumans()[1] for i,c in ipairs{"ent_armor_vest3","ent_armor_helmet1"} do local e=ents.Create(c) e:SetPos(h:GetPos()+Vector(60,i*30-45,20)) e:Spawn() h:SetNWEntity("ctar"..i,e) end' 1.4
  Invoke-Game cl 'for i=1,2 do local e=LocalPlayer():GetNWEntity("ctar"..i) if IsValid(e) then for j,m in ipairs(e:GetMaterials()) do CT.Log(j,m,e:GetSubMaterial(j-1)) end CT.Shot("wi_"..i,e,200,45,18) end end' 0.5
}
function End-Test { Invoke-Game sv 'local D=XP.GetData(player.GetHumans()[1]) D.more=CT.old and util.JSONToTable(CT.old) or nil sql.Query("UPDATE hg_xp SET stats="..sql.SQLStr(CT.old or "").." WHERE steamid="..sql.SQLStr(player.GetHumans()[1]:SteamID64()))' 0.3
  Invoke-Game cl 'RunConsoleCommand("fps_max",CT.fps) if CT.ns then RunConsoleCommand("engine_no_focus_sleep",CT.ns) end' 0.4; Get-Errors; Leave-Game }

# second turn
function Test-Two {
  Invoke-Game cl ($tcl.Substring(0,$tcl.IndexOf('CT.fps ='))+"`n"+$tcl2) 0.2
  $f="local O=hg.occs CT.O=O CT.ns0,CT.ow0=O.NodeState,O.Owned CT.have={builder_base=true,builder_t1=true,builder_t2=true,doctor_base=true} CT.lvl=9 O.Owned=function(p,r,k) return CT.have[r..'_'..k] or false end O.NodeState=function(p,r,k,l,m) if CT.have[r..'_'..k] then return 'owned' end local pr,pk=O.PrereqOf(r,k) if pr and not CT.have[pr..'_'..pk] then return 'locked' end local n=O.NodeOf(r,k) return (n.level<=CT.lvl and n.price<=6000) and 'available' or 'locked' end local pm=FindMetaTable('Player') CT.gl=pm.GetXPLevel pm.GetXPLevel=function() return CT.lvl end"
  Invoke-Game cl "$f hg.OpenSkillsMenu() timer.Simple(2.2,function() CT.Screen('sk_00') CT.have.cook_base=true end) for i=1,5 do timer.Simple(2.25+i*0.15,function() CT.Screen('sk_1'..i) end) end" 3.6
  Invoke-Game cl 'CT.O.NodeState,CT.O.Owned=CT.ns0,CT.ow0 FindMetaTable("Player").GetXPLevel=CT.gl for _,b in ipairs(CT.All(vgui.GetWorldPanel(),"DButton")) do local p=b:GetParent() if p and p.ShowRecord then p:Remove() break end end' 0.3
  Invoke-Game cl 'CT.n=0 local d=DrawAccesories CT.da=d DrawAccesories=function(a,b,name,...) if CT.trace and CT.n<60 and name~="none" then CT.n=CT.n+1 CT.Log("DA",name,CT.sc or "-") end return d(a,b,name,...) end local sr=render.SetScissorRect CT.sr=sr render.SetScissorRect=function(x,y,x2,y2,on) CT.sc=on and (math.floor(x).." "..math.floor(y).." "..math.floor(x2).." "..math.floor(y2)) or "off" return sr(x,y,x2,y2,on) end' 0.1
}

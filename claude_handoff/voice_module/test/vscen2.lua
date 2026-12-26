local h,b,c=CT.Host() for _,p in player.Iterator() do if p:Nick()=='Tester1' then b=p elseif p:Nick()=='Tester2' then c=p end end
for _,p in player.Iterator() do p.cantalk=true end
local V=hg.VoiceFx V.askBots=true
local dry=CT.dry or h:GetPos() CT.dry=dry
local wet=Vector(-3000,2000,-600) local top=Vector(wet) while bit.band(util.PointContents(top),32)~=0 and top.z<400 do top.z=top.z+8 end
local FAR=dry+Vector(-3600,3000,300)
local function At(p,v) p:SetMoveType(MOVETYPE_NONE) p:SetPos(v) p:SetLocalVelocity(vector_origin) end
local function Radio(...) for _,p in ipairs({...}) do p:Give('weapon_walkie_talkie') p:SelectWeapon('weapon_walkie_talkie') local w=p:GetWeapon('weapon_walkie_talkie') w.isOn=true w.Frequency=88.6 end end
local function Reset() for _,p in ipairs({h,b,c}) do p:StripWeapon('weapon_walkie_talkie') p.ChatWhisper=false p.PlayerClassName=nil p.organism.o2[1]=30 p.organism.holdingbreath=false if p.armors and p.armors.face then hg.DropArmor(p,p.armors.face) end eightbit.SetPitch(p:UserID(),1) end At(h,dry) At(b,dry+Vector(80,0,0)) At(c,dry+Vector(500,0,0)) end
local W=function(p) return p:GetWeapon('weapon_walkie_talkie') end
local T={
{'near, no radio',function() end},
{'radio: me near, bot2 far',function() Radio(b,h,c) At(c,FAR) end},
{'radio: me far, bot2 near',function() Radio(b,h,c) At(b,FAR) At(c,FAR+Vector(300,0,0)) end},
{'radio: both far',function() Radio(b,h,c) At(b,FAR) end},
{'bot2 far without radio',function() Radio(b,h) At(c,FAR) end},
{'bot2 far, other frequency',function() Radio(b,h,c) At(c,FAR) W(c).Frequency=92.3 end},
{'radio off mid-sentence',function() Radio(b,h,c) At(c,FAR) end,function() W(b).isOn=false end},
{'bot2 walks up mid-sentence',function() Radio(b,h,c) At(c,FAR) end,function() At(c,dry+Vector(500,0,0)) end},
{'whisper by radio, me at 300',function() Radio(b,h,c) At(h,dry+Vector(380,0,0)) b.ChatWhisper=true end},
{'gas mask',function() hg.AddArmor(b,'mask2') end},
{'gas mask + TZP, bot2 by radio',function() hg.AddArmor(b,'mask2') Radio(b,h,c) At(c,FAR) eightbit.SetPitch(b:UserID(),1.55) end},
{'ballistic mask',function() hg.AddArmor(b,'mask1') end},
{'mouth under, me above, bot2 under',function() At(b,wet) At(c,wet+Vector(200,0,0)) At(h,top+Vector(0,0,40)) end},
{'only bot2 under water',function() At(b,top+Vector(0,0,40)) At(c,wet) At(h,top+Vector(100,0,40)) end},
{'radio from under water',function() Radio(b,h,c) At(b,wet) end},
{'radio, bot2 far and under water',function() Radio(b,h,c) At(c,wet) end},
{'dives mid-sentence',function() At(b,top+Vector(0,0,40)) At(h,top+Vector(100,0,40)) end,function() At(b,wet) end},
{'Combine: me near, bot2 far',function() b.PlayerClassName='Combine' c.PlayerClassName='Combine' At(c,FAR) end},
}
local clip='D:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/data/claude_test/in1.raw'
local i=0
hook.Add('StartVoice','ct',function(s) if s==b then table.insert(CT.beep,'start '..math.Round(CurTime()-CT.t0,2)) end end) hook.Add('EndVoice','ct',function(s) if s==b then table.insert(CT.beep,'end '..math.Round(CurTime()-CT.t0,2)) end end)
local function Next()
 i=i+1 local t=T[i] if not t then Reset() print('GOT ALL DONE') return end
 if not CT.only[i] or i<(CT.from or 1) or i>(CT.to or 99) then return Next() end
 Reset() t[2]() for _,x in ipairs(file.Find('claude_test/ear_*','DATA')) do file.Delete('claude_test/'..x) end CT.beep={}
 timer.Simple(0.45,function()
  eightbit.TestGot(b:UserID()) local p0=select(3,eightbit.GetVoice(b:UserID())) or 0 local k,sp=0,false CT.t0=CurTime()
  timer.Create('ct_talk',0.06,24,function()
   if k==12 and t[3] then t[3]() end
   eightbit.TestSpeak(b:EntIndex()-1,clip,k) k=k+1 sp=sp or b:IsSpeaking()
   if k==24 then
    local s=string.gsub(eightbit.TestGot(b:UserID()),'(%d+):(%d+)=',function(u,w) local pl=Player(tonumber(u)) w=tonumber(w) return (pl==h and 'me' or pl==c and 'bot2' or 'self')..'('..(w==99 and 'as said' or (bit.band(w,7)>0 and 'radio'..bit.band(w,7) or 'by ear')..(w>=8 and '+ear wet' or ''))..')=' end)
    local e,p=eightbit.GetVoice(b:UserID())
    print('GOT',i,t[1],s,'| effect',e,'pitch',p,'speaker wet',V.HeadUnderWater(b),'speaking',sp)
    timer.Simple(0.8,function() for _,x in ipairs(file.Find('claude_test/ear_*','DATA')) do file.Write('claude_test/s'..i..'_'..string.match(x,'_(%d+)%.raw')..'.dat',file.Read('claude_test/'..x,'DATA') or '') file.Delete('claude_test/'..x) end print('NOTE beeps',i,table.concat(CT.beep,' ')) Next() end)
   end
  end)
 end)
end
Next()

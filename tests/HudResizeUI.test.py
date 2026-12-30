#!/usr/bin/env python3
"""Execute the real Main resize and caption code through shrinking and restoring."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/client/Main.client.luau").read_text()
start = source.index("local function phoneCaption()")
caption = source[start:source.index("\nlocal function render()", start)]
start = source.index("local function place(gui:")
body = source[start:source.index('\nscreen:GetPropertyChangedSignal("AbsoluteSize")', start)]
nav_source = (ROOT / "src/client/JobNavigation.luau").read_text()
start = nav_source.index("local function distanceText(")
nav_caption = nav_source[start:nav_source.index("\nfunction Navigation.start", start)]
start = nav_source.index("\tlocal short = false")
nav_body = nav_source[start:nav_source.index('\n\tchip:GetPropertyChangedSignal("AbsoluteSize")', start)]
header = r'''
local Layout=require("../src/shared/HudLayout")
local Theme=require("../src/shared/Theme")
local Strings=require("../src/shared/Strings")
local InputConfig=require("../src/shared/InputConfig")
local function gui()return{Visible=true,IsA=function()return true end,SetAttribute=function(self,key,value)self[key]=value end}end
local wallet,languageButton,homeButton,objective=gui(),gui(),gui(),gui()
local title,balance,objectiveTitle,objectiveHint=gui(),gui(),gui(),gui()
local objectiveLimit={}
local private,apps=gui(),gui()
local action,nav,reward=gui(),gui(),gui()
local disc,arrowScale,distance,destination=gui(),gui(),gui(),gui()
local chip=nav
function objective:FindFirstChild()return action end
local attrs={ShowHints=true};local status="Ready"
local player={GetAttribute=function()return status end}
local screen={AbsoluteSize={X=1449,Y=846},GetAttribute=function(_,k)return attrs[k]end,FindFirstChild=function(_,key)return if key=="DistrictReward" then reward else nav end}
local UIS={TouchEnabled=false}
local Vector2={zero={},new=function(x,y)return{X=x,Y=y}end}
local UDim2={new=function(xs,x,ys,y)return{X={Scale=xs,Offset=x},Y={Scale=ys,Offset=y}}end}
function UDim2.fromOffset(x,y)return UDim2.new(0,x,0,y)end
local language="en"
local function size(w,h)screen.AbsoluteSize={X=w,Y=h}end
'''
checks = r'''
resize();local oldHome=homeButton.Position
assert(reward.Fits and reward.Position.Y.Offset>=nav.Position.Y.Offset+nav.Size.Y.Offset)
size(625,230);resize()
assert(not reward.Fits and not reward.Visible,"Reward prompt covers compact objective")
assert(homeButton.Position~=oldHome and homeButton.Position.Y.Offset+homeButton.Size.Y.Offset<=230,"Shrinking below 240 kept stale Home geometry")
assert(not title.Visible and balance.Position.Y.Offset==8 and homeButton.Text==Strings.text(language,"home"),"Low HUD retained large captions")
assert(not private.Visible and apps.Position.Y.Offset==64 and apps.Size.Y.Offset==-144,"Low phone cannot show a full app row")
assert(objectiveTitle.Visible and not objectiveHint.Visible and action.Position.Y.Offset==48 and action.Size.Y.Offset>=44,"Compact HUD lost goal or action")
objectiveHint.Text="confirmed error";attrs.JobHintError=true;resize()
assert(not objectiveTitle.Visible and objectiveHint.Visible and objectiveHint.Position.Y.Offset==8 and objectiveHint.Size.Y.Offset==36,"Compact HUD hid its error")
assert(objectiveHint.Text=="confirmed error" and action.Visible,"Resize changed error text or removed the action")
attrs.JobHintError=false;attrs.ShowHints=false;resize()
assert(objectiveTitle.Visible and not objectiveHint.Visible,"Error expiry did not restore the goal")
for _,locale in {"en","ru"}do
 language=locale
 local function t(key)return Strings.text(locale,key)end
 assert(distanceText(t,false,13.4,"Ready",104)==(if locale=="en" then "№104 · 14 studs" else "№104 · 14 до цели"),"Narrow route lost delivery address or distance")
 assert(distanceText(t,false,nil,"Finding",104)=="№104" and distanceText(t,true,nil,"Ready",104)=="№104 · "..t("arrived"),"Narrow route lost address at arrival or during pathfinding")
 assert(distanceText(t,false,13.4,"Ready",nil)==string.format(t("routeDistance"),14),"Regular route distance changed")
 for _,s in {{280,224},{625,230},{625,359},{625,360},{1449,846},{625,230}}do
  size(s[1],s[2]);resize()
  assert(homeButton.Position.X.Offset+homeButton.Size.X.Offset<=s[1] and homeButton.Position.Y.Offset+homeButton.Size.Y.Offset<=s[2],"Home escaped after shrink/restore")
 end
end
size(1449,846);resize()
assert(title.Visible and balance.Position.Y.Offset==28 and private.Visible and apps.Position.Y.Offset==104 and apps.Size.Y.Offset==-184,"Growing window did not restore details")
assert(homeButton.Text==Strings.text(language,"home").." ["..InputConfig.phoneKey.."]","Desktop hotkey caption did not return")
attrs.ShowHints=true;attrs.JobHintError=true;resize()
assert(objectiveTitle.Visible and objectiveHint.Visible and objectiveHint.Position.Y.Offset==35 and objectiveHint.Size.Y.Offset==48,"Large HUD retained compact error placement")
attrs.JobHintError=false;UIS.TouchEnabled=true;size(374,608);resize()
assert(not title.Visible and homeButton.Text==Strings.text(language,"home") and action.Visible,"Touch layout regressed")
assert(reward.Fits and reward.Position.Y.Offset>nav.Position.Y.Offset+nav.Size.Y.Offset and reward.Position.Y.Offset+44<=608-56,"Reward clashes with portrait controls")
for _,locale in {"en","ru"}do
 language=locale
 for _,s in {{280,224},{320,224},{440,256},{568,262},{280,224},{374,608}}do
  size(s[1],s[2]);resize()
  chip.AbsoluteSize={Y=nav.Size.Y.Offset};resizeChip()
  local outer=objective.Size.X.Offset
  local hit=outer*action.Size.X.Scale+action.Size.X.Offset
  assert(action.Visible and hit>=44 and action.Size.Y.Offset>=44,"Touch action shrank below usable size")
  if s[1]<522 and s[1]>s[2] then
   assert(hit>=116 and action.Position.Y.Offset==0 and action.TextSize==13,"Narrow action did not occupy the top row")
   assert(objective.Position.Y.Offset+action.Size.Y.Offset<s[2]/3,"Primary control occupies thumbstick capture")
   assert(not reward.Fits and not reward.Visible,"Reward overlaps narrow touch controls")
   assert(balance.Position.Y.Offset==2 and balance.TextSize==14 and balance.Size.Y.Offset==-4,"Small wallet text does not fit")
   assert(nav.Size.Y.Offset==24 and disc.Size.Y.Offset==16 and arrowScale.Scale==0.4,"Compact arrow exceeds its strip")
   assert(not destination.Visible and distance.Visible and distance.TextSize==13,"Compact route lost the distance")
  else
   assert(action.TextSize==15 and balance.TextSize==24 and nav.Size.Y.Offset==64,"Normal touch geometry did not restore")
   assert(disc.Size.Y.Offset==48 and arrowScale.Scale==1 and destination.Visible and distance.TextSize==15,"Normal route did not restore")
  end
 end
end
UIS.TouchEnabled=false;status="Error";size(625,230);resize()
assert(not action.Visible and objectiveTitle.Visible,"Resize enabled gameplay under a profile error")
status="Ready";resize();assert(action.Visible,"Profile recovery did not restore the action")
'''
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools") as script:
    script.write(header + caption + "\n" + body + "\n" + nav_caption + "\n" + nav_body + checks)
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)
print("PASS HudResizeUI: actual resize/captions, low app rows, errors, EN/RU, shrink/restore, touch and profile guard")

#!/usr/bin/env python3
"""Execute real completion policy and guide actions, without a Roblox renderer."""
from pathlib import Path
import subprocess,tempfile
ROOT=Path(__file__).resolve().parents[1]
source=(ROOT/'src/client/FirstStepsController.luau').read_text()
a=source.index('\tlocal function observe(');b=source.index('\n\tlocal function hide',a);observe=source[a:b]
a=source.index('\tlocal function step(');b=source.index('\n\treturn {',a);step=source[a:b]
header='''
local lastStatus=nil
local pending,announced=false,false
local selected=nil
local shown=0
local panel={Visible=false}
local hints=true
local status="Ready"
local data={status="Done"}
local function progress()return data end
local hum={Health=100}
local char={FindFirstChildOfClass=function()return hum end}
local player={Character=char,GetAttribute=function()return status end}
local modal=false
local screen={Enabled=true,GetAttribute=function(_,key)return if key=="ModalOpen"then modal else hints end}
local function hide()panel.Visible=false;selected=nil end
local function show()shown+=1;panel.Visible=true;pending=false;announced=true end
'''
checks='''
observe("Done");step(false);assert(shown==0,"Completed profile auto-replayed guide on join")
lastStatus=nil;observe("Active");observe("Waiting");observe("Done")
step(true);assert(shown==0 and pending,"Build/paint mode interrupted by completion")
modal=true;step(false);assert(shown==0 and pending,"Another app was interrupted by completion")
modal=false;screen.Enabled=false;step(false);assert(shown==0 and pending,"Hidden HUD consumed completion")
screen.Enabled=true;hum.Health=0;step(false);assert(shown==0,"Dead avatar got a modal")
hum.Health=100;status="Loading";data=nil;step(false);assert(shown==0,"Unconfirmed profile got completion")
status="Ready";data={status="Done"};step(false);assert(shown==1 and not pending and announced,"Confirmed completion missing")
hide();observe("Done");step(false);assert(shown==1 and not panel.Visible,"Sync repeated completion")
lastStatus=nil;announced=false;observe("Active");observe("Done");hints=false;step(false)
assert(shown==1 and not pending and announced,"Hidden hints still forced guide")
hints=true;step(false);assert(shown==1,"Re-enabling hints replayed completion")
'''
a=source.index('\tlocal function selectedStep(');b=source.index('\n\tlocal render:',a);selection=source[a:b]
a=source.index('\tprimary.Activated:Connect(');b=source.index('\n\tback.Activated:',a);callback=source[a:b]
header2='''
local Guide=require("../src/shared/FirstSteps")
local selected=nil
local data=Guide.evaluate({completed=false,paid=false,ownsFurniture=false,phase="Offer"})
local function progress()return data end
local panel={Visible=true}
local clicked
local primary={Active=true,Activated={Connect=function(_,fn)clicked=fn end}}
local targets={}
local function dismiss()panel.Visible=false end
local rejected=nil
local function navigate(t)
 if t==rejected then return false end
 table.insert(targets,t);return true
end
'''
checks2='''
clicked();clicked();assert(#targets==1 and targets[1]=="Jobs","Guide duplicated/skipped first action")
panel.Visible=true;selected="buy";clicked();assert(targets[2]=="Shop" and data.completed==0,"Read-ahead changed completion")
panel.Visible=true;selected=nil;data=Guide.evaluate({completed=false,paid=true,ownsFurniture=true,phase="Completed"});clicked()
assert(targets[3]=="Furniture","Owned furniture did not lead to inventory")
panel.Visible=true;data=Guide.evaluate({completed=true,paid=true,ownsFurniture=true,phase="Completed"});clicked()
assert(targets[4]=="Room","Completed cycle did not lead to room plan")
panel.Visible=true;selected="paint";clicked();assert(targets[5]=="Current" and data.completed==7,"Replay reset guide")
panel.Visible=true;data=nil;clicked();assert(#targets==5,"Unavailable guide navigated")
'''
start=source.index('\t\tif choices then',source.index('list:ClearAllChildren()'))
choices=source[start:source.index('\n\t\telseif p then',start)]+'\nend'
style=source[source.index('\tlocal glyphs:'):source.index('\tlocal function progress')]
label=source[source.index('\tlocal function label('):source.index('\tlocal function button(')]
choice_test=header2+"""
local list={Visible=true}
local buttons,created={},{}
local unavailable,reviewing=false,false
local state=nil
local function render()end
local function button(parent,name,y)
 local b={Name=name,Parent=parent,Position={0,16,0,y},Size={1,-32,0,48}}
 b.Activated={Connect=function(_,fn)b.click=fn end}
 buttons[name]=b
 return b
end
local UDim2={new=function(...)return {...}end,fromOffset=function(x,y)return {0,x,0,y} end}
local UDim={new=function(...)return {...}end}
local Vector2={zero={0,0}}
local Color3={fromRGB=function(...)return {...}end}
local Enum={Font={GothamMedium="GothamMedium",GothamBold="GothamBold"},TextXAlignment={Left="Left"}}
local Instance={new=function(class)
 local object={ClassName=class}
 table.insert(created,object)
 return object
end}
local Strings=require("../src/shared/Strings")
local locale="en"
local function t(k)return Strings.text(locale,k) end
"""+label+style+"""
local function draw()
 local choices=data and data.status=="Done"
 local y=0
"""+choices+"""
 return y
end
assert(draw()==0 and not buttons.Workshop and not buttons.NewJob)
data={status="Done"}

local function child(parent,name)
 for _,c in created do
  if c.Parent==parent and (c.Name==name or c.ClassName==name) then return c end
 end
 error("Missing "..name)
end
local function xy(value,w,h)return value[1]*w+value[2],value[3]*h+value[4] end
local function bounds(node,parentW,parentH)
 local x,y=xy(node.Position,parentW,parentH)
 local w,h=xy(node.Size,parentW,parentH)
 assert(x>=0 and y>=0 and w>=1 and h>=1 and x+w<=parentW and y+h<=parentH,node.Name.." is out of bounds")
 return x,y,w,h
end
local function luminance(rgb)
 local function channel(v)
  v/=255
  return if v<.04045 then v/12.92 else ((v+.055)/1.055)^2.4
 end
 return .2126*channel(rgb[1])+.7152*channel(rgb[2])+.0722*channel(rgb[3])
end
local function contrast(a,b)
 a,b=luminance(a),luminance(b)
 return (math.max(a,b)+.05)/(math.min(a,b)+.05)
end
local specs={
 {"NewJob","guidePainting","guidePaintingChoice"},
 {"Workshop","guideWorkshop","guideWorkshopChoice"},
 {"Courier","guideCourier","guideCourierChoice"},
 {"Repair","guideRepair","guideRepairChoice"}
}
-- Independent first-activity copy contract; this bounds text, not engine glyph widths.
local firstCaptions={
 en={"Paint a new wall","Build and test\\na stool","Deliver by bike","Find the fault\\nand test the door"},
 ru={"Покрась\\nновую стену","Собери и проверь\\nтабурет","Вези посылку\\nна велосипеде","Найди поломку\\nи проверь дверь"},
}
for _,language in {"en","ru"} do
 locale=language
 assert(draw()==196 and #targets==0,"Decorating must not navigate/activate")
 assert(buttons.ReviewSteps.SelectionOrder==5)
 local signatures,colors={},{}
 for i,sp in specs do
  local b=buttons[sp[1]]
  local badge,title,caption=child(b,"ProfessionBadge"),child(b,"ProfessionTitle"),child(b,"ProfessionCaption")
  assert(b.Selectable and b.SelectionOrder==i)
  assert(title.Text==t(sp[2]) and caption.Text==t(sp[3]) and b.Text==title.Text.."\\n"..caption.Text)
  assert(caption.Text==firstCaptions[language][i],"Expected the actual first activity")
  local lines=string.split(caption.Text,"\\n")
  assert(#lines>=1 and #lines<=2,"Activity text uses more than two authored lines")
  for _,line in lines do
   local length=utf8.len(line)
   assert(length and length>0 and length<=17,"Activity line exceeds compact copy budget")
  end
  assert(b.TextTransparency==1 and title.TextWrapped and caption.TextWrapped and title.TextScaled)
  local constraint=child(title,"UITextSizeConstraint")
  assert(constraint.MinTextSize==12 and constraint.MaxTextSize==14 and caption.TextSize==12)
  assert(contrast(title.TextColor3,b.BackgroundColor3)>=4.5 and contrast(caption.TextColor3,b.BackgroundColor3)>=4.5)
  for _,node in {badge,title,caption} do assert(node.Active==false and node.Selectable==false) end
  local pieces={}
  for _,piece in created do
   if piece.Parent==badge and piece.ClassName=="Frame" then
    local x,y,w,h=bounds(piece,24,24)
    assert(piece.Active==false and piece.Selectable==false and contrast(piece.BackgroundColor3,badge.BackgroundColor3)>=4.5)
    table.insert(pieces,table.concat({x,y,w,h},":"))
   end
  end
  assert(#pieces>=4 and #pieces<=6,"Bounded number of glyph primitives")
  local signature,color=table.concat(pieces,"/"),table.concat(badge.BackgroundColor3,":")
  assert(not signatures[signature] and not colors[color],"Each activity has distinct shapes and colors")
  signatures[signature],colors[color]=true,true
  for _,viewport in {{320,568},{567,260},{1440,846}} do
   -- Uses GuidePanel's margins and maximum size. In short landscape, the
   -- scroll viewport fits one complete card; remaining rows stay in canvas.
   local panelW,panelH=math.min(560,viewport[1]-24),math.min(488,viewport[2]-24)
   local x,y,w,h=bounds(b,panelW,196)
   assert(w>=44 and h>=44 and panelH-170>=h)
   local bx,by,bw,bh=bounds(badge,w,h)
   local tx,ty,tw,th=bounds(title,w,h)
   local _,cy,cw,ch=bounds(caption,w,h)
   assert(cw>=116 and ch==28,"Caption lost the two-line area at minimum width")
   assert(bx+bw<tx and by+bh<cy and ty+th<cy and tw>=89)
   for j=i+1,#specs do
    local xx,yy,ww,hh=bounds(buttons[specs[j][1]],panelW,196)
    assert(x+w<=xx or xx+ww<=x or y+h<=yy or yy+hh<=y,"Choice touch targets overlap")
   end
   local _,reviewY=bounds(buttons.ReviewSteps,panelW,196)
   assert(y+h<reviewY)
  end
 end
end
list.Visible=false;buttons.Workshop.click();assert(#targets==0)
list.Visible=true;data=nil;buttons.Workshop.click();assert(#targets==0)
data={status="Done"};buttons.Workshop.click();buttons.Workshop.click();assert(#targets==1 and targets[1]=="Workshop")
panel.Visible=true;buttons.NewJob.click();assert(#targets==2 and targets[2]=="Jobs")
panel.Visible=true;rejected="Courier";buttons.Courier.click();assert(#targets==2 and panel.Visible and unavailable)
rejected=nil;buttons.Courier.click();assert(#targets==3 and targets[3]=="Courier")
panel.Visible=true;buttons.Repair.click();assert(#targets==4 and targets[4]=="Repair")
panel.Visible=true;buttons.Repair.Parent=nil;buttons.Repair.click();assert(#targets==4 and panel.Visible)
buttons.ReviewSteps.click();assert(reviewing and not unavailable and #targets==4,"Tutorial review triggered a route")
"""
build=(ROOT/'src/client/BuildController.luau').read_text()
a=build.index('\t\t\t\tif outcome == "Confirmed" then')
b=build.index('\n\t\t\t\tif outcome == "Rejected"',a)
confirmation="""
local function confirm(firstPlacement,onboarding,hints)
 local outcome,s="Confirmed",{onboarding=onboarding}
 local screen={GetAttribute=function(_,key)assert(key=="ShowHints");return hints end}
 local exitToInventory
 local function stop(toInventory)exitToInventory=toInventory end
 local function respond()
"""+build[a:b]+"""
 end
 respond()
 return exitToInventory
end
assert(confirm(true,"DONE",true)==false,"First placement did not make room for the guide")
assert(confirm(true,"DONE",false)==true,"Hidden hints unexpectedly closed the furniture inventory")
assert(confirm(false,"DONE",true)==true,"Repeat placements stopped returning to inventory")
assert(confirm(true,"PLACE",true)==true,"Unconfirmed onboarding interrupted the inventory")
"""
for name,body in [('completion',header+observe+step+checks),('actions',header2+selection+callback+checks2),('activity choices',choice_test),('placement transition',confirmation)]:
 with tempfile.NamedTemporaryFile('w',suffix='.luau',dir=ROOT/'.tools')as f:
  f.write(body);f.flush();subprocess.run([str(ROOT/'.tools/bin/luau'),f.name],cwd=ROOT,check=True)
 print('PASS FirstStepsUI:',name)

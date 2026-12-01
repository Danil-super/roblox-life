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
choice_test=header2+"""
local list={Visible=true}
local buttons={}
local review,unavailable=false,false
local reviewing=false
local state=nil
local function render()end
local function button(parent,name)
 local b={Parent=parent}
 b.Activated={Connect=function(_,fn)b.click=fn end}
 buttons[name]=b
 return b
end
local UDim2={new=function(...)return {...}end}
local Vector2={zero={0,0}}
local function t(k)return k end
local choices=data.status=="Done"
"""+choices+"""
assert(not buttons.Workshop and not buttons.NewJob)
data={status="Done"};choices=true
"""+choices+"""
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

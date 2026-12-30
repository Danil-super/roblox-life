#!/usr/bin/env python3
"""Run actual home-route callbacks, projections, status publishing and map drawing."""
from pathlib import Path
import subprocess
import tempfile
ROOT=Path(__file__).resolve().parents[1]
home=(ROOT/'src/client/HomeController.luau').read_text()
def run(name,body):
    with tempfile.NamedTemporaryFile('w',suffix='.luau',dir=ROOT/'.tools') as f:
        f.write(body);f.flush()
        subprocess.run([str(ROOT/'.tools/bin/luau'),f.name],cwd=ROOT,check=True)
    print('PASS HomeRouteUI:',name)
a=home.index('\thomeRouteButton.Activated:Connect(function()')
callback=home[a:home.index('\n\trouteButton.Activated',a)]
a=home.index('\t\ttravel = function(): Goals.Goal?')
projection=home[a:home.index('\n\t\trender = render,',a)]
a=home.index('\t\tlocal selected = routeTarget')
publish=home[a:home.index('\n\t\tlocal cue =',a)]
a=home.index('\t\thomeRouteButton.Text = t(')
caption=home[a:home.index('\n\t\tlocal errorText =',a)]
# Header keeps the real button in lexical scope before render, as in production.
header=r'''
local Goals=require("../src/shared/NavigationGoal")
local Strings=require("../src/shared/Strings")
local routeTarget=nil
local state={available=true,nearHome=false,nearShop=true,origin={64,0,128},homeName="Home_1"}
local lang="en";local function t(key)return Strings.text(lang,key)end
local attrs={};local screen={SetAttribute=function(_,key,value)attrs[key]=value end}
local player={GetAttribute=function()return "Ready"end}
local job={jobId="keep-job",workId="keep-work"}
local purchase,storing,build,profile=nil,nil,false,"Ready"
local function planBlocked()return purchase~=nil or storing~=nil or build or profile~="Ready"end
local hidden,rendered,clicked=0,0,nil
local homePanel={Visible=true}
local homeRouteButton={Activated={Connect=function(_,callback)clicked=callback end}}
local function hidePanels()hidden+=1 end
local function render()
 rendered+=1;local s=state
'''+publish+caption+r'''
end
local workspace={FindFirstChild=function()return nil end}
local api={
'''+projection+r'''
}
'''+callback
checks=r'''
for _,locale in {"en","ru"}do
 lang=locale;render();assert(homeRouteButton.Active and homeRouteButton.Text==t("walkHome"))
 clicked();assert(routeTarget=="Home"and not homePanel.Visible and hidden>=1)
 local goal=api.travel();assert(goal.kind=="Home"and goal.roomName=="Home_1"and attrs.TravelState=="Home:true:false")
 assert(homeRouteButton.Text==t("stopHomeRoute")and homeRouteButton.Active)
 state.nearHome=true;render();assert(attrs.TravelState=="Home:true:true"and api.travel().near)
 homePanel.Visible=true;clicked();assert(routeTarget==nil and api.travel()==nil)
 assert(not homeRouteButton.Active and homeRouteButton.Text==t("alreadyHome")and attrs.TravelState=="")
 clicked();assert(routeTarget==nil,"Already home invented a trip")
 state.nearHome=false
end
for _,reason in {"purchase","store","build","profile","snapshot","hidden","missing"}do
 routeTarget="Shop";homePanel.Visible=reason~="hidden"
 purchase=if reason=="purchase"then {requestId="immutable-buy"}else nil
 storing=if reason=="store"then {requestId="immutable-store"}else nil
 build=reason=="build";profile=if reason=="profile"then "Lost"else "Ready"
 state.available=reason~="snapshot";local snapshot=state;if reason=="missing"then state=nil end
 clicked();assert(routeTarget=="Shop","Blocked selection replaced route: "..reason)
 if purchase then assert(purchase.requestId=="immutable-buy")end
 if storing then assert(storing.requestId=="immutable-store")end
 state=snapshot
end
purchase=nil;storing=nil;build=false;profile="Ready";state.available=true;homePanel.Visible=true
clicked();assert(routeTarget=="Home","Home did not replace Shop")
api.stopRoute();assert(routeTarget==nil and attrs.TravelState=="","Explicit stop retained stale HUD")
assert(job.jobId=="keep-job"and job.workId=="keep-work","Local route changed active work")
'''
run('home callbacks, projection, guards, pending IDs, stop and captions EN/RU',header+checks)
# Execute the existing map renderer rather than asserting source substrings.
s=(ROOT/'src/client/MapController.luau').read_text();a=s.index('\tlocal function draw(): ()');b=s.index('\n\tlocal function resize',a)
run('home marker once, map legend/arrival/availability and immutable route pool',r'''
local Math=require("../src/shared/MapMath")
local status="Ready";local Players={LocalPlayer={GetAttribute=function()return status end}}
local UDim2={fromOffset=function(x,y)return{x=x,y=y}end,new=function(...)return{...}end}
local function t(key)return key end
local state,home,root=nil,nil,nil
local width,height=400,150;local routePoints={};local routeIndex=1
local house={BackgroundColor3="blue"};local playerDot={BackgroundColor3="gold"};local outline={};local homeLegendOutline={}
local target,road={},{ };local lines={};for i=1,128 do lines[i]={}end
local follow,heading,back={},{},{};local youLabel,homeLabel,clientLabel={},{},{}
local clientIcon,hint={},{}
'''+s[a:b]+r'''
home={X=64,Z=128};state={kind="Home",available=true,near=true,destination={64,3,128},areaKey="home"}
draw();assert(house.Visible and not target.Visible and not clientIcon.Visible and not clientLabel.Visible,"Duplicate home target")
assert(outline.Color=="gold"and homeLegendOutline.Color=="gold"and homeLabel.Text=="mapHomeGoal","Map did not identify selected house")
assert(hint.Text=="arrived"and follow.Active)
state.available=false;draw();assert(hint.Text=="mapUnavailable"and not follow.Active)
state.available=true;status="Lost";draw();assert(hint.Text=="mapUnavailable"and not follow.Active)
status="Ready";state.kind="Shop";draw();assert(target.Visible and clientIcon.Visible and clientLabel.Text=="mapShop"and outline.Color=="blue")
state.kind="Workshop";state.areaKey="workshopDesk";draw();assert(target.Visible and clientLabel.Visible and clientLabel.Text=="workshopDesk")
state=nil;draw();assert(house.Visible and not target.Visible and homeLabel.Text=="home"and hint.Text=="mapNoJob")
assert(#lines==128,"Route renderer changed object pool")
''')

# Exercise the same room lookup, approach and server-step transition as the HUD.
start = home.index('\tlocal function ownedRoom(')
resolver = home[start:home.index('\n\tlocal function render()', start)]
run('assembly desk ownership, arrival and route retirement', r'''
local routeTarget, workshopStep, workshopGoal
local distance, owner, step = 9, 7, 0
local Vector3 = {new = function(x,y,z) return {X=x,Y=y,Z=z} end}
local root = {IsA=function(_,kind) return kind=="BasePart" end,
 Position=setmetatable({}, {__sub=function() return {Magnitude=distance} end})}
local player = {UserId=7, Character={FindFirstChild=function() return root end}}
local desk = {IsA=root.IsA,CFrame={PointToWorldSpace=function(_,p) return p end}}
local workAction
local bench = {GetAttribute=function(_,k) return if k=="Step" then step else workAction end}
local phase="Offer"
local post={FindFirstChild=function(_,k)return if k=="Plate" then desk else nil end}
local across=false
local station={GetAttribute=function(_,k)return if k=="AcrossStreet" then across else phase end,FindFirstChild=function(_,k)return if k=="Pickup" or k=="Recipient" then post elseif k=="CargoBike" then {FindFirstChild=function()return desk end} elseif k=="WorkPoint" then desk else nil end}
local room = {GetAttribute=function() return owner end,FindFirstChild=function(_,name)
 if name=="Courier" or name=="RepairDoor" then return station end
 return if name=="Desk" then desk elseif name=="StoolBench" then bench else nil end}
local homes = {FindFirstChild=function(_,name) return if name=="Home_7" then room else nil end}
local workspace = {FindFirstChild=function() return homes end}
local s = {homeName="Home_7",available=true,nearHome=true}
''' + (ROOT/'src/client/DistrictSites.luau').read_text().split('return Sites\n')[0] + resolver + r'''
routeTarget="Workshop";updateWorkshop(s)
assert(workshopGoal.kind=="Workshop" and not workshopGoal.near and workshopStep==0)
distance=3;updateWorkshop(s);assert(workshopGoal.near and step==0)
s.nearHome=false;updateWorkshop(s);assert(not workshopGoal.near)
step=1;workAction="kitUnpack";updateWorkshop(s);assert(workshopGoal.actionKey=="kitUnpack" and workshopStep==1)
step=2;workAction="kitPlan";updateWorkshop(s);assert(workshopGoal.actionKey=="kitPlan")
step=17;workAction=nil;updateWorkshop(s);assert(not routeTarget and not workshopGoal)
for _,reason in {"other owner","missing bench","unknown home","unavailable"} do
 routeTarget,workshopStep="Workshop",nil
 owner=if reason=="other owner" then 8 else 7
 step=if reason=="missing bench" then nil else 0
 s.homeName=if reason=="unknown home" then "" else "Home_7"
 s.available=reason~="unavailable"
 updateWorkshop(s);assert(not workshopGoal and not routeTarget,reason)
end
owner=7;s.homeName="Home_7";s.available=true;s.nearHome=false;distance=2
for _,kind in {"Courier","Repair"} do
 routeTarget,workshopStep,phase=kind,nil,"Offer"
 updateWorkshop(s);assert(workshopGoal.kind==kind and workshopGoal.near and workshopStep=="Offer")
 if kind=="Courier" then
  for _,st in {"Pickup","Carry","Mount","Ride","Unload","Mount","Ride","Unload","Handover"} do
   phase=st;updateWorkshop(s);assert(workshopGoal and workshopStep==st and workshopGoal.near==(st~="Ride"),st)
  end
  phase="Paid"
 else
  for _,st in {"Inspect","Diagnose","Parts","Align","Open","Close","Diagnose","Parts","Align","Open","Close","Submit"} do
   phase=st;updateWorkshop(s);assert(workshopGoal and workshopStep==st and workshopGoal.actionKey==Sites.workAction(room,kind,st))
  end
  phase="Paid"
 end
 updateWorkshop(s);assert(not routeTarget and not workshopGoal)
end
routeTarget,phase="Courier","Ride";across=nil
updateWorkshop(s);assert(not workshopGoal and not routeTarget,"A partially replicated destination must not direct to the near post")
across=false;routeTarget="Courier";updateWorkshop(s)
assert(workshopGoal and workshopGoal.kind=="Courier" and not workshopGoal.near,"Known destination did not restore the normal route")
routeTarget="Shop";updateWorkshop(s);assert(routeTarget=="Shop" and not workshopGoal)
''')

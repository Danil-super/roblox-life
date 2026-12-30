#!/usr/bin/env python3
"""Actual closed R3a server plus independent simulated client replica/UI/path callbacks.

No native replication, stock prompt rendering, phone, physical pathfinding or persistent write.
"""
from pathlib import Path
import tempfile, subprocess

ROOT=Path(__file__).resolve().parents[1]
# Use actual R3a service/World/scene and the exact existing fixture construction,
# not a second hand-written server access model.
base=(ROOT/"tests/OwnWorkshopAccess.test.py").read_text()
exec(base[:base.index("source=prefix+portal+scenery+world+shape+scene+cargo+door+locker+lamp+bell+service+tests")])
initial=tests[:tests.index("-- Actual ownership denied paths")]
def body(path, marker, name, imports=""):
    return "\nlocal "+name+"=(function()\n"+imports+"\n"+fragment(path,marker)+"\nend)()\n"
client=r'''
local clientWorkspace=Instance.new("Folder");clientWorkspace.Name="ClientWorkspace"
local clientHomes=Instance.new("Folder");clientHomes.Name="Homes";clientHomes.Parent=clientWorkspace
local clientCells=Instance.new("Folder");clientCells.Name="OwnWorkshops";clientCells.Parent=clientWorkspace
local clientPlayer={UserId=first.UserId,CharacterAdded=sig(),attrs={ProfileStatus="Ready",OnboardingStep="DONE",HomePosition=first.home.spawn.Position}}
local clientSignals={}
function clientPlayer:GetAttribute(k)return self.attrs[k]end
function clientPlayer:GetAttributeChangedSignal(k)
 if not clientSignals[k] then clientSignals[k]=sig() end;return clientSignals[k]
end
function clientPlayer:SetAttribute(k,v)self.attrs[k]=v;self:GetAttributeChangedSignal(k):Fire()end
local heartbeat,promptShown=sig(),sig()
local ClientPlayers={LocalPlayer=clientPlayer}
local clientGame={GetService=function(_,key)
 if key=="Players" then return ClientPlayers elseif key=="ProximityPromptService" then return {PromptShown=promptShown}
 elseif key=="RunService" then return {Heartbeat=heartbeat} end;error(key)
end}
local function replica(class)
 local o=Instance.new(class)
 local attrs,props={},{}
 function o:GetAttributeChangedSignal(k)if not attrs[k]then attrs[k]=sig()end;return attrs[k]end
 function o:GetPropertyChangedSignal(k)if not props[k]then props[k]=sig()end;return props[k]end
 local oldSet=o.SetAttribute
 function o:SetAttribute(k,v)local old=self:GetAttribute(k);oldSet(self,k,v);if old~=v then self:GetAttributeChangedSignal(k):Fire()end end
 o.AncestryChanged=sig();o.Activated=sig()
 local mt=getmetatable(o);local oldIndex,oldNew=mt.__index,mt.__newindex
 mt.__index=function(self,k)if k=="Enabled"then return rawget(self,"localEnabled")end;return oldIndex(self,k)end
 mt.__newindex=function(self,k,v)
  if k=="Enabled"then local old=rawget(self,"localEnabled");rawset(self,"localEnabled",v);if old~=v then self:GetPropertyChangedSignal(k):Fire()end
  elseif k=="Parent"then oldNew(self,k,v);self.AncestryChanged:Fire()
  else oldNew(self,k,v)end
 end
 return o
end
local copyProps={"CFrame","Size","Anchored","CanCollide","CanQuery","CanTouch","Transparency","Health","Sit","SeatPart","HoldDuration","MaxActivationDistance","RequiresLineOfSight","AutoLocalize","ActionText","ObjectText","Enabled","BackgroundColor3","BackgroundTransparency","ZIndex","Position","Font","TextColor3"}
local function copy(from,parent)
 local o=replica(from.class);o.Name=from.Name
 for _,p in copyProps do if from[p]~=nil then o[p]=from[p] end end
 for k,v in from.attrs do o:SetAttribute(k,v)end
 o.Parent=parent
 for _,child in from:GetChildren() do copy(child,o)end
 return o
end
local home1=copy(first.home.model,clientHomes);local home2=copy(second.home.model,clientHomes)
local gate1=home1:FindFirstChild("OwnWorkshopGate");local gate2=home2:FindFirstChild("OwnWorkshopGate")
local p1=gate1:FindFirstChild("Entry"):FindFirstChild("OwnWorkshopEntry")
local p2=gate2:FindFirstChild("Entry"):FindFirstChild("OwnWorkshopEntry")
p1.HoldDuration=0.3499999940395355
clientPlayer.Character=copy(first.Character,clientWorkspace)
local function root()return clientPlayer.Character:FindFirstChild("HumanoidRootPart")end
local function hum()return clientPlayer.Character:FindFirstChildOfClass("Humanoid")end
local screen=replica("ScreenGui");screen.Enabled=true
local function clientTick()now+=0.1;heartbeat:Fire(0.1)end
'''
ray=prefix[prefix.index("function workspace:Raycast"):prefix.index("local clearanceHook")]
client+="\ndo local workspace=clientWorkspace\n"+ray+"\nend\n"
client+=body("src/client/OwnWorkshopObservation.luau","local Observation = {}","ClientObservation","local workspace,Access,Portal=clientWorkspace,AccessGeometry,PortalGeometry")
client+=body("src/client/OwnWorkshopPrompts.luau","local Controller = {}","ClientPrompts","local game,Observation=clientGame,ClientObservation")
client+=body("src/client/OwnWorkshopRoute.luau","local Route = {}","ClientRoute",'local Access,Portal,Observation=AccessGeometry,PortalGeometry,ClientObservation\nlocal Goals=require("../src/shared/NavigationGoal")')
client+=r'''
local Goals=require("../src/shared/NavigationGoal")
local locale="en"
local function language()return locale end
assert(ClientPrompts.start(screen,language,false)==nil and heartbeat:Count()==0 and promptShown:Count()==0,"Disabled tracker allocated listeners")
local controller=assert(ClientPrompts.start(screen,language,true),"Synthetic client refused")
assert(ClientPrompts.start(screen,language,true)==nil,"Repeated tracker duplicated listeners")
assert(p1.Enabled and not p2.Enabled and entry(first).Enabled and entry(second).Enabled,"Client visibility not isolated/owner-only")
assert(p1.ActionText==Strings.text("en","ownWorkshopEnter"),"Unlocalized entry")
locale="ru";controller.render();assert(p1.ActionText==Strings.text("ru","ownWorkshopEnter"),"Language update missing")
screen:SetAttribute("ModalOpen",true);assert(not p1.Enabled,"Modal did not hide entry")
first.status="Saving";profiles.changed:Fire(first)
local closed=entry(first):GetAttribute("AccessStamp")
assert(closed~=nil and gate(first):GetAttribute("AccessStamp")==closed and not entry(first).Enabled,"Server close stamp missing")
-- Deliberately separate each replication event and local Enabled.
p1:SetAttribute("AccessStamp",closed);p1.Enabled=true
screen:SetAttribute("ModalOpen",false);assert(not p1.Enabled,"Modal restore blindly enabled closed server prompt")
gate1:SetAttribute("AccessStamp",closed)
first.status="Ready";profiles.changed:Fire(first)
local opened=entry(first):GetAttribute("AccessStamp")
assert(opened~=closed and gate(first):GetAttribute("AccessStamp")==opened,"Server Open stamp missing")
p1:SetAttribute("AccessStamp",opened);p1.Enabled=true;assert(not p1.Enabled,"Mixed server stamp enabled")
gate1:SetAttribute("AccessStamp",opened);assert(p1.Enabled,"Coherent server stamp failed to recover")
local duplicate=replica("Folder");duplicate.Name="Renovation";duplicate:SetAttribute("Phase","Carry");duplicate.Parent=home1
clientTick();assert(not p1.Enabled,"Duplicate optional carry treated as absent")
duplicate:Destroy();clientTick();assert(p1.Enabled,"Duplicate removal not recoverable")
hum().Sit=true;clientTick();assert(not p1.Enabled,"Seat allowed entry")
hum().Sit=false;root().links={home2};clientTick();assert(not p1.Enabled,"Foreign connected part allowed entry")
root().links=nil;root().unknownLinks=true;clientTick();assert(not p1.Enabled,"Unknown links allowed entry")
root().unknownLinks=false;home1:FindFirstChild("Courier"):SetAttribute("Phase","Loaded");clientTick();assert(not p1.Enabled,"Loaded courier allowed entry")
home1:FindFirstChild("Courier"):SetAttribute("Phase","Offer");root().CFrame=CFrame.new(vec(11.5,3,18));clientTick();assert(not p1.Enabled,"Old overlap allowed entry")
root().CFrame=CFrame.new(vec(14,3,18.5));clientTick();assert(p1.Enabled,"Valid approach failed")
screen:SetAttribute("VisitingOwnerId",second.UserId);assert(not p1.Enabled,"Guest shortcut allowed access")
screen:SetAttribute("VisitingOwnerId",nil);assert(p1.Enabled,"Own entry blocked after visiting")
-- Real server hold/pivot, separate client replica set after server.
hold(entry(first),first);local cellServer=assert(cell(first),"Server actual cell not admitted")
local cellClient=copy(cellServer,clientCells)
local ep=cellClient:FindFirstChild("WorkshopMarkers"):FindFirstChild("Exit"):FindFirstChild("OwnWorkshopExit")
assert(cellServer:GetAttribute("AccessStamp")==exit(first):GetAttribute("AccessStamp") and exit(first).Enabled,"Admitted exact exit stamp missing")
p1:SetAttribute("AccessStamp",entry(first):GetAttribute("AccessStamp"));gate1:SetAttribute("AccessStamp",gate(first):GetAttribute("AccessStamp"))
root().CFrame=CFrame.new(first.root.Position);clientTick();assert(ep.Enabled and not p1.Enabled,"Current owned actual exit missing")
first.status="Saving";profiles.changed:Fire(first);clientPlayer:SetAttribute("ProfileStatus","Saving")
assert(exit(first).Enabled and ep.Enabled and controller.read().exitSafe,"Saving grace hid exact physical exit")
local original=Goals.home(true,{available=true,nearHome=true,homeName="Home_101",origin={0,0,0}})
local originalTarget=home1:FindFirstChild("HomeSpawn")
local route=ClientRoute.start(controller.read,function()return original,originalTarget end)
local saving=route.project(controller.read(),original,originalTarget)
assert(saving.mode=="WorkshopLocal" and saving.goal==nil and saving.exitHint,"Saving permitted work route")
first.status="Ready";profiles.changed:Fire(first);clientPlayer:SetAttribute("ProfileStatus","Ready")
local nearView=route.project(controller.read(),original,originalTarget)
assert(nearView.mode=="WorkshopLocal" and nearView.goal.near and nearView.target==ep.Parent and nearView.goal.kind==original.kind and original.near and original.destination[3]==0,"Actual exit-only immutable near projection failed")
assert(ClientRoute.terminalDisposition(nearView)=="WorkshopMapOnly","Original near terminal action not gated")
-- Old view retained, no fresh projector call.
root().CFrame=CFrame.new(vec(0,3,635));assert(not nearView.current() and ClientRoute.terminalDisposition(nearView)=="Disabled","Old near view survived movement")
clientTick()
local current=route.project(controller.read(),original,originalTarget)
assert(current.mode=="WorkshopLocal" and current.goal and not current.goal.near and current.goal.destination[3]==649.5,"Far interior approach projection")
local function unknownAt(x,y,z)
 root().CFrame=CFrame.new(vec(x,y,z))
 local v=route.project(controller.read(),original,originalTarget)
 assert(v.mode=="WorkshopUnknown" and not v.goal and not v.root and ClientRoute.terminalDisposition(v)=="Disabled","Off-map root restored city")
end
for _,p in {{24,3,640},{0,-5,640},{0,14,640},{0,3,570},{-57,3,100}}do unknownAt(p[1],p[2],p[3])end
root().CFrame=CFrame.new(vec(0,3,635));clientTick()
local v=route.project(controller.read(),original,originalTarget)
local leaf=cellClient:FindFirstChild("OpaqueLeaf");leaf.CanCollide=false
assert(not v.current() and route.project(controller.read(),original,originalTarget).mode=="WorkshopUnknown","Old leaf metadata remained usable")
leaf.CanCollide=true
cellClient:SetAttribute("AdmittedOwnerId",second.UserId)
assert(route.project(controller.read(),original,originalTarget).mode=="WorkshopUnknown" and not v.current(),"Foreign member became own")
clientTick();assert(not ep.Enabled,"Foreign member retained exit prompt")
cellClient:SetAttribute("AdmittedOwnerId",first.UserId);clientTick()
local noGoal=route.project(controller.read(),nil,nil)
assert(noGoal.mode=="WorkshopLocal" and noGoal.goal==nil and ClientRoute.terminalDisposition(noGoal)=="Disabled","No original route invented a goal")
print("PASS R3b: actual server/client isolated stamps/float/owner/modal/transport, Saving, exact route and wing quarantine")
'''
client+=r'''
-- Simulated native widget and engine path APIs; actual map/navigation source
-- below creates and manipulates widgets, not an extracted fake map result.
local UDim={new=function(s,o)return{Scale=s,Offset=o}end}
local V2={new=function(x,y)return{X=x,Y=y}end}
local U2={fromOffset=function(x,y)return{X={Scale=0,Offset=x},Y={Scale=0,Offset=y}}end,
 fromScale=function(x,y)return{X={Scale=x,Offset=0},Y={Scale=y,Offset=0}}end,
 new=function(xs,xo,ys,yo)return{X={Scale=xs,Offset=xo},Y={Scale=ys,Offset=yo}}end}
local function gui(class)
 local o=replica(class);o.AbsoluteSize=V2.new(256,200);o.Enabled=true
 function o:Clone()
  local n=gui(self.class);n.Name=self.Name;n.BackgroundColor3=self.BackgroundColor3
  for _,c in self:GetChildren()do local d=c:Clone();d.Parent=n end
  return n
 end
 return o
end
local GuiInstance={new=gui}
Enum.Font.GothamBold="Bold";Enum.TextXAlignment={Left="Left"};Enum.PathStatus={Success=1};Enum.PathWaypointAction={Walk=1}
local jobs=gui("Frame");jobs.Name="Objective";jobs.Parent=screen
local phone=gui("Frame");phone.Parent=screen
local pathQueue,pathObjects={},{}
local pathCase="good"
local PathTask={spawn=function(fn)table.insert(pathQueue,coroutine.create(fn))end}
local function pathTick()
 local c=table.remove(pathQueue,1);assert(c,"No queued path")
 local ok,err=coroutine.resume(c);assert(ok,tostring(err))
 if coroutine.status(c)~="dead" then table.insert(pathQueue,c)end
end
local PathService={CreatePath=function(_,config)
 local p={Status=1,Blocked=sig(),destroyed=false}
 function p:ComputeAsync(a,b)
  coroutine.yield()
  local middle=vec(a.X,0,(a.Z+b.Z)/2)
  local start=vec(a.X,0,a.Z);local finish=vec(b.X,0,b.Z)
  if pathCase=="start" then start=vec(a.X+2.01,0,a.Z)
  elseif pathCase=="end" then finish=vec(b.X+2.01,0,b.Z)
  elseif pathCase=="single" then self.raw={{Position=middle,Action=1}};return
  elseif pathCase=="jump" then self.raw={{Position=start,Action=1},{Position=middle,Action=2},{Position=finish,Action=1}};return
  elseif pathCase=="gap" then self.raw={{Position=start,Action=1},{Position=finish,Action=1}};return
  elseif pathCase=="outside" then middle=vec(24,0,middle.Z)end
  self.raw={{Position=start,Action=1},{Position=middle,Action=1},{Position=finish,Action=1}}
 end
 function p:GetWaypoints()return self.raw end
 function p:Destroy()self.destroyed=true end
 table.insert(pathObjects,p);return p
end}
'''
client+=body("src/client/WalkingRoute.luau","local Route = {}","WalkingRoute",'local Service,task,workspace=PathService,PathTask,clientWorkspace\nlocal Progress=require("../src/shared/PathProgress")\nlocal Geometry=PortalGeometry')
client+=body("src/client/JobNavigation.luau","local Navigation = {}","Navigation",'local Instance,Vector2,UDim2,workspace=GuiInstance,V2,U2,clientWorkspace\nlocal RouteMath=require("../src/shared/RouteMath")\nlocal game=clientGame')
client+=body("src/client/MapController.luau","local Controller = {}","MapController",'local Instance,Vector2,UDim2,Players=GuiInstance,V2,U2,ClientPlayers\nlocal Math=require("../src/shared/MapMath")')
# Actual terminal travel branch from current JobController, preserved unmodified.
job=fragment("src/client/JobController.luau","\t\tlocal travel = travelGoal()","\n\t\tlocal s = state")
client+=r'''
local terminalCalls,mapCalls=0,0
local function actualTerminal()
 local player=clientPlayer
 local function travelGoal()return original end
 local function stopTravel()terminalCalls+=1 end
 local function homeAction(_)terminalCalls+=1 end
 local map={show=function()mapCalls+=1 end}
'''+job+r'''
end
local function activate(v)
 local action=ClientRoute.terminalDisposition(v)
 if action=="DistrictPass"then actualTerminal() elseif action=="WorkshopMapOnly"then mapCalls+=1 end
end
local nav=Navigation.start(screen,function()error("Synthetic route must not dispatch actual terminal")end)
local map=MapController.start(screen,phone,language)
local panel=screen:FindFirstChild("MapPanel");local mbody=panel:FindFirstChild("Body")
local board=mbody:FindFirstChild("Block")
local line=board:FindFirstChild("Route1");local road=board:FindFirstChild("Road");local target=board:FindFirstChild("Client")
local follow=panel:FindFirstChild("Follow")
local function t(k)return Strings.text(locale,k)end
local function draw(v)
 nav.update(v.goal,v.target,v.root,true,t,v)
 local points,index,status=nav.route()
 map.update(v.root,vec(0,0,0),v.goal,points,index,v,status)
end
local function fresh()return route.project(controller.read(),original,originalTarget)end
local function clearPath()
 nav.update(nil,nil,nil,false,t,nil)
end
local function nextTime()now+=4;clientTick()end
map.show()
root().CFrame=CFrame.new(vec(0,3,635));clientTick()
v=fresh();activate(v);assert(mapCalls==1 and terminalCalls==0,"Local stale near invoked terminal callback")
draw(v);pathTick();pathTick();draw(fresh())
assert(line.Visible and target.Visible and follow.Active and not road.Visible and not board:FindFirstChild("Home").Visible,"Actual local path/map missing or district drawn")
local Math=require("../src/shared/MapMath")
local layout=Math.workshopLayout(256,200)
local tx,ty=Math.workshopPixel(-1.9,11.15,layout.width,layout.height)
assert(math.abs(target.Position.X.Offset-tx)<0.001 and math.abs(target.Position.Y.Offset-ty)<0.001,"Exit icon at approach rather than actual marker")
for _,size in {{280,224},{320,224},{625,230},{280,608},{374,608},{1280,720}}do
 local pw,ph=math.min(480,size[1]-24),math.min(388,size[2]-24)
 panel.AbsoluteSize=V2.new(pw,ph);mbody.AbsoluteSize=V2.new(pw,ph-90)
 mbody:GetPropertyChangedSignal("AbsoluteSize"):Fire()
 local compact=Math.workshopLayout(pw,ph)
 local x1,y1=Math.workshopPixel(-16,-12,compact.width,compact.height)
 local x2,y2=Math.workshopPixel(16,12,compact.width,compact.height)
 assert(math.abs((x2-x1)/32-(y1-y2)/24)<0.001 and x1>=10 and x2<=compact.width-10 and y2>=10 and y1<=compact.height-10,"Local equal scale or clipping")
 assert(34+compact.hintY+28<=ph-56 and pw/2-24>=44,"Workshop compact hint/button collision")
 assert(follow.Size.Y.Offset==44 and board.Size.Y.Offset==compact.height and target.Visible,"Actual local layout not updated")
end
panel.AbsoluteSize=V2.new(256,200);mbody.AbsoluteSize=V2.new(256,110);mbody:GetPropertyChangedSignal("AbsoluteSize"):Fire()

local stale=fresh()
home1:FindFirstChild("Moving"):SetAttribute("Phase","Carry")
assert(not stale.current(),"Cached exact phase Carry remained available")
follow.Activated:Fire()
assert(map.isVisible() and not follow.Active and not target.Visible and not line.Visible,"Stale Follow acted before phase redraw")
draw(stale);assert(not screen:FindFirstChild("WorkWallMarker").Enabled,"Stale near/path survived phase Carry")
home1:FindFirstChild("Moving"):SetAttribute("Phase","Offer");clientTick();clearPath();nextTime()
draw(fresh());pathTick();pathTick();draw(fresh());assert(line.Visible,"Path did not recover from fresh safe phase")
stale=fresh()
local savedPoints,savedIndex,savedStatus=nav.route()
map.hide();cellClient:SetAttribute("AccessStamp","v1:Exit:1:99:Closed")
map.update(stale.root,vec(0,0,0),stale.goal,savedPoints,savedIndex,stale,savedStatus)
cellClient:SetAttribute("AccessStamp",ep:GetAttribute("AccessStamp"));map.show()
assert(not target.Visible and not line.Visible and not follow.Active,"Hidden stale same-mode update resurrected after Open")
clientTick();draw(fresh());assert(line.Visible,"Fresh map update did not recover")
root().CFrame=CFrame.new(vec(10,3,635));map.render()
assert(not line.Visible and not target.Visible and not follow.Active,"Retained local map drew unverified drift connector")
root().CFrame=CFrame.new(vec(0,3,635));map.render()
assert(not line.Visible and not target.Visible and not follow.Active,"Cleared local path resurrected without new update")
clientTick();clearPath();nextTime();draw(fresh());pathTick();pathTick();draw(fresh())
-- Retest exact stamp invalidation after valid fresh render.
stale=fresh()
cellClient:SetAttribute("AccessStamp","v1:Exit:1:99:Closed")
map.render();assert(not line.Visible and not target.Visible and not follow.Active and not road.Visible,"Old actual map render resurrected stale stamp")
cellClient:SetAttribute("AccessStamp",ep:GetAttribute("AccessStamp"));map.render();assert(not target.Visible and not follow.Active and not line.Visible,"Old local map resurfaced after stamp restored")
cellClient:SetAttribute("AccessStamp","v1:Exit:1:99:Closed")
draw(stale);assert(not screen:FindFirstChild("WorkWallMarker").Enabled and #nav.route()==0,"Old cached route resurrected")
cellClient:SetAttribute("AccessStamp",ep:GetAttribute("AccessStamp"));clientTick()
clearPath()
for _,failure in {"start","end","single","gap","jump","outside"}do
 pathCase=failure;nextTime();draw(fresh());pathTick();pathTick();draw(fresh())
 assert(not line.Visible and not target.Visible and not follow.Active and #nav.route()==0,"Invalid actual local path adopted: "..failure)
 clearPath()
end
pathCase="good";nextTime();draw(fresh());pathTick()
-- Change real client member after asynchronous compute has started, no draw.
cellClient:SetAttribute("AdmittedOwnerId",second.UserId)
pathTick();assert(#nav.route()==0,"Old async result installed after membership invalidated")
cellClient:SetAttribute("AdmittedOwnerId",first.UserId);clientTick();clearPath()
nextTime();draw(fresh());pathTick();root().CFrame=CFrame.new(vec(10,3,635));pathTick()
assert(#nav.route()==0,"Stale async result survived drift")
root().CFrame=CFrame.new(vec(0,3,649.5));clientTick();local oldNear=fresh();draw(oldNear)
assert(target.Visible and follow.Active and screen:FindFirstChild("WorkWallMarker").Enabled,"Actual near marker absent")
controller.stop();assert(not ep.Enabled and heartbeat:Count()==0 and promptShown:Count()==0 and not controller.read().live and not controller.snapshot().live,"Stop leaked observation/listeners")
map.render();draw(oldNear);assert(not target.Visible and not follow.Active and not screen:FindFirstChild("WorkWallMarker").Enabled,"Old near rendering survived stopped tracker")
-- Actual native server exit, genuine current replica city-side root.
local serverExit=exit(first);local oldServerStamp=serverExit:GetAttribute("AccessStamp")
hold(serverExit,first);assert(not cell(first) and serverExit:GetAttribute("AccessStamp")~=oldServerStamp and not serverExit.Enabled,"Server actual exit/close stamp failed")
root().CFrame=CFrame.new(first.root.Position)
local restarted=assert(ClientPrompts.start(screen,language,true),"Closed restart failed")
local district=ClientRoute.start(restarted.read,function()return original,originalTarget end)
local dv=district.project(restarted.read(),original,originalTarget)
assert(dv.mode=="District" and dv.goal==original and dv.target==originalTarget,"Actual city return did not preserve original resolver")
activate(dv);assert(terminalCalls==1,"Actual existing terminal callback did not resume")
draw(dv);assert(road.Visible and board:FindFirstChild("Home").Visible,"Ordinary map not restored")
local extraModels={}
for i=1,15 do local m=replica("Model");m.Name="Home_"..(800+i);m.Parent=clientHomes;table.insert(extraModels,m)end
clientTick()
local crowded=district.project(restarted.read(),original,originalTarget)
assert(crowded.mode=="District" and crowded.goal==original and not restarted.read().entry,"Crowded replica erased ordinary district")
root().CFrame=CFrame.new(vec(24,3,640));map.render()
assert(not road.Visible and not board:FindFirstChild("Home").Visible and not target.Visible and not follow.Active and mbody.Position.Y.Offset==34,"Retained district view drew city or clipped unknown layout after wing move")
draw(dv);assert(not road.Visible and not screen:FindFirstChild("WorkWallMarker").Enabled and ClientRoute.terminalDisposition(dv)=="Disabled","Old district view dispatched wing guidance")
local terminalBefore=terminalCalls;activate(dv);assert(terminalCalls==terminalBefore,"Stale district terminal dispatched")
for _,m in extraModels do m:Destroy()end
restarted.stop();stop();tick(10)
assert(writes==0,"Presentation changed persistent state")
print("PASS R3b: actual navigation/async/local map marker, stale near/stop, real exit and original callback")
'''
source=prefix+portal+scenery+world+shape+scene+cargo+door+locker+lamp+bell+service+initial+client
with tempfile.NamedTemporaryFile("w",suffix=".luau",dir=ROOT/".tools",encoding="utf-8") as f:
    f.write(source);f.flush()
    subprocess.run([str(ROOT/".tools/bin/luau"),f.name],check=True)

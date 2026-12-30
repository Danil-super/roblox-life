#!/usr/bin/env python3
"""Actual unbound R3a service/World/Scene against deterministic simulated engine.

The fixture uses real model constructors and authored geometry, not Roblox
physics, networking, data store, or a Ready v29 production session.
"""
from pathlib import Path
import ast, json, tempfile, subprocess

ROOT = Path(__file__).resolve().parents[1]
project = json.loads((ROOT / "default.project.json").read_text())["tree"]
assert "OwnWorkshopAccess" not in (ROOT / "src/server/Main.server.luau").read_text()
assert "OwnWorkshopAccessEnabled" not in project["ServerStorage"]["DevelopmentSettings"]

def fragment(path, begin, end=None):
    text = (ROOT / path).read_text()
    start = text.index(begin)
    return text[start:] if end is None else text[start:text.index(end, start)]

def model_parts(node, parent):
    lines = []
    for name, value in node.items():
        p = value.get("$properties", {}) if isinstance(value, dict) else {}
        if "Size" in p and "CFrame" in p:
            lines.append("part(%s,%s,%s,vec(%s),vec(%s),%s,%s)" % (
                parent, json.dumps(value["$className"]), json.dumps(name),
                ",".join(map(str, p["Size"])), ",".join(map(str, p["CFrame"][:3])),
                str(p.get("CanCollide", True)).lower(), p.get("Transparency", 0)))
    return "\n".join(lines)

# Reuse the repository's existing deterministic HomePortal mock mechanics.
tree = ast.parse((ROOT / "tests/HomePortal.test.py").read_text())
raw = next(ast.literal_eval(n.value.func.value) for n in tree.body
           if isinstance(n, ast.Assign) and any(isinstance(t, ast.Name) and t.id == "fixture" for t in n.targets))
prefix = raw[:raw.index("for i=1,5 do")]
prefix = prefix.replace("AUTHORED_PARTS", model_parts(project["ServerStorage"]["StarterDormTemplate_v1"], "model"))
prefix = prefix.replace("p.CanCollide,p.CanQuery,p.Transparency=solid,true,transparency;", "p.Anchored=true;p.CanTouch=false;p.CanCollide,p.CanQuery,p.Transparency=solid,true,transparency;")
prefix = prefix.replace("local Scenery={decorateRoom=function()end}", "")
prefix = prefix.replace("local funcs={}\n local e={}", "local funcs={}\n local e={}\n function e:Count()local n=0;for _ in funcs do n+=1 end;return n end")
prefix = prefix.replace("local task={delay=function()end}", "local tasks={};local task={delay=function()end,wait=function()coroutine.yield()end,spawn=function(fn)local c=coroutine.create(fn);table.insert(tasks,c);assert(coroutine.resume(c))end}")
prefix = prefix.replace("local funcs={}\n local e={}", "local funcs={}\n local e={}")
prefix += r'''
local PortalGeometry=Geometry
local WorkshopGeometry=require("../src/server/Domain/OwnWorkshopGeometry")
local AccessGeometry=require("../src/shared/OwnWorkshopAccessGeometry")
local Codec=require("../src/server/Domain/OwnWorkshopCodec")
local Config=require("../src/server/Domain/EconomyConfig")
local Repair=require("../src/server/Domain/DoorRepair")
local Layout=require("../src/shared/StreetLayout")
local Move=require("../src/server/Domain/MovingJob")
vm.__eq=function(a,b)return a.X==b.X and a.Y==b.Y and a.Z==b.Z end
fm.__eq=function(a,b)return a.Position==b.Position and a.yaw==b.yaw end
Vector3.zero=vec(0,0,0)
Enum.Material=setmetatable({},{__index=function(_,k)return k end})
Enum.NormalId={Front={Name="Front"},Back={Name="Back"}}
Enum.Font={GothamBold="Bold",GothamMedium="Medium"};Enum.PartType={Ball="Ball"}
Enum.SurfaceGuiSizingMode={FixedSize="FixedSize"}
local Vector2={new=function(a,b)return {a,b}end}
local UDim2={fromScale=function(...)return {...}end,fromOffset=function(...)return {...}end,new=function(...)return {...}end}
local OverlapParams={new=function()return {}end}
local oldNew=Instance.new
local liveConnections=0
Instance.new=function(class)
 local o=oldNew(class)
 -- Actual detached Shape captures class, immutable attributes and static properties.
 -- Extend only the fixture's instance read surface; preserve all query/motion defaults.
 o.ClassName=class;o.Archivable=true
 function o:GetAttributes()return table.clone(self.attrs)end
 if class=="Model" then function o:GetScale()return 1 end end
 if class=="Part" then
  o.Transparency=0;o.CastShadow=true;o.Reflectance=0;o.CollisionGroup="Default"
  o.LocalTransparencyModifier=0;o.PivotOffset=CFrame.new(0,0,0);o.Shape="Block"
 end
 if class=="PointLight" then o.Enabled=true end
 function o:GetPivot()return self.PrimaryPart and self.PrimaryPart.CFrame or CFrame.new(0,0,0)end
 function o:GetConnectedParts()if self.unknownLinks then error("unavailable connected parts")end;return self.links or {} end
 return o
end
local moveCalls=0
local oldNew2=Instance.new
Instance.new=function(class)
 local o=oldNew2(class)
 local pivot=o.PivotTo
 function o:PivotTo(f)
  if self.isActor then moveCalls+=1;if self.failMove then error("synthetic PivotTo failure")end end
  pivot(self,f)
  if self.afterMove then self.afterMove() end
 end
 return o
end
local function tick(n)
 for i=1,n do
  now+=0.1
  for _,c in table.clone(tasks)do if coroutine.status(c)~="dead" then local ok,why=coroutine.resume(c);assert(ok,tostring(why))end end
 end
end
local function filtered(part,params)
 for _,x in params.FilterDescendantsInstances or {} do
  if part==x or part:IsDescendantOf(x) then return true end
 end
 return not part.CanQuery or (params.RespectCanCollide and not part.CanCollide)
end
local function bounds(part)
 local p=part.Position;local s=part.Size
 if not p or not s then return end
 local angle=part.CFrame and part.CFrame.yaw or 0
 return p,vec((math.abs(math.cos(angle))*s.X+math.abs(math.sin(angle))*s.Z)/2,s.Y/2,(math.abs(math.sin(angle))*s.X+math.abs(math.cos(angle))*s.Z)/2)
end
local physicsUnavailable=false
function workspace:Raycast(origin,delta,params)
 if physicsUnavailable then error("synthetic query unavailable")end
 if blocked then return {Instance=workspace,Position=origin}end
 local best=math.huge;local hit
 for _,p in objects do
  if p:IsA("BasePart") and p:IsDescendantOf(workspace) and not filtered(p,params) then
   local c,h=bounds(p)
   if c then
    local low,high=0,1
    for _,k in {"X","Y","Z"} do
     local a,b=c[k]-h[k]-origin[k],c[k]+h[k]-origin[k];local d=delta[k]
     if math.abs(d)<1e-8 then if a>0 or b<0 then low,high=1,0;break end
     else local t1,t2=a/d,b/d;low=math.max(low,math.min(t1,t2));high=math.min(high,math.max(t1,t2))end
    end
    if low<=high and low<best then best=low;hit=p end
   end
  end
 end
 return if hit then {Instance=hit,Position=origin+delta*best} else nil
end
local clearanceHook
function workspace:GetPartBoundsInBox(frame,size,params)
 if physicsUnavailable then error("synthetic overlap unavailable")end
 if clearanceHook and size.X==3 then local hook=clearanceHook;clearanceHook=nil;hook(frame.Position) end
 local found={}
 for _,p in objects do
  if p:IsA("BasePart") and p:IsDescendantOf(workspace) and not filtered(p,params) then
   local c,h=bounds(p)
   if c then
    local d=c-frame.Position
    if math.abs(d.X)<h.X+size.X/2 and math.abs(d.Y)<h.Y+size.Y/2 and math.abs(d.Z)<h.Z+size.Z/2 then table.insert(found,p)end
   end
  end
 end
 return found
end
local neighborhood=Instance.new("Model");neighborhood.Name="Neighborhood";neighborhood.Parent=workspace
NEIGHBORHOOD
local shop=Instance.new("Model");shop.Name="NeighborhoodShop";shop.Parent=workspace
SHOP
'''
prefix = prefix.replace("NEIGHBORHOOD", model_parts(project["Workspace"]["Neighborhood"], "neighborhood"))
prefix = prefix.replace("SHOP", model_parts(project["Workspace"]["NeighborhoodShop"], "shop"))
portal = "\nlocal PortalScene=(function()\n"+fragment("src/server/HomePortalScene.luau","local Scene = {}")+"\nend)()\n"
scenery = "\nlocal Scenery=(function()\n"+fragment("src/server/NeighborhoodScenery.luau","local Scenery = {}")+"\nend)()\nScenery.start()\n"
world = "\nflag.Value=true\nlocal World=(function()\n"+fragment("src/server/World.luau","local settings =")+"\nend)()\n"
world += r"""
local worldMoveCalls=0
local actualMove=World.moveCharacter
World.moveCharacter=function(...)worldMoveCalls+=1;return actualMove(...)end
"""

shape = "\nlocal Shape=(function()\n"+fragment("src/server/OwnWorkshopShape.luau","local Shape = {}")+"\nend)()\n"
scene = "\nlocal WorkshopScene=(function()\nlocal Geometry=WorkshopGeometry\n"+fragment("src/server/OwnWorkshopScene.luau","local Scene = {}")+"\nend)()\n"
cargo = "\nlocal Cargo=(function()\n"+fragment("src/server/CourierScene.luau","local Scene = {}","function Scene.parcel(")+fragment("src/server/CourierScene.luau","function Scene.post(","function Scene.bike(")+"\nreturn Scene\nend)()\n"
door = "\nlocal DoorScene=(function()\n"+fragment("src/server/DoorScene.luau","local Scene = {}")+"\nend)()\n"
locker = "\n"+fragment("src/server/WorkwearService.luau","local function createLocker(","local function lockerFor(")+"\n"
lamp = "\nlocal function lamp(home)\n"+fragment("src/server/LampService.luau",'\t\tlocal model = Instance.new("Model")',"\t\tlocal near, prompt =")+"\nmodel.Parent=home.model\nreturn point\nend\n"
bell = "\nlocal function bell(home,host)\n"+fragment("src/server/VisitService.luau",'\t\t\tlocal post = Instance.new("Part")',"\t\t\tlocal status =")+"\nreturn post\nend\n"
service = fragment("src/server/OwnWorkshopAccessService.luau","local Service = {}")
# Pure dependencies stay real; only engine dependency injection in actual body.
service=service.replace('local Access = require(RS.Shared.OwnWorkshopAccessGeometry)','local Access = AccessGeometry;engineImports+=1').replace('local Portal = require(RS.Shared.HomePortalGeometry)','local Portal = PortalGeometry;engineImports+=1').replace('local Scene = require("./OwnWorkshopScene")','local Scene = WorkshopScene;engineImports+=1').replace('local Cargo = require("./CourierScene")','local Cargo = Cargo;engineImports+=1').replace('local World = require("./World")','local World = World;engineImports+=1')
assert "require(" not in service
service = r'''
local engineImports=0
local RS={}
local game={GetService=function(_,key) if key=="Players" then return Players elseif key=="ReplicatedStorage"then return RS end;error(key)end}
local Geometry=WorkshopGeometry
local Service=(function()
'''+service+"\nend)()\n"

tests=r'''
-- The new real Shape module must be wired, not a bypassed constructor guard.
do
 local view=assert(WorkshopScene.create(1,"Assembly"),"Detached source fixture absent")
 assert(WorkshopScene.verify(view,1,"Assembly",nil),"Canonical detached signature rejected")
 local peg=assert(view.model:FindFirstChild("WorkshopDetails"):FindFirstChild("Pegboard"),"Authored pegboard absent")
 peg:SetAttribute("FixtureMutation",true)
 assert(not WorkshopScene.verify(view,1,"Assembly",nil),"Shape fingerprint accepted altered base attribute")
 peg:SetAttribute("FixtureMutation",nil)
 assert(WorkshopScene.verify(view,1,"Assembly",nil),"Restored exact detached signature rejected")
 view.model:Destroy()
end
local quoteA={quoteId="fixture-a",catalogId="test-only",templateId="fixture-assembly",templateVersion=1,dollars=17}
local quoteB={quoteId="fixture-b",catalogId="test-only",templateId="fixture-supplies",templateVersion=1,dollars=19}
local templates={{templateId="fixture-assembly",templateVersion=1,layout="Assembly"},{templateId="fixture-supplies",templateVersion=1,layout="Supplies"}}
local decor={{templateId="fixture-assembly",templateVersion=1,catalogItemId="floor-plant-v1",modelVersion=Config.catalog["floor-plant-v1"].modelVersion}}
assert(Service.scope({},{},{})==nil,"Empty scope accepted")
assert(Service.scope({quoteA},{},{{templateId="unknown",templateVersion=1,layout="Assembly"}})==nil,"Unknown template scope accepted")
assert(Service.scope({quoteA},{},{[2]=templates[1]})==nil,"Sparse scope accepted")
local scope=assert(Service.scope({quoteA,quoteB},decor,templates),"Synthetic trusted scope absent")
local writes=0
local profiles={changed=sig(),read=function(p)return if p.unavailable then nil else p.profile end,home=function(p)return p.home end,change=function()writes+=1;error("R3a wrote profile")end}
local function ready(id,q)
 local p=Profile.new(id);p.schemaVersion=29;p.onboarding={step="DONE",completed=true}
 p.ownWorkshop={deed={ownerUserId=id,operationId="personal-workshop:"..id,requestId="fixture-request",quoteId=q.quoteId,catalogId=q.catalogId,templateId=q.templateId,templateVersion=1,paidDollars=q.dollars,acquiredAt=5},revision=1,placements={}}
 return assert(Profile.decode(p,id,scope.history),"Synthetic exact reader declined")
end
local function player(id,slot,owned)
 local p={UserId=id,DisplayName="Fixture"..id,Parent=Players,status="Ready",CharacterAdded=sig()}
 function p:GetAttribute(k)return if k=="ProfileStatus"then self.status else nil end
 function p:SetAttribute(k,v)self[k]=v end
 p.Character,p.root,p.hum=newCharacter(vec(0,3,-40));p.Character.isActor=true
 p.hum.Sit=false
 if slot then
  p.home=World.createHome(p,slot)
  p.profile=if owned then ready(id,if slot%2==1 then quoteA else quoteB) else Profile.new(id)
  local base=p.home.origin
  p.root.CFrame=CFrame.new(base+vec(14,3,18.5))
  p.profileBefore=if owned then Profile.copy(p.profile,scope.history) else Profile.copy(p.profile)
  local stations={}
  for _,name in {"Courier","Moving","Renovation","Atelier","PersonalGarage","PersonalTransport"} do
   local f=Instance.new("Folder");f.Name=name;f.Parent=p.home.model;f:SetAttribute("Phase","Offer");stations[name]=f
  end
  p.courier=Cargo.post(stations.Courier,"Pickup",base+vec(5,0,18),"POST")
  p.moving=Cargo.post(stations.Moving,"Pickup",base+vec(16,0,27),"MOVE")
  local garage=Cargo.post(stations.PersonalGarage,"Sale",base+vec(10,0,27),"VAN")
  local parking=Cargo.post(stations.PersonalGarage,"Parking",base+vec(-17,0,30),"VAN")
  Cargo.post(stations.PersonalTransport,"Parking",base+vec(-6,0,30),"P")
  Cargo.post(stations.Renovation,"Depot",base+vec(-10,0,22),"KIT")
  Cargo.post(stations.Atelier,"Depot",base+vec(-28,0,22),"ART")
  local _,doorPoint=DoorScene.create(p.home.model,base)
  p.workPoints={p.courier,p.moving,garage,parking,doorPoint,lamp(p.home),bell(p.home,p),createLocker(p.home).panel,p.home.portal.entry}
  p.stations=stations
 end
 table.insert(members,p)
 return p
end
local function pos(p,x,y,z)p.root.CFrame=CFrame.new(p.home.origin+vec(x,y,z))end
local function hold(prompt,p)prompt.PromptButtonHoldBegan:Fire(p);tick(4);prompt.Triggered:Fire(p)end
local function gate(p)return p.home.model:FindFirstChild("OwnWorkshopGate")end
local function entry(p)return assert(gate(p),"Facade absent"):FindFirstChild("Entry"):FindFirstChild("OwnWorkshopEntry")end
local function cells()local f=workspace:FindFirstChild("OwnWorkshops");return if f then f:GetChildren() else {}end
local function cell(p) for _,v in cells()do if v:GetAttribute("OwnerUserId")==p.UserId then return v end end end
local function exit(p)return assert(cell(p),"Cell absent"):FindFirstChild("WorkshopMarkers"):FindFirstChild("Exit"):FindFirstChild("OwnWorkshopExit")end
local function near(a,b)return (a-b).Magnitude<0.2 end
local before=#objects
assert(Service.start(profiles,false,scope)==nil and Service.start(profiles,true,nil)==nil and Service.start(profiles,true,table.clone(scope))==nil,"Denied startup created controller")
assert(#objects==before and #tasks==0 and engineImports==0 and profiles.changed:Count()==0 and Players.PlayerRemoving:Count()==0,"OFF/nil/forged scope allocated/imported/listened")
-- Build all 16 actual registered public homes and station geometry. One is
-- initially unentitled (ordinary v3); one unsupported nonempty v29 later.
local all={}
for i=1,16 do all[i]=player(100+i,i,i~=16)end
local first=all[1];local second=all[2];local last=all[16]
local blockedOwned=all[15];local valid15=blockedOwned.profile
blockedOwned.profile=Profile.copy(valid15,scope.history)
local w=blockedOwned.profile.ownWorkshop
blockedOwned.profile.inventory.plant={catalogItemId="floor-plant-v1",modelVersion=Config.catalog["floor-plant-v1"].modelVersion,acquiredAt=1,purchaseOperationId="purchase:fixture",paidDollars=1}
w.placements.plant={x=2,y=0,z=2,rotationY=0,workshopTemplateVersion=1}
-- Supported nonempty history can decode; R3 must not show it empty.
assert(Profile.decode(blockedOwned.profile,blockedOwned.UserId,scope.history)~=nil,"Nonempty historical fixture not valid")
local stop=assert(Service.start(profiles,true,scope),"Closed synthetic start refused")
assert(Service.start(profiles,true,scope)==nil,"Second service started")
assert(not gate(last) and not gate(blockedOwned) and #cells()==0,"Unowned/nonempty or preallocated cell")
for i=1,14 do
 local p=all[i];local x,z=Rules.origin(i)
 assert(p.home.origin==vec(x,0,z),"Wrong home origin")
 local m=gate(p):FindFirstChild("Entry")
 assert(m.Position==p.home.origin+vec(14,3.2,12.85) and m.Anchored and not m.CanCollide and not m.CanQuery,"Wrong facade marker")
 for _,point in p.workPoints do
  local radius=7.5
  for _,xz in {{13.5,18},{14,18.5},{15.5,19},{13.5,19},{13.5,14.25},{15.5,14.25}} do
   local root=p.home.origin+vec(xz[1],if xz[2]<17 then 2.5 else 3,xz[2])
   local body=OverlapParams.new(); body.FilterDescendantsInstances={p.Character};body.RespectCanCollide=true
   assert(#workspace:GetPartBoundsInBox(CFrame.new(root),vec(3,5.5,3),body)==0,"Actual approach hull collision at slot "..i)
   local pathRay=RaycastParams.new();pathRay.FilterDescendantsInstances={p.Character}
   assert(workspace:Raycast(root,m.Position-root,pathRay)==nil,"Actual approach LOS missing slot "..i)
   assert(AccessGeometry.facadeApproaches(xz[1],3,xz[2]),"Narrow approach fixture not legal")
   assert((point.Position-root).Magnitude>radius,"Actual competing workpoint overlaps narrow approach at slot "..i.."/"..point.Name)
  end
 end
 local ray=RaycastParams.new();ray.FilterDescendantsInstances={p.Character}
 assert(workspace:Raycast(p.root.Position,m.Position-p.root.Position,ray)==nil,"Facade LOS obstructed slot "..i)
end
print("PASS R3a: inert startup, exact scope, authored facade/station positions before final two owners eligible")
-- Actual ownership denied paths, no foreign or direct trigger, old broad point,
-- early cancel and observed temporary LOS break during same hold.
local ep=entry(first);local char=first.Character
ep.Triggered:Fire(first);hold(ep,second);assert(#cells()==0,"Foreign/no-begin entered")
pos(first,11.5,3,18);hold(ep,first);assert(#cells()==0,"Old overlap entered")
pos(first,14,3,18.5)
ep.PromptButtonHoldBegan:Fire(first);tick(1);ep.PromptButtonHoldEnded:Fire(first);tick(4);ep.Triggered:Fire(first);assert(#cells()==0,"Aborted hold entered")
ep.PromptButtonHoldBegan:Fire(first);tick(1);blocked=true;tick(1);blocked=false;tick(2);ep.Triggered:Fire(first);assert(#cells()==0,"Observed LOS break not cancelled")
physicsUnavailable=true;hold(ep,first);physicsUnavailable=false;assert(#cells()==0,"Unavailable LOS admitted")
ep.PromptButtonHoldBegan:Fire(first);tick(1);pos(first,0,3,18);tick(1);pos(first,14,3,18.5);tick(2);ep.Triggered:Fire(first)
assert(#cells()==0,"Observed approach break did not cancel hold")
ep.PromptButtonHoldBegan:Fire(first);now+=0.4;ep.PromptButtonHoldEnded:Fire(first);now+=0.2;ep.PromptButtonHoldEnded:Fire(first);now+=0.2;ep.Triggered:Fire(first)
assert(#cells()==0,"Repeated release extended completed hold")
local extra=player(998,nil,false);hold(ep,first);assert(#cells()==0,"Overflow admitted new entry")
extra.Parent=nil;extra.Character.Parent=nil;table.remove(members,#members);tick(5);profiles.changed:Fire(first)
assert(World.visit(first,second.home),"Guest fixture failed");pos(first,14,3,18.5);hold(ep,first);assert(#cells()==0,"Guest membership admitted workshop")
World.forgetVisit(first.UserId)

first.hum.Sit=true;hold(ep,first);first.hum.Sit=false;assert(#cells()==0,"Seated actor entered")
first.stations.Courier:SetAttribute("Phase","Loaded");hold(ep,first);first.stations.Courier:SetAttribute("Phase","Offer");assert(#cells()==0,"Active loaded transport entered")
first.root.links={first.courier};hold(ep,first);first.root.links=nil;assert(#cells()==0,"External connected cargo entered")
first.unavailable=true;hold(ep,first);first.unavailable=false;profiles.changed:Fire(first);assert(#cells()==0,"Unavailable profile entered")
first.status="Saving";hold(ep,first);first.status="Ready";profiles.changed:Fire(first);assert(#cells()==0,"Saving actor entered")
-- Actual all sixteen available after fixture replaces nonempty/unowned
-- confirmed snapshots (only test boundary, never game mutation).
blockedOwned.profile=valid15;profiles.changed:Fire(blockedOwned)
last.profile=ready(last.UserId,quoteB);last.profileBefore=Profile.copy(last.profile,scope.history);profiles.changed:Fire(last)
for i=15,16 do
 local p=all[i]
 local m=gate(p):FindFirstChild("Entry")
 assert(m.Position==p.home.origin+vec(14,3.2,12.85),"Late slot facade mismatch")
 local ray=RaycastParams.new();ray.FilterDescendantsInstances={p.Character}
 assert(workspace:Raycast(p.root.Position,m.Position-p.root.Position,ray)==nil,"Facade LOS obstructed at final slot")
 for _,point in p.workPoints do
  for _,xz in {{13.5,18},{14,18.5},{15.5,19},{13.5,19},{13.5,14.25},{15.5,14.25}} do
   local root=p.home.origin+vec(xz[1],if xz[2]<17 then 2.5 else 3,xz[2])
   local body=OverlapParams.new();body.FilterDescendantsInstances={p.Character};body.RespectCanCollide=true
   assert(#workspace:GetPartBoundsInBox(CFrame.new(root),vec(3,5.5,3),body)==0,"Final slot approach hull collision")
   assert(workspace:Raycast(root,m.Position-root,ray)==nil,"Final slot approach LOS missing")
   assert((point.Position-root).Magnitude>7.5,"Competing final slot prompt")
  end
 end
end
-- Late changes during actual landing clearance must be rechecked immediately,
-- before invoking the mover (which can break a SeatWeld before returning false).
local seat=Instance.new("VehicleSeat");seat.Parent=workspace
local weld=Instance.new("Weld");weld.Name="SeatWeld";weld.Part1=first.root;weld.Parent=seat
local noMove=worldMoveCalls
clearanceHook=function()first.hum.SeatPart=seat;first.hum.Sit=true end
hold(entry(first),first)
assert(clearanceHook==nil and worldMoveCalls==noMove and weld.Parent==seat and first.hum.Sit and not cell(first),"Late seated guard called partial-dismount mover")
first.hum.SeatPart=nil;first.hum.Sit=false;seat:Destroy();tick(5);profiles.changed:Fire(first)
clearanceHook=function()first.root.links={first.courier}end
hold(entry(first),first)
assert(clearanceHook==nil and worldMoveCalls==noMove and not cell(first),"Late external cargo connected after clearance was moved")
first.root.links=nil;tick(5);profiles.changed:Fire(first)
clearanceHook=function()pos(first,0,3,18.5)end
hold(entry(first),first)
assert(clearanceHook==nil and worldMoveCalls==noMove and not cell(first),"Late movement out of facade still teleported")
pos(first,14,3,18.5);tick(5);profiles.changed:Fire(first)
-- A live partial avatar has no root instance in its character. Its actual
-- pivot occupies the landing even though no queryable body blocks the box.
clearanceHook=function()
 second.root.CFrame=CFrame.new(0,3,649.5);second.root.Parent=nil
end
hold(entry(first),first)
assert(clearanceHook==nil and worldMoveCalls==noMove and cell(first),"Partial live avatar did not block landing or retain floor")
second.root.Parent=second.Character;pos(second,14,3,18.5);tick(10)
assert(not cell(first),"Partial avatar gone did not free quarantine")
profiles.changed:Fire(first);ep=entry(first)
-- First hold completed release BEFORE Triggered; exact successful pivot.
ep.PromptButtonHoldBegan:Fire(first);tick(2);ep.PromptButtonHoldEnded:Fire(second);ep.Triggered:Fire(second);tick(2);ep.PromptButtonHoldEnded:Fire(first);ep.Triggered:Fire(first)
local c=assert(cell(first),"Valid entry did not create actual cell")
assert(near(first.root.Position,vec(0,3,649.5)) and c:FindFirstChild("OpaqueLeaf").CanCollide and c:GetAttribute("AdmittedOwnerId")==first.UserId and first.Character==char,"Actual sealed pivot incorrect")
ep.Triggered:Fire(first);assert(#cells()==1,"Duplicate entry allocated another model")
assert(c:FindFirstChild("Desk") and not c:FindFirstChild("HomeSpawn"),"Workshop leaked spawn/bench interaction")
local ex=exit(first);local previousMoved=moveCalls;hold(ex,second);assert(moveCalls==previousMoved,"Foreign exit moved")
-- Recoverable temporary read failure: no re-entry, no forced movement during short grace, safe exit.
first.unavailable=true;tick(8);assert(cell(first)==c,"Short busy grace destroyed inside member")
local exitSeat=Instance.new("VehicleSeat");exitSeat.Parent=workspace
local exitWeld=Instance.new("Weld");exitWeld.Name="SeatWeld";exitWeld.Part1=first.root;exitWeld.Parent=exitSeat
local exitBefore=worldMoveCalls
clearanceHook=function()first.hum.SeatPart=exitSeat;first.hum.Sit=true end
hold(ex,first)
assert(worldMoveCalls==exitBefore and exitWeld.Parent==exitSeat and cell(first)==c,"Late exit seat called mover")
first.hum.SeatPart=nil;first.hum.Sit=false;exitSeat:Destroy()

hold(ex,first);assert(not cell(first) and near(first.root.Position,first.home.origin+vec(14,3,18.5)),"Safe exit during read uncertainty failed")
first.unavailable=false;profiles.changed:Fire(first);tick(5)
assert(gate(first) and first.Character==char,"Home/character changed")
-- Both safe landing points occupied by real solid queryable fixture parts:
-- retry without moving; no occupied floor may be destroyed.
hold(entry(first),first);assert(cell(first),"Blocked-exit fixture entry failed")
local facadeBlock=part(workspace,"Part","FacadeBlock",vec(2,2,2),first.home.origin+vec(14,3,18.5),true,0)
local homeBlock=part(workspace,"Part","HomeBlock",vec(2,2,2),first.home.spawn.Position+vec(0,3,0),true,0)
local blockedBefore=worldMoveCalls
hold(exit(first),first);assert(cell(first) and worldMoveCalls==blockedBefore,"Blocked both landings caused unsafe move")
facadeBlock:Destroy();homeBlock:Destroy()
-- Engine query failure is uncertainty, not empty space. Retain the actual
-- scene and member until safe egress can run after restored query access.
physicsUnavailable=true;tick(5);assert(cell(first) and worldMoveCalls==blockedBefore,"Unavailable physics dropped floor or moved")
physicsUnavailable=false;tick(10);assert(not cell(first),"Recovered physics did not safely reclaim")
profiles.changed:Fire(first);hold(entry(first),first);assert(cell(first),"Persistent unavailable read fixture entry failed")
first.unavailable=true;tick(45);assert(not cell(first) and not gate(first),"Persistent unavailable read did not safely recover")
first.unavailable=false;profiles.changed:Fire(first)

print("PASS R3a: actual owner/range/LOS/hold/transport, real sealed scene and safe escape")
-- Every slot materializes actual alternating layout, blocked landings and
-- entrance failure are reversible. No simulated profile writes.
for i,p in all do
 pos(p,14,3,18.5);profiles.changed:Fire(p);hold(entry(p),p)
 local v=assert(cell(p),"Valid all-slot entry missing "..i)
 local o=WorkshopGeometry.origin(i)
 assert(near(p.root.Position,vec(o.x,o.y+3,o.z+9.5)) and v:GetAttribute("WorkshopLayout")== (if i%2==1 then "Assembly" else "Supplies"),"Actual cell layout/origin")
 assert(v:FindFirstChild("OpaqueLeaf").Anchored and v:FindFirstChild("OpaqueLeaf").CanQuery and v:FindFirstChild("OpaqueLeaf").Transparency==0,"Sealed leaf changed")
end
assert(#cells()==16,"Cell cap/actual all-slot availability incorrect")
-- 17th transient player occupies first reserved cell; do not skip it,
-- force dismount/drop or remove its floor when owner exits.
local overflow=player(999,nil,false);overflow.root.CFrame=CFrame.new(0,3,640);overflow.hum.Sit=true
local oldMove=moveCalls
tick(5)
assert(cell(first) and cell(first):GetAttribute("AdmittedOwnerId")==nil and overflow.hum.Sit and near(overflow.root.Position,vec(0,3,640)),"Overflow seated intruder was moved, floor dropped, or stale admitted marker kept")
assert(moveCalls>=oldMove,"Movement accounting")
assert(not entry(first).Enabled,"Overflow failed closed new entry")
-- No-home/unknown hands remains quarantined after seat cleared.
overflow.hum.Sit=false;tick(5);assert(cell(first),"Unknown hands/no-home floor discarded")
overflow.Parent=nil;table.remove(members,#members);tick(5)
assert(cell(first) and overflow.Character.Parent==workspace,"Absent-list live intruder floor destroyed")
overflow.Character.Parent=nil;tick(10)
assert(not cell(first),"Disconnected gone occupant blocked exact quarantine cleanup")
-- Other valid owners retain cells and return normally. Actual home spawn
-- is unchanged for all; no profile/inventory/counters changed.
for i=2,16 do local p=all[i];if cell(p) then hold(exit(p),p) end end
assert(#cells()==0,"Ordinary exits leaked cell")
for _,p in all do
 assert(p.home.spawn==p.RespawnLocation and p.home.model.Parent==homes,"Home changed")
 assert(p.profile.wallet.dollars==p.profileBefore.wallet.dollars and p.profile.revision==p.profileBefore.revision and #p.profile.recentOperations==#p.profileBefore.recentOperations,"R3a changed persistent game state")
end
assert(writes==0,"Profile write from access")
print("PASS R3a: 16 actual scenes and all-live overflow/quarantine cleanup, no persistent mutation")
-- Authority revision changes and death/new character invalidate membership,
-- no automatic re-entry. Read snapshots are changed only by the fixture.
local oldSaved=first.profile
tick(5);profiles.changed:Fire(first);hold(entry(first),first)
assert(cell(first),"Revision fixture entry missing")
first.profile=Profile.copy(first.profile,scope.history);first.profile.ownWorkshop.revision+=1;profiles.changed:Fire(first);tick(5)
assert(not cell(first),"Changed workshop revision retained admission")
first.profile=oldSaved;profiles.changed:Fire(first);hold(entry(first),first);assert(cell(first),"Death fixture entry missing")
local dead=first.Character;first.hum.Health=0;tick(5);assert(not cell(first),"Dead member retained cell")
dead.Parent=nil;first.Character,first.root,first.hum=newCharacter(first.home.origin+vec(14,3,18.5));first.Character.isActor=true
first.hum.Sit=false;first.CharacterAdded:Fire(first.Character);profiles.changed:Fire(first);tick(5)
assert(not cell(first),"Respawn automatically entered workshop")
-- Actual cell creation/pivot failure and stale callbacks cannot publish membership.
tick(5);pos(first,14,3,18.5);profiles.changed:Fire(first)
first.Character.failMove=true;hold(entry(first),first);first.Character.failMove=false;tick(5)
assert(not cell(first),"Movement failure leaked occupied or empty cell")
hold(entry(first),first);assert(cell(first),"Retry after failed movement not recoverable")
local staleExit=exit(first)
first.root.CFrame=CFrame.new(first.home.origin+vec(0,3,0));tick(5)
assert(not cell(first),"ReturnHome-observed position not reclaimed")
staleExit.PromptButtonHoldBegan:Fire(first);tick(4);staleExit.Triggered:Fire(first)
assert(not cell(first),"Destroyed stale exit recreated cell")
-- Actual owner leaves membership/list before its SAME live character departs.
pos(first,14,3,18.5);profiles.changed:Fire(first);hold(entry(first),first)
local oldCell=assert(cell(first),"Disconnect fixture entry failed")
Players.PlayerRemoving:Fire(first);first.Parent=nil;table.remove(members,1)
first.home.model:Destroy();tick(5)
assert(cell(first)==oldCell and first.Character.Parent==workspace,"Same-character disconnect floor dropped")
local replacement=player(501,1,true);profiles.changed:Fire(replacement)
assert(not gate(replacement) and cell(first)==oldCell,"Slot reused while prior live body occupied")
first.Character.Parent=nil;tick(10);profiles.changed:Fire(replacement)
assert(not cell(first) and gate(replacement),"Gone body did not release exact retired slot")
hold(entry(replacement),replacement);assert(cell(replacement),"Replacement slot could not enter")
hold(exit(replacement),replacement);tick(5);profiles.changed:Fire(replacement)
-- Partial pivot followed by disconnect, before Inside membership, with
-- nonqueryable live body absent from Players. It still owns a floor hazard.
replacement.Character.afterMove=function()
 replacement.root.CanQuery=false
 Players.PlayerRemoving:Fire(replacement)
 replacement.Parent=nil;table.remove(members,#members)
 error("synthetic partial pivot then disconnected")
end
hold(entry(replacement),replacement)
local partial=assert(cell(replacement),"Partially moved absent-list body lost its floor")
assert(partial:GetAttribute("AdmittedOwnerId")==nil and replacement.Character.Parent==workspace,"Partial failure committed membership or dropped body")
tick(10);assert(cell(replacement)==partial,"Nonqueryable attempted character floor destroyed before body departed")
replacement.Character.Parent=nil;tick(10);assert(not cell(replacement),"Gone attempted character did not release quarantined slot")
stop();tick(10);assert(not workspace:FindFirstChild("OwnWorkshops") and not gate(replacement) and profiles.changed:Count()==0 and Players.PlayerRemoving:Count()==0,"Stop leaked folder/facade/listener")
print("PASS R3a: failure, stale callbacks, return-home observation and stop cleanup")
'''
source=prefix+portal+scenery+world+shape+scene+cargo+door+locker+lamp+bell+service+tests
with tempfile.NamedTemporaryFile(mode="w",suffix=".luau",dir=ROOT/".tools",encoding="utf-8") as f:
    f.write(source);f.flush()
    subprocess.run([str(ROOT/".tools/bin/luau"),f.name],check=True)

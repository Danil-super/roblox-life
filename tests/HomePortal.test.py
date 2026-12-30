#!/usr/bin/env python3
"""Actual World clone, fixed gate, authorization and current route leg on a simulated engine.
AABB checks use authored room geometry and the actual gate part. Native camera/physics remain separate.
"""
from pathlib import Path
import json, subprocess, tempfile

ROOT=Path(__file__).resolve().parents[1]
project=json.loads((ROOT/'default.project.json').read_text())['tree']['ServerStorage']
assert project['DevelopmentSettings']['PersonalHomeGateEnabled']['$properties']['Value'] is False
assert project['DevelopmentSettings']['WorkwearSalesEnabled']['$properties']['Value'] is False
assert project['DevelopmentSettings']['StudioDataStoreTest']['$properties']['Value'] is False

def body(path, marker, name):
    s=(ROOT/path).read_text()
    return '\nlocal '+name+' = (function()\n'+s[s.index(marker):]+'\nend)()\n'

# Use actual authored local AABB parts, preserving solid/visible properties.
parts=[]
for name, data in project['StarterDormTemplate_v1'].items():
    p=data.get('$properties',{}) if isinstance(data,dict) else {}
    if 'Size' in p and 'CFrame' in p:
        parts.append('part(model,%s,%s,vec(%s),vec(%s),%s,%s)' % (
            json.dumps(data['$className']),json.dumps(name),','.join(map(str,p['Size'])),
            ','.join(map(str,p['CFrame'][:3])),str(p.get('CanCollide',True)).lower(),p.get('Transparency',0)))

fixture=r'''
local Geometry=require("../src/shared/HomePortalGeometry")
local Rules=require("../src/server/Domain/RoomRules")
local Access=require("../src/server/Domain/RoomAccess")
local Profile=require("../src/server/Domain/Profile")
local Strings=require("../src/shared/Strings")
local now=100;local os={clock=function()return now end}
local function sig()
 local funcs={}
 local e={}
 function e:Connect(fn)funcs[fn]=true;return{Disconnect=function()funcs[fn]=nil end}end
 function e:Once(fn)local c;c=e:Connect(function(...)c:Disconnect();fn(...)end);return c end
 function e:Fire(...)for fn in table.clone(funcs)do if funcs[fn]then fn(...)end end end
 return e
end
local vm={}
vm.__index=function(v,k)if k=="Magnitude"then return math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z)end end
local function vec(x,y,z)return setmetatable({X=x,Y=y,Z=z},vm)end
vm.__add=function(a,b)return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
vm.__sub=function(a,b)return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
vm.__mul=function(a,n)return vec(a.X*n,a.Y*n,a.Z*n)end
local Vector3={new=vec,one=vec(1,1,1)}
local function typeof(x)return if getmetatable(x)==vm then "Vector3" else type(x)end
local fm={}
local function frame(x,y,z)return setmetatable({Position=if type(x)=="table"then x else vec(x or 0,y or 0,z or 0),yaw=0},fm)end
fm.__add=function(a,b)return setmetatable({Position=a.Position+b,yaw=a.yaw},fm)end
fm.__mul=function(a,b)return setmetatable({Position=a.Position+b.Position,yaw=a.yaw+b.yaw},fm)end
local CFrame={new=frame,Angles=function(_,y,_)return setmetatable({Position=vec(0,0,0),yaw=y},fm)end}
local Enum={Material={Wood="Wood",Metal="Metal"},SurfaceType={Smooth="Smooth"},RaycastFilterType={Exclude="Exclude"}}
local Color3={fromRGB=vec};local RaycastParams={new=function()return {}end}
local task={delay=function()end};local objects={}
local homes;local gateBirths=0
local Instance={new=function(class)
 local o=setmetatable({Name=class,class=class,attrs={},Destroying=sig()}, {
  __index=function(self,k)if k=="Parent"then return rawget(self,"parent")elseif k=="CFrame"then return rawget(self,"cf")end end,
  __newindex=function(self,k,v)
   if k=="Parent"then
    if v and v==homes and self.mockTemplate=="StarterDormTemplate_v1" and homes:GetAttribute("PersonalHomeGateEnabled")==true then
     assert(self:FindFirstChild("PrivateHomeGate"),"Room replicated before the solid gate existed");gateBirths+=1
    end
    rawset(self,"parent",v)
   elseif k=="CFrame"then rawset(self,"cf",v);rawset(self,"Position",v.Position)
   else rawset(self,k,v)end
  end,
 })
 table.insert(objects,o)
 function o:IsA(k)return self.class==k or (k=="BasePart" and (self.class=="Part" or self.class=="SpawnLocation" or self.class=="VehicleSeat"))end
 function o:SetAttribute(k,v)self.attrs[k]=v end
 function o:GetAttribute(k)return self.attrs[k]end
 function o:GetChildren()local r={};for _,x in objects do if x.Parent==self then table.insert(r,x)end end;return r end
 function o:GetDescendants()local r={};for _,x in objects do if x:IsDescendantOf(self)then table.insert(r,x)end end;return r end
 function o:FindFirstChild(n)for _,x in self:GetChildren()do if x.Name==n then return x end end end
 function o:WaitForChild(n)return assert(self:FindFirstChild(n),"Missing mock "..n)end
 function o:FindFirstChildOfClass(k)for _,x in self:GetChildren()do if x:IsA(k)then return x end end end
 function o:IsDescendantOf(a)local p=self.Parent;while p do if p==a then return true end;p=p.Parent end;return false end
 function o:Destroy()self.Destroying:Fire();for _,x in self:GetChildren()do x:Destroy()end;self.Parent=nil;self.destroyed=true end
 function o:PivotTo(f)
  local pivot=if self.PrimaryPart then self.PrimaryPart.Position else vec(0,0,0)
  for _,x in self:GetDescendants()do
   if x:IsA("BasePart")then
    local p=x.Position-pivot;local c,s=math.cos(f.yaw),math.sin(f.yaw)
    x.CFrame=CFrame.new(f.Position+vec(p.X*c+p.Z*s,p.Y,-p.X*s+p.Z*c))
   end
  end
 end
 if class=="BindableEvent"then o.Event=sig();function o:Fire(...)self.Event:Fire(...)end end
 if class=="ProximityPrompt"then o.Triggered=sig();o.PromptButtonHoldBegan=sig();o.PromptButtonHoldEnded=sig()end
 return o
end}
local function part(parent,class,name,size,position,solid,transparency)
 local p=Instance.new(class);p.Name,p.Size,p.CFrame=name,size,CFrame.new(position);p.CanCollide,p.CanQuery,p.Transparency=solid,true,transparency;p.Parent=parent;return p
end
local workspace=Instance.new("Folder")
homes=Instance.new("Folder");homes.Name="Homes";homes.Parent=workspace
local blocked=false
function workspace:Raycast()return if blocked then {} else nil end
local ServerStorage=Instance.new("Folder")
local settings=Instance.new("Folder");settings.Name="DevelopmentSettings";settings.Parent=ServerStorage
local flag=Instance.new("BoolValue");flag.Name="PersonalHomeGateEnabled";flag.Value=false;flag.Parent=settings
local function template(name)
 local t=Instance.new("Model");t.Name=name;t.Parent=ServerStorage
 function t:Clone()
  local model=Instance.new("Model");model.mockTemplate=name
  AUTHORED_PARTS
  return model
 end
end
template("StarterDormTemplate_v1");template("ClientApartmentTemplate_v1")
local Scenery={decorateRoom=function()end}
local Players={PlayerRemoving=sig(),RespawnTime=5};local members={}
function Players:GetPlayers()return members end
function Players:GetPlayerByUserId(id)for _,p in members do if p.Parent==self and p.UserId==id then return p end end end
local function newCharacter(position)
 local char=Instance.new("Model");char.Parent=workspace
 local hum=Instance.new("Humanoid");hum.Died=sig();hum.Health=100;hum.Parent=char
 local root=part(char,"Part","HumanoidRootPart",vec(2,2,1),position,false,1);char.PrimaryPart=root
 return char,root,hum
end
for i=1,5 do
 local p={UserId=i,DisplayName="Player"..i,Parent=Players,ready=true,profile=Profile.new(i),status=sig(),CharacterAdded=sig()}
 p.Character,p.root,p.hum=newCharacter(vec(0,3,14));function p:SetAttribute()end
 function p:GetAttribute(k)return if k=="ProfileStatus" then (if self.ready then "Ready"else"Error")else nil end
 function p:GetAttributeChangedSignal()return self.status end
 function p:IsFriendsWithAsync()return self.friend==true end
 members[i]=p
end
local owner,guest,third,fourth,fifth=table.unpack(members)
local profiles={changed=sig(),read=function(p)return if p.ready then p.profile else nil end,home=function(p)return p.home end}
local writes=0
function profiles.change(p,mutate,guard)
 if not guard()or not mutate(p.profile)then return false end
 writes+=1;p.profile=Profile.copy(p.profile);profiles.changed:Fire(p);return true
end
local history={};local remote={OnServerEvent=sig(),IsA=function()return true end,FireClient=function(_,p,state)table.insert(history,state);p.snapshot=state end}
local RS={WaitForChild=function()return remote end};local id=0;local HttpService={GenerateGUID=function()id+=1;return "token-"..id end}
'''.replace('AUTHORED_PARTS','\n'.join(parts))
scene=body('src/server/HomePortalScene.luau','local Scene = {}','PortalScene')
world_src=(ROOT/'src/server/World.luau').read_text()
world='\nlocal function world()\n'+world_src[world_src.index('local settings ='):]+ '\nend\n'
portal=body('src/server/HomePortalService.luau','local Service = {}','GateService')
visit=body('src/server/VisitService.luau','local Service = {}','VisitService')
route=body('src/client/HomePortalRoute.luau','local Route = {}','PortalRoute')
profile_src=(ROOT/'src/server/ProfileService.luau').read_text()
death=profile_src[profile_src.index('\t\tplayer.CharacterAdded:Connect(function(character: Model)'):profile_src.index('\n\t\tlocal loaded, loadReason =',profile_src.index('\t\tplayer.CharacterAdded:Connect(function(character: Model)'))]
death='\nlocal function bindDeath(player)\nlocal context={closing=false}\n'+death+'\nend\n'
job_src=(ROOT/'src/client/JobController.luau').read_text()
bridge=job_src[job_src.index('\t\tlocal preparation, preparationTarget = preparationGoal('):job_src.index('\n\t\tinteraction.step(')]
map_src=(ROOT/'src/client/MapController.luau').read_text()
map_draw=map_src[map_src.index('\tlocal function draw(): ()'):map_src.index('\n\tlocal function resize')]
projection=r'''
local Goals=require("../src/shared/NavigationGoal")
local Math=require("../src/shared/MapMath")
local UDim2={fromOffset=function(x,y)return{X=x,Y=y}end,new=function(x,y,z,w)return{x=x,y=y,z=z,w=w}end}
local function projectFromActualJob(travel,actor)
 local player,screen=actor,{GetAttribute=function(_,k)return if k=="VisitingOwnerId"then actor.snapshot and actor.snapshot.visiting else nil end}
 local target=nil;local rootPart=actor.root;local goal=travel;local s=nil;local nearWall=false;local navigating=true
 local function preparationGoal()return nil,nil end
 local last,displayed
 local navigation={update=function(g,part)last={goal=g,target=part}end,route=function()return{},1 end}
 local map={update=function(_,_,g)displayed=g end}
'''+bridge+r'''
 assert(last.goal==displayed,"Map and waypoint did not share one portal projection")
 return last.goal,last.target
end
local function drawActualMap(goal,actor)
 local state,home,root=goal,actor.home.origin,actor.root
 local Players={LocalPlayer=actor};local width,height=400,150;local routePoints,routeIndex={},1
 local house={BackgroundColor3="blue"};local playerDot={BackgroundColor3="gold"}
 local outline,homeLegendOutline,target,road={},{},{},{}
 local lines={};for i=1,128 do lines[i]={}end
 local follow,heading,back={},{},{};local youLabel,homeLabel,clientLabel={},{},{};local clientIcon,hint={},{}
 local function t(k)return Strings.text("en",k)end
'''+map_draw+r'''
 draw();return target.Visible,target.Position,clientLabel.Text,hint.Text
end
'''


checks=r'''
local function hit(a,b,center,size,expand)
 local enter,leave=0,1
 for _,axis in {"X","Y","Z"}do
  local radius=size[axis]/2+(if expand then (if axis=="X"or axis=="Y"then 1 else 0) else 0)
  local low,high=center[axis]-radius,center[axis]+radius;local d=b[axis]-a[axis]
  if d==0 then if a[axis]<low or a[axis]>high then return nil end
  else local u,v=(low-a[axis])/d,(high-a[axis])/d;enter,leave=math.max(enter,math.min(u,v)),math.min(leave,math.max(u,v));if enter>leave then return nil end end
 end
 return enter
end
local function firstHit(model,a,b,physical)
 local nearest,d=nil,2
 for _,p in model:GetDescendants()do
  if p:IsA("BasePart")and(if physical then p.CanCollide else p.Transparency~=1)then
   local q=hit(a,b,p.Position,p.Size,physical);if q and q<d then nearest,d=p,q end
  end
 end
 return nearest
end
local function createHomes()
 for i,p in members do p.home=World.createHome(p,i)end
end
local eye,plant,walking=vec(0,3,14),vec(5,2,-5),vec(0,3,11)
local raw={key="shop",kind="Shop",destination={32,3,0},labelKey="shopTitle",areaKey="shopTitle",available=true,near=false}
local rawTarget={}
World=world();createHomes();GateService.start(profiles)
assert(homes:GetAttribute("PersonalHomeGateEnabled")==false and not owner.home.portal and gateBirths==0,"OFF built a gate")
assert(not firstHit(owner.home.model,eye,plant,false)and not firstHit(owner.home.model,eye,walking,true),"Old open geometry fixture is not red")
local g,target=PortalRoute.project(homes,1,nil,raw,rawTarget,owner.root);assert(g==raw and target==rawTarget,"OFF changed route")
for _,p in members do p.home.model:Destroy()end
profiles.changed=sig();Players.PlayerRemoving=sig() -- simulate a new server, not a live flag toggle
flag.Value=true;World=world();createHomes();GateService.start(profiles)
assert(gateBirths==5 and homes:GetAttribute("PersonalHomeGateEnabled")==true,"Each private room must have a gate before replication")
local private=owner.home;local gate=assert(private.portal);local leaf=gate.leaf
assert(leaf.Anchored and leaf.CanCollide and leaf.CanQuery and leaf.Transparency==0,"Gate not opaque/solid")
assert(firstHit(private.model,eye,plant,false)==leaf and firstHit(private.model,eye,walking,true)==leaf,"Gate failed actual visible/physical corridor")
assert(leaf.Size.X>=6.2 and leaf.Size.Y>=8.2 and leaf.CFrame.Position.Z==12,"Gate leaves uncovered wall opening")
local work=World.createWorkplace(owner,private);assert(not work.portal and work.origin.Z==68,"Client painting workplace changed")
assert(private.origin.X==0 and private.origin.Z==0 and owner.RespawnLocation==private.spawn,"P0 origin/spawn changed")
local entry=assert(gate.entry:FindFirstChild("HomePortalEntry"));local exit=assert(gate.exit:FindFirstChild("HomePortalExit"))
local function hold(prompt,p)prompt.PromptButtonHoldBegan:Fire(p);now+=.4;prompt.Triggered:Fire(p);prompt.PromptButtonHoldEnded:Fire(p)end
local function at(p,x,y,z)p.root.Position=vec(x,y,z)end
local function z(p)return p.root.Position.Z end
at(owner,0,3,14);entry.Triggered:Fire(owner);assert(z(owner)==14,"Unheld trigger entered")
entry.PromptButtonHoldBegan:Fire(owner);now+=.1;entry.PromptButtonHoldEnded:Fire(owner);now+=.4;entry.Triggered:Fire(owner);assert(z(owner)==14,"Early release later entered")
entry.PromptButtonHoldBegan:Fire(owner);now+=4;entry.Triggered:Fire(owner);assert(z(owner)==14,"Stale hold entered")
at(guest,0,3,14);hold(entry,guest);assert(z(guest)==14 and not World.guestHome(2),"Foreign owner prompt admitted guest")
at(owner,0,3,10);hold(entry,owner);assert(z(owner)==10,"Owner entered from wrong side")
at(owner,0,3,14);hold(exit,owner);assert(z(owner)==14,"Exterior exit bypass")
at(owner,0,3,30);hold(entry,owner);assert(z(owner)==30,"Distant actor entered")
at(owner,0,3,14);blocked=true;hold(entry,owner);blocked=false;assert(z(owner)==14,"Obstructed actor entered")
owner.ready=false;hold(entry,owner);owner.ready=true;assert(z(owner)==14,"Unready actor entered")
owner.hum.Health=0;hold(entry,owner);owner.hum.Health=100;assert(z(owner)==14,"Dead actor entered")
owner.hum.SeatPart={};hold(entry,owner);owner.hum.SeatPart=nil;assert(z(owner)==14,"Seated actor entered")
entry.PromptButtonHoldBegan:Fire(owner);now+=.4;local old=owner.Character;owner.Character,owner.root,owner.hum=newCharacter(vec(0,3,14));entry.Triggered:Fire(owner);assert(z(owner)==14,"Stale previous character entered")
old:Destroy();entry.PromptButtonHoldBegan:Fire(owner);now+=.4;entry.Parent=nil;entry.Triggered:Fire(owner);entry.Parent=gate.entry;assert(z(owner)==14,"Detached prompt entered")
local homeGoal={key="home",kind="Home",destination={0,3,0},labelKey="goToHome",areaKey="homeTitle",available=true,near=false}
g,target=PortalRoute.project(homes,1,nil,homeGoal,rawTarget,owner.root)
assert(g~=homeGoal and g.actionKey=="homePortalEnter"and target==gate.entry and g.destination[3]==15 and not homeGoal.near,"Home route lost actual entry leg or mutated terminal goal")
local actualGoal,actualTarget=projectFromActualJob(homeGoal,owner)
assert(actualGoal.key==g.key and actualTarget==gate.entry,"Actual JobController did not project gate on map and waypoint")
local visible,marker,caption,hint=drawActualMap(actualGoal,owner)
assert(visible and caption=="Enter home" and hint=="Enter home","Map hid gate as if original Home endpoint reached")
local bounds=Math.include(Math.bounds(0,0,actualGoal.destination[1],actualGoal.destination[3]),owner.root.Position.X,owner.root.Position.Z)
local mx,my=Math.pixel(actualGoal.destination[1],actualGoal.destination[3],bounds,400,150)
assert(marker.X==mx and marker.Y==my,"Map marked interior instead of gate approach")
hold(entry,owner);assert(z(owner)==9.5 and owner.profile.onboarding.completed==false,"Fresh owner did not enter before onboarding")
entry.Triggered:Fire(owner);assert(z(owner)==9.5,"Replay moved again")
g,target=PortalRoute.project(homes,1,nil,homeGoal,rawTarget,owner.root);assert(g==homeGoal and target==rawTarget,"Entry did not resume ultimate home goal")
g,target=PortalRoute.project(homes,1,nil,raw,rawTarget,owner.root);assert(g.key~=raw.key and g.actionKey=="homePortalExit"and target==gate.exit and g.destination[3]==9.5,"P0 shop route did not lead to inner exit")
local client={key="paint",kind="Job",destination={0,3,68},labelKey="job",areaKey="client",available=true,near=false}
g,target=PortalRoute.project(homes,1,nil,client,rawTarget,owner.root);assert(g.actionKey=="homePortalExit","P0 paint route did not lead to exit")
hold(exit,owner);assert(z(owner)==16 and writes==0,"Fresh owner exit failed or wrote profile")
g,target=PortalRoute.project(homes,1,nil,client,rawTarget,owner.root);assert(g==client and target==rawTarget,"Exit did not resume actual paint route")
local outsideStation={key="courier",kind="Courier",roomName="Home_1",address=304,destination={10,3,20},labelKey="districtCourier",areaKey="districtCourier",available=true,near=false}
g=PortalRoute.project(homes,1,nil,outsideStation,rawTarget,owner.root);assert(g==outsideStation and g.address==304,"Outside station parent mistaken for indoor destination")
local indoor={key="workshop",kind="Workshop",roomName="Home_1",destination={10,3,-8},labelKey="workshopDesk",areaKey="workshopDesk",available=true,near=false}
g=PortalRoute.project(homes,1,nil,indoor,rawTarget,owner.root);assert(g.actionKey=="homePortalEnter","Workshop route did not lead to entrance")
gate.entry.Parent=nil;assert(PortalRoute.project(homes,1,nil,homeGoal,rawTarget,owner.root)==nil,"Partial geometry invented path through gate");gate.entry.Parent=gate.folder
local actualSize=leaf.Size;leaf.Size=vec(1,1,1);assert(PortalRoute.project(homes,1,nil,homeGoal,rawTarget,owner.root)==nil,"Partial leaf published a route");local oldZ=z(owner);hold(entry,owner);assert(z(owner)==oldZ,"Malformed gate still permitted entry");leaf.Size=actualSize
assert(leaf.CanCollide and leaf.Transparency==0,"Owner movement opened the door globally")
-- Actual VisitService is still sole guest admission authority.
for _,p in members do p.profile.onboarding={step="DONE",completed=true} end
VisitService.start(profiles)
local bell=owner.home.model:FindFirstChild("VisitBell"):FindFirstChild("HomeVisit")
local function command(p,k,v)now+=1;remote.OnServerEvent:Fire(p,k,v)end
local function ring(p)now+=1;bell.Triggered:Fire(p)end
at(guest,0,3,14);ring(guest);assert(not World.guestHome(2),"Private visit bypassed")
command(owner,"policy","Public");ring(guest);assert(World.guestHome(2)==private and z(guest)==9.5,"Actual public visit did not pass fixed gate")
at(third,0,3,14);at(fourth,0,3,14);at(fifth,0,3,14);ring(third);ring(fourth);ring(fifth);assert(#World.guestIds(private)==3 and not World.guestHome(5),"Gate changed visitor capacity")
local ownGoal={key="home2",kind="Home",destination={64,3,0},labelKey="goToHome",areaKey="homeTitle",available=true,near=false}
g,target=PortalRoute.project(homes,2,guest.snapshot.visiting,ownGoal,rawTarget,guest.root)
assert(g.actionKey=="homePortalExit"and target==gate.exit,"Admitted guest had no exit leg")
local before=writes;hold(exit,guest);assert(z(guest)==16 and not World.guestHome(2)and writes==before,"Guest exit did not clear exact membership or wrote profile")
g=PortalRoute.project(homes,2,guest.snapshot.visiting,ownGoal,rawTarget,guest.root);assert(g.actionKey=="homePortalEnter"and g.destination[1]>60,"Guest exit did not continue to own home")
command(owner,"policy","Private");assert(not World.guestHome(3)and not World.guestHome(4)and z(third)==16 and z(fourth)==16,"Policy revocation stranded guest behind gate")
at(guest,0,3,10);hold(exit,guest);assert(z(guest)==10 and World.isPrivateIntrusion(guest.root.Position,2),"Unauthed root was treated as an admitted guest")
assert(World.returnHome(guest,guest.home)and guest.root.Position.X==64 and not World.guestHome(2),"Existing intrusion return/respawn safe location changed")
command(owner,"policy","Friends");at(guest,0,3,14);guest.friend=false;ring(guest);assert(not World.guestHome(2),"Unconfirmed friend admitted")
guest.friend=true;ring(guest);assert(World.guestHome(2)==private,"Confirmed friend lost entry")
command(owner,"policy","InviteOnly");assert(not World.guestHome(2),"Policy switch retained membership")
command(owner,"invite",2);command(guest,"accept",guest.snapshot.invite.id);assert(World.guestHome(2)==private,"Explicit invite lost gate entry")
local oldChar=guest.Character;bindDeath(guest);guest.CharacterAdded:Fire(oldChar);exit.PromptButtonHoldBegan:Fire(guest);now+=.4;guest.hum.Health=0;guest.hum.Died:Fire();assert(not World.guestHome(2),"Actual death hook retained guest membership");guest.Character,guest.root,guest.hum=newCharacter(vec(64,3,0));guest.CharacterAdded:Fire(guest.Character);exit.Triggered:Fire(guest)
assert(guest.root.Position.X==64 and not World.guestHome(2),"Death/respawn old hold moved new avatar");oldChar:Destroy()
command(owner,"invite",2);command(guest,"accept",guest.snapshot.invite.id);assert(World.guestHome(2)==private)
Players.PlayerRemoving:Fire(owner);assert(not World.guestHome(2)and z(guest)==16,"Host disconnect stranded guest");owner.Parent=nil;gate.folder:Destroy();assert(private.model:FindFirstChild("PrivateHomeGate")==nil,"Gate not destroyed")
assert(guest.profile.wallet.dollars==0 and guest.profile.progression.xp==0 and owner.profile.wallet.dollars==0,"Portal sent money/reward")
for _,lang in {"en","ru"}do for _,k in {"homePortalDoor","homePortalEntry","homePortalEnter","homePortalExit"}do if k~="homePortalEntry"then assert(Strings.text(lang,k)~=k,"Missing portal localization")end end end
print("PASS actual World + gate geometry OFF/ON, opaque/collision AABB, owner hold/side/identity, real Visit policies/capacity/revoke/rejoin/exit, route legs and no reward/write")
'''
# World is initialized twice to test the real startup switch. Services close over
# each live World definition; no game client or external traffic.
source=fixture+scene+world+'\nlocal World\n'+portal+visit+route+death+projection+checks
with tempfile.NamedTemporaryFile('w', suffix='.luau', dir=ROOT/'.tools') as f:
    f.write(source);f.flush();subprocess.run([str(ROOT/'.tools/bin/luau'),f.name],cwd=ROOT,check=True)

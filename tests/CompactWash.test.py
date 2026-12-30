#!/usr/bin/env python3
"""Actual compact van factory, road controller, owner prompt, garage and wash in a local engine fixture."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
def body(path, marker, end):
    text = (ROOT / path).read_text()
    return text[text.index(marker):text.rindex(end)]

fixture = r'''
local Profile=require("../src/server/Domain/Profile")
local Strings=require("../src/shared/Strings")
local Move=require("../src/server/Domain/MovingJob")
local Economy=require("../src/server/Domain/Economy")
local VanMotion=require("../src/server/Domain/VanMotion")
local now=0
local os={clock=function()return now end}
local function signal()
 local active,once={},{}
 local s={}
 function s:Connect(cb)
  active[cb]=true
  return {Disconnect=function()active[cb]=nil end}
 end
 function s:Once(cb)once[cb]=true end
 function s:Fire(...)
  for cb in table.clone(active) do if active[cb] then cb(...) end end
  for cb in table.clone(once) do once[cb]=nil;cb(...) end
 end
 function s:count() local n=0;for _ in active do n+=1 end;return n end
 return s
end
local Players={players={}}
function Players:GetPlayers()return self.players end
local RunService={Heartbeat=signal()}
local Vector3={}
local vm={}
function Vector3.new(x,y,z)return setmetatable({X=x or 0,Y=y or 0,Z=z or 0},vm)end
function vm.__index(v,k)if k=="Magnitude"then return math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z)end end
function vm.__add(a,b)return Vector3.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
function vm.__sub(a,b)return Vector3.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
function vm.__mul(a,b)return Vector3.new(a.X*b,a.Y*b,a.Z*b)end
function vm.__eq(a,b)return a.X==b.X and a.Y==b.Y and a.Z==b.Z end
Vector3.zero=Vector3.new(0,0,0)
local Vector2={new=function(x,y)return{x=x,y=y}end}
local CFrame={}
local frame={}
local frameMeta={}
function frameMeta.__eq(a,b)return a.Position==b.Position and a.yaw==b.yaw end
-- Avoid recursively composing the final rotation in the fixture itself.
function frameMeta.__mul(a,b)
 local x,z=b.Position.X,b.Position.Z
 local c,s=math.cos(a.yaw),math.sin(a.yaw)
 return frame(a.Position+Vector3.new(c*x+s*z,b.Position.Y,-s*x+c*z),a.yaw+b.yaw)
end
frame=function(p,yaw)return setmetatable({Position=p,yaw=yaw,LookVector=Vector3.new(-math.sin(yaw),0,-math.cos(yaw))},frameMeta)end
function CFrame.new(x,y,z)return frame(if type(x)=="table" then x else Vector3.new(x or 0,y or 0,z or 0),0)end
function CFrame.Angles(_,y,_)return frame(Vector3.new(0,0,0),y)end
local colorMT={}
colorMT.__index=colorMT
function colorMT:Lerp(other,t)return setmetatable({r=self.r+(other.r-self.r)*t,g=self.g+(other.g-self.g)*t,b=self.b+(other.b-self.b)*t},colorMT)end
local Color3={fromRGB=function(r,g,b)return setmetatable({r=r,g=g,b=b},colorMT)end}
local UDim2={fromScale=function(a,b)return{a,b}end}
local Enum=setmetatable({},{__index=function(t,k)local v=setmetatable({},{__index=function(_,q)return q end});rawset(t,k,v);return v end})
local RaycastParams={new=function()return{}end}
local methods={}
local mt={}
function mt.__index(o,k)
 if k=="Position" and o.p.CFrame then return o.p.CFrame.Position end
 return methods[k] or o.p[k]
end
function mt.__newindex(o,k,v)
 local previous=o.p[k]
 if previous==v then return end
 if k=="Parent" and previous then
  local index=table.find(previous.children,o)
  if index then table.remove(previous.children,index)end
 end
 o.p[k]=v
 if k=="Parent" then
  if previous then previous.ChildRemoved:Fire(o)end
  if v then table.insert(v.children,o);v.ChildAdded:Fire(o)end
 end
 local event=o.properties[k]
 if event then event:Fire()end
end
function methods:IsA(kind)return self.ClassName==kind or(kind=="BasePart"and(self.ClassName=="Part"or self.ClassName=="VehicleSeat"))end
function methods:FindFirstChild(name)for _,n in self.children do if n.Name==name then return n end end end
function methods:FindFirstChildOfClass(kind)for _,n in self.children do if n:IsA(kind)then return n end end end
function methods:GetChildren()return table.clone(self.children)end
function methods:IsDescendantOf(root)local n=self.Parent;while n do if n==root then return true end;n=n.Parent end;return false end
function methods:GetAttribute(key)return self.attrs[key]end
function methods:SetAttribute(key,val)
 if self.attrs[key]==val then return end
 self.attrs[key]=val
 if self.attrSignals[key]then self.attrSignals[key]:Fire()end
end
function methods:GetAttributeChangedSignal(key)if not self.attrSignals[key]then self.attrSignals[key]=signal()end;return self.attrSignals[key]end
function methods:GetPropertyChangedSignal(key)if not self.properties[key]then self.properties[key]=signal()end;return self.properties[key]end
function methods:Destroy()
 if self.dead then return end
 self.dead=true
 self.Destroying:Fire()
 for _,n in self:GetChildren()do n:Destroy()end
 self.Parent=nil
end
function methods:Sit(hum)self.Occupant=hum;hum.SeatPart=self end
local Instance={}
local allPrompts={}
function Instance.new(class)
 local o=setmetatable({p={ClassName=class,Name=class,Enabled=true,Destroying=signal(),ChildAdded=signal(),ChildRemoved=signal()},attrs={},children={},properties={},attrSignals={}},mt)
 if class=="ProximityPrompt"then
  o.PromptButtonHoldBegan,o.PromptButtonHoldEnded,o.Triggered=signal(),signal(),signal()
  table.insert(allPrompts,o)
 elseif class=="RemoteEvent"then o.OnServerEvent=signal()
 elseif class=="BindableEvent"then o.Event=signal()
  o.Fire=function(self,...)self.Event:Fire(...)end
 end
 return o
end
local workspace=Instance.new("Folder")
local blocked=false
function workspace:Raycast(origin,delta,filter)
 assert(type(origin)=="table"and type(delta)=="table"and filter.FilterType=="Exclude","Actual owner pending LOS missing")
 return if blocked then{}else nil
end
local function child(parent,class,name)
 local x=Instance.new(class);x.Name,x.Parent=name,parent;return x
end
local function actor(id,home)
 local p=Instance.new("Player")
 -- Players is a service stand-in, not an ordinary hierarchy object.
 p.p.Parent=Players
 p.UserId=id;p.CharacterAdded=signal();p.CharacterRemoving=signal()
 local c=child(workspace,"Model","Avatar")
 local hum=child(c,"Humanoid","Humanoid")
 hum.Health=100
 local root=child(c,"Part","HumanoidRootPart")
 root.CFrame=CFrame.new(home.origin)
 p.Character=c;p:SetAttribute("ProfileStatus","Ready")
 return p,hum,root
end
'''
# Each production module is put in its own lexical scope, just as require does.
scene = body("src/server/CourierScene.luau", "local Scene = {}", "return Scene")
owner = body("src/server/OwnerPrompt.luau", "local OwnerPrompt = {}", "return OwnerPrompt")
drive = body("src/server/RoadDrive.luau", "local Drive = {}", "return Drive")
wash = body("src/server/CompactWash.luau", "local Wash = {}", "return Wash")
starter = body("src/server/StarterVehicleService.luau", "local Service = {}", "return Service")
sources = (
    "local Scene=(function()\n"+scene+"\nreturn Scene end)()\n"
    "local OwnerPrompt=(function()\n"+owner+"\nreturn OwnerPrompt end)()\n"
    "local Drive=(function()\n"+drive+"\nreturn Drive end)()\n"
    "local Wash=(function()\n"+wash+"\nreturn Wash end)()\n"
    "local Starter=(function()\n"+starter+"\nreturn Service end)()\n"
)
checks = r'''
local function make(id,enabled,owned)
 local home={model=child(workspace,"Model","Home"..id),origin=Vector3.new(0,0,id*128)}
 home.spawn={Position=home.origin}
 local owner,hum,root=actor(id,home)
 home.model:SetAttribute("OwnerUserId",id)
 local profile=Profile.new(id)
 profile.onboarding={step="DONE",completed=true}
 profile.movesCompleted=1
 profile.wallet.dollars=Move.compactPrice
 profile.schemaVersion=9
 if owned then assert(Economy.buyCompact(profile),"Could not seed valid previously purchased own van")end
 local available,calls=true,0
 local profiles={changed=signal()}
 function profiles.home(p)return if p==owner then home else nil end
 function profiles.read(p)return if p==owner and available then profile else nil end
 function profiles.change(_,mutate,guard)
  assert(guard(),"Wrong existing mutation guard")
  calls+=1
  assert(mutate(profile),"Existing mutation failed")
 end
 Players.players={owner}
 Starter.start(profiles,enabled)
 local garage=assert(home.model:FindFirstChild("PersonalGarage"),"Actual garage missing")
 local model=garage:FindFirstChild("CompactVan")
 local ctx={home=home,owner=owner,hum=hum,root=root,profile=profile,profiles=profiles,garage=garage,
  model=model,available=function(v)available=v end,calls=function()return calls end}
 if model then
  ctx.seat=assert(model:FindFirstChild("Driver"),"Actual compact driver missing")
  ctx.start=ctx.seat.CFrame
  ctx.parking=garage:FindFirstChild("Parking"):FindFirstChild("Plate")
  ctx.hood=model:FindFirstChild("Hood")
  ctx.initial=ctx.hood.Color
 end
 return ctx
end
local function washPrompt(ctx)
 for _,p in ctx.parking:GetChildren()do if p:GetAttribute("ActionKey")=="garageWash"then return p end end
end
local function findKey(part,key)
 for _,p in part:GetChildren()do if p:GetAttribute("ActionKey")==key then return p end end
end
local function tick(ctx,t,steps)
 for _=1,steps do
  now+=.1
  ctx.seat:FindFirstChild("RideInput").OnServerEvent:Fire(ctx.owner,t,0)
  RunService.Heartbeat:Fire(.1)
 end
end
local function drive(ctx,steps)
 ctx.seat:Sit(ctx.hum)
 tick(ctx,1,steps)
 ctx.seat.Occupant=nil;ctx.hum.SeatPart=nil
end
local offer=make(3,true,false)
assert(not offer.model and not offer.garage:FindFirstChild("Wash"),"Feature created a vehicle or work for a non-owner")
local off=make(4,false,true)
drive(off,80)
assert(off.model:GetAttribute("WashDirtLevel")==nil and off.hood.Color==off.initial and not washPrompt(off),"OFF feature changed own van or prompts")
off.garage:Destroy()
local c=make(5,true,true)
assert(c.model:GetAttribute("WashDirtLevel")==0 and c.hood.Color==c.initial and not washPrompt(c),"Clean van was not clean")
local money,revision,xp,rep,schema=c.profile.wallet.dollars,c.profile.revision,c.profile.progression.xp,c.profile.progression.reputation,c.profile.schemaVersion
local clean={}
for _,p in c.model:GetChildren()do if p:IsA("BasePart") then clean[p]=p.Color end end
-- A real occupied RoadDrive session is the only source of cosmetic mileage.
c.seat:Sit(c.hum)
tick(c,0,15)
assert(c.model:GetAttribute("WashDirtLevel")==0,"Stationary inputs made dirt")
tick(c,1,50)
assert(c.model:GetAttribute("WashDirtLevel")>=1 and c.hood.Color~=c.initial and not washPrompt(c),"Real moving owned van did not gain visible dirt / offered wash while driving")
tick(c,1,320)
assert(c.model:GetAttribute("WashDirtLevel")==3,"Dirt was not bounded")
c.seat.Occupant=nil;c.hum.SeatPart=nil
assert(not washPrompt(c),"Distant parked van offered wash")
-- Existing ordinary E recall, not new wash logic, returns an empty van.
local recall=assert(findKey(c.parking,"garageRecall"),"Existing return-to-parking action missing")
c.root.CFrame=CFrame.new(c.parking.Position+Vector3.new(0,0,2.5))
now+=1;recall.PromptButtonHoldBegan:Fire(c.owner);now+=.4;recall.Triggered:Fire(c.owner)
assert(c.seat.CFrame==c.start and c.model:GetAttribute("WashDirtLevel")==3,"Recall altered cosmetic mileage")
local prompt=assert(washPrompt(c),"Dirt parked owner did not receive optional wash")
assert(prompt.KeyboardKeyCode=="F" and prompt:GetAttribute("Owner")==c.owner.UserId
 and prompt:GetAttribute("ActionKey")=="garageWash" and prompt.HoldDuration==.8
 and Strings.text("en",prompt:GetAttribute("ActionKey"))=="Wash your van"
 and Strings.text("ru",prompt:GetAttribute("ActionKey"))=="Помыть фургон"
 and Strings.text("ru",prompt:GetAttribute("CaptionKey"))=="Пустой фургон на парковке · бесплатно",
 "Actual wash prompt failed owner, explicit key or localization")
local pose=c.seat.CFrame
local function begin(who)
 now+=1;prompt.PromptButtonHoldBegan:Fire(who or c.owner)
end
local function trigger(delay,who)
 now+=delay;prompt.Triggered:Fire(who or c.owner)
end
local function unchanged(message)
 assert(c.model:GetAttribute("WashDirtLevel")==3 and c.hood.Color~=c.initial and c.seat.CFrame==pose,message)
end
trigger(.8);unchanged("Unheld prompt washed van")
begin(offer.owner);trigger(.8,offer.owner);unchanged("Foreign owner washed van")
begin();now+=.1;prompt.PromptButtonHoldEnded:Fire(c.owner);trigger(.8);unchanged("Early release retained wash token")
begin();trigger(.1);unchanged("Instant wash advanced")
begin();trigger(5);unchanged("Expired wash advanced")
begin();blocked=true;trigger(.8);blocked=false;unchanged("Blocked wash advanced")
begin();c.root.CFrame=CFrame.new(c.parking.Position+Vector3.new(500,0,0));trigger(.8);unchanged("Far actor washed van");c.root.CFrame=CFrame.new(c.parking.Position+Vector3.new(0,0,2.5))
begin();c.hum.Health=0;trigger(.8);c.hum.Health=100;unchanged("Dead avatar washed van")
begin();c.available(false);trigger(.8);c.available(true);unchanged("Unavailable profile washed van")
begin();local before=c.owner.Character;c.owner.Character=offer.owner.Character;trigger(.8);c.owner.Character=before;unchanged("New avatar inherited hold")
begin();c.owner:SetAttribute("ProfileStatus","Saving");assert(not washPrompt(c),"Saving profile offered wash")
c.owner:SetAttribute("ProfileStatus","Ready");prompt=assert(washPrompt(c),"Ready profile did not recover optional wash");trigger(.8);unchanged("Saving reset token failed")
begin();local trip=child(c.seat,"BindableEvent","ParcelTravel");assert(not washPrompt(c),"Leased van offered wash")
trip:Destroy();prompt=assert(washPrompt(c),"Lease release did not recover wash");trigger(.8);unchanged("Lease changes did not clear pending wash")
local moving=child(c.home.model,"Folder","Moving");moving:SetAttribute("Phase","Offer")
prompt=assert(washPrompt(c),"Empty offer blocked wash")
begin();moving:SetAttribute("Phase","Carry");assert(not washPrompt(c),"Active cargo offered wash")
moving:SetAttribute("Phase","Paid");prompt=assert(washPrompt(c),"Completed moving failed to recover wash");trigger(.8);unchanged("Active moving phase retained token")
begin();c.seat:SetAttribute("ParcelInHands",true);assert(not washPrompt(c),"Cargo hands offered wash")
c.seat:SetAttribute("ParcelInHands",nil);prompt=assert(washPrompt(c),"Freed cargo did not recover wash");trigger(.8);unchanged("Cargo state retained hold")
begin();c.seat.CFrame=CFrame.new(c.start.Position+Vector3.new(5,0,0));assert(not washPrompt(c),"Away van offered wash")
c.seat.CFrame=pose;prompt=assert(washPrompt(c),"Returned van did not recover wash");trigger(.8);unchanged("Away-and-return retained hold")
begin();c.seat:Sit(c.hum);assert(not washPrompt(c),"Occupied van offered wash");c.seat.Occupant=nil;c.hum.SeatPart=nil
prompt=assert(washPrompt(c),"Released empty seat did not recover wash");trigger(.8);unchanged("Occupancy change retained hold")
begin();c.seat:SetAttribute("CourierOwner",offer.owner.UserId);assert(not washPrompt(c),"Foreign driver showed wash")
c.seat:SetAttribute("CourierOwner",c.owner.UserId);prompt=assert(washPrompt(c),"Owner recovery hid wash");trigger(.8);unchanged("Ownership change retained hold")
begin();c.model.Parent=off.home.model;assert(not washPrompt(c),"Stale model showed wash")
c.model.Parent=c.garage;prompt=assert(washPrompt(c),"Current model recovery hid wash");trigger(.8);unchanged("Stale model round-trip retained hold")
begin();c.profile.ownsCompact=false;trigger(.8);c.profile.ownsCompact=true;unchanged("Unowned profile washed van")
local atelier=child(c.home.model,"Folder","Atelier");atelier:SetAttribute("Phase","Ready")
begin();atelier:SetAttribute("Phase","Carry");assert(not washPrompt(c),"Carrying supplies offered wash")
atelier:SetAttribute("Phase","Ready");prompt=assert(washPrompt(c),"Released supplies hid wash");trigger(.8);unchanged("Carried supplies retained hold")
-- Long enough completed hold remains valid when End arrives before Triggered.
begin();now+=.1;prompt.PromptButtonHoldEnded:Fire(offer.owner);now+=.7;prompt.PromptButtonHoldEnded:Fire(c.owner);prompt.Triggered:Fire(c.owner)
assert(c.model:GetAttribute("WashDirtLevel")==0 and not washPrompt(c) and c.seat.CFrame==pose,"Confirmed wash moved van or did not clean")
for p,colour in clean do assert(p.Color==colour,"Wash did not restore exact body colour")end
prompt.Triggered:Fire(c.owner)
assert(c.model:GetAttribute("WashDirtLevel")==0,"Old wash replay changed clean van")
assert(c.profile.wallet.dollars==money and c.profile.revision==revision and c.profile.progression.xp==xp and c.profile.progression.reputation==rep and c.profile.schemaVersion==schema and c.calls()==0,"Cosmetic wash changed persisted rewards")
local priorListeners=RunService.Heartbeat:count()
c.garage:Destroy()
assert(prompt.dead and c.seat:GetPropertyChangedSignal("CFrame"):count()==0 and c.owner:GetAttributeChangedSignal("ProfileStatus"):count()==0 and RunService.Heartbeat:count()==priorListeners,"Garage cleanup leaked wash listeners")
prompt.Triggered:Fire(c.owner)
print("PASS CompactWash: actual OFF parity, owned clamped mileage, empty parking, hold/LOS/ownership/lease lifecycle, localized prompt, bounded colors, no writes")
'''
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools") as script:
    script.write(fixture + sources + checks)
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], check=True)

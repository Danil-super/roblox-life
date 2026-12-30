"""Run the courier's actual spatial checks and payout callback through Saving."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
service = (root / "src/server/CourierService.luau").read_text()
checks = service[service.index("local function canReach("):service.index("local draw:")]
stage_code = service[service.index("local lastStage:"):service.index("local function prompt(")]
start = service.index("prompt(", service.index('elseif phase == "Handover" then'))
callback = service[start:service.index("\n\t\t\tend\n\t\tend", start)]
fixture = """
local Profile=require("../src/server/Domain/Profile")
local Economy=require("../src/server/Domain/Economy")
local data=Profile.new(9)
local mt={__sub=function(a,b)return {Magnitude=math.abs(a.x-b.x)} end}
local function point(x)return setmetatable({x=x},mt) end
local root={Position=point(0),IsA=function()return true end}
local hum={Health=100}
local char={IsDescendantOf=function()return true end,FindFirstChild=function()return root end,FindFirstChildOfClass=function()return hum end}
local status="Ready"
local Players={}
local owner={Parent=Players,Character=char,GetAttribute=function()return status end}
local home={model={}}
local folder={Parent=home.model}
local blocked=false
local workspace={Raycast=function()return if blocked then {} else nil end}
local RaycastParams={new=function()return {} end}
local Enum={RaycastFilterType={Exclude=1}}
local destination={Position=point(0),CFrame=1}
local seat={Position=point(3)}
local fleetSeat=seat
local returningFleet=false
local function returnFleetWhenEmpty()end
local phase,sequence,busy,driven="Handover",1,false,false
local attempt="existing"
local CFrame={new=function()return 1 end}
local moving=MOVING
local settle=if moving then Economy.completeMove else Economy.deliverParcel
local function count(p)return (if moving then p.movesCompleted else p.parcelsDelivered) or 0 end
local groundOffset=1
local paid,calls=0,0
local function cargo()paid+=1 end
local function draw()end
local captured
local riding=false
local function rider()return riding end
local published={}
function folder:SetAttribute(k,v)assert(k=="RouteStage");table.insert(published,v)end
local function prompt(_,key,_,cb)assert(key==(if moving then "moveSubmit" else "courierSubmit"));captured=cb end
local available=true
local profiles={home=function()return home end,
 read=function()return if available then data else nil end,
 change=function(_,mutate,guard)
  status="Saving" -- ProfileService.change sets this before evaluating the guard.
  if guard() then
   assert(mutate(data));calls+=1;available=false
  end
  status="Ready"
 end}
"""
cases = """
phase="Loaded";publishStage();publishStage()
riding=true;publishStage();driven=true;publishStage()
riding=false;publishStage()
seat.Position=point(15);publishStage();riding=true;publishStage()
assert(table.concat(published,",")=="Mount,Ride,Unload,Mount,Ride","Dock, dismount or repeated movement published an incorrect stage")
phase,driven="Handover",false;publishStage()
captured(root);assert(calls==0,"Never rode with this parcel")
driven=true;seat.Position=point(15);captured(root);assert(calls==0,"Bike at wrong address")
seat.Position=point(3);root.Position=point(19);captured(root);assert(calls==0,"Distant recipient interaction")
root.Position=point(1);hum.Health=0;captured(root);assert(calls==0,"Dead courier was paid")
hum.Health=100;blocked=true;captured(root);assert(calls==0,"Obstructed interaction")
blocked=false;assert(canReach({},destination)==nil,"Foreign courier")
captured(root);assert(calls==1 and phase=="Handover" and paid==0 and data.wallet.dollars==(if moving then 120 else 45),"Saving guard or lost acknowledgement broke settlement")
available=true;captured(root);assert(calls==1 and phase=="Paid" and paid==1,"Retry did not confirm the existing reward")
"""
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=root / ".tools") as script:
    for moving in ("false", "true"):
        script.write("do\n" + fixture.replace("MOVING", moving) + checks + stage_code + callback + cases + "\nend\n")
    script.flush()
    subprocess.run([str(root / ".tools/bin/luau"), script.name], check=True)
print("PASS courier handover: address, driver, distance, LOS, Saving guard and exact retry")

# Check the offered address and feed its labels through the server sorting callbacks.
quote = service.split("local nextOrder = sequence + 1", 1)[1].split("\n\t\t\t\tend", 1)[0]
sort = service.split('elseif phase == "Sort" then', 1)[1].split('elseif phase == "Pack" then', 1)[0]
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=root / ".tools") as script:
    script.write("""
local Config=require("../src/server/Domain/EconomyConfig")
for sequence=0,11 do
 local nextOrder=sequence+1
 local nearPost,farPost={},{}
 local baseAddress=104
 local destination,address,labels,terms
 local folder={SetAttribute=function(self,key,value)self[key]=value end}
""" + quote + """
 local far=nextOrder%4==0
 assert(destination==(if far then farPost else nearPost) and folder.Address==(if far then 304 else 104))
 assert(folder.AcrossStreet==far and folder.SortRequired==(nextOrder%3==0) and folder.Fragile==(nextOrder%2==0))
 assert(folder.OfferPay==(if folder.Fragile then 65 else 45))
 if not labels then continue end
 assert(labels[1]==address or labels[2]==address)
 local phase,sortHint="Sort","courierMatchLabel"
 local dispatchBoxes,actions={},{}
 local free=false
 local function handsFree()return free end
 local folder,depot,root={},{CFrame=1},{CFrame=2}
 local handOffset,groundOffset=1,1
 local loads,destroyed=0,0
 local function cargo(parent,_,weld)
  assert(parent==folder and weld==(if terms.fragile then nil else root));loads+=1
 end
 local function draw()end
 for _,number in labels do
  table.insert(dispatchBoxes,{PrimaryPart={},GetAttribute=function()return number end,
   Destroy=function()destroyed+=1 end})
 end
 local function prompt(carton,key,hint,cb,alternate,label)
  local i=if alternate then 2 else 1
  assert(carton==dispatchBoxes[i].PrimaryPart and key=="courierChooseBox" and hint==sortHint and label==labels[i])
  actions[label]=cb
 end
""" + sort + """
 actions[address+1](root)
 assert(sortHint=="courierWrongLabel" and phase=="Sort" and loads==0 and destroyed==0)
 if not terms.fragile then
  actions[address](root)
  assert(phase=="Sort" and #dispatchBoxes==2 and loads==0,"Hands already occupied")
 end
 free=true;actions[address](root)
 assert(phase==(if terms.fragile then "Pack" else "Carry"))
 assert(loads==1 and destroyed==2 and #dispatchBoxes==0)
end
""")
    script.flush()
    subprocess.run([str(root / ".tools/bin/luau"), script.name], check=True)
print("PASS postal sorting: both labels, busy hands, wrong address, cleanup and fragile packing")

# Both packing choices go through the same held, owner-only prompt as pickup.
pack = service.split('elseif phase == "Pack" then', 1)[1].split('elseif phase == "Pickup" then', 1)[0]
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=root / ".tools") as script:
    script.write("""
local phase,packingHint="Pack","courierCeramicHint"
local actions,refreshes,boxes={},0,0
local folder,depot,groundOffset={},{CFrame=1},1
local function cargo(parent,_,weld)
 assert(phase=="Pickup" and parent==folder and weld==nil);boxes+=1
end
local function draw()refreshes+=1 end
local function prompt(target,key,hint,callback,alternate)
 assert(target==depot and hint==packingHint and (alternate==true)==(key=="courierPad"))
 actions[key]=callback
end
""" + pack + """
assert(actions.courierPickup==nil)
actions.courierPaper();assert(phase=="Pack" and packingHint=="courierRattle" and boxes==0)
actions.courierPad();assert(phase=="Pickup" and boxes==1 and refreshes==2)
""")
    script.flush()
    subprocess.run([str(root / ".tools/bin/luau"), script.name], check=True)
print("PASS ceramics packing: two choices, corrective hint and padded pickup")

leaving = service.split("local leaving = owner.CharacterRemoving:Connect(function()", 1)[1].split("\n\t\tend)", 1)[0]
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=root / ".tools") as script:
    script.write("""
local phase,sideways,blocked="Carry",true,true
local folder={Parent=true}
local depot,rack={CFrame=5},{CFrame=7}
local groundOffset,rackOffset=1,2
local targetFrame,weld,draws=nil,nil,0
local function cargo(parent,frame,target)
 assert(parent==folder);targetFrame,weld=frame,target
end
local function draw()draws+=1 end
local function respawn()
""" + leaving + """
end
respawn();assert(phase=="Pickup" and not sideways and not blocked and targetFrame==5 and weld==nil)
phase,sideways="Handover",true
respawn();assert(phase=="Loaded" and sideways and targetFrame==14 and weld==rack and draws==2)
""")
    script.flush()
    subprocess.run([str(root / ".tools/bin/luau"), script.name], check=True)
print("PASS moving wardrobe: reset hand rotation at depot, restore loaded rotation at handover")

binding = service[service.index("local function usePersonal("):service.index("draw = function()")]
release = service[service.index("local function releaseRide("):service.index("local terms =")]
trip_fixture = """
local function signal()
 local s={}
 function s:Connect(callback)
  self.callback=callback
  return {Disconnect=function()self.callback=nil end}
 end
 return s
end
local function node(class)
 local n={attrs={},children={}}
 function n:IsA(k)return k==class end
 function n:GetAttribute(k)return self.attrs[k] end
 function n:SetAttribute(k,v)self.attrs[k]=v end
 function n:FindFirstChild(k)return self.children[k] end
 return n
end
local owner={UserId=17};local home={model=node("Model")}
local moving=false
local parking=node("Folder");local model=node("Model")
home.model.children.PersonalTransport=parking;parking.children.PersonalRide=model
local saddle=node("VehicleSeat");local ownRack=node("BasePart")
model.children.Saddle,model.children.Rack=saddle,ownRack
local occupant=signal()
function saddle:GetPropertyChangedSignal(k)assert(k=="Occupant");return occupant end
local Instance={new=function(k)assert(k=="BindableEvent");return {Event=signal(),Destroy=function(self)self.destroyed=true end}end}
local fleetSeat,fleetRack={},{}
local seat,rack=fleetSeat,fleetRack
local trip,occupancy=nil,nil
local phase,driven,mounted,updates="Offer",false,false,0
local function rider()return mounted end
local function publishStage()updates+=1 end
"""
trip_cases = """
for _,kind in {"Bike","Scooter"} do
 model.attrs.Kind=kind;saddle.attrs.CourierOwner=owner.UserId
 assert(not usePersonal(nil),"Missing saved selection accepted")
 saddle.attrs.CourierOwner=100;assert(not usePersonal(kind),"Foreign transport")
 saddle.attrs.CourierOwner=owner.UserId;saddle.Occupant={};assert(not usePersonal(kind),"Occupied transport")
 saddle.Occupant=nil;model.children.Rack=nil;assert(not usePersonal(kind),"Missing own rack")
 model.children.Rack=ownRack
 assert(usePersonal(kind) and seat==saddle and rack==ownRack,"Failed to bind chosen ride")
 local old=trip;local move=trip.Event.callback
 mounted=true;phase="Carry";driven=false;move(100);assert(not driven,"Preloading mileage counted")
 mounted=false;phase="Loaded";move(100);assert(not driven,"Empty seat credited")
 mounted=true;move(31.9);assert(not driven,"Short trip accepted")
 move(.2);assert(driven,"Verified riding distance missed")
 releaseRide();assert(not occupancy and not occupant.callback and old.destroyed and not trip and seat==fleetSeat and rack==fleetRack,"Route release kept personal controls")
 driven=false;move(100);assert(not driven,"Released trip updated next order")
end
"""
starter = (root / "src/server/StarterVehicleService.luau").read_text()
starter = starter[starter.index("local function attach(owner:"):]
update_mount = starter[starter.index("local function updateMount()"):starter.index('seat:GetAttributeChangedSignal("ParcelInHands")')]
handover_flag = service[service.index('if trip then', service.index('folder:SetAttribute("Phase", phase)')):service.index('publishStage()', service.index('folder:SetAttribute("Phase", phase)'))]
mount_cases = """
local function phaseChanged(nextPhase)
 phase=nextPhase
 SET_FLAG
 updateMount()
end
seat=saddle;trip={}
phaseChanged("Loaded");assert(mount.Parent==seat,"Mount unavailable before ride")
seat.Occupant={};updateMount();assert(not mount.Parent,"Duplicate mount on occupied seat")
phaseChanged("Handover");seat.Occupant=nil;updateMount()
assert(not mount.Parent,"Dismount stole E from handover")
phaseChanged("Loaded");assert(mount.Parent==seat,"Respawn stranded driver")
seat.Occupant=nil;updateMount();phaseChanged("Handover");assert(not mount.Parent,"Late unload showed mount")
phaseChanged("Paid");assert(mount.Parent==seat,"Paid driver cannot ride away")
""".replace("SET_FLAG", handover_flag)
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=root / ".tools") as script:
    script.write(trip_fixture + release + binding + trip_cases + "\nlocal mount={}\n" + update_mount + mount_cases)
    script.flush()
    subprocess.run([str(root / ".tools/bin/luau"), script.name], check=True)
print("PASS personal parcel trip: ownership, matching rack, loaded driver mileage, release and stale callbacks")


# Run both ordinary postal routes and moving attachment in the actual service;
# isolated engine stand-ins allow exercising stale callbacks and save races.
service_body = service[service.index("local Service = {}"):].removesuffix("return Service\n")
scene_source = (root / "src/server/CourierScene.luau").read_text()
hands_free = scene_source[scene_source.index("function Scene.handsFree("):scene_source.index("local function part(")]
abandon_fixture = r"""
local Profile=require("../src/server/Domain/Profile")
local Economy=require("../src/server/Domain/Economy")
local Config=require("../src/server/Domain/EconomyConfig")
local Move=require("../src/server/Domain/MovingJob")
local Plans=require("../src/server/Domain/DistrictPlan")
local now,serial=0,0
local os={clock=function()return now end,time=function()return 100 end}
local Http={GenerateGUID=function(_,braces)assert(not braces);serial+=1;return "courier-attempt-"..serial end}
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
 function s:callback()return next(active) end
 function s:connected()return next(active)~=nil end
 function s:count()local n=0;for _ in active do n+=1 end;return n end
 return s
end
local vmt={}
local function v(x,y,z)return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},vmt) end
vmt.__add=function(a,b)return v(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
vmt.__sub=function(a,b)return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
local Vector3={new=v}
local fmt={}
local function frame(x,y,z)
 return setmetatable({Position=if type(x)=="table" then x else v(x,y,z)},fmt)
end
fmt.__mul=function(a,b)return frame(a.Position+b.Position) end
local CFrame={new=frame,Angles=function()return frame(0,0,0) end}
local Vector2={new=function()return {} end}
local Enum={KeyCode={F="F"},RaycastFilterType={Exclude=1},GamepadKeyCode={ButtonY="Y"}}
local RaycastParams={new=function()return {} end}
local nodes={}
local function new(kind)
 local props={Name=kind,ClassName=kind,attributes={},signals={},Destroying=signal(),Position=v(0,0,0)}
 local n={}
 setmetatable(n,{__index=props,__newindex=function(_,k,val)
  props[k]=val
  if k=="CFrame" then props.Position=val.Position end
  if k=="Sit" and val==false and props.SeatPart and not props.DeferDismount then
   local seat=props.SeatPart;props.SeatPart=nil;seat.Occupant=nil
   seat:GetPropertyChangedSignal("Occupant"):Fire()
  end
 end})
 function n:IsA(class)return class==kind or (class=="BasePart" and (kind=="VehicleSeat" or kind=="Part")) end
 function n:GetChildren()
  local list={}
  for _,child in nodes do if child.Parent==self then table.insert(list,child) end end
  return list
 end
 function n:FindFirstChild(name)for _,child in self:GetChildren() do if child.Name==name then return child end end end
 function n:FindFirstChildOfClass(class)for _,child in self:GetChildren() do if child:IsA(class) then return child end end end
 function n:IsDescendantOf(ancestor)local parent=self.Parent;while parent do if parent==ancestor then return true end;parent=parent.Parent end;return false end
 function n:GetAttribute(k)return props.attributes[k] end
 function n:SetAttribute(k,val)props.attributes[k]=val end
 function n:GetPropertyChangedSignal(k)
  props.signals[k]=props.signals[k] or signal();return props.signals[k]
 end
 function n:GetAttributeChangedSignal(k)return self:GetPropertyChangedSignal("attr:"..k) end
 function n:Destroy()
  if self.destroyed then return end
  self.Destroying:Fire()
  for _,child in self:GetChildren() do child:Destroy() end
  self.Parent=nil;self.destroyed=true
 end
 if kind=="ProximityPrompt" then n.PromptButtonHoldBegan,n.Triggered=signal(),signal() end
 if kind=="BindableEvent" then n.Event=signal() end
 if kind=="VehicleSeat" then
  function n:Sit(hum)
   assert(not self.Occupant and not hum.SeatPart);hum.Sit=true;hum.SeatPart=self;self.Occupant=hum
   self:GetPropertyChangedSignal("Occupant"):Fire()
  end
 end
 table.insert(nodes,n);return n
end
local function child(parent,kind,name)
 local n=new(kind);n.Parent,n.Name=parent,name;return n
end
local Instance={new=new}
local workspace=new("Workspace")
function workspace:Raycast()return nil end
local Players=new("Players")
function Players:GetPlayers()return{} end
Players.PlayerRemoving=signal()
local remote=child(workspace,"RemoteEvent","DistrictJobCommand")
remote.OnServerEvent=signal()
local RS={WaitForChild=function(_,key)assert(key=="DistrictJobCommand");return remote end}
local Scene={}
function Scene.post(folder,name,position)
 local group=child(folder,"Model",name)
 local p=child(group,"Part","Plate");p.CFrame=frame(position);return p
end
local function vehicle(folder,pose,van)
 local model=child(folder,"Model",if van then "CargoVan" else "CargoBike")
 local seat=child(model,"VehicleSeat",if van then "Driver" else "Saddle");seat.CFrame=pose
 local rack=child(model,"Part",if van then "Bay" else "Rack");rack.CFrame=pose
 if van then child(model,"Part","StrapAnchor") end
 return seat,rack
end
function Scene.bike(folder,pose)return vehicle(folder,pose,false) end
function Scene.van(folder,pose)return vehicle(folder,pose,true) end
function Scene.parcel(folder,pose,weld,fragile,open,address)
 local parcel=child(folder,"Model","Parcel")
 local box=child(parcel,"Part","Carton");box.CFrame=pose;parcel.PrimaryPart=box
 parcel.WeldTarget=weld;parcel.Open=open;parcel.Fragile=fragile;parcel:SetAttribute("Address",address)
 if weld then local joint=child(box,"WeldConstraint","CargoWeld");joint.Part0=weld end
 return parcel
end
function Scene.cabinet(folder,pose,weld,load,secured)
 local model=Scene.parcel(folder,pose,weld);model.Name="MovingCabinet"
 model.LoadId=load.id;model.Secured=secured
 return model
end
local RoadDrive={}
function RoadDrive.bind(actor,seat,_,_,_,_,allowed,moved,seating)
 seat:SetAttribute("CourierOwner",actor.UserId)
 seat.Input=child(seat,"RemoteEvent","RideInput")
 seat.CanDrive,seat.Moved=allowed,moved
 seat:GetPropertyChangedSignal("Occupant"):Connect(seating)
end
local contexts={}
local profiles={changed=signal()}
function profiles.home(actor)local ctx=contexts[actor];return if ctx and ctx.homeAvailable then ctx.home else nil end
function profiles.read(actor)local ctx=contexts[actor];return if ctx and ctx.available then ctx.data else nil end
function profiles.change(actor,mutate,guard)
 local ctx=contexts[actor];ctx.calls+=1
 if ctx.duringSave then ctx.duringSave() end
 actor:SetAttribute("ProfileStatus","Saving")
 assert(guard() and mutate(ctx.data),"Settlement rejected an authorized handover")
 actor:SetAttribute("ProfileStatus","Ready")
 if ctx.loseReply then ctx.available=false;return false,"Uncertain" end
 return true
end
"""
abandon_cases = r"""
Service.start(profiles)
assert(remote.OnServerEvent:connected(),"No ordinary courier abandon command")
local function abandon(ctx,token,actor,action)
 remote.OnServerEvent:Fire(actor or ctx.actor,action or "abandonCourier",token)
end
local function clone(x)
 if type(x)~="table" then return x end
 local c={};for k,v in x do c[k]=clone(v) end;return c
end
local function equal(a,b)
 if type(a)~="table" or type(b)~="table" then return a==b end
 for k,v in a do if not equal(v,b[k]) then return false end end
 for k in b do if a[k]==nil then return false end end
 return true
end
local uid=0
local function setup(order,mode,moveOrder,compact)
 uid+=1
 local actor=child(Players,"Player","Player"..uid);actor.UserId=uid
 actor:SetAttribute("ProfileStatus","Ready")
 actor.CharacterRemoving=signal()
 actor.Character=child(workspace,"Model","Character"..uid)
 local hum=child(actor.Character,"Humanoid","Humanoid");hum.Health=100
 local root=child(actor.Character,"Part","HumanoidRootPart");root.CFrame=frame(0,0,0)
 local room=child(workspace,"Model","Home_"..uid)
 local home={model=room,origin=v(0,0,0)}
 local data=Profile.new(uid);data.onboarding={completed=true,step="DONE"};data.parcelsDelivered=order-1
 local ctx={actor=actor,home=home,data=data,available=true,homeAvailable=true,calls=0,hum=hum,root=root,mode=mode}
 contexts[actor]=ctx
 if moveOrder then
  if compact then data.wallet.dollars=900 end
  for i=1,moveOrder-1 do assert(Economy.completeMove(data,i,100,Move.generated(uid,i).straps)) end
 end
 if compact then
  assert(Economy.buyCompact(data),"Fixture compact purchase failed")
  local garage=child(room,"Folder","PersonalGarage")
  local ownSeat,ownRack=Scene.van(garage,frame(-16,2,40))
  local van=ownSeat.Parent;van.Name="CompactVan";van:SetAttribute("Kind","Compact")
  ownSeat:SetAttribute("CourierOwner",uid)
  ctx.compactSeat,ctx.compactRack,ctx.compactModel=ownSeat,ownRack,van
  ctx.compactInput=child(ownSeat,"RemoteEvent","RideInput")
  ownSeat:GetPropertyChangedSignal("Occupant"):Connect(function()end)
  room:SetAttribute("CompactVanReady",true)
 end
 if mode~="Fleet" then
  data.starterVehicle=mode
  local parking=child(room,"Folder","PersonalTransport")
  local ownSeat,ownRack=Scene.bike(parking,frame(-6,2,35));local model=ownSeat.Parent;model.Name="PersonalRide";model:SetAttribute("Kind",mode)
  ownSeat:SetAttribute("CourierOwner",actor.UserId)
  ctx.ownSeat,ctx.ownRack,ctx.ownModel=ownSeat,ownRack,model
  ctx.ownInput=child(ownSeat,"RemoteEvent","RideInput")
  ctx.ownUpdates=0
  ownSeat:GetPropertyChangedSignal("Occupant"):Connect(function()ctx.ownUpdates+=1 end)
  room:SetAttribute("PersonalRideReady",true)
 end
 profiles.changed:Fire(actor)
 ctx.folder=assert(room:FindFirstChild("Courier"));ctx.moving=assert(room:FindFirstChild("Moving"))
 ctx.moveFleet=ctx.moving:FindFirstChild("CargoVan"):FindFirstChild("Driver")
 ctx.moveRack=ctx.moving:FindFirstChild("CargoVan"):FindFirstChild("Bay")
 ctx.moveStart=ctx.moveFleet.CFrame
 ctx.fleet=ctx.folder:FindFirstChild("CargoBike"):FindFirstChild("Saddle")
 ctx.fleetRack=ctx.folder:FindFirstChild("CargoBike"):FindFirstChild("Rack")
 ctx.seat=ctx.ownSeat or ctx.fleet
 return ctx
end
local function prompt(ctx,key,label)
 for _,p in nodes do
  if not p.destroyed and p.Parent and p.Parent.Parent and p:IsA("ProximityPrompt")
   and p:GetAttribute("Owner")==ctx.actor.UserId and p:GetAttribute("ActionKey")==key
   and (label==nil or p:GetAttribute("Extra")==label) then return p end
 end
 error("Missing prompt "..key.." at "..tostring(ctx.folder:GetAttribute("Phase")))
end
local function hold(ctx,key,label)
 local p=prompt(ctx,key,label)
 ctx.root.Position=p.Parent.Position
 p.PromptButtonHoldBegan:Fire(ctx.actor);now+=0.3
 return p.Triggered:callback()
end
local function use(ctx,key,label)hold(ctx,key,label)(ctx.actor) end
local function quote(ctx)
 local q={}
 for _,key in {"Address","OfferPay","AcrossStreet","SortRequired","Fragile"} do q[key]=ctx.folder:GetAttribute(key) end
 return q
end
local function activeCargo(ctx)
 local number=0
 for _,item in ctx.folder:GetChildren() do if item.Name=="Parcel" or item.Name=="DispatchParcel" then number+=1 end end
 return number
end
local function prepare(ctx,target)
 use(ctx,if ctx.ownSeat then "courierOwnAccept" else "courierAccept")
 local token=ctx.folder:GetAttribute("CancelToken")
 assert(type(token)=="string" and #token>0,"Active postal order has no attempt token")
 local phase=ctx.folder:GetAttribute("Phase")
 if phase=="Sort" then
  use(ctx,"courierChooseBox",ctx.folder:GetAttribute("Address")+1)
  if target=="Sort" then return token,"courierChooseBox",ctx.folder:GetAttribute("Address") end
  use(ctx,"courierChooseBox",ctx.folder:GetAttribute("Address"))
 end
 if ctx.folder:GetAttribute("Phase")=="Pack" then
  use(ctx,"courierPaper")
  if target=="Pack" then return token,"courierPad" end
  use(ctx,"courierPad")
 end
 if ctx.folder:GetAttribute("Phase")=="Pickup" then
  if target=="Pickup" then return token,"courierPickup" end
  use(ctx,"courierPickup")
 end
 assert(ctx.folder:GetAttribute("Phase")=="Carry")
 if target=="Carry" then return token,"courierStrap" end
 use(ctx,"courierStrap")
 assert(ctx.folder:GetAttribute("Phase")=="Loaded")
 if target=="Mount" then
  return token,if ctx.ownSeat then "courierUnload" else "courierMount"
 end
 if ctx.ownSeat then ctx.ownSeat:Sit(ctx.hum) else use(ctx,"courierMount") end
 if target=="Ride" then return token,"courierUnload" end
 local post=ctx.folder:FindFirstChild(if ctx.folder:GetAttribute("AcrossStreet") then "AcrossRecipient" else "Recipient"):FindFirstChild("Plate")
 ctx.seat.CFrame=frame(post.Position)
 if ctx.ownSeat then ctx.ownSeat:FindFirstChild("ParcelTravel").Event:Fire(32) else ctx.fleet.Moved(32) end
 assert(ctx.folder:GetAttribute("RouteStage")=="Unload")
 if target=="Unload" then return token,"courierUnload" end
 use(ctx,"courierUnload")
 assert(ctx.folder:GetAttribute("Phase")=="Handover")
 return token,"courierSubmit"
end
local function restored(ctx,offer,saved,calls)
 assert(ctx.folder:GetAttribute("Phase")=="Offer" and ctx.folder:GetAttribute("RouteStage")=="Offer" and ctx.folder:GetAttribute("CancelToken")==nil)
 assert(activeCargo(ctx)==0,"Reset orphaned job cargo/dispatch")
 assert(equal(quote(ctx),offer) and equal(saved,ctx.data) and ctx.calls==calls,"Reset changed the offer or durable profile")
 assert(Scene.handsFree(ctx.home.model,""),"Reset did not release its hands")
end
local seen={}
for _,mode in {"Fleet","Bike","Scooter"}do
 for _,order in {1,2,3,4,6}do
  local ctx=setup(order,mode)
  local offer,saved=quote(ctx),clone(ctx.data)
  abandon(ctx,"offer")
  assert(ctx.folder:GetAttribute("Phase")=="Offer" and ctx.calls==0)
  local targets={"Carry","Mount","Ride","Unload","Handover"}
  if order%3==0 then table.insert(targets,"Sort") end
  if order%2==0 then table.insert(targets,"Pack") end
  if order%3~=0 or order%2==0 then table.insert(targets,"Pickup") end
  for _,target in targets do
   local token,key,label=prepare(ctx,target)
   assert(not seen[token],"Reaccepted unpaid courier sequence reused old attempt")
   seen[token]=true
   local stale=hold(ctx,key,label)
   local oldCargo={}
   for _,item in ctx.folder:GetChildren() do if item.Name=="Parcel" or item.Name=="DispatchParcel" then table.insert(oldCargo,item) end end
   assert(#oldCargo>0)
   local trip=ctx.ownSeat and ctx.ownSeat:FindFirstChild("ParcelTravel")
   local tripCallback=trip and trip.Event:callback()
   local pose=ctx.seat.CFrame
   local mounted=ctx.hum.SeatPart
   abandon(ctx,token)
   restored(ctx,offer,saved,0)
   assert(ctx.fleet:FindFirstChild("RideInput")==ctx.fleet.Input)
   for _,item in oldCargo do assert(item.destroyed) end
   if ctx.ownSeat then
    assert(ctx.ownSeat.Parent==ctx.ownModel and ctx.ownSeat.CFrame==pose and ctx.ownSeat:FindFirstChild("RideInput")==ctx.ownInput)
    assert(ctx.hum.SeatPart==mounted and not ctx.ownSeat:FindFirstChild("ParcelTravel") and not ctx.ownSeat:GetAttribute("ParcelInHands"))
    assert(ctx.ownSeat:GetPropertyChangedSignal("Occupant"):count()==1,"Reset disconnected the private seat watcher or leaked courier occupancy")
    assert(trip and trip.destroyed,"Own trip was not released")
   else
    assert(ctx.fleet.CFrame==pose and not ctx.hum.SeatPart,"Fleet reset teleported or stranded rider")
   end
   now+=0.3;stale(ctx.actor);abandon(ctx,token)
   restored(ctx,offer,saved,0)
   -- The player's private ride and seat state may persist, but dismount before voluntarily starting a second delivery.
   if ctx.hum.SeatPart then ctx.hum.Sit=false end
   local fresh=prepare(ctx,if order%3==0 then "Sort" elseif order%2==0 then "Pack" else "Pickup")
   assert(fresh~=token and not seen[fresh])
   seen[fresh]=true
   local stage=ctx.folder:GetAttribute("RouteStage")
   if tripCallback then tripCallback(10000) end
   ctx.fleet.Moved(10000)
   stale(ctx.actor);abandon(ctx,token)
   assert(ctx.folder:GetAttribute("CancelToken")==fresh and ctx.folder:GetAttribute("RouteStage")==stage,"Old callback changed replacement trip")
   abandon(ctx,fresh)
   restored(ctx,offer,saved,0)
  end
 end
end
-- A private seat already leased to another route is not overwritten or cleaned up.
local occupied=setup(1,"Bike")
local unrelated=child(occupied.ownSeat,"BindableEvent","ParcelTravel")
occupied.ownSeat:SetAttribute("ParcelInHands",true)
use(occupied,"courierOwnAccept")
assert(occupied.folder:GetAttribute("Phase")=="Offer" and activeCargo(occupied)==0)
assert(not unrelated.destroyed and occupied.ownSeat:GetAttribute("ParcelInHands") and occupied.ownSeat:FindFirstChild("RideInput")==occupied.ownInput)
unrelated:Destroy();occupied.ownSeat:SetAttribute("ParcelInHands",nil)
local restoredToken=prepare(occupied,"Pickup");abandon(occupied,restoredToken)
-- An older profile cannot turn an already assigned later sequence into a replacement order.
local delayed=setup(6,"Fleet");local delayedToken=prepare(delayed,"Sort")
delayed.data.parcelsDelivered=2;abandon(delayed,delayedToken)
assert(delayed.folder:GetAttribute("CancelToken")==delayedToken and activeCargo(delayed)==2)
delayed.data.parcelsDelivered=5;abandon(delayed,delayedToken);assert(activeCargo(delayed)==0)
-- Explicit guard checks and an independently attached moving job.
local ctx=setup(1,"Bike");local peer=setup(1,"Scooter")
local token=prepare(ctx,"Carry")
local peerToken=prepare(peer,"Pickup")
ctx.moving:SetAttribute("Phase","Carry")
local movingCargo=child(ctx.moving,"Model","MovingCabinet")
local project=child(ctx.home.model,"Folder","Renovation");project:SetAttribute("Phase","Handover")
local projectCargo=child(project,"Model","ProjectParcel")
local before=clone(ctx.data)
abandon(ctx,token,peer.actor);abandon(ctx,token,nil,"abandonMoving");abandon(ctx,token,nil,"abandonLamp")
abandon(ctx,"wrong");abandon(ctx,nil);abandon(ctx,{});abandon(ctx,string.rep("x",37))
ctx.actor:SetAttribute("ProfileStatus","Saving");abandon(ctx,token);ctx.actor:SetAttribute("ProfileStatus","Ready")
ctx.available=false;abandon(ctx,token);ctx.available=true
ctx.homeAvailable=false;abandon(ctx,token);ctx.homeAvailable=true
ctx.hum.Health=0;abandon(ctx,token);ctx.hum.Health=100
ctx.actor.Parent=nil;abandon(ctx,token);ctx.actor.Parent=Players
assert(ctx.folder:GetAttribute("CancelToken")==token and activeCargo(ctx)==1 and ctx.calls==0)
assert(peer.folder:GetAttribute("CancelToken")==peerToken)
abandon(ctx,token)
assert(not movingCargo.destroyed and ctx.moving:GetAttribute("Phase")=="Carry" and not Scene.handsFree(ctx.home.model,""),
 "Courier reset destroyed another job or freed its hands")
assert(peer.folder:GetAttribute("CancelToken")==peerToken and activeCargo(peer)==1)
assert(project:GetAttribute("Phase")=="Handover" and not projectCargo.destroyed)
assert(equal(ctx.data,before))
ctx.moving:SetAttribute("Phase","Offer");movingCargo:Destroy();project:Destroy()
-- Respawn resets normal spatial progress but doesn't rotate the active cancellation token.
local t2=prepare(ctx,"Carry");ctx.actor.CharacterRemoving:Fire()
assert(ctx.folder:GetAttribute("Phase")=="Pickup" and ctx.folder:GetAttribute("CancelToken")==t2)
abandon(ctx,t2);assert(activeCargo(ctx)==0)
-- A late vehicle seating notification can redraw prompts during Saving without changing
-- this delivery attempt, owner, or Handover state. It must not invalidate an otherwise
-- valid transaction.
local late=setup(1,"Fleet");local lateToken=prepare(late,"Handover")
late.duringSave=function()
 late.fleet:GetPropertyChangedSignal("Occupant"):Fire()
 abandon(late,lateToken)
 assert(late.folder:GetAttribute("Phase")=="Handover" and late.folder:GetAttribute("CancelToken")==lateToken)
end
use(late,"courierSubmit")
assert(late.data.wallet.dollars==45 and late.calls==1 and late.folder:GetAttribute("Phase")=="Paid")
-- A successful handover with a lost reply must reconcile Paid, not issue a replacement for the same sequence.
local paidToken=prepare(ctx,"Handover")
ctx.duringSave=function()
 abandon(ctx,paidToken)
 assert(ctx.folder:GetAttribute("CancelToken")==paidToken and ctx.folder:GetAttribute("Phase")=="Handover")
end
ctx.loseReply=true
local oldSubmit=hold(ctx,"courierSubmit");oldSubmit(ctx.actor)
ctx.duringSave=nil
assert(ctx.calls==1 and not ctx.available and ctx.data.wallet.dollars==45)
abandon(ctx,paidToken);assert(ctx.folder:GetAttribute("CancelToken")==paidToken)
ctx.available=true
local paid=clone(ctx.data)
abandon(ctx,paidToken)
assert(ctx.folder:GetAttribute("Phase")=="Paid" and ctx.folder:GetAttribute("RouteStage")=="Paid" and not ctx.folder:GetAttribute("CancelToken"))
assert(equal(ctx.data,paid) and ctx.calls==1 and activeCargo(ctx)==1)
assert(not ctx.ownSeat:FindFirstChild("ParcelTravel") and not ctx.ownSeat:GetAttribute("ParcelInHands"))
oldSubmit(ctx.actor);abandon(ctx,paidToken);assert(equal(ctx.data,paid) and ctx.calls==1)
ctx.loseReply=false
local nextToken=prepare(ctx,"Handover")
assert(nextToken~=paidToken)
use(ctx,"courierSubmit")
assert(ctx.folder:GetAttribute("Phase")=="Paid" and ctx.data.parcelsDelivered==2 and ctx.data.wallet.dollars==110 and ctx.calls==2)
abandon(ctx,nextToken);assert(ctx.data.wallet.dollars==110 and ctx.calls==2)
Players.PlayerRemoving:Fire(peer.actor);abandon(peer,peerToken)
assert(peer.folder:GetAttribute("CancelToken")==peerToken,"Player removal left a callable reset handler")
print("PASS ordinary courier abandon: all active phases, same terms, held prompts, personal rides, stale callbacks, isolation and paid recovery")
-- Actual Moving route controls, independent of ordinary Courier.
local function cancelMove(ctx,token,actor,action)
 remote.OnServerEvent:Fire(actor or ctx.actor,action or "abandonMoving",token)
end
local function moveQuote(ctx)
 local q={}
 for _,k in {"Address","OfferPay","Rent","Template","OrderId","Seed","Tall","StrapsRequired","OwnVanEligible"} do
  q[k]=ctx.moving:GetAttribute(k)
 end
 return q
end
local function cabinet(ctx)
 local found
 for _,item in ctx.moving:GetChildren() do
  if item.Name=="MovingCabinet" then assert(not found,"Duplicate Moving cabinet");found=item end
 end
 return found
end
local function prepareMove(ctx,target,own)
 local f=ctx.moving
 use(ctx,if f:GetAttribute("Tall") then "moveTallAccept" elseif f:GetAttribute("StrapsRequired") then "moveStrapsAccept" else "moveAccept")
 local token=f:GetAttribute("CancelToken")
 assert(type(token)=="string" and #token>0,"Moving order has no independent attempt token")
 assert(f:GetAttribute("Phase")=="Rent")
 if target=="TooSmall" then use(ctx,"moveBike");assert(f:GetAttribute("TooSmall"));return token,"moveRent" end
 if target=="Rent" then return token,"moveRent" end
 use(ctx,if own then "moveOwnVan" else "moveRent")
 assert(f:GetAttribute("Phase")=="Pickup" and f:GetAttribute("Rent")== (if own then 0 else Move.rent))
 if target=="Pickup" then return token,"movePickup" end
 use(ctx,"movePickup");assert(f:GetAttribute("Phase")=="Carry" and cabinet(ctx).WeldTarget==ctx.root)
 if f:GetAttribute("Tall") then
  use(ctx,"moveLoad");assert(f:GetAttribute("Phase")=="Carry","Upright wardrobe loaded")
  if target=="Tilt" then return token,"moveTilt" end
  use(ctx,"moveTilt")
 end
 if target=="Carry" then return token,"moveLoad" end
 use(ctx,"moveLoad")
 if f:GetAttribute("StrapsRequired") then
  assert(f:GetAttribute("Phase")=="Secure" and not cabinet(ctx).Secured)
  if target=="Secure" then return token,"moveSecure" end
  use(ctx,"moveSecure");assert(cabinet(ctx).Secured)
 end
 assert(f:GetAttribute("Phase")=="Loaded")
 local seat=if own then ctx.compactSeat else ctx.moveFleet
 assert(cabinet(ctx).WeldTarget==(if own then ctx.compactRack else ctx.moveRack))
 if target=="Mount" then return token,if own then "moveUnload" else "moveDrive" end
 if own then seat:Sit(ctx.hum) else use(ctx,"moveDrive") end
 if target=="Ride" then
  seat.CFrame=frame(29,2.02,40)
  return token,"moveUnload"
 end
 local dest=f:FindFirstChild("Recipient"):FindFirstChild("Plate")
 seat.CFrame=frame(dest.Position)
 if own then seat:FindFirstChild("ParcelTravel").Event:Fire(32) else seat.Moved(32) end
 assert(f:GetAttribute("RouteStage")=="Unload")
 if target=="Unload" then return token,"moveUnload" end
 use(ctx,"moveUnload")
 assert(f:GetAttribute("Phase")=="Handover" and cabinet(ctx).WeldTarget==ctx.root)
 return token,"moveSubmit"
end
local function moveRestored(ctx,offer,saved,calls)
 assert(ctx.moving:GetAttribute("Phase")=="Offer" and ctx.moving:GetAttribute("RouteStage")=="Offer" and ctx.moving:GetAttribute("CancelToken")==nil)
 assert(not cabinet(ctx),"Reset orphaned Moving cabinet")
 assert(equal(moveQuote(ctx),offer) and equal(saved,ctx.data) and ctx.calls==calls,"Moving reset changed quote, fees, or persisted progress")
 assert(not ctx.moving:GetAttribute("TooSmall"))
end
local moveSeen={}
for _,spec in {{1,false},{2,false},{2,true},{3,false}} do
 local order,own=spec[1],spec[2]
 local ctx=setup(1,"Fleet",order,own or order==3)
 local offer,saved=moveQuote(ctx),clone(ctx.data)
 local seat=if own then ctx.compactSeat else ctx.moveFleet
 local targets={"Rent","Pickup","Carry","Mount","Ride","Unload","Handover"}
 if order==1 then table.insert(targets,"TooSmall") end
 if order==2 then table.insert(targets,"Tilt") end
 if order==3 then table.insert(targets,"Secure");assert(not offer.OwnVanEligible) end
 cancelMove(ctx,"offer")
 for _,target in targets do
  local t,key=prepareMove(ctx,target,own)
  assert(not moveSeen[t]);moveSeen[t]=true
  local stale=hold(ctx,key)
  local cargo=cabinet(ctx);assert(cargo)
  local trip=own and seat:FindFirstChild("ParcelTravel")
  local oldTravel=trip and trip.Event:callback()
  local pose,mounted=seat.CFrame,ctx.hum.SeatPart
  local delayed=not own and target=="Ride"
  if delayed then ctx.hum.DeferDismount=true end
  cancelMove(ctx,t)
  moveRestored(ctx,offer,saved,0)
  assert(cargo.destroyed and ctx.moveFleet:FindFirstChild("RideInput")==ctx.moveFleet.Input and not ctx.moveFleet.CanDrive())
  if own then
   assert(seat.Parent==ctx.compactModel and seat.CFrame==pose and seat:FindFirstChild("RideInput")==ctx.compactInput)
   assert(ctx.hum.SeatPart==mounted and not seat:FindFirstChild("ParcelTravel") and not seat:GetAttribute("ParcelInHands"))
   assert(seat:GetPropertyChangedSignal("Occupant"):count()==1)
   if target~="Rent" then assert(trip and trip.destroyed) end
  elseif delayed then
   assert(ctx.moveFleet.Occupant==ctx.hum and seat.CFrame==pose and ctx.hum.Sit==false,
    "Reset teleported occupied fleet or failed to request dismount")
   ctx.hum.DeferDismount=false;ctx.hum.Sit=false
   assert(not seat.Occupant and (seat.Position-ctx.moveStart.Position).Magnitude==0,"Fleet did not return after asynchronous dismount")
  else
   assert(not ctx.hum.SeatPart and (ctx.moveFleet.Position-ctx.moveStart.Position).Magnitude==0)
  end
  now+=.3;stale(ctx.actor);cancelMove(ctx,t);moveRestored(ctx,offer,saved,0)
  if ctx.hum.SeatPart then ctx.hum.Sit=false end
  local fresh=prepareMove(ctx,"Pickup",own)
  assert(fresh~=t and not moveSeen[fresh]);moveSeen[fresh]=true
  local stage=ctx.moving:GetAttribute("RouteStage")
  if oldTravel then oldTravel(10000) end
  ctx.moveFleet.Moved(10000);stale(ctx.actor);cancelMove(ctx,t)
  assert(ctx.moving:GetAttribute("CancelToken")==fresh and ctx.moving:GetAttribute("RouteStage")==stage)
  cancelMove(ctx,fresh);moveRestored(ctx,offer,saved,0)
 end
 local token=prepareMove(ctx,"Handover",own)
 local dollars,xp=saved.wallet.dollars,saved.progression.xp
 use(ctx,"moveSubmit")
 local expected=if order==1 then 120 elseif order==2 then (if own then 185 else 155) else 145
 local expectedXP=if order==1 then 20 elseif order==2 then 25 else 26
 assert(ctx.data.wallet.dollars==dollars+expected and ctx.data.progression.xp==xp+expectedXP and ctx.data.movesCompleted==order)
 assert(ctx.calls==1 and ctx.moving:GetAttribute("Phase")=="Paid" and not ctx.moving:GetAttribute("CancelToken"))
 local paid=clone(ctx.data);cancelMove(ctx,token);assert(equal(ctx.data,paid))
end
-- Own transport must not overwrite/unlease a pre-existing, independent trip.
local occupiedVan=setup(1,"Fleet",2,true)
local unrelatedVanTrip=child(occupiedVan.compactSeat,"BindableEvent","ParcelTravel")
occupiedVan.compactSeat:SetAttribute("ParcelInHands",true)
local rentToken=prepareMove(occupiedVan,"Rent",true)
use(occupiedVan,"moveOwnVan")
assert(occupiedVan.moving:GetAttribute("Phase")=="Rent","Moving replaced a foreign trip")
cancelMove(occupiedVan,rentToken)
assert(not unrelatedVanTrip.destroyed and occupiedVan.compactSeat:GetAttribute("ParcelInHands") and occupiedVan.compactSeat:FindFirstChild("RideInput")==occupiedVan.compactInput)
unrelatedVanTrip:Destroy();occupiedVan.compactSeat:SetAttribute("ParcelInHands",nil)
local ownerCheck=prepareMove(occupiedVan,"Rent",true)
occupiedVan.compactSeat:SetAttribute("CourierOwner",999)
use(occupiedVan,"moveOwnVan")
assert(occupiedVan.moving:GetAttribute("Phase")=="Rent" and not occupiedVan.compactSeat:FindFirstChild("ParcelTravel"))
occupiedVan.compactSeat:SetAttribute("CourierOwner",occupiedVan.actor.UserId)
cancelMove(occupiedVan,ownerCheck)
-- Even if the route's captured trip was independently replaced, an abort
-- cannot clear the new trip's flag or destroy it with the old model.
local replacing=setup(1,"Fleet",2,true)
local replacingToken=prepareMove(replacing,"Carry",true)
local capturedTrip=replacing.compactSeat:FindFirstChild("ParcelTravel")
capturedTrip.Parent=nil
local replacementTrip=child(replacing.compactSeat,"BindableEvent","ParcelTravel")
replacing.compactSeat:SetAttribute("ParcelInHands",true)
cancelMove(replacing,replacingToken)
assert(capturedTrip.destroyed and not replacementTrip.destroyed and replacing.compactSeat:GetAttribute("ParcelInHands"))
-- Guard and isolation: foreign actor/key/token, not Ready, unknown, dead;
-- sibling's same-owner cargo and another owner's route remain untouched.
local moveOwner=setup(1,"Fleet",1,false)
local foreign=setup(1,"Fleet",1,false)
local moveToken=prepareMove(moveOwner,"Carry",false)
local foreignToken=prepareMove(foreign,"Rent",false)
local beforeMove=clone(moveOwner.data)
moveOwner.folder:SetAttribute("Phase","Carry")
local unrelatedParcel=child(moveOwner.folder,"Model","Parcel")
local projectMove=child(moveOwner.home.model,"Folder","Atelier");projectMove:SetAttribute("Phase","Handover")
local anotherCargo=child(projectMove,"Model","ProjectParcel")
cancelMove(moveOwner,moveToken,foreign.actor);cancelMove(moveOwner,moveToken,nil,"abandonCourier")
cancelMove(moveOwner,"wrong");cancelMove(moveOwner,nil);cancelMove(moveOwner,{});cancelMove(moveOwner,string.rep("x",37))
moveOwner.actor:SetAttribute("ProfileStatus","Saving");cancelMove(moveOwner,moveToken);moveOwner.actor:SetAttribute("ProfileStatus","Ready")
moveOwner.available=false;cancelMove(moveOwner,moveToken);moveOwner.available=true
moveOwner.homeAvailable=false;cancelMove(moveOwner,moveToken);moveOwner.homeAvailable=true
moveOwner.hum.Health=0;cancelMove(moveOwner,moveToken);moveOwner.hum.Health=100
assert(moveOwner.moving:GetAttribute("CancelToken")==moveToken and cabinet(moveOwner) and moveOwner.calls==0)
cancelMove(moveOwner,moveToken)
assert(equal(moveOwner.data,beforeMove) and not unrelatedParcel.destroyed and not anotherCargo.destroyed)
assert(foreign.moving:GetAttribute("CancelToken")==foreignToken and moveOwner.folder:GetAttribute("Phase")=="Carry")
Players.PlayerRemoving:Fire(foreign.actor);cancelMove(foreign,foreignToken)
assert(foreign.moving:GetAttribute("CancelToken")==foreignToken)
-- A foreign occupant is not manipulated by an owner's cancellation.
local occupiedFleet=setup(1,"Fleet",1,false)
local foreignFleetToken=prepareMove(occupiedFleet,"Mount",false)
occupiedFleet.moveFleet.CFrame=frame(29,2.02,40)
occupiedFleet.moveFleet:Sit(foreign.hum)
local fleetPose=occupiedFleet.moveFleet.CFrame
cancelMove(occupiedFleet,foreignFleetToken)
assert(occupiedFleet.moveFleet.Occupant==foreign.hum and foreign.hum.Sit and occupiedFleet.moveFleet.CFrame==fleetPose)
foreign.hum.Sit=false
assert(not occupiedFleet.moveFleet.Occupant and (occupiedFleet.moveFleet.Position-occupiedFleet.moveStart.Position).Magnitude==0)
-- The current profile must not rewind to an older sequence; old route removal is terminal.
local oldMove=setup(1,"Fleet",3,false);local oldMoveToken=prepareMove(oldMove,"Rent",false)
oldMove.data.movesCompleted=1;cancelMove(oldMove,oldMoveToken)
assert(oldMove.moving:GetAttribute("CancelToken")==oldMoveToken and cabinet(oldMove))
oldMove.data.movesCompleted=2;cancelMove(oldMove,oldMoveToken)
assert(not cabinet(oldMove))
local oldDestroy=prepareMove(oldMove,"Rent",false);oldMove.moving:Destroy()
profiles.changed:Fire(oldMove.actor);oldMove.moving=oldMove.home.model:FindFirstChild("Moving")
local freshDestroy=prepareMove(oldMove,"Rent",false)
cancelMove(oldMove,oldDestroy);assert(oldMove.moving:GetAttribute("CancelToken")==freshDestroy)
cancelMove(oldMove,freshDestroy);assert(not cabinet(oldMove))
-- A late movement notification before loading may not qualify the next order.
local staleMotion=setup(1,"Fleet",1,false)
local motionToken=prepareMove(staleMotion,"Pickup",false)
local recipient=staleMotion.moving:FindFirstChild("Recipient"):FindFirstChild("Plate")
staleMotion.moveFleet.CFrame=frame(recipient.Position)
staleMotion.moveFleet.Moved(10000)
use(staleMotion,"movePickup");use(staleMotion,"moveLoad")
assert(staleMotion.moving:GetAttribute("RouteStage")=="Mount","Old movement qualified an unloaded order")
use(staleMotion,"moveUnload")
assert(staleMotion.moving:GetAttribute("Phase")=="Loaded","Unload accepted without a verified ride")
cancelMove(staleMotion,motionToken)
local respawnToken=prepareMove(staleMotion,"Carry",false)
staleMotion.actor.CharacterRemoving:Fire()
assert(staleMotion.moving:GetAttribute("CancelToken")==respawnToken and staleMotion.moving:GetAttribute("Phase")=="Pickup" and not cabinet(staleMotion).WeldTarget)
cancelMove(staleMotion,respawnToken)
-- Repeat with confirmed paid-but-unacknowledged profile on both vehicle branches.
for _,own in {false,true}do
 local ctx=setup(1,"Fleet",2,own)
 local saved=clone(ctx.data)
 local token=prepareMove(ctx,"Handover",own)
 ctx.duringSave=function()
  cancelMove(ctx,token)
  assert(ctx.moving:GetAttribute("Phase")=="Handover" and ctx.moving:GetAttribute("CancelToken")==token)
 end
 ctx.loseReply=true
 local old=hold(ctx,"moveSubmit");old(ctx.actor)
 ctx.duringSave=nil
 assert(not ctx.available and ctx.data.wallet.dollars==saved.wallet.dollars+(if own then 185 else 155))
 cancelMove(ctx,token);assert(ctx.moving:GetAttribute("CancelToken")==token)
 ctx.available=true
 local paid=clone(ctx.data)
 cancelMove(ctx,token)
 assert(ctx.moving:GetAttribute("Phase")=="Paid" and not ctx.moving:GetAttribute("CancelToken") and ctx.moving:GetAttribute("OrderId")=="move:"..ctx.actor.UserId..":3")
 assert(equal(ctx.data,paid) and ctx.calls==1 and cabinet(ctx))
 if own then assert(not ctx.compactSeat:FindFirstChild("ParcelTravel") and not ctx.compactSeat:GetAttribute("ParcelInHands"))end
 old(ctx.actor);cancelMove(ctx,token);assert(equal(ctx.data,paid) and ctx.calls==1)
end
print("PASS ordinary Moving abandon: rental, compact, three templates, exact quote, delayed dismount, ownership and paid recovery")
"""
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=root / ".tools") as script:
    script.write(abandon_fixture + hands_free + service_body + abandon_cases)
    script.flush()
    subprocess.run([str(root / ".tools/bin/luau"), script.name], check=True)

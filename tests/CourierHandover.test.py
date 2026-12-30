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
local phase,sequence,busy,driven="Handover",1,false,false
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

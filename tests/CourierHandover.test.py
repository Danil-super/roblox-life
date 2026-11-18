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

"""Exercise the real workshop callbacks with controlled player, room and save lifecycles."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / "src/server/StoolService.luau").read_text()
body = source[source.index("local Service = {}"):].removesuffix("return Service\n")
fixture = """
local Assembly=require("../src/server/Domain/StoolAssembly")
local Profile=require("../src/server/Domain/Profile")
local Economy=require("../src/server/Domain/Economy")
local Config=require("../src/server/Domain/EconomyConfig")
local Rules=require("../src/server/Domain/RoomRules")
local Plans=require("../src/server/Domain/DistrictPlan")
local now=0
local os={clock=function() return now end,time=function()return 100 end}
local mt={}
local function point(x,y,z)
 return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},mt)
end
mt.__sub=function(a,b)return point(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
mt.__add=function(a,b)return point(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
local Vector3={new=point}
local Vector2={new=function()end}
local Enum={KeyCode={E="E",F="F",R="R"},RaycastFilterType={Exclude=1}}
local RaycastParams={new=function()return {} end}
local shown={}
local Instance={new=function()
 local prompt={attrs={}}
 function prompt:SetAttribute(k,v)self.attrs[k]=v end
 function prompt:Destroy()shown[self.attrs.ActionKey]=nil end
 prompt.PromptButtonHoldBegan={Connect=function(_,cb)prompt.begin=cb end}
 prompt.Triggered={Connect=function(_,cb)prompt.trigger=cb;shown[prompt.attrs.ActionKey]=prompt end}
 return prompt
end}
local desk={Position=point(10,3,-8),IsA=function()return true end}
local model
local room={FindFirstChild=function(_,n)return if n=="Desk" then desk else model end}
local home={origin=point(0,0,0),model=room}
local Bench={create=function()model={Parent=room,Destroy=function(self)self.Parent=nil end,SetAttribute=function(self,k,v)self[k]=v end,FindFirstChild=function(_,key)return if key=="HexKey" then {} else nil end};return{model=model,draw=function(_,_,_,firstJoint)model.FirstJoint=firstJoint;return{}end}end}
local root={Position=point(8,3,-6),IsA=function()return true end}
local hum={Health=100}
local char={IsDescendantOf=function()return true end,FindFirstChild=function()return root end,FindFirstChildOfClass=function()return hum end}
local actor={UserId=5,Character=char}
local Players={GetPlayers=function()return{actor}end}
actor.Parent=Players
local status="Ready"
function actor:GetAttribute()return status end
local blocked=false
local workspace={Raycast=function()return if blocked then {Instance={}} else nil end}
local data=Profile.new(5)
local available=true
local attachment
local calls=0
local loseReply=false
local profiles={changed={Connect=function(_,cb)attachment=cb end},home=function()return home end,
 read=function()return if available then data else nil end,change=function(_,mutate,guard)
 calls+=1
 assert(guard() and mutate(data),"Payout failed authorized commit guard")
 if loseReply then available=false;return false,"Uncertain" end
 return true
 end}
"""
checks = """
Service.start(profiles)
assert(not model,"Kit opened before first furniture installation")
data.onboarding={completed=true,step="DONE"}
attachment(actor)
local function use(key)local p=shown[key];p.begin(actor);now+=1;p.trigger(actor) end
local old=shown.kitAccept
old.trigger({}); assert(model.Step==0,"Another player activated the bench")
hum.Health=0;use("kitAccept");hum.Health=100
blocked=true;use("kitAccept");blocked=false
root.Position=point(0,3,8);use("kitAccept");root.Position=point(8,3,-6)
status="Saving";use("kitAccept");status="Ready"
assert(model.Step==0 and calls==0,"Unavailable or unreachable bench accepted work")
use("kitAccept");now+=1;old.trigger(actor)
assert(model.Step==1,"Stale prompt advanced a new step")
use("kitUnpack");shown.kitPlan.trigger(actor)
assert(model.Step==2,"Two inputs bypassed the timing guard")
shown.kitPlan.begin(actor);now+=0.19;shown.kitPlan.trigger(actor)
assert(model.Step==3,"A full short hold was dropped while a new prompt was visible")
assert(model.FirstJoint and model.RouteAction=="kitLeg","First workbench route did not identify the exact leg")
for leg=1,4 do
 if leg==2 then use("kitOffcut") end
 use("kitLeg")
 assert(not shown.kitPress,"Press before qualification")
 if leg==1 then assert(model.FirstJoint and model.RouteAction=="kitFit","First socket hint is missing")
 else assert(not model.FirstJoint,"First-time hint leaked into a later joint") end
 use("kitFit");assert(not model.FirstJoint,"First-joint hint survived a fit");use("kitHex")
end
assert(data.wallet.dollars==0 and model.Step==15,"Checking parts paid early")
use("kitCheck");loseReply=true;use("kitHandover")
assert(calls==1 and data.wallet.dollars==60 and model.Step==16,"Lost receipt was treated as confirmed")
available=true;use("kitHandover")
assert(calls==1 and data.wallet.dollars==60 and model.Step==17,"Retry wrote a second payment")
assert(shown.shelfAccept.attrs.Number==55 and shown.shelfAccept.attrs.Extra==15)
local stale=shown.kitAccept;use("shelfAccept");now+=1;stale.trigger(actor)
assert(model.Kit=="shelf" and model.Step==1 and model.Mistakes==0)
use("kitUnpack");use("shelfPlan")
assert(model.RouteAction=="kitSelectPart" and model.Quote==70,"Shelf quoted the wrong clean reward")
use("kitOffcut");assert(model.Step==3 and model.Mistakes==1 and model.RouteAction=="kitSelectPart" and model.Quote==55)
for _,key in {"shelfLeft","shelfSeat","kitHex","shelfRight","shelfSeat","kitHex","shelfPlank","shelfSlide","kitHex"}do use(key)end
use("shelfTest");assert(model.Step==13 and data.wallet.dollars==60)
local handover=shown.shelfHandover
use("shelfHandover");assert(not available and model.Step==13 and data.wallet.dollars==115)
available=true;use("shelfHandover");now+=1;handover.trigger(actor)
assert(model.RouteAction==nil and model.Quote==nil and model.Step==14 and calls==2 and data.stoolsBuilt==1 and data.shelvesBuilt==1)
assert(shown.cabinetAccept.KeyboardKeyCode=="R" and shown.cabinetAccept.attrs.Number==70)
use("cabinetAccept");use("kitUnpack");use("cabinetPlan")
use("cabinetSides");use("cabinetCase");use("kitHex");use("cabinetReversed")
assert(model.Step==6 and model.Mistakes==1 and shown.cabinetRails.attrs.CaptionKey=="cabinetRailHint")
for _,key in {"cabinetRails","cabinetAlign","kitHex","cabinetTray","cabinetInsert","cabinetHandle"}do use(key)end
assert(model.Step==12 and not shown.cabinetHandover and data.wallet.dollars==115)
use("cabinetOpen");assert(model.Step==13 and not shown.cabinetHandover)
use("cabinetClose");assert(model.Step==14 and data.wallet.dollars==115)
use("cabinetHandover");assert(model.Step==14 and not available and data.wallet.dollars==185)
available=true;use("cabinetHandover");assert(model.Step==15 and calls==3 and data.cabinetsBuilt==1)
use("kitAccept");assert(model.Kit=="stool" and model.Step==1 and model.Mistakes==0)
use("kitUnpack");use("kitPlan")
assert(not model.FirstJoint and model.RouteAction=="kitSelectPart","Experienced stool order received starter guidance")
use("kitLeg")
local press=assert(shown.kitPress);assert(press.KeyboardKeyCode=="F" and shown.kitFit.KeyboardKeyCode=="E")
now+=1;press.trigger(actor);assert(model.Step==4,"Press without a hold")
press.begin(actor);now+=0.1;press.trigger(actor);assert(model.Step==4,"Short press hold")
data.shelvesBuilt=nil;use("kitPress");assert(model.Step==4,"Lost qualification bypassed at trigger")
data.shelvesBuilt=1;use("kitPress");assert(model.Step==6 and model.Mistakes==0 and not shown.kitPress)
press.begin(actor);now+=1;press.trigger(actor);assert(model.Step==6,"Stale press")
for leg=2,4 do use("kitLeg");use("kitPress") end
assert(model.Step==15 and not shown.kitPress and not shown.kitHandover and data.wallet.dollars==185)
use("kitCheck");loseReply=false;use("kitHandover");assert(data.wallet.dollars==260 and data.stoolsBuilt==2)


"""
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=root / ".tools") as f:
    f.write(fixture + body + checks)
    f.flush()
    subprocess.run([str(root / ".tools/bin/luau"), f.name], check=True)
print("PASS stool workbench: owner, living character, visibility, ordered actions, stale prompts and uncertain payment")


# Run the real model projection, with minimal stand-ins for Instance and transforms.
bench = (root / "src/server/StoolBench.luau").read_text()
bench = bench[bench.index("local Bench = {}"):].removesuffix("return Bench\n")
visual_fixture = r"""
local vectorMeta = {}
local function vector(x,y,z) return setmetatable({X=x,Y=y,Z=z},vectorMeta) end
vectorMeta.__add=function(a,b)return vector(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
local Vector3={new=vector,zero=vector(0,0,0)}
local frameMeta={}
local frame
frame=function()
 return setmetatable({PointToWorldSpace=function(_,pos)return pos end},frameMeta)
end
frameMeta.__mul=frame
local CFrame={new=frame,Angles=frame}
local Color3={fromRGB=function(...)return {...}end}
local Enum={Material={},SurfaceType={},HighlightDepthMode={Occluded="Occluded"}}
local highlights={}
local Instance={new=function(kind)
 local item={Destroying={Once=function()end},Destroy=function(self) self.destroyed=true end}
 if kind=="Highlight" then table.insert(highlights,item) end
 return item
end}
local function otherKit() return function()return Vector3.zero end end
local Cabinet,Shelf={create=otherKit},{create=otherKit}
local desk={CFrame=frame(),Size=vector(4,1,3),Parent={}}
"""
visual_checks = r"""
local view=Bench.create(desk)
local initial=view.draw(2,false,false,true)
assert(#highlights==0,"Blueprint step highlighted an unavailable operation")
assert(view.draw(3,false,false,true)==initial,"Hint moved the interaction anchor")
local guide=assert(highlights[1],"Active first leg has no outline")
assert(guide.Adornee.Name=="Leg1" and guide.Parent==view.model and
 guide.DepthMode=="Occluded" and guide.FillTransparency==1,"First leg cue is not a local outline")
view.draw(3,false,false,true)
assert(#highlights==1,"Wrong-choice redraw allocated a second outline")
view.draw(4,false,false,true)
assert(guide.Adornee.Name=="Socket1" and not guide.destroyed,"First socket did not reuse the guide")
view.draw(5,false,false,true)
assert(guide.destroyed,"Outline survived successful insertion")
view.draw(6,false,false,true)
view.draw(3,false,false,false)
assert(#highlights==1,"Later or experienced joint allocated a beginner guide")
for _,kit in {"shelf","cabinet"}do
 local other=Bench.create(desk,kit)
 other.draw(3,false,false,true)
end
assert(#highlights==1,"Non-stool order allocated a stool outline")
"""
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=root / ".tools") as f:
    f.write(visual_fixture + bench + visual_checks)
    f.flush()
    subprocess.run([str(root / ".tools/bin/luau"), f.name], check=True)
print("PASS first stool joint: leg outline, socket transfer, retry reuse, cleanup and kit isolation")

"""Exercise the real workshop callbacks with controlled player, room and save lifecycles."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / "src/server/StoolService.luau").read_text()
body = source[source.index("local Service = {}"):].removesuffix("return Service\n")
fixture = """
local Assembly=require("../src/server/Domain/StoolAssembly")
local WorkPlan=require("../src/shared/AssemblyWorkPlan")
local OfferPreview=require("../src/shared/DistrictOfferPreview")
local Profile=require("../src/server/Domain/Profile")
local Economy=require("../src/server/Domain/Economy")
local Config=require("../src/server/Domain/EconomyConfig")
local Rules=require("../src/server/Domain/RoomRules")
local Plans=require("../src/server/Domain/DistrictPlan")
local now=0
local tokens=0
local Http={GenerateGUID=function(_,braces)assert(not braces);tokens+=1;return "attempt-"..tokens end}
local remoteHandler, removeHandler
local remote={IsA=function(_,kind)return kind=="RemoteEvent" end,OnServerEvent={Connect=function(_,cb)remoteHandler=cb end}}
local RS={WaitForChild=function(_,name)assert(name=="DistrictJobCommand");return remote end}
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
local room={FindFirstChild=function(_,n)return if n=="Desk" then desk elseif n=="StoolBench" and model and model.Parent then model else nil end}
local home={origin=point(0,0,0),model=room}
local workpoints=0
local Bench={create=function(_,kit)
 local made={Parent=room,ViewKit=kit or "stool",SetAttribute=function(self,k,v)self[k]=v end,FindFirstChild=function(_,key)return if key=="HexKey" then {} else nil end}
 workpoints+=1
 function made:Destroy()self.Parent=nil;self.Destroyed=true;workpoints-=1 end
 model=made
 return {model=made,draw=function(step,hasPress,pressed,firstJoint)assert(not made.Destroyed);made.FirstJoint=firstJoint;made.Press=hasPress;made.Pressed=pressed;made.DrawStep=step;return{}end}
end}
local root={Position=point(8,3,-6),IsA=function()return true end}
local hum={Health=100}
local char={IsDescendantOf=function()return true end,FindFirstChild=function()return root end,FindFirstChildOfClass=function()return hum end}
local actor={UserId=5,Character=char}
local Players={GetPlayers=function()return{actor}end,PlayerRemoving={Connect=function(_,cb)removeHandler=cb end}}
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
local duringSave=nil
local homeAvailable=true
local profiles={changed={Connect=function(_,cb)attachment=cb end},home=function()return if homeAvailable then home else nil end,
 read=function()return if available then data else nil end,change=function(_,mutate,guard)
 calls+=1
 if duringSave then duringSave() end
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
local function checkPlan()
 if model.Phase~="Active" then
  assert(model.AssemblyPlan==nil,"Terminal work kept its assembly plan")
  local view=assert(OfferPreview.evaluate({raw=model.OfferPreview,key=model.OfferPreviewKey,kind="Workshop",
   phase=model.Phase,token=model.CancelToken,featured=model.CommissionKit,commissionId=model.CommissionId,
   commissionQuote=model.CommissionQuote}),"Actual desk did not publish three current quotes")
  for _,q in view.kits do
   assert(q.base==Config.assemblyPay[q.kit].dollars and q.max==Economy.assemblyDollars(q.kit,0,q.kit==model.CommissionKit),
    "Preview disagrees with actual current payout function")
  end
  return
 end
 assert(model.OfferPreview==nil and model.OfferPreviewKey==nil,"Active desk kept prospective quote")
 local plan=assert(WorkPlan.evaluate({raw=model.AssemblyPlan,token=model.CancelToken,phase=model.Phase,
  kit=model.Kit,step=model.Step,mistakes=model.Mistakes,quote=model.Quote}),"AssemblyPlan disagrees with authoritative workbench attrs")
 assert(plan.mistakes==model.Mistakes and plan.quote==model.Quote)
 return plan
end
local function use(key)local p=shown[key];p.begin(actor);now+=1;p.trigger(actor);checkPlan() end
checkPlan()
local old=shown.kitAccept
old.trigger({}); assert(model.Step==0,"Another player activated the bench")
hum.Health=0;use("kitAccept");hum.Health=100
blocked=true;use("kitAccept");blocked=false
root.Position=point(0,3,8);use("kitAccept");root.Position=point(8,3,-6)
status="Saving";use("kitAccept");status="Ready"
assert(model.Step==0 and calls==0,"Unavailable or unreachable bench accepted work")
-- New players can cancel before their first leg fit and see the same teaching cues again.
assert(remoteHandler and removeHandler,"No ordinary workshop abandon command")
use("kitAccept");use("kitUnpack");use("kitPlan");use("kitLeg")
local starterToken=assert(model.CancelToken,"First-time assembly has no attempt token")
assert(type(model.AssemblyPlan)=="string","Confirmed assembly steps have no coherent plan snapshot")
local starterFit=shown.kitFit;starterFit.begin(actor)
assert(model.FirstJoint and not model.Press and not shown.kitPress)
remoteHandler(actor,"abandonWorkshop",starterToken)
assert(model.Step==0 and model.Phase=="Offer" and model.CancelToken==nil and not model.FirstJoint
 and not model.Press and not model.CommissionKit and Economy.assemblyCount(data,"stool")==0 and calls==0)
-- The held prompt was invalidated, even though its trigger is still queued.
now+=1;starterFit.trigger(actor)
assert(model.Step==0)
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
assert(data.wallet.dollars==0 and data.progression.reputation==0 and model.Step==15,"Checking parts paid early")
use("kitCheck");loseReply=true;use("kitHandover")
assert(calls==1 and data.wallet.dollars==60 and data.progression.reputation==1 and model.Step==16,"Confirmed corrected stool must earn reputation once, even with lost acknowledgement")
available=true;use("kitHandover")
assert(calls==1 and data.wallet.dollars==60 and data.progression.reputation==1 and model.Step==17,"Retry wrote a second payment/reputation award")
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
assert(model.RouteAction==nil and model.Quote==nil and model.Step==14 and calls==2 and data.stoolsBuilt==1 and data.shelvesBuilt==1 and data.progression.reputation==2,"Corrected shelf lost or duplicated reputation")
assert(shown.cabinetAccept.KeyboardKeyCode=="R" and shown.cabinetAccept.attrs.Number==70)
use("cabinetAccept");use("kitUnpack");use("cabinetPlan")
use("cabinetSides");use("cabinetCase");use("kitHex");use("cabinetReversed")
assert(model.Step==6 and model.Mistakes==1 and shown.cabinetRails.attrs.CaptionKey=="cabinetRailHint")
for _,key in {"cabinetRails","cabinetAlign","kitHex","cabinetTray","cabinetInsert","cabinetHandle"}do use(key)end
assert(model.Step==12 and not shown.cabinetHandover and data.wallet.dollars==115)
use("cabinetOpen");assert(model.Step==13 and not shown.cabinetHandover)
use("cabinetClose");assert(model.Step==14 and data.wallet.dollars==115)
use("cabinetHandover");assert(model.Step==14 and not available and data.wallet.dollars==185)
available=true;use("cabinetHandover");assert(model.Step==15 and calls==3 and data.cabinetsBuilt==1 and data.progression.reputation==3,"Cabinet lost or duplicated reputation")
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
use("kitCheck");loseReply=false;use("kitHandover");assert(data.wallet.dollars==260 and data.stoolsBuilt==2 and data.progression.reputation==4)

-- A complete snapshot must survive a voluntary reset, including paid commission
-- sequences, XP, earlier home items, and receipts, not only wallet balance.
local function clone(value)
 if type(value)~="table" then return value end
 local copy={}
 for k,v in value do copy[k]=clone(v) end
 return copy
end
local function equal(a,b)
 if type(a)~="table" or type(b)~="table" then return a==b end
 for k,v in a do if not equal(v,b[k]) then return false end end
 for k in b do if a[k]==nil then return false end end
 return true
end
local actions={stool="kitAccept",shelf="shelfAccept",cabinet="cabinetAccept"}
local function accept(kit)
 use(actions[kit])
 assert(model.Step==1 and model.Kit==kit and model.Phase=="Active")
 local token=model.CancelToken
 assert(type(token)=="string" and #token>0,"Every active kit must publish a new attempt token")
 return token
end
local function abandon(token,who,action)
 remoteHandler(who or actor,action or "abandonWorkshop",token)
end
local function progress(target)
 while model.Step<target do use(Assembly.action(model.Step,model.Kit)) end
end
local function commissionOffer()
 local featured,number=Economy.assemblyCommission(data)
 return {CommissionKit=featured,CommissionQuote=Economy.assemblyDollars(featured,0,true),CommissionId="assembly:"..actor.UserId..":"..number,CommissionSeed=Plans.seed(actor.UserId,number)}
end
local function offerRestored(offer)
 assert(model.Step==0 and model.Phase=="Offer" and model.CancelToken==nil and model.Kit=="stool")
 assert(model.AssemblyPlan==nil,"Cancel retained an old work plan")
 assert(model.ViewKit=="stool" and not model.FirstJoint and not model.Pressed and model.DrawStep==0 and model.Press,"Reset left an old kit, first-joint guide or press cycle")
 assert(model.Quote==nil and model.RouteAction==nil and model.Mistakes==0 and workpoints==1,"Reset left transient quote, progress or work point")
 for k,v in offer do assert(model[k]==v,"Cancellation changed commission metadata "..k) end
 for _,key in actions do assert(shown[key] and shown[key].attrs.Owner==actor.UserId) end
end
local initial=clone(data)
local initialCalls=calls
local offer=commissionOffer()
-- Explicitly ignore wrong-kind, foreign, malformed, missing-profile or dead-owner requests.
local first=accept("stool")
local modelBefore=model
abandon(first,{});abandon(first,nil,"abandonLamp");abandon(first,nil,"abandonDoor")
abandon(nil);abandon({});abandon(string.rep("x",37));abandon("stale")
status="Saving";abandon(first);status="Ready"
available=false;abandon(first);available=true
hum.Health=0;abandon(first);hum.Health=100
homeAvailable=false;abandon(first);homeAvailable=true
actor.Parent=nil;abandon(first);actor.Parent=Players
assert(model==modelBefore and model.Step==1 and model.CancelToken==first and calls==initialCalls)
local paidStools=data.stoolsBuilt
data.stoolsBuilt=nil;abandon(first);data.stoolsBuilt=paidStools
assert(model.Step==1 and model.CancelToken==first,"Attempt reset against a stale paid sequence")
-- A legitimate reset is allowed from the owner's directory away from the workbench.
root.Position=point(0,3,8);abandon(first);root.Position=point(8,3,-6)
offerRestored(offer)
assert(equal(data,initial) and calls==initialCalls)
-- All ordinary phases, including both quality checks, handover-ready and press.
local seen={[first]=true}
for _,kit in {"stool","shelf","cabinet"} do
 for target=1,Assembly.checkStep(kit)+1 do
  local token=accept(kit)
  assert(not seen[token],"Reaccepted unpaid sequence reused the old attempt")
  seen[token]=true
  progress(target)
  local activeStep=model.Step
  local key,wrong=Assembly.action(activeStep,kit)
  if wrong then use(wrong);assert(model.Mistakes==1) end
  local stale=shown[key];stale.begin(actor)
  local previous=model
  abandon(token)
  if kit~="stool" then assert(previous.Destroyed and previous~=model,"Old specialized kit survived reset") end
  offerRestored(offer)
  abandon(token);now+=1;stale.trigger(actor)
  assert(model.Step==0,"Queued prompt resurrected an abandoned order")
  local replacement=accept(kit)
  assert(not seen[replacement],"New attempt reused canceled token")
  seen[replacement]=true
  abandon(token);stale.trigger(actor);assert(model.Step==1,"Stale command affected replacement order")
  abandon(replacement)
  offerRestored(offer)
  assert(equal(data,initial) and calls==initialCalls,"Cancellation touched a durable profile field")
 end
end
for _,kit in {"stool","shelf","cabinet"} do
 local token=accept(kit)
 while not shown.kitPress do
  use(Assembly.action(model.Step,kit))
 end
 use("kitPress")
 assert(model.Press and model.Pressed,"Qualified press did not animate")
 abandon(token);offerRestored(offer)
 assert(equal(data,initial) and calls==initialCalls)
end
-- Select and restart the exact featured commission, retaining the net clean quote.
local featured=offer.CommissionKit
local token=accept(featured)
assert(model.Quote==offer.CommissionQuote)
progress(3);abandon(token);offerRestored(offer)
local retry=accept(featured)
assert(retry~=token and model.Quote==offer.CommissionQuote)
progress(Assembly.checkStep(featured)+1)
-- While the real save callback is in flight, reject even a forged Ready-state cancellation.
duringSave=function()abandon(retry);assert(model.CancelToken==retry and model.Phase=="Active") end
loseReply=true
local handover=shown[Assembly.action(model.Step,featured)]
use(Assembly.action(model.Step,featured))
duringSave=nil
assert(not available and model.CancelToken==retry and model.Phase=="Active")
abandon(retry)
assert(model.CancelToken==retry,"Reset an uncertain settlement")
available=true
local paid=clone(data)
assert(data.wallet.dollars==initial.wallet.dollars+offer.CommissionQuote and data.progression.reputation==initial.progression.reputation+1 and calls==initialCalls+1,"Commission reconciliation lost or duplicated reputation")
abandon(retry)
assert(model.AssemblyPlan==nil,"Reconciled paid work retained a stale plan")
assert(model.Phase=="Paid" and model.Step==Assembly.checkStep(featured)+2 and model.CancelToken==nil,
 "Confirmed payment was treated as abandonment after reply loss")
assert(equal(data,paid) and calls==initialCalls+1)
now+=1;handover.trigger(actor);abandon(retry)
assert(equal(data,paid) and calls==initialCalls+1,"Old handover/cancel duplicated a reward")
-- A fresh normal completion likewise cannot be cancelled by any previous token.
loseReply=false
local next=accept("stool")
local nextQuote=model.Quote
progress(16);use("kitHandover")
assert(model.Phase=="Paid" and model.CancelToken==nil and data.wallet.dollars==paid.wallet.dollars+nextQuote and data.progression.reputation==paid.progression.reputation+1)
local final=clone(data)
abandon(next);abandon(retry);assert(equal(data,final) and calls==initialCalls+2)
local last=accept("shelf")
removeHandler(actor);abandon(last)
assert(model.Step==1 and model.CancelToken==last,"Disconnected owner retained a callable command")


"""
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=root / ".tools") as f:
    f.write(fixture + body + checks)
    f.flush()
    subprocess.run([str(root / ".tools/bin/luau"), f.name], check=True)
print("PASS stool workbench: all three kits, owner/hold, all active phases, abandonment, press/commission and uncertain payment")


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
local highlights,attachments,parts={}, {}, {}
local Instance={new=function(kind)
 local item={}
 item.Destroying={Once=function(_,cb)item.destroying=cb end}
 function item:Destroy()
  self.destroyed=true
  if self.destroying then self.destroying() end
 end
 if kind=="Highlight" then table.insert(highlights,item)
 elseif kind=="Attachment" then table.insert(attachments,item)
 elseif kind=="Part" then table.insert(parts,item) end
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
view.draw(3,true,false,true)
local resetGuide=assert(highlights[2])
view.draw(4,true,true,true)
view.draw(0,true,false,false)
assert(resetGuide.destroyed,"Abandon left the first-joint guide")
for _,p in parts do
 if p.Parent==view.model then
  if p.Name=="KitBox" then assert(p.Transparency==0) end
  if p.Name=="Blueprint" or p.Name=="Seat" or string.match(p.Name,"^Leg%d") then
   assert(p.Transparency==1,"Reset left visible assembled parts")
  end
 end
end
view.model:Destroy()
assert(attachments[1].destroyed,"Replaced view left its desk attachment alive")
"""
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=root / ".tools") as f:
    f.write(visual_fixture + bench + visual_checks)
    f.flush()
    subprocess.run([str(root / ".tools/bin/luau"), f.name], check=True)
print("PASS first stool joint: leg outline, socket transfer, retry reuse, cleanup and kit isolation")

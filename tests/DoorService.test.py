"""Run actual repair prompts through ownership, hold timing and uncertain settlement."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / "src/server/DoorService.luau").read_text()
body = source[source.index("local Service = {}"):].removesuffix("return Service\n")
fixture = """
local Profile=require("../src/server/Domain/Profile")
local Repair=require("../src/server/Domain/DoorRepair")
local WorkPlan=require("../src/shared/RepairWorkPlan")
local OfferPreview=require("../src/shared/DistrictOfferPreview")
local Economy=require("../src/server/Domain/Economy")
local Config=require("../src/server/Domain/EconomyConfig")
local Plans=require("../src/server/Domain/DistrictPlan")
local now,blocked,ready=0,false,true
local os={clock=function()return now end,time=function()return 100 end}
local mt={__sub=function(a,b)return {Magnitude=math.abs(a.x-b.x)} end}
local function point(x)return setmetatable({x=x},mt)end
local root={Position=point(2),IsA=function()return true end}
local hum={Health=100}
local char={IsDescendantOf=function()return true end,FindFirstChild=function()return root end,FindFirstChildOfClass=function()return hum end}
local owner={UserId=18,Character=char,GetAttribute=function()return if ready then "Ready" else "Saving" end}
local cancelRemoteHandler
local cancelRemote={IsA=function()return true end,OnServerEvent={Connect=function(_,cb)cancelRemoteHandler=cb end}}
local RS={WaitForChild=function()return cancelRemote end}
local serial=0
local Http={GenerateGUID=function()serial+=1;return "token-"..serial end}
local Players={GetPlayers=function()return {owner} end,PlayerRemoving={Connect=function()end}}
owner.Parent=Players
local Enum={KeyCode={},RaycastFilterType={Exclude=1}}
local Vector2={new=function()end}
local RaycastParams={new=function()return {} end}
local workspace={Raycast=function()return if blocked then {} else nil end}
local shown={}
local Instance={new=function()
 local prompt={SetAttribute=function()end}
 prompt.PromptButtonHoldBegan={Connect=function(_,cb)prompt.begin=cb end}
 prompt.Triggered={Connect=function(_,cb)prompt.fire=cb;shown[prompt.ActionText]=prompt end}
 return prompt
end}
local model,phase,attach
local home={model={FindFirstChild=function()return model end}}
local aim={Position=point(2),ClearAllChildren=function()
 for _,prompt in shown do prompt.Parent=nil end
 table.clear(shown)
end}
local Scene={create=function()
 model={Parent=home.model,SetAttribute=function(self,key,value) self[key]=value end}
 return model,aim,function(s)phase=s.phase;model.Phase=s.phase;model.Position=s.position end,function()return {Stand=true,Hinge=true,Latch=true,Guide=true,Scale=true} end
end}
local data=Profile.new(18)
local uncertain,calls=false,0
local profiles={changed={Connect=function(_,cb)attach=cb end},home=function()return home end,
 read=function()return if uncertain then nil else data end,
 change=function(_,mutate,guard)
  ready=false
  local token=model.CancelToken
 if token then cancelRemoteHandler(owner,"abandonDoor",token) end
 assert(guard() and mutate(data),"Saving blocked valid repair payout")
  calls+=1;ready=true;uncertain=true
 end}
"""
checks = """
Service.start(profiles)
assert(not model,"Door appeared before tutorial completion")
data.onboarding={completed=true,step="DONE"}
attach(owner)
local function checkPlan()
 if phase=="Offer" or phase=="Paid" then
  assert(not model.RepairPlan and not model.RepairRound,"Terminal door retained repair plan")
  local preview=assert(OfferPreview.evaluate({raw=model.OfferPreview,kind="Repair",phase=model.Phase,stage=model.Phase,
   key=model.OfferPreviewKey,orderId=model.OrderId,quote=model.OfferPay,paired=model.Paired,precision=model.Precision,token=model.CancelToken}),
   "Actual door did not publish a neutral prospective quote")
  assert(preview.quote==model.OfferPay and preview.phase==phase and preview.steps[#preview.steps]=="doorPlanSubmit"
   and (table.find(preview.steps,"offerDoorRepeat")~=nil)==model.Paired,"Door offer mismatched actual paired/precision quote")
  assert(not preview.raw:find("hinge",1,true) and not preview.raw:find("latch",1,true),"Door offer revealed hidden fault")
  return
 end
 assert(not model.OfferPreview and not model.OfferPreviewKey,"Active door retained a prospective plan")
 return assert(WorkPlan.evaluate({raw=model.RepairPlan,token=model.CancelToken,kind="Door",phase=model.Phase,
  round=model.RepairRound,paired=model.Paired,quote=model.OfferPay,action=nil}),"Active door snapshot disagrees with actual station")
end
local function use(key)
 local input=shown[key];input.begin(owner);now+=.3;input.fire(owner);checkPlan()
end
checkPlan()
local accept=shown.doorAccept
accept.begin(owner);now+=.01;accept.fire(owner)
local other={Character=char};accept.begin(other);now+=4;accept.fire(other)
blocked=true;use("doorAccept");blocked=false
hum.Health=0;use("doorAccept");hum.Health=100
root.Position=point(24);use("doorAccept");root.Position=point(2)
ready=false;use("doorAccept");ready=true
assert(phase=="Offer" and calls==0,"Unauthorized hold advanced order")
accept.begin(owner);owner.Character=table.clone(char);now+=.4;accept.fire(owner)
assert(phase=="Offer","Replaced character kept the hold")
local function cancel(actor,token)
 cancelRemoteHandler(actor,"abandonDoor",token)
end
cancel(owner,"stale");assert(phase=="Offer","Inactive door was abandoned")
use("doorAccept");accept.fire(owner)
local firstToken,firstOrder,firstSeed=assert(model.CancelToken),model.OrderId,model.Seed
assert(type(model.RepairPlan)=="string","Active door has no coherent repair plan")
use("doorInspect");local oldPrompt=shown.doorHinge
oldPrompt.begin(owner)
cancel(other,firstToken);cancel(owner,"bogus")
assert(phase=="Diagnose","Invalid cancellation changed a repair")
ready=false;cancel(owner,firstToken);ready=true
assert(phase=="Diagnose","Unready profile cancelled an order")
hum.Health=0;cancel(owner,firstToken);hum.Health=100
assert(phase=="Diagnose","Dead character cancelled an order")
cancel(owner,firstToken)
assert(not model.RepairPlan and not model.RepairRound,"Reset retained old door plan")
assert(phase=="Offer" and not model.CancelToken and calls==0 and data.wallet.dollars==0 and data.progression.xp==0 and data.progression.reputation==0,
 "Abandonment changed profile or failed to reset the repair")
assert(model.OrderId==firstOrder and model.Seed==firstSeed and model.OfferPay==65,"Abandonment changed the offer")
now+=.4;oldPrompt.fire(owner)
assert(phase=="Offer","Old prompt advanced the reset repair")
use("doorAccept")
local secondToken=assert(model.CancelToken)
assert(secondToken~=firstToken,"Same-order retry reused its cancellation token")
cancel(owner,firstToken)
assert(phase=="Inspect" and model.CancelToken==secondToken and calls==0,"Replay abandoned a new attempt")
use("doorInspect")
local diagnosisPlan=model.RepairPlan;use("doorLatch");assert(model.RepairPlan==diagnosisPlan,"Wrong diagnosis advanced repair plan")
use("doorHinge")
local partPlan=model.RepairPlan;use("doorPlate");assert(model.RepairPlan==partPlan,"Wrong part advanced repair plan")
use("doorPin")
local alignPlan=model.RepairPlan;use("doorFasten");assert(model.RepairPlan==alignPlan,"Wrong fastening advanced repair plan")
for _,key in {"doorAdjust","doorAdjust","doorFasten","doorOpen","doorClose"} do use(key)end
assert(phase=="Submit" and calls==0 and data.progression.reputation==0,"Functional test paid early")
use("doorSubmit")
assert(phase=="Submit" and uncertain and data.wallet.dollars==65 and data.progression.reputation==1,"Confirmed door with lost acknowledgement must award reputation once")
cancel(owner,secondToken)
assert(phase=="Submit" and uncertain,"Abandonment closed an uncertain payout")
uncertain=false;cancel(owner,secondToken)
assert(phase=="Paid" and calls==1 and data.doorsRepaired==1 and data.wallet.dollars==65 and data.progression.reputation==1,"Abandonment changed confirmed payment or reputation")
assert(not model.RepairPlan and not model.RepairRound,"Paid reconciliation retained an active plan")
cancel(owner,secondToken)
assert(phase=="Paid" and not model.CancelToken and calls==1,"Replay reset a paid repair")
local function steps(keys)for _,k in keys do use(k)end end
local latch={"doorLatch","doorPlate","doorAdjust","doorFasten","doorOpen","doorClose"}
steps({"doorAccept","doorInspect"});steps(latch);use("doorSubmit");uncertain=false;use("doorSubmit")
assert(model.OfferPay==100 and model.Paired and data.wallet.dollars==130,"Wrong terms for the third call")
steps({"doorAccept","doorInspect","doorHinge","doorPin","doorAdjust","doorAdjust","doorFasten","doorOpen","doorClose"})
assert(not shown.doorSubmit and phase=="Diagnose" and shown.doorLatch.ObjectText=="doorStillSticks","Early handover after hinge")
local cycleTwo=checkPlan()
assert(cycleTwo.current==2 and cycleTwo.checked==1 and cycleTwo.counts[6]==1 and cycleTwo.states[7]=="Next",
 "First paired close was treated as complete repair")
local pairToken,pairOrder,pairSeed=model.CancelToken,model.OrderId,model.Seed
cancel(owner,pairToken)
assert(phase=="Offer" and not model.RepairPlan and not model.RepairRound and model.OrderId==pairOrder and model.Seed==pairSeed)
checkPlan()
steps({"doorAccept","doorInspect","doorHinge","doorPin","doorAdjust","doorAdjust","doorFasten","doorOpen","doorClose"})
assert(model.CancelToken~=pairToken and checkPlan().checked==1 and model.RepairRound==2)
cancel(owner,pairToken);assert(phase=="Diagnose" and model.RepairRound==2)
use("doorHinge");assert(phase=="Diagnose" and calls==2 and data.wallet.dollars==130,"Fixed hinge diagnosed again")
steps(latch);assert(phase=="Submit" and calls==2 and data.progression.xp==30)
use("doorSubmit");uncertain=false;use("doorSubmit")
local restored=Profile.copy(data)
assert(calls==3 and restored.doorsRepaired==3 and restored.wallet.dollars==230 and restored.progression.xp==55 and restored.progression.paintingXP==0 and restored.progression.reputation==3,"Dual repair lost or duplicated its payment")
assert(model.OfferPay==85 and not model.Paired and model.Precision and shown.doorAccept.ObjectText=="doorNextOffer","Next precision offer quoted incorrectly")
steps({"doorAccept","doorInspect","doorLatch","doorPlate"})
use("doorFasten");assert(phase=="Align" and calls==3,"Bad precision setting passed")
for _=2,Repair.generated(owner.UserId,4).target do use("doorAdjust") end
steps({"doorFasten","doorOpen","doorClose","doorSubmit"});uncertain=false;use("doorSubmit")
assert(calls==4 and data.wallet.dollars==315 and data.doorsRepaired==4 and data.progression.reputation==4,"Precision repair was not paid once")
-- Cancel from every ordinary phase using the true next template, without financial changes.
local nextWork=Repair.generated(owner.UserId,5)
local nextOrder,nextSeed,nextPay=model.OrderId,model.Seed,model.OfferPay
for _,target in {"Inspect","Diagnose","Parts","Align","Open","Close","Submit"} do
 use("doorAccept")
 if phase~=target then use("doorInspect") end
 if phase~=target then use(if nextWork.hinge then "doorHinge" else "doorLatch") end
 if phase~=target then use(if nextWork.hinge then "doorPin" else "doorPlate") end
 if phase~=target then
  for _=1,nextWork.notches do
   if model.Position==nextWork.target then break end
   use("doorAdjust")
  end
  assert(model.Position==nextWork.target,"The actual adjustment did not reach the quoted template mark")
  use("doorFasten")
 end
 if phase~=target then use("doorOpen") end
 if phase~=target then use("doorClose") end
 assert(phase==target and checkPlan(),"Failed to reach real repair phase before abandon")
 local token=model.CancelToken
 cancel(owner,token)
 assert(phase=="Offer" and not model.RepairPlan and not model.RepairRound and model.OrderId==nextOrder and model.Seed==nextSeed and model.OfferPay==nextPay)
 checkPlan()
 assert(calls==4 and data.wallet.dollars==315 and data.progression.reputation==4,"Voluntary reset changed a paid profile")
end
"""
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=root / ".tools") as script:
    script.write(fixture + body + checks)
    script.flush()
    subprocess.run([str(root / ".tools/bin/luau"), script.name], check=True)
print("PASS door service: ownership, hold, safe local abandonment, replay and uncertain handover")

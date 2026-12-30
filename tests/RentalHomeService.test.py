#!/usr/bin/env python3
"""Exercise apartment-only furniture ownership, HomeState and model reconciliation.

The actual HomeService body and domain rules run against a deterministic
Roblox object/remote fixture. This does not substitute for native or cloud QA.
"""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/server/HomeService.luau").read_text()
body = source[source.index("local Service = {}"):].removesuffix("return Service\n")
fixture = r'''
local Profile=require("../src/server/Domain/Profile")
local Economy=require("../src/server/Domain/Economy")
local Config=require("../src/server/Domain/EconomyConfig")
local Furniture=require("../src/server/Domain/Furniture")
local RoomRules=require("../src/server/Domain/RoomRules")
local Rental=require("../src/server/Domain/Rental")
local RentalRules=require("../src/server/Domain/RentalRules")
local HomePlan=require("../src/shared/HomePlan")
local Finishes=require("../src/server/Domain/RoomFinishes")
local Codec=require("../src/server/Domain/OwnWorkshopCodec")
local Held=require("../src/server/Domain/HeldPurchaseProof")
local Inventory=require("../src/shared/FurnitureInventory")
local StoreFlow=require("../src/shared/StoreFlow")
local PlacementFlow=require("../src/shared/PlacementFlow")
local PurchaseFlow=require("../src/shared/PurchaseFlow")
local nodes={}
local function object(class,name,parent)
 local o={Name=name,Parent=parent,attrs={}}
 table.insert(nodes,o)
 function o:IsA(k) return class==k end
 function o:GetChildren()
  local children={}
  for _,node in nodes do if node.Parent==self then table.insert(children,node) end end
  return children
 end
 function o:FindFirstChild(n)
  for _,node in self:GetChildren() do if node.Name==n then return node end end
 end
 function o:FindFirstChildOfClass(k)
  for _,node in self:GetChildren() do if node:IsA(k) then return node end end
 end
 function o:WaitForChild(n) return assert(self:FindFirstChild(n),n) end
 function o:IsDescendantOf(ancestor)
  local node=self.Parent
  while node do if node==ancestor then return true end;node=node.Parent end
  return false
 end
 function o:GetAttribute(k)return self.attrs[k]end
 function o:SetAttribute(k,v)self.attrs[k]=v end
 function o:GetDescendants()return self:GetChildren()end
 function o:Destroy()self.Parent=nil end
 function o:PivotTo(frame)self.frame=frame end
 function o:ScaleTo()end
 return o
end
local Instance={new=function(class)return object(class)end}
local mt={}
local function vector(x,y,z)
 return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},mt)
end
mt.__add=function(a,b)return vector(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
mt.__sub=function(a,b)return vector(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
local Vector3={new=vector,zero=vector(0,0,0)}
local frameMT={__mul=function(a,b)return {position=a.position,yaw=b.yaw}end}
local CFrame={
 new=function(x,y,z)return setmetatable({position=if type(x)=="table" then x else vector(x,y,z)},frameMT)end,
 Angles=function(_,yaw,_)return {yaw=yaw}end,
}
local signal={Connect=function()end}
local workspace=object("Workspace","Workspace");local shop=object("Folder","NeighborhoodShop",workspace)
local counter=object("BasePart","Counter",shop);counter.Position=vector(32,1,0)
local model=object("Model","Home_7",workspace);model:SetAttribute("OwnerUserId",7)
local home={model=model,origin=vector(64,0,0)}
for _,name in {"BedBase","Mattress","Blanket","Pillow"} do object("BasePart",name,model)end
local player={UserId=7,CharacterAdded=signal,CharacterRemoving=signal}
local profileStatus="Ready"
local statusHook
function player:GetAttribute(key)
 assert(key=="ProfileStatus")
 if statusHook then local hook=statusHook;statusHook=nil;hook()end
 return profileStatus
end
local removed
local removalSignal={Connect=function(_,fn)removed=fn end}
function removalSignal:Fire(actor)assert(removed);removed(actor)end
local Players={PlayerAdded=signal,PlayerRemoving=removalSignal,GetPlayers=function()return {player}end}
player.Parent=Players
local character=object("Model","Character",workspace);player.Character=character
local root=object("BasePart","HumanoidRootPart",character);root.Position=home.origin+vector(8,2,4)
local humanoid=object("Humanoid","Humanoid",character);humanoid.Health=100
local World={returnHome=function()root.Position=home.origin+vector(8,2,4)end}
local task={defer=function(fn,...)fn(...)end}
local modelCreations=0
local Models={create=function()modelCreations+=1;return object("Model")end}
local FinishScene={apply=function(_,_,_)end}
local DividerDoor={apply=function()error("Unexpected divider")end}
local HomeLights={attach=function()end}
local seq=0
local Http={GenerateGUID=function()seq+=1;return "fixture-id-"..seq end}
local time=0
local os={clock=function()time+=1;return time end,time=function()return 100 end}
local RS=object("Folder","ReplicatedStorage")
local handler
local command=object("RemoteEvent","HomeCommand",RS)
command.OnServerEvent={Connect=function(_,fn)handler=fn end}
local latest
local state=object("RemoteEvent","HomeState",RS)
function state:FireClient(actor,value) assert(actor==player);latest=value end
local preview=object("RemoteEvent","HomePreview",RS)
local latestPreview
function preview:FireClient(actor,value)assert(actor==player);latestPreview=value end
local p=Profile.new(7)
p.onboarding={step="DONE",completed=true}
p.wallet.dollars=1500
local changed,writes,attempts=nil,0,0
local history,readOverride
local profiles={
 changed={Connect=function(_,fn)changed=fn end},
 read=function(actor)assert(actor==player);if readOverride then return readOverride()end;return Profile.copy(p,history)end,
 home=function(actor)assert(actor==player);return home end,
 change=function(actor,mutate,guard)
  assert(actor==player and (not guard or guard()))
  attempts+=1
  local candidate=Profile.copy(p,history)
  if not mutate(candidate) then return false,"Rejected" end
  p=assert(Profile.decode(candidate,7,history),"Invalid confirmed profile")
  writes+=1
  return true,nil
 end,
}
'''
checks = r'''
Service.start(profiles)
assert(latest.available and latest.nearHome and #latest.items==0 and latest.profileRevision==nil and latest.heldPurchaseProof==nil)
local function send(packet)
 handler(player,packet)
 assert(latest.available and latest.error==nil,tostring(latest.error))
end
local function roomCommand(action,extra)
 local packet={action=action,editorId=latest.editorId,revision=latest.revision}
 for k,v in extra or {} do packet[k]=v end
 send(packet)
end
local function owned(id)
 local found
 for _,item in latest.items do
  if item.id==id then assert(not found,"Duplicate owned ID in snapshot");found=item end
 end
 return assert(found,"Owned item disappeared from HomeState")
end
local function buy(request,catalog)
 root.Position=counter.Position
 send({action="buy",requestId=request,catalogId=catalog})
 assert(latest.ack==request)
 root.Position=home.origin+vector(8,2,4)
 for _,item in latest.items do if item.purchaseOperationId=="purchase:"..request then return item.id end end
 error("Purchase absent in inventory")
end
local function place(id,pose,request)
 roomCommand("place",{itemId=id,pose=pose,requestId=request})
 assert(latest.placementAck==request)
end
local function folder()return assert(model:FindFirstChild("Furniture"))end
local function assertPose(actual,expected)
 assert(actual and actual.x==expected.x and actual.z==expected.z and actual.rotationY==expected.rotationY,"Wrong saved pose")
end
local function oneModel(id,catalog,pose)
 local found
 for _,node in folder():GetChildren() do
  if node.Name==id then assert(not found,"Duplicate active world model");found=node end
 end
 assert(found and found:GetAttribute("OwnerUserId")==7 and found:GetAttribute("CatalogId")==catalog,"Missing or foreign world model")
 local pos=found.frame.position
 assert(pos.X==home.origin.X+pose.x and pos.Z==home.origin.Z+pose.z and math.abs(found.frame.yaw-math.rad(pose.rotationY))<1e-8,"World model at wrong pose")
end

local dormPose={x=8,z=6,rotationY=0,mode="Grid"}
local apartmentPose={x=-10,z=-6,rotationY=90,mode="Grid"}
local guestDormPose={x=-10,z=6,rotationY=0,mode="Grid"}
local dormId=buy("buy-dorm","floor-plant-v1")
place(dormId,dormPose,"place-dorm")
local beforeRent=latest.dollars
roomCommand("rent")
assert(latest.dollars==beforeRent-RentalRules.price and not owned(dormId).placed and #folder():GetChildren()==0)
local apartmentId=buy("buy-apartment","side-table-v1")
assert(apartmentId~=dormId and #latest.items==2)
place(apartmentId,apartmentPose,"place-apartment")
assertPose(owned(apartmentId).placed,apartmentPose)
oneModel(apartmentId,"side-table-v1",apartmentPose)
assert(#folder():GetChildren()==1 and not owned(dormId).placed)
local beforeExpiry=latest.dollars
local apartmentEditor=latest.editorId

-- Expiry is the same domain transaction as ProfileService uses; HomeService gets
-- the committed change and must expose the retained inventory and active layout.
assert(profiles.change(player,function(candidate)
 return Rental.consume(candidate,RentalRules.term+RentalRules.grace)
end))
changed(player)
assert(latest.available and latest.rental.remaining==0 and latest.rental.returned and latest.layout==Furniture.layout)
assert(latest.editorId~=apartmentEditor and latest.dollars==beforeExpiry and #latest.items==2)
assertPose(owned(dormId).placed,dormPose)
assert(not owned(apartmentId).placed and owned(apartmentId).purchaseOperationId=="purchase:buy-apartment"
 and p.inventory[apartmentId].catalogItemId=="side-table-v1","Apartment-only item was lost or appeared placed")
assertPose(p.housing.lease.archive.placements[apartmentId],apartmentPose)
oneModel(dormId,"floor-plant-v1",dormPose)
assert(#folder():GetChildren()==1 and not folder():FindFirstChild(apartmentId),"Expired apartment model leaked into the dorm")

-- Install that exact ID directly from the free-room inventory, with no second
-- purchase or charge. Replaying a confirmed placement cannot create a model.
local writeBefore=writes
place(apartmentId,guestDormPose,"place-saved-in-dorm")
place(apartmentId,guestDormPose,"place-saved-in-dorm")
assert(writes==writeBefore+1 and latest.dollars==beforeExpiry and #latest.items==2)
assertPose(owned(apartmentId).placed,guestDormPose)
oneModel(apartmentId,"side-table-v1",guestDormPose)
assert(#folder():GetChildren()==2,"Reinstalling owned furniture duplicated or removed a model")
assertPose(p.housing.lease.archive.placements[apartmentId],apartmentPose)

-- Simulate profile serialization across the next layout transition. The two
-- layouts may save different poses for the same ID; only one model is active.
p=Profile.copy(p)
changed(player)
roomCommand("rent")
assert(latest.dollars==beforeExpiry-RentalRules.price and #latest.items==2 and #folder():GetChildren()==1)
assertPose(owned(apartmentId).placed,apartmentPose)
assertPose(p.housing.lease.archive.placements[apartmentId],guestDormPose)
assert(not owned(dormId).placed and not folder():FindFirstChild(dormId))
oneModel(apartmentId,"side-table-v1",apartmentPose)
local invCount=0
for _ in p.inventory do invCount+=1 end
assert(invCount==2 and p.inventory[apartmentId].purchaseOperationId=="purchase:buy-apartment","Re-rent changed ownership")
print("PASS rental: apartment-only item remains installable in dorm, no rebuy, restored original pose and one active world model")
-- R1's actual ProfileStore still blocks v29. Supply a valid read-only
-- synthetic profile directly to the real HomeService mock to exercise dormant
-- defensive code, not a live workshop acquisition or writer.
local held=buy("workshop-held-fixture","floor-plant-v1")
local heldModelVersion=p.inventory[held].modelVersion
history=assert(Codec.history({
 {quoteId="fixture-q",catalogId="fixture-w",templateId="fixture-room",templateVersion=2,dollars=1},
},{
 {templateId="fixture-room",templateVersion=2,catalogItemId="floor-plant-v1",modelVersion=heldModelVersion},
}),"Synthetic history invalid")
p.schemaVersion=29
p.ownWorkshop={
 deed={ownerUserId=7,operationId="personal-workshop:7",requestId="synthetic",quoteId="fixture-q",
  catalogId="fixture-w",templateId="fixture-room",templateVersion=2,paidDollars=1,acquiredAt=100},
 revision=3,placements={[held]={x=8,y=0,z=6,rotationY=0,workshopTemplateVersion=2}},
}
p=assert(Profile.decode(p,7,history),"Readable v29 fixture invalid")
local oldActive=assert(folder():FindFirstChild(apartmentId),"Ordinary active model missing")
local staleHeldModel=object("Model",held,folder())
local beforeProjectionCreations=modelCreations
local beforeWrites,beforeAttempts=writes,attempts
local beforeMoney,beforeXP,beforeRep,beforeRevision,beforeRoom=p.wallet.dollars,p.progression.xp,p.progression.reputation,p.revision,p.housing.revision
local beforeReceipt=#p.recentOperations
local beforeWorkshop=p.ownWorkshop.placements[held]
local originalOperation=p.inventory[held].purchaseOperationId
changed(player)
assert(latest.available and #latest.items==2 and owned(apartmentId).placed and not owned(dormId).placed,
 "Home-only snapshot must keep ordinary active and alternate/stored items")
local function homeListContains(id)
 for _,item in latest.items do if item.id==id then return true end end
 return false
end
assert(not homeListContains(held) and p.inventory[held].purchaseOperationId==originalOperation,
 "Workshop-held property must not falsely appear Stored or disappear from actual ownership")
local projected=Inventory.project(latest.items,"Stored")
assert(projected.counts.All==2 and projected.counts.Stored==1 and projected.counts.Placed==1 and #projected.items==1
 and projected.items[1].id==dormId,"Home stored projection incorrectly counted workshop or alternate inventory")
for _,goal in latest.plan.goals do
 for _,req in goal.requirements do assert(req.itemId~=held,"Home plan selected a workshop-held item") end
end
assert(not staleHeldModel.Parent and not folder():FindFirstChild(held) and folder():FindFirstChild(apartmentId)==oldActive
 and #folder():GetChildren()==1 and modelCreations==beforeProjectionCreations,
 "Home reconciliation retained/created a workshop model or replaced ordinary model")
-- The existing legacy observer must still not falsely confirm from the
-- home-only list and bare acknowledgement. The new status path is separate.
local exactReplay=assert(Economy.purchase(p,"workshop-held-fixture","floor-plant-v1","must-not-mint",999),"Held item paid replay lost exact receipt")
assert(exactReplay.itemInstanceId==held and p.inventory["must-not-mint"]==nil and p.wallet.dollars==beforeMoney and #p.recentOperations==beforeReceipt,
 "Held item replay double-debited or minted")
local pendingBuy=PurchaseFlow.request(nil,"floor-plant-v1","workshop-held-fixture",0)
local pendingProof,proofOutcome,proofId=PurchaseFlow.observe(pendingBuy,latest.items,"workshop-held-fixture",nil)
assert(pendingProof==pendingBuy and proofOutcome=="Pending" and proofId==nil,
 "Legacy observer must not falsely confirm from home-only list/ack")

local editor=latest.editorId
local heldPose={x=8,z=6,rotationY=0,mode="Grid"}
handler(player,{action="probe",editorId=editor,itemId=held,sequence=1,revision=beforeRoom,pose=heldPose})
assert(latestPreview and latestPreview.itemId==held and latestPreview.sequence==1 and latestPreview.pose==nil and latestPreview.error=="NotOwned",
 "Actual home preview authorized workshop-held ID")

for _,revision in {beforeRoom,beforeRoom-1} do
 local pending=StoreFlow.request(nil,held,editor,revision,"held-store",0)
 assert(pending,"Store fixture did not create pending command")
 local packet={action="store",editorId=editor,itemId=held,revision=revision,requestId="held-store"}
 handler(player,packet);handler(player,packet)
 local left,outcome=StoreFlow.observe(pending,latest)
 assert(latest.storeAck=="held-store" and latest.error=="NotOwned" and left==nil and outcome=="Rejected",
  "Duplicate/stale home store fast-path returned a false confirmation for held workshop item")
 local place=PlacementFlow.start("held-place",editor,held,revision,heldPose,0)
 local proposal={action="place",editorId=editor,itemId=held,revision=revision,requestId="held-place",pose=heldPose}
 handler(player,proposal);handler(player,proposal)
 local pendingPlace,placeOutcome=PlacementFlow.observe(place,latest)
 assert(latest.placementAck=="held-place" and latest.error=="NotOwned" and pendingPlace==nil and placeOutcome=="Rejected",
  "Duplicate/stale home placement resolved as success")
end
assert(writes==beforeWrites and attempts==beforeAttempts,"Held workshop commands reached a profile mutation callback")
handler(player,{action="store",editorId="stale-editor",itemId=held,revision=beforeRoom,requestId="stale-held"})
assert(latest.storeAck=="stale-held" and latest.error=="StaleRevision","Expired editor token accepted held item")
model:SetAttribute("OwnerUserId",8)
handler(player,{action="store",editorId=editor,itemId=held,revision=beforeRoom,requestId="wrong-home"})
assert(latest.storeAck=="wrong-home" and latest.error=="GoHome","Foreign home could edit workshop-held inventory")
model:SetAttribute("OwnerUserId",7)
handler(player,{action="store",editorId=editor,itemId="foreign-id",revision=beforeRoom,requestId="foreign-store"})
assert(latest.storeAck=="foreign-store" and latest.error=="NotOwned" and writes==beforeWrites,"Foreign inventory store changed profile")
-- The ordinary archive-only item still behaves exactly as Stored in this
-- home, and exact old placement replay still avoids a second write/model.
local pendingOrdinary=StoreFlow.request(nil,dormId,editor,beforeRoom,"archive-store",0)
handler(player,{action="store",editorId=editor,itemId=dormId,revision=beforeRoom,requestId="archive-store"})
local ordinaryLeft,ordinaryOutcome=StoreFlow.observe(pendingOrdinary,latest)
assert(ordinaryLeft==nil and ordinaryOutcome=="Confirmed" and latest.error==nil and p.housing.lease.archive.placements[dormId],
 "Old archive-only home-store no-op or alternate pose was broken")
local oldPose=owned(apartmentId).placed
local prior=PlacementFlow.start("old-replay",editor,apartmentId,beforeRoom-1,{x=oldPose.x,z=oldPose.z,rotationY=oldPose.rotationY,mode="Grid"},0)
handler(player,{action="place",editorId=editor,itemId=apartmentId,revision=beforeRoom-1,requestId="old-replay",
 pose={x=oldPose.x,z=oldPose.z,rotationY=oldPose.rotationY,mode="Grid"}})
local remaining,ordinaryPlace=PlacementFlow.observe(prior,latest)
assert(remaining==nil and ordinaryPlace=="Confirmed" and latest.error==nil,"Old exact ordinary placement replay should still confirm")
assert(writes==beforeWrites and p.schemaVersion==29 and p.revision==beforeRevision and p.housing.revision==beforeRoom
 and p.wallet.dollars==beforeMoney and p.progression.xp==beforeXP and p.progression.reputation==beforeRep
 and #p.recentOperations==beforeReceipt and p.inventory[held].purchaseOperationId==originalOperation
 and p.ownWorkshop.placements[held]==beforeWorkshop and not p.housing.placements[held],
 "Scoped home commands changed inventory, deed, revision, receipt, XP, cash or schema")
assert(not homeListContains(held) and not folder():FindFirstChild(held) and folder():FindFirstChild(apartmentId)==oldActive
 and #folder():GetChildren()==1 and modelCreations==beforeProjectionCreations,
 "Refused home workshop commands created a duplicate model or falsely Stored item")
print("PASS home workshop guard: real snapshots/preview/commands reject held item, no false client success, ordinary alternate/replay preserved")
-- R2b's exact read-only prior-status route on the real callback. This is a
-- synthetic confirmed v29 fixture, not an enabled profile writer/lease.
local function query(req,sku)
 handler(player,{action="buy",requestId=req,catalogId=sku})
 return latest
end
local function heldQuery()return query("workshop-held-fixture","floor-plant-v1")end
local startAttempts,startWrites,startSeq=attempts,writes,seq
local lostReceipt=heldQuery() -- Leave this first response unobserved, like a lost ack.
assert(lostReceipt.heldPurchaseProof and lostReceipt.available and not lostReceipt.nearShop
 and lostReceipt.profileRevision==p.revision and seq==startSeq and attempts==startAttempts and writes==startWrites,
 "Already acquired held status away must not call transaction or generate new purchase ID")
player.Character=nil -- Respawn does not invalidate owner-bound historical status.
local repeated=heldQuery()
local pp=repeated.heldPurchaseProof
assert(pp and pp.ownerUserId==7 and pp.location=="Workshop" and pp.requestId=="workshop-held-fixture"
 and pp.receipt.itemInstanceId==held and pp.receipt.operationId==exactReplay.operationId and pp.receipt.subjectId==exactReplay.subjectId
 and pp.receipt.dollarsDelta==exactReplay.dollarsDelta and pp.receipt.at==exactReplay.at and pp.modelVersion==heldModelVersion
 and pp.profileRevision==repeated.profileRevision and pp.workshopRevision==p.ownWorkshop.revision and not homeListContains(held),
 "Repeated held status after respawn did not contain exact current historical receipt")
local resolved,kind,resolvedItem,watermark=PurchaseFlow.observeSnapshot(pendingBuy,repeated,7,true,nil)
assert(resolved==nil and kind=="ConfirmedWorkshop" and resolvedItem==nil and watermark==p.revision,
 "Actual lost historical ack away did not settle independent proof")
assert(attempts==startAttempts and writes==startWrites and p.revision==beforeRevision and p.wallet.dollars==beforeMoney,
 "Held replay re-entered purchase/store or changed money/revision")
player.Character=character

handler(player,{action="sync"})
assert(latest.heldPurchaseProof==nil and latest.profileRevision==p.revision,"Unrelated sync cached a previous held proof")
local awayNew=query("new-never-buy","floor-plant-v1")
assert(awayNew.error=="GoShop" and not awayNew.heldPurchaseProof and attempts==startAttempts,"New away request bypassed purchase guard")
local awayWrong=query("workshop-held-fixture","side-table-v1")
assert(awayWrong.error=="GoShop" and not awayWrong.heldPurchaseProof and attempts==startAttempts,"Wrong SKU away bypassed original guard")
root.Position=counter.Position
local wrong=query("workshop-held-fixture","side-table-v1")
assert(wrong.error=="OperationConflict" and not wrong.heldPurchaseProof and writes==startWrites and attempts==startAttempts+1,
 "Wrong SKU inside shop changed original request conflict semantics")
root.Position=home.origin+vector(8,2,4)
startAttempts=attempts
profileStatus="Saving"
local busy=heldQuery()
assert(not busy.available and busy.error=="Unavailable" and not busy.heldPurchaseProof and #busy.items==0
 and busy.profileRevision==p.revision and attempts==startAttempts,"Saving held status emitted proof or failed observation-only header")
profileStatus="Ready"

local function secondRead(fresh)
 local reads=0
 readOverride=function()
  reads+=1
  if reads==1 then return Profile.copy(p,history) end
  return fresh()
 end
 local response=heldQuery()
 readOverride=nil
 assert(reads==2,"Must build status from fresh second confirmed read")
 return response
end
local function unavailable(response)
 assert(response and not response.available and response.error=="Unavailable" and not response.heldPurchaseProof and #response.items==0
  and response.dollars==0 and response.plan==nil and response.career==nil and response.homeName=="",
  "A targeted failed fresh recheck leaked visible proof or profile data")
 local still,result=PurchaseFlow.observeSnapshot(pendingBuy,response,7,true,nil)
 assert(still==pendingBuy and result=="Pending","Pre-watermark observer falsely confirmed a failed targeted response")
 assert(attempts==startAttempts and writes==startWrites,"Failed read-only proof fell through to purchase writer")
end
unavailable(secondRead(function()return nil end))
local downgrade=Profile.copy(p,history)
downgrade.schemaVersion=27;downgrade.ownWorkshop=nil
unavailable(secondRead(function()return downgrade end))
local wrongOwner=Profile.copy(p,history);wrongOwner.userId=8
unavailable(secondRead(function()return wrongOwner end))
local mismatch=Profile.copy(p,history)
mismatch.inventory[held].acquiredAt+=1
unavailable(secondRead(function()return mismatch end))
local older=Profile.copy(p,history);older.revision-=1
unavailable(secondRead(function()return older end))
-- A replaced HomeService context during read must not return an old proof
-- even when the raw receipt still matches.
local replaced=secondRead(function()
 Players.PlayerRemoving:Fire(player)
 return Profile.copy(p,history)
end)
unavailable(replaced)
assert(replaced.profileRevision==nil,"Replaced context published stale revision header")
-- A context replaced during the Ready getter after the earlier check must
-- also suppress an otherwise successful pure receipt recheck.
statusHook=function()Players.PlayerRemoving:Fire(player)end
local replacedLate=heldQuery()
unavailable(replacedLate)
assert(replacedLate.profileRevision==nil,"Post-check context replacement published proof/header")
local afterContext=heldQuery()
assert(afterContext.heldPurchaseProof and afterContext.available,"Fresh same-owner context no longer confirms")

-- General malformed-foreign version-aware snapshots are unavailable and
-- contain no ownership/receipt data even on sync.
readOverride=function()return wrongOwner end
handler(player,{action="sync"})
readOverride=nil
assert(not latest.available and latest.error=="Unavailable" and #latest.items==0 and latest.dollars==0
 and latest.profileRevision==nil and latest.homeName=="","Malformed foreign v29 snapshot leaked private data")

-- A genuinely same exact prior item moving to home before response is
-- represented by ordinary *real* visible ownership, not a workshop claim.
local moved=Profile.copy(p,history)
moved.ownWorkshop.placements[held]=nil;moved.ownWorkshop.revision+=1;moved.revision+=1
moved=assert(Profile.decode(moved,7,history),"Home-transition synthetic fresh profile invalid")
local ordinaryProof=secondRead(function()return moved end)
assert(ordinaryProof.available and not ordinaryProof.heldPurchaseProof and homeListContains(held) and ordinaryProof.profileRevision==moved.revision,
 "Same exact item newly home-eligible did not emit truthful ordinary data")
local ordinaryPending,ordinaryResult,id=PurchaseFlow.observeSnapshot(pendingBuy,ordinaryProof,7,true,watermark)
assert(ordinaryPending==nil and ordinaryResult=="Confirmed" and id==held,"Real fresh home item failed ordinary confirmation")

local zero=Profile.copy(p,history)
zero.inventory[held].paidDollars=0;zero.inventory[held].acquiredAt=0
zero.recentOperations={}
zero=assert(Profile.decode(zero,7,history),"Historical zero fixture rejected")
readOverride=function()return Profile.copy(zero,history)end
local priorZero=heldQuery()
readOverride=nil
assert(priorZero.heldPurchaseProof and priorZero.heldPurchaseProof.receipt.dollarsDelta==0 and priorZero.heldPurchaseProof.receipt.at==0,
 "Server replaced zero/aged historical amount or time")
assert(select(2,PurchaseFlow.observeSnapshot(pendingBuy,priorZero,7,true,nil))=="ConfirmedWorkshop","Valid zero proof did not settle")
assert(writes==startWrites and attempts==startAttempts and p.revision==beforeRevision and p.wallet.dollars==beforeMoney
 and p.ownWorkshop.placements[held]==beforeWorkshop and #p.recentOperations==beforeReceipt,
 "Status/recheck scenarios changed actual paid item or profile")
print("PASS actual HomeService: read-only lost ack away/respawn, exact proof/current header, changed/foreign/context failure empty, old guard and zero history")


'''
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools") as script:
    script.write(fixture + body + checks)
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)

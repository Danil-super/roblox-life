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
local Players={PlayerAdded=signal,PlayerRemoving=signal,GetPlayers=function()return {player}end}
player.Parent=Players
local character=object("Model","Character",workspace);player.Character=character
local root=object("BasePart","HumanoidRootPart",character);root.Position=home.origin+vector(8,2,4)
local humanoid=object("Humanoid","Humanoid",character);humanoid.Health=100
local World={returnHome=function()root.Position=home.origin+vector(8,2,4)end}
local task={defer=function(fn,...)fn(...)end}
local Models={create=function()return object("Model")end}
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
function preview:FireClient()end
local p=Profile.new(7)
p.onboarding={step="DONE",completed=true}
p.wallet.dollars=1500
local changed,writes=nil,0
local profiles={
 changed={Connect=function(_,fn)changed=fn end},
 read=function(actor)assert(actor==player);return Profile.copy(p)end,
 home=function(actor)assert(actor==player);return home end,
 change=function(actor,mutate,guard)
  assert(actor==player and (not guard or guard()))
  local candidate=Profile.copy(p)
  if not mutate(candidate) then return false,"Rejected" end
  p=assert(Profile.decode(candidate,7),"Invalid confirmed profile")
  writes+=1
  return true,nil
 end,
}
'''
checks = r'''
Service.start(profiles)
assert(latest.available and latest.nearHome and #latest.items==0)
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
'''
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools") as script:
    script.write(fixture + body + checks)
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)

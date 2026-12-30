"""Exercise the local Jobs directory with replicated stations, offers and changing rates."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
sites = (root / "src/client/DistrictSites.luau").read_text().split("\nreturn Sites")[0]
ui = (root / "src/client/DistrictJobsController.luau").read_text()
ui = ui[ui.index("local District ="):ui.rindex("\nreturn District")]
fixture = """
local Strings=require("../src/shared/Strings")
local AssemblyPlan=require("../src/shared/AssemblyWorkPlan")
local RoutePlan=require("../src/shared/RouteWorkPlan")
local RepairPlan=require("../src/shared/RepairWorkPlan")
local ProjectPlan=require("../src/shared/ProjectWorkPlan")
local OfferPreview=require("../src/shared/DistrictOfferPreview")
local GuiService={}
local Config=require("../src/server/Domain/EconomyConfig")
local nodes={}
local Instance={new=function(kind)
 local node={ClassName=kind,Visible=true,Active=true,attrs={}}
 table.insert(nodes,node)
 function node:IsA(k)return k==kind or (k=="BasePart" and kind=="VehicleSeat") end
 function node:GetChildren()local children={};for _,item in nodes do if item.Parent==self then table.insert(children,item) end end;return children end
 function node:FindFirstChild(n)for _,item in self:GetChildren() do if item.Name==n then return item end end end
 function node:GetAttribute(k)return self.attrs[k] end
 function node:IsDescendantOf(ancestor)local parent=self.Parent;while parent do if parent==ancestor then return true end;parent=parent.Parent end;return false end
 function node:SetAttribute(k,v)self.attrs[k]=v end
 function node:GetPropertyChangedSignal()return {Connect=function(_,cb)self.changed=cb end}end
 node.Activated={Connect=function(_,cb)node.click=cb end}
 return node
end}
local function child(parent,kind,name)local node=Instance.new(kind);node.Parent,node.Name=parent,name;return node end
local UDim2={new=function(_,x,_,y)return {X=x,Y=y} end,fromScale=function()return {} end,fromOffset=function(x,y)return {X=x,Y=y} end}
local Vector2={new=function()return {} end,zero={}}
local now=10
local os={clock=function()return now end}
local Vector3={new=function(x,y,z)return {X=x,Y=y,Z=z} end}
local Color3={fromRGB=function()return {} end}
local Enum={Font={},TextXAlignment={Left="Left"}}
local workspace=Instance.new("Workspace")
"""
checks = """
local homes=child(workspace,"Folder","Homes")
local room=child(homes,"Model","Home_1");room.attrs.OwnerUserId=1
local clientRoom=child(homes,"Model","Client_1");clientRoom.attrs.OwnerUserId=1
local desk=child(room,"BasePart","Desk")
local point=child(desk,"Attachment","WorkPoint")
local bench=child(room,"Model","StoolBench");bench.attrs.Step=0
local courier=child(room,"Folder","Courier");courier.attrs.RouteStage="Offer";courier.attrs.Address=104
child(child(courier,"Part","Pickup"),"BasePart","Plate")
local bike=child(courier,"Model","CargoBike");child(bike,"VehicleSeat","Saddle");child(bike,"BasePart","Rack")
local near=child(child(courier,"Part","Recipient"),"BasePart","Plate");near.attrs.RecipientAddress=104
local personal=child(child(room,"Folder","PersonalTransport"),"Model","PersonalRide");local privateRack=child(personal,"BasePart","Rack");local privateSeat=child(personal,"VehicleSeat","Saddle");privateSeat.attrs.CourierOwner=1;privateSeat.attrs.OfferSeatUnoccupied=true;personal.attrs.Kind="Scooter"
local moving=child(room,"Folder","Moving");moving.attrs.RouteStage="Offer";moving.attrs.Address=201
child(child(moving,"Model","Pickup"),"BasePart","Plate");local moveRecipient=child(child(moving,"Model","Recipient"),"BasePart","Plate");moveRecipient.attrs.RecipientAddress=201
local van=child(moving,"Model","CargoVan");child(van,"BasePart","Bay");child(van,"VehicleSeat","Driver")
local nook=child(room,"Folder","Renovation");local brief=child(nook,"BasePart","Brief");local kit=child(child(nook,"Part","Depot"),"BasePart","Plate");local mat=child(nook,"BasePart","Delivery");local shelfPoint=child(nook,"BasePart","ShelfPoint");shelfPoint.attrs.ActionKey="shelfLeft";nook.attrs.Phase="Offer"
local door=child(room,"Model","RepairDoor");door.attrs.Phase="Offer";door.attrs.OfferPay=65;door.attrs.Paired=false;door.attrs.Precision=false;local doorPoint=child(door,"BasePart","WorkPoint")
child(room,"BasePart","Lamp")
local jobs=Instance.new("Frame");local heading=child(jobs,"TextLabel","Heading")
local rates=Instance.new("RemoteEvent");local stateEvent=rates
"""
server = (root / "src/server/JobService.luau").read_text()
rates = server[server.index("\tlocal minPay, maxPay"):server.index("\n\tlocal contexts:")]
checks += "\nlocal EconomyConfig=Config\n" + rates + """
moving.attrs.Rent=require("../src/server/Domain/MovingJob").rent;nook.attrs.OfferPay=Config.nookPay.dollars;moving.attrs.OfferPay=120;courier.attrs.OfferPay=45
local player=Instance.new("Player");player.UserId=1;player.attrs.OnboardingStep="PLACE"
local lang,ready,selected="en",true,{}\nlocal cancelled,cancelledKinds={},{}
local actions={abandonDoor="Repair",abandonLamp="Lamp",abandonWorkshop="Workshop",abandonCourier="Courier",abandonMoving="Moving"}
local districtCommand={FireServer=function(_,action,token)
 table.insert(cancelled,token);table.insert(cancelledKinds,(assert(actions[action],"Unexpected district command: "..action)))
end}
local function t(k)return Strings.text(lang,k) end
local routeAck=true
local actualRender=District.start(jobs,heading,player,rates,t,function()return ready and player.attrs.OnboardingStep=="DONE"end,function(k)table.insert(selected,k);return routeAck end,__ABANDON_CALLBACK__)
local open=jobs:FindFirstChild("District");local page=jobs:FindFirstChild("DistrictPage")
local list=page:FindFirstChild("List");local function card(k)return list:FindFirstChild(k)end
local details=assert(page:FindFirstChild("OfferDetails"),"Directory lacks prospective offer details")
local detailBody=details:FindFirstChild("Body")
-- Existing directory fixture historically published only scalar price and route
-- stage. Supply the coherent offer snapshot in controlled complete-offer cases.
-- New partial/stale scenarios below call actualRender directly, without this publisher.
courier.attrs.AcrossStreet=false;courier.attrs.SortRequired=false;courier.attrs.Fragile=false;courier.attrs.OwnRideEligible=false
moving.attrs.Tall=false;moving.attrs.StrapsRequired=false;moving.attrs.OwnVanEligible=false
local function publishOffers()
 for _,entry in {{courier,"Courier"},{moving,"Moving"}} do
  local m,k=entry[1],entry[2]
  local a=m.attrs
  if (a.RouteStage=="Offer" or a.RouteStage=="Paid") and not a.CancelToken then
   a.Phase=a.RouteStage;a.OfferPreviewKey=k.."-fixture"
   if k=="Moving" then
    a.Template=if a.Tall then "move-wardrobe-v1" elseif a.StrapsRequired then "move-secured-v1" else "move-cabinet-v1"
    a.OfferOwnEligible=a.OwnVanEligible;a.OfferPersonalKind=if a.OfferOwnEligible then "Compact" else nil
   else a.OfferPersonalKind=if a.OwnRideEligible then "Scooter" else nil end
   a.OfferPreview=OfferPreview.encodeRoute({kind=k,phase=a.Phase,stage=a.RouteStage,key=a.OfferPreviewKey,
    address=a.Address,quote=a.OfferPay,rent=a.Rent,across=a.AcrossStreet,sorted=a.SortRequired,fragile=a.Fragile,
    tall=a.Tall,straps=a.StrapsRequired,template=a.Template,personalKind=a.OfferPersonalKind,own=if k=="Courier" then a.OwnRideEligible else a.OfferOwnEligible})
  elseif a.RouteStage~="Offer" and a.RouteStage~="Paid" and not a.CancelToken then
   local stage=a.RouteStage
   a.Phase=if stage=="Mount" or stage=="OwnMount" or stage=="Ride" or stage=="Unload" then "Loaded"
    elseif stage=="OwnCarry" or stage=="Tilt" or stage=="OwnTilt" then "Carry" else stage
   a.OfferPreview=nil;a.OfferPreviewKey=nil
  end
 end
 local a=bench.attrs
 if a.Step==0 or a.Phase=="Paid" then
  a.Phase=if a.Step==0 then "Offer" else "Paid"
  a.Kit=a.Kit or "stool";a.OfferPreviewKey="desk-fixture"
  if a.CommissionKit then a.CommissionId="assembly:1:4" else a.CommissionId=nil end
  local quotes={}
  for _,k in {"stool","shelf","cabinet"} do
   local pay=Config.assemblyPay[k]
   table.insert(quotes,{kit=k,base=pay.dollars,max=pay.dollars+pay.cleanBonus+(if a.CommissionKit==k then Config.assemblyCommission.dollars else 0)})
  end
  a.OfferPreview=OfferPreview.encodeWorkshop({kind="Workshop",phase=a.Phase,key=a.OfferPreviewKey,
   featured=a.CommissionKit,commissionQuote=a.CommissionQuote,commissionId=a.CommissionId},quotes)
 elseif a.RouteAction and not a.CancelToken then a.Phase="Active" end
 for _,entry in {{"RepairDoor","Repair"},{"LampBench","Lamp"},{"Renovation","Renovation"},{"Atelier","Atelier"}} do
  local m=room:FindFirstChild(entry[1]);local k=entry[2]
  if m then
   local f=m.attrs
   if (f.Phase=="Offer" or f.Phase=="Paid") and not f.CancelToken then
    f.OfferPreviewKey=k..":1:fixture"
    if k=="Repair" then f.OrderId=f.OfferPreviewKey end
    f.OfferPreview=OfferPreview.encodeStation({kind=k,phase=f.Phase,stage=f.Phase,key=f.OfferPreviewKey,
     orderId=f.OrderId,quote=f.OfferPay,paired=f.Paired,precision=f.Precision})
   else f.OfferPreviewKey=nil;f.OfferPreview=nil end
  end
 end
end
local function render()publishOffers();actualRender()end
local function detailText()
 local lines={}
 for _,row in detailBody:GetChildren() do if row.Visible then table.insert(lines,row.Text) end end
 return table.concat(lines," | ")
end
render();open.click();assert(not open.Visible and not page.Visible,"Directory opened before DONE")
player.attrs.OnboardingStep="DONE";render();open.click();assert(page.Visible)
local sort=page:FindFirstChild("Sort")
local function order(expected)
 for row,kind in expected do assert(card(kind).Position.Y==(row-1)*74,kind.." row "..row) end
end
order({"Workshop","Courier","Repair","Moving","Renovation"})
local chosenBefore=#selected
door.attrs.Phase="Inspect";render();order({"Repair","Workshop","Courier","Moving","Renovation"})
assert(card("Repair").Text:find(t("districtResume"),1,true),"Current job has no resume label")
assert(card("Repair").SelectionOrder==1 and #selected==chosenBefore,"Reordering activated a route or left old gamepad order")
lang="ru";render();assert(card("Repair").Text:find("Продолжить",1,true),"Resume not in Russian")
sort.click();order({"Renovation","Moving","Repair","Workshop","Courier"})
assert(card("Repair").SelectionOrder==3,"Payout sort affected by active job")
sort.click();order({"Repair","Workshop","Courier","Moving","Renovation"})
local abandon=card("RepairAbandon")
local keep=card("KeepRepair")
local confirm=card("ConfirmRepair")
assert(not abandon.Visible, "No server attempt: repair must not be cancellable")
door.attrs.CancelToken="door-one"
render();assert(abandon.Visible and not keep.Visible and not confirm.Visible)
assert(abandon.Position.Y==74 and card("Workshop").Position.Y==124,"Repair controls overlapped other cards")
abandon.click()
assert(keep.Visible and confirm.Visible and #cancelled==0 and abandon.Text==t("districtRepairAbandonWarning"))
assert(abandon.Text:find("Без выплаты",1,true),"Russian confirmation did not name the lost progress/payment")
keep.click()
assert(not confirm.Visible and #cancelled==0,"Keeping the order sent a cancellation")
abandon.click()
door.attrs.CancelToken="newer"
confirm.click()
assert(#cancelled==0,"Stale confirmation sent a cancellation")
render();assert(not confirm.Visible)
lang="en";render();abandon.click()
assert(abandon.Text==t("districtRepairAbandonWarning"),"English confirmation missing")
confirm.click();confirm.click()
assert(#cancelled==1 and cancelled[1]=="newer" and abandon.Text==t("districtRepairAbandonPending"),
 "A confirmation sent no token or repeated it immediately")
-- Same active attempt, delayed replication; closing or changing UI must never revoke it.
for _,locale in {"en","ru"} do
 lang=locale;render()
 assert(keep.Text==t("abandonClose") and confirm.Text==t("saving") and not confirm.Active,
  "Pending cancellation falsely offers Keep, or permits an immediate retry: "..locale)
 assert(abandon.Text==t("districtRepairAbandonPending"))
 keep.click();assert(not page.Visible,"Pending Close did not close the directory")
 open.click();abandon.click();confirm.click()
 assert(page.Visible and keep.Text==t("abandonClose") and not confirm.Active and #cancelled==1,
  "Close/reopen reset pending state or retry cooldown: "..locale)
end
page:FindFirstChild("Back").click();open.click();confirm.click()
assert(keep.Text==t("abandonClose") and #cancelled==1 and not confirm.Active,"Back reset pending")
jobs.Visible=false;jobs.changed();render()
jobs.Visible=true;render();open.click();confirm.click()
assert(keep.Text==t("abandonClose") and #cancelled==1 and not confirm.Active,"Phone close reset pending")
ready=false;render();assert(not page.Visible)
ready=true;render();open.click();confirm.click()
assert(keep.Text==t("abandonClose") and #cancelled==1 and not confirm.Active,"Profile readiness reset pending")
door.attrs.Phase="Diagnose";render()
assert(keep.Text==t("abandonClose") and #cancelled==1,"A step of the same attempt reset pending")
door.Parent=nil;render()
assert(abandon.Visible and keep.Text==t("abandonClose") and not confirm.Active,"Unavailable model falsely ended pending")
door.Parent=room;render()
now=11.99;confirm.click();render()
assert(#cancelled==1 and not confirm.Active,"Retry early after delayed replication")
now=12
for _,locale in {"en","ru"} do
 lang=locale;render()
 assert(keep.Text==t("abandonClose") and confirm.Text==t("abandonRetry") and confirm.Active)
end
confirm.click();confirm.click()
assert(#cancelled==2 and cancelled[2]=="newer" and not confirm.Active,"Retry duplicated or changed attempt")
door.attrs.CancelToken="third";render()
assert(not confirm.Visible and not keep.Visible and abandon.Visible and abandon.Active,
 "New server attempt did not expire pending cancellation")
abandon.click();confirm.click()
assert(#cancelled==3 and cancelled[3]=="third","New attempt incorrectly inherited cooldown")
keep.click();assert(not page.Visible)
door.attrs.CancelToken=nil
door.attrs.Phase="Paid";render();assert(not page.Visible,"Hidden server resolution stole focus")
open.click();order({"Workshop","Courier","Repair","Moving","Renovation"})
assert(not abandon.Visible and not confirm.Visible,"Paid repair still offers abandonment")
assert(not card("Repair").Text:find(t("districtResume"),1,true),"Completed job still marked active")
door.attrs.Phase="Offer";lang="en";render()
moving.attrs.Rent=nil;render();order({"Workshop","Courier","Repair","Renovation"})
assert(not card("Moving").Active and card("Moving").SelectionOrder>4,"Unavailable job blocked active rows")
moving.attrs.Rent=30;render()
sort.click();order({"Renovation","Moving","Repair","Workshop","Courier"})
for _,locale in {"ru","en"} do
 lang=locale;render()
 assert(card("Moving").Text:find(string.format(t("districtMoveQuote"),201,150,30,120),1,true))
 assert(card("Renovation").Text:find("$360",1,true) and sort.Text==t("offersByPay"))
end
moving.attrs.OfferPay=50;render();order({"Renovation","Repair","Workshop","Moving","Courier"})
assert(card("Moving").Text:find(string.format(t("districtMoveQuote"),201,80,30,50),1,true),"Ranked by gross rental price")
moving.attrs.OfferPay=120
nook.attrs.Phase="Completed";render();order({"Moving","Repair","Workshop","Courier","Renovation"})
assert(card("Renovation").Active and not card("Renovation").Text:find("$",1,true))
moving.attrs.Rent=nil;render();order({"Repair","Workshop","Courier","Renovation","Moving"})
assert(not card("Moving").Active);moving.attrs.Rent=30
courier.attrs.OfferPay=65;render();order({"Moving","Courier","Repair","Workshop","Renovation"})
courier.attrs.OfferPay=45;nook.attrs.Phase="Offer";render();sort.click();order({"Workshop","Courier","Repair","Moving","Renovation"})
for _,locale in {"ru","en"} do
 lang=locale;render()
 for k,price in {Workshop="$55–$85",Repair="$65",Courier="$45",Moving="$120"} do
  local b=card(k);assert(b.Active and string.find(b.Text,price,1,true) and string.find(b.Text,t("districtCard"..k),1,true))
  local before=#selected
  b.click()
  if k=="Repair" or k=="Workshop" or k=="Courier" or k=="Moving" then
   assert(details.Visible and #selected==before,"Offer card accepted or routed before explicit choice")
   assert(not list.Visible and detailText():find(t("offerPlannedStages"),1,true))
   details:FindFirstChild("Route").click()
  end
  assert(selected[#selected]==k and #selected==before+1)
 end
end
for _,locale in {"ru","en"} do
 lang=locale
 for phase,expected in {Offer={brief,"nookAccept"},Collect={kit,"nookLift"},Carry={mat,"nookDeliver"},Delivered={mat,"nookStartPaint"},Busy={mat,"nookBusy"},Painting={mat,"nookPainting"},Painted={shelfPoint,"shelfLeft"},Furnished={brief,"nookSubmit"},Completed={brief,"nookReviewResult"}} do
  nook.attrs.Phase=phase;render();local b=card("Renovation")
  assert(Sites.station(room,"Renovation")==expected[1] and b.Active and b.Text:find(t(expected[2]),1,true),b.Text)
  local before=#selected;b.click()
  if phase=="Offer" then assert(details.Visible and #selected==before,"Nook offer skipped preview");details:FindFirstChild("Route").click() end
  assert(selected[#selected]=="Renovation" and #selected==before+1)
 end
end
moving.attrs.Tall=true;moving.attrs.OfferPay=155
for _,locale in {"en","ru"} do lang=locale;render();assert(card("Moving").Text:find("$155",1,true) and card("Moving").Text:find(t("moveWardrobe"),1,true)) end
courier.attrs.Fragile=true;courier.attrs.OfferPay=65
for _,locale in {"en","ru"} do lang=locale;render();assert(card("Courier").Text:find("$65",1,true) and card("Courier").Text:find(t("courierCeramics"),1,true)) end
courier.attrs.SortRequired=true;courier.attrs.AcrossStreet=true;courier.attrs.Address=304
for _,locale in {"en","ru"} do
 lang=locale
 for _,fragile in {false,true} do
  courier.attrs.Fragile=fragile;courier.attrs.OfferPay=if fragile then 65 else 45
  render();local b=card("Courier")
  assert(not b.Active and b.Text:find(t("offerDetailsLoading"),1,true),"Missing actual far marker was offered")
 end
end
courier.attrs.RouteStage="Ride";assert(Sites.station(room,"Courier")==nil,"Directed to wrong recipient before address replicated")
local far=child(child(courier,"Model","AcrossRecipient"),"BasePart","Plate");far.attrs.RecipientAddress=304
for _,across in {true,false} do
 courier.attrs.AcrossStreet=across
 for _,stage in {"Ride","Unload","Handover"} do
  courier.attrs.RouteStage=stage
  local part,step,offset=Sites.station(room,"Courier")
  local z=if across then (if stage=="Ride" then -6 else -2) else (if stage=="Ride" then 4 else 2)
  assert(part==(if across then far else near) and step==stage and offset.Z==z)
 end
end
courier.attrs.SortRequired=false;courier.attrs.Address=104;courier.attrs.RouteStage="Paid"
door.attrs.Phase="Paid";door.attrs.OfferPay=100;door.attrs.Paired=true
for _,locale in {"en","ru"} do lang=locale;render();assert(card("Repair").Text:find("$100",1,true) and card("Repair").Text:find(t("doorPairBrief"),1,true))end
for _,locale in {"ru","en"} do
 lang=locale
 for phase,key in {Inspect="doorInspect",Diagnose="doorFindFault",Parts="doorSelectPart",Align="doorAlignMarks",Open="doorOpen",Close="doorClose",Submit="doorSubmit"}do
  door.attrs.Phase=phase;render();local b=card("Repair");assert(b.Active and b.Text:find("$100",1,true) and b.Text:find(t(key),1,true));b.click();assert(selected[#selected]=="Repair")
 end
 bench.attrs.Step=3;bench.attrs.RouteAction="kitSelectPart";bench.attrs.Quote=70;render();assert(card("Workshop").Active and card("Workshop").Text:find(t("kitSelectPart"),1,true) and card("Workshop").Text:find("$70",1,true))
 bench.attrs.Quote=55;render();assert(card("Workshop").Text:find("$55",1,true))
end
door.attrs.Phase="Paid";bench.attrs.Step=0;bench.attrs.RouteAction=nil;bench.attrs.Quote=nil
local count=#selected
for _,locale in {"en","ru"} do
 lang=locale
 for stage,action in {Tilt="moveTilt",Rent="moveSelect",Pickup="movePickup",Carry="moveLoad",Secure="moveSecure",Mount="moveDrive",Ride="moveRide",Unload="moveUnload",Handover="moveSubmit"} do
  moving.attrs.RouteStage=stage;render();local b=card("Moving")
  assert(b.Active and b.Text:find(t(action),1,true) and b.Text:find("№201",1,true));b.click();assert(selected[#selected]=="Moving")
 end
 for stage,target in {OwnCarry=privateRack,OwnMount=privateSeat} do
  courier.attrs.RouteStage=stage;render();assert(Sites.station(room,"Courier")==target and card("Courier").Active,"Route pointed to fleet vehicle")
 end
 for stage,action in {Sort="courierSort",Pack="courierPack",Pickup="courierPickup",Carry="courierStrap",Mount="courierMount",Ride="courierPedal",Unload="courierUnload",Handover="courierSubmit"} do
  courier.attrs.RouteStage=stage;render();local b=card("Courier")
  assert(b.Active and b.Text:find(t(action),1,true) and b.Text:find("№104",1,true));b.click();assert(selected[#selected]=="Courier")
 end
end
count=#selected
courier.attrs.RouteStage="unknown";card("Courier").click();render();assert(not card("Courier").Active)
assert(not card("Lamp").Active and card("Lamp").Text:find(t("lampUnlock"),1,true),"Lamp opened before a door was paid")
local lamp=child(room,"Model","LampBench");local lampPoint=child(lamp,"BasePart","WorkPoint")
lamp.attrs.OfferPay=90;lamp.attrs.Phase="Offer";render()
assert(card("Lamp").Active and card("Lamp").Text:find("$90",1,true) and Sites.station(room,"Lamp")==lampPoint)
lamp.attrs.Phase="High";lamp.attrs.RouteAction="lampHigh";render()
assert(card("Lamp").Text:find(t("lampHigh"),1,true))
card("Lamp").click();assert(selected[#selected]=="Lamp")

local lampAbandon,lampKeep,lampConfirm=card("LampAbandon"),card("KeepLamp"),card("ConfirmLamp")
assert(lampAbandon and lampKeep and lampConfirm, "Known active lamp has no confirmation controls")
assert(not lampAbandon.Visible,"An active stage without token cannot be cancelled yet")
lamp.attrs.CancelToken="lamp-one";door.attrs.Phase="Inspect";door.attrs.CancelToken="repair-same"
render()
assert(lampAbandon.Visible and abandon.Visible and lampAbandon.Position.Y==card("Lamp").Position.Y+74)
assert(lampAbandon.SelectionOrder==card("Lamp").SelectionOrder+1)
local already=#cancelled
lang="ru";render();lampAbandon.click()
assert(lampAbandon.Text==t("districtLampAbandonWarning") and #cancelled==already)
assert(lampAbandon.Text:find("светильник",1,true),"Russian confirmation doesn't identify the lamp")
lampKeep.click()
assert(not lampConfirm.Visible and #cancelled==already)
lampAbandon.click();lamp.attrs.CancelToken="lamp-two";lampConfirm.click();render()
assert(#cancelled==already and not lampConfirm.Visible,"A changed token did not invalidate the unsubmitted question")
lang="en";now=30;render();lampAbandon.click()
assert(lampAbandon.Text==t("districtLampAbandonWarning") and lampAbandon.Text:find("lamp",1,true))
assert(not confirm.Visible,"Lamp question changed the door state")
lampConfirm.click();lampConfirm.click()
assert(#cancelled==already+1 and cancelled[#cancelled]=="lamp-two" and cancelledKinds[#cancelled]=="Lamp")
assert(lampAbandon.Text==t("districtLampAbandonPending") and not lampConfirm.Active)
lampKeep.click();assert(not page.Visible)
open.click();lampConfirm.click()
assert(#cancelled==already+1 and not lampConfirm.Active and lampKeep.Text==t("abandonClose"))
lamp.Parent=nil;render()
assert(lampAbandon.Visible and not lampConfirm.Active,"An absent bench falsely confirmed the cancellation")
lamp.Parent=room;ready=false;render();lampConfirm.click()
assert(not page.Visible and #cancelled==already+1)
ready=true;render();open.click();lampConfirm.click()
assert(not lampConfirm.Active and #cancelled==already+1,"Profile recovery reset the cooldown")
now=31.99;lampConfirm.click();assert(#cancelled==already+1)
now=32;render();assert(lampConfirm.Active and lampConfirm.Text==t("abandonRetry"))
lampConfirm.click();lampConfirm.click()
assert(#cancelled==already+2 and cancelled[#cancelled]=="lamp-two" and cancelledKinds[#cancelled]=="Lamp")
-- The second active kind has its own token and cooldown.
abandon.click();confirm.click()
assert(#cancelled==already+3 and cancelled[#cancelled]=="repair-same" and cancelledKinds[#cancelled]=="Repair")
assert(lampAbandon.Text==t("districtLampAbandonPending") and not lampConfirm.Active)
lamp.attrs.CancelToken=nil;lamp.attrs.RouteAction=nil;lamp.attrs.Phase="Paid";render()
assert(not lampAbandon.Visible and not lampConfirm.Visible and keep.Text==t("abandonClose"))
door.attrs.CancelToken=nil;door.attrs.Phase="Offer";render()
assert(not keep.Visible and not confirm.Visible)
local workAbandon,workKeep,workConfirm=card("WorkshopAbandon"),card("KeepWorkshop"),card("ConfirmWorkshop")
assert(workAbandon and workKeep and workConfirm,"Active workshop has no explicit reset controls")
assert(not workAbandon.Visible)
bench.attrs.Phase="Active";bench.attrs.Step=4;bench.attrs.RouteAction="kitFit";bench.attrs.Quote=75
render();assert(not workAbandon.Visible,"Workshop reset available without attempt token")
bench.attrs.CancelToken="work-one"
door.attrs.Phase="Inspect";door.attrs.CancelToken="door-active"
lamp.attrs.Phase="Replace";lamp.attrs.RouteAction="lampSelectModule";lamp.attrs.CancelToken="lamp-active"
render()
assert(workAbandon.Visible and abandon.Visible and lampAbandon.Visible)
assert(workAbandon.Position.Y==card("Workshop").Position.Y+74 and workAbandon.SelectionOrder==card("Workshop").SelectionOrder+1)
local alreadyWork=#cancelled
for _,locale in {"en","ru"} do
 lang=locale;render();workAbandon.click()
 assert(workConfirm.Visible and workAbandon.Text==t("districtWorkshopAbandonWarning") and #cancelled==alreadyWork)
 workKeep.click();assert(not workConfirm.Visible and #cancelled==alreadyWork)
end
workAbandon.click();bench.attrs.CancelToken="work-two";workConfirm.click();render()
assert(#cancelled==alreadyWork and not workConfirm.Visible)
now=50;workAbandon.click();workConfirm.click();workConfirm.click()
assert(#cancelled==alreadyWork+1 and cancelled[#cancelled]=="work-two" and cancelledKinds[#cancelled]=="Workshop")
assert(workAbandon.Text==t("districtWorkshopAbandonPending") and not workConfirm.Active)
abandon.click();confirm.click();lampAbandon.click();lampConfirm.click()
assert(#cancelled==alreadyWork+3 and cancelledKinds[#cancelled-1]=="Repair" and cancelledKinds[#cancelled]=="Lamp")
assert(workAbandon.Text==t("districtWorkshopAbandonPending") and not workConfirm.Active)
workKeep.click();open.click();workConfirm.click()
assert(#cancelled==alreadyWork+3 and workKeep.Text==t("abandonClose") and not workConfirm.Active)
-- A specialized kit may be replaced during replication. Absence or partial model isn't acknowledgement.
bench.Parent=nil;render()
assert(workAbandon.Visible and not workConfirm.Active and workKeep.Text==t("abandonClose"))
bench.Parent=room;bench.attrs.Phase=nil;bench.attrs.CancelToken=nil;render()
assert(workAbandon.Visible and not workConfirm.Active and workKeep.Text==t("abandonClose"))
bench.attrs.Phase="Active";bench.attrs.CancelToken="work-two";bench.attrs.Step=nil;render()
assert(workAbandon.Visible and not workConfirm.Active and workKeep.Text==t("abandonClose"))
bench.attrs.Step=5
ready=false;render();workConfirm.click()
ready=true;render();open.click()
now=51.99;workConfirm.click();render();assert(#cancelled==alreadyWork+3 and not workConfirm.Active)
now=52;render();assert(workConfirm.Active and workConfirm.Text==t("abandonRetry"))
workConfirm.click();workConfirm.click()
assert(#cancelled==alreadyWork+4 and cancelled[#cancelled]=="work-two" and cancelledKinds[#cancelled]=="Workshop")
bench.attrs.Phase="Offer";bench.attrs.CancelToken=nil;bench.attrs.Step=0;bench.attrs.RouteAction=nil;bench.attrs.Quote=nil;render()
assert(not workAbandon.Visible and not workConfirm.Visible and keep.Visible and lampKeep.Visible,
 "Workshop reset changed other active kinds")
bench.attrs.Phase="Active";bench.attrs.Step=16;bench.attrs.RouteAction="kitHandover";bench.attrs.Quote=75;bench.attrs.CancelToken="work-three"
render();workAbandon.click();workConfirm.click()
assert(cancelled[#cancelled]=="work-three","New workshop attempt inherited old pending state")
bench.attrs.Phase="Paid";bench.attrs.Step=17;bench.attrs.RouteAction=nil;bench.attrs.Quote=nil;bench.attrs.CancelToken=nil
render();assert(not workAbandon.Visible and not workConfirm.Visible)
bench.attrs.Phase="Offer";bench.attrs.Step=0
door.attrs.Phase="Offer";door.attrs.CancelToken=nil;lamp.attrs.Phase="Offer";lamp.attrs.CancelToken=nil;lamp.attrs.RouteAction=nil
render()
local courierAbandon,courierKeep,courierConfirm=card("CourierAbandon"),card("KeepCourier"),card("ConfirmCourier")
assert(courierAbandon and courierKeep and courierConfirm,"Active courier has no explicit reset controls")
assert(not courierAbandon.Visible)
for _,stage in {"Sort","Pack","Pickup","Carry","Loaded","Handover"}do
 courier.attrs.Phase=stage;courier.attrs.RouteStage=if stage=="Loaded" then "Ride" else stage
 courier.attrs.CancelToken="courier-attempt";render()
 assert(courierAbandon.Visible and courierAbandon.Position.Y==card("Courier").Position.Y+74)
end
local courierSent=#cancelled
for _,locale in {"ru","en"}do
 lang=locale;render();courierAbandon.click()
 assert(courierKeep.Visible and courierConfirm.Visible and courierAbandon.Text==t("districtCourierAbandonWarning") and #cancelled==courierSent)
 courierKeep.click();assert(not courierConfirm.Visible and #cancelled==courierSent)
end
courierAbandon.click();courier.attrs.CancelToken="courier-current";courierConfirm.click();render()
assert(#cancelled==courierSent and not courierConfirm.Visible)
now=70;courierAbandon.click();courierConfirm.click();courierConfirm.click()
assert(#cancelled==courierSent+1 and cancelledKinds[#cancelled]=="Courier" and cancelled[#cancelled]=="courier-current")
assert(courierAbandon.Text==t("districtCourierAbandonPending") and not courierConfirm.Active)
-- All other ordinary work controls maintain independent pending identities.
door.attrs.Phase="Inspect";door.attrs.CancelToken="door-separate"
lamp.attrs.Phase="Inspect";lamp.attrs.RouteAction="lampInspect";lamp.attrs.CancelToken="lamp-separate"
bench.attrs.Phase="Active";bench.attrs.Step=2;bench.attrs.RouteAction="kitPlan";bench.attrs.Quote=75;bench.attrs.CancelToken="work-separate"
render();abandon.click();confirm.click();lampAbandon.click();lampConfirm.click();workAbandon.click();workConfirm.click()
assert(#cancelled==courierSent+4 and cancelledKinds[#cancelled]=="Workshop" and not courierConfirm.Active)
courierKeep.click();open.click();courierConfirm.click()
assert(#cancelled==courierSent+4 and courierKeep.Text==t("abandonClose") and not courierConfirm.Active)
courier.Parent=nil;render();assert(courierAbandon.Visible and not courierConfirm.Active)
courier.Parent=room;courier.attrs.Phase=nil;render();assert(courierAbandon.Visible and not courierConfirm.Active)
courier.attrs.Phase="Loaded";courier.attrs.RouteStage="Ride";render()
ready=false;render();ready=true;render();open.click()
now=71.99;courierConfirm.click();render();assert(#cancelled==courierSent+4 and not courierConfirm.Active)
now=72;render();assert(courierConfirm.Active and courierConfirm.Text==t("abandonRetry"))
courierConfirm.click();assert(#cancelled==courierSent+5 and cancelledKinds[#cancelled]=="Courier")
courier.attrs.Phase="Paid";courier.attrs.RouteStage="Paid";courier.attrs.CancelToken=nil;render()
assert(not courierAbandon.Visible and not courierConfirm.Visible and keep.Visible and lampKeep.Visible and workKeep.Visible)
courier.attrs.Phase="Offer";courier.attrs.RouteStage="Offer";courier.attrs.CancelToken="stale"
render();assert(not courierAbandon.Visible)
courier.attrs.CancelToken=nil
door.attrs.Phase="Offer";door.attrs.CancelToken=nil
lamp.attrs.Phase="Offer";lamp.attrs.CancelToken=nil;lamp.attrs.RouteAction=nil
bench.attrs.Phase="Offer";bench.attrs.Step=0;bench.attrs.RouteAction=nil;bench.attrs.Quote=nil;bench.attrs.CancelToken=nil
render()
local movingAbandon,movingKeep,movingConfirm=card("MovingAbandon"),card("KeepMoving"),card("ConfirmMoving")
assert(movingAbandon and movingKeep and movingConfirm,"Moving never offered explicit reset")
moving.attrs.Phase="Offer";moving.attrs.CancelToken="stale";render();assert(not movingAbandon.Visible)
for _,stage in {"Rent","Pickup","Carry","Secure","Loaded","Handover"}do
 moving.attrs.Phase=stage;moving.attrs.RouteStage=if stage=="Loaded" then "Ride" else stage
 moving.attrs.CancelToken="moving-initial";render()
 assert(movingAbandon.Visible and movingAbandon.Position.Y==card("Moving").Position.Y+74)
end
local movingSent=#cancelled
for _,locale in {"ru","en"}do
 lang=locale;render();movingAbandon.click()
 assert(movingKeep.Visible and movingConfirm.Visible and movingAbandon.Text==t("districtMovingAbandonWarning") and #cancelled==movingSent)
 movingKeep.click();assert(not movingConfirm.Visible and #cancelled==movingSent)
end
movingAbandon.click();moving.attrs.CancelToken="moving-current";movingConfirm.click();render()
assert(#cancelled==movingSent and not movingConfirm.Visible)
now=80;movingAbandon.click();movingConfirm.click();movingConfirm.click()
assert(#cancelled==movingSent+1 and cancelledKinds[#cancelled]=="Moving" and cancelled[#cancelled]=="moving-current")
assert(movingAbandon.Text==t("districtMovingAbandonPending") and not movingConfirm.Active)
courier.attrs.Phase="Pickup";courier.attrs.RouteStage="Pickup";courier.attrs.CancelToken="courier-separate"
render();courierAbandon.click();courierConfirm.click()
assert(#cancelled==movingSent+2 and cancelledKinds[#cancelled]=="Courier" and not movingConfirm.Active)
movingKeep.click();open.click();movingConfirm.click()
assert(#cancelled==movingSent+2 and movingKeep.Text==t("abandonClose") and not movingConfirm.Active)
page:FindFirstChild("Back").click();open.click();movingConfirm.click()
jobs.Visible=false;jobs.changed();render();jobs.Visible=true;render();open.click();movingConfirm.click()
assert(#cancelled==movingSent+2 and movingKeep.Text==t("abandonClose"),"Closing jobs reset pending Moving request")
moving.Parent=nil;render();assert(movingAbandon.Visible and not movingConfirm.Active)
moving.Parent=room;moving.attrs.Phase=nil;render();assert(movingAbandon.Visible and not movingConfirm.Active)
moving.attrs.Phase="Carry"
for _,step in {"Tilt","OwnTilt","OwnCarry"}do
 moving.attrs.RouteStage=step;render();assert(movingKeep.Text==t("abandonClose") and not movingConfirm.Active)
end
moving.attrs.Phase="Loaded"
for _,step in {"OwnMount","Ride","Unload"}do
 moving.attrs.RouteStage=step;render();assert(movingKeep.Text==t("abandonClose") and not movingConfirm.Active)
end
ready=false;render();ready=true;render();open.click()
now=81.99;movingConfirm.click();render();assert(#cancelled==movingSent+2 and not movingConfirm.Active)
now=82;render();assert(movingConfirm.Active and movingConfirm.Text==t("abandonRetry"))
movingConfirm.click();assert(#cancelled==movingSent+3 and cancelledKinds[#cancelled]=="Moving" and cancelled[#cancelled]=="moving-current")
moving.attrs.Phase="Paid";moving.attrs.RouteStage="Paid";moving.attrs.CancelToken=nil;render()
assert(not movingAbandon.Visible and not movingConfirm.Visible and courierKeep.Visible)
moving.attrs.Phase="Rent";moving.attrs.RouteStage="Rent";moving.attrs.CancelToken="moving-fresh";render()
movingAbandon.click();movingConfirm.click();assert(cancelledKinds[#cancelled]=="Moving" and cancelled[#cancelled]=="moving-fresh")
movingKeep.click();assert(not page.Visible)
moving.attrs.Phase="Offer";moving.attrs.RouteStage="Offer";moving.attrs.CancelToken=nil;render()
assert(not page.Visible);open.click();assert(not movingAbandon.Visible and not movingConfirm.Visible)
courier.attrs.Phase="Offer";courier.attrs.RouteStage="Offer";courier.attrs.CancelToken=nil
render()
bench.attrs.CommissionKit="shelf";bench.attrs.CommissionQuote=88
door.attrs.Paired=false;door.attrs.Precision=true;door.attrs.OfferPay=85;door.attrs.Phase="Offer"
moving.attrs.RouteStage="Offer";moving.attrs.StrapsRequired=true;moving.attrs.OfferPay=145;moving.attrs.Tall=false
for _,locale in {"en","ru"} do
 lang=locale;render()
 assert(card("Workshop").Text:find("$88",1,true) and card("Workshop").Text:find(t("assemblyCommission-shelf"),1,true))
 assert(card("Repair").Text:find("$85",1,true) and card("Repair").Text:find(t("doorPrecisionBrief"),1,true))
 assert(card("Moving").Text:find("$145",1,true) and card("Moving").Text:find(t("moveStrapsOrder"),1,true))
end
local workshopPlan=assert(card("WorkshopPlan"),"Jobs has no visible workshop plan")
assert(card("CourierPlan") and card("MovingPlan"),"Jobs has no passive logistics plans")
assert(not workshopPlan.Visible,"Plan visible for an unaccepted offer")
local function planChild(key)return assert(workshopPlan:FindFirstChild(key),key) end
local function planState(kit,step,token,errors,quote)
 local check=if kit=="stool" then 15 elseif kit=="shelf" then 12 else 13
 local verify=if kit=="cabinet" then 12 else check
 bench.attrs.Phase="Active";bench.attrs.Kit=kit;bench.attrs.Step=step
 bench.attrs.CancelToken=token;bench.attrs.Mistakes=errors;bench.attrs.Quote=quote
 bench.attrs.RouteAction="kitSelectPart"
 bench.attrs.AssemblyPlan=assert(AssemblyPlan.encode(token,kit,step,check,verify,errors,quote))
 render()
end
local selectedBefore=#selected
for _,locale in {"ru","en"} do
 lang=locale
 for _,case in {{"stool",6,1,4,3},{"shelf",6,1,3,3},{"cabinet",6,1,3,3},{"cabinet",9,2,3,3},
  {"cabinet",12,3,3,4},{"cabinet",13,3,3,4},{"cabinet",14,3,3,5}} do
  local kit,step,unit,total,current=table.unpack(case)
  planState(kit,step,"plan-attempt",1,55)
  assert(workshopPlan.Visible and not workshopPlan.Active and not workshopPlan.Selectable and not workshopPlan.click)
  assert(planChild("Title").Text==string.format(t("assemblyPlanTitle"),t("assemblyPlan-"..kit),current-1))
  assert(planChild("Step3").Text:find(string.format(t("assemblyPlanBuild-"..kit),unit,total),1,true))
  for i=1,5 do
   local row=planChild("Step"..i)
   assert(not row.Active and not row.Selectable and not row.click)
   assert(row.Text:find(t("workPlan"..(if i<current then "Done" elseif i==current then "Current" else "Next")),1,true)==1)
  end
  assert(planChild("Summary").Text==string.format(t("assemblyPlanQuote"),1,55))
  assert(workshopPlan.Position.Y==card("Workshop").Position.Y+74)
  assert(workAbandon.Position.Y==workshopPlan.Position.Y+workshopPlan.Size.Y+6,
   "Plan overlapped ordinary cancellation controls")
  assert(workAbandon.SelectionOrder==card("Workshop").SelectionOrder+1)
  local bottom=0
  for _,label in workshopPlan:GetChildren() do
   assert(label.Position.Y>=bottom,"Plan rows overlap")
   bottom=label.Position.Y+label.Size.Y
  end
  assert(bottom<=workshopPlan.Size.Y and list.CanvasSize.Y>=workAbandon.Position.Y+44)
 end
end
card("Workshop").click();assert(#selected==selectedBefore+1 and selected[#selected]=="Workshop")
sort.click();assert(workshopPlan.Visible and workshopPlan.Position.Y==card("Workshop").Position.Y+74)
sort.click()
-- Keep one coherent snapshot through an actual work step, a mismatched update,
-- and a correction without using another job's token or sending a command.
planState("stool",4,"plan-current",0,75)
local previous=bench.attrs.AssemblyPlan
local currentScroll={Y=77};list.CanvasPosition=currentScroll
bench.attrs.Step=6;render();assert(not workshopPlan.Visible,"Mixed step showed an old plan")
assert(list.CanvasPosition==currentScroll,"A partial plan reset the Jobs scroll")
planState("stool",6,"plan-current",0,75)
assert(list.CanvasPosition==currentScroll,"Restoring the plan reset Jobs scroll")
bench.attrs.Quote=nil;render();assert(not workshopPlan.Visible,"Incomplete quote showed a plan")
planState("stool",6,"plan-current",1,60)
assert(planChild("Step3").Text:find(string.format(t("assemblyPlanBuild-stool"),1,4),1,true))
assert(planChild("Summary").Text==string.format(t("assemblyPlanQuote"),1,60))
bench.attrs.AssemblyPlan=previous;render();assert(not workshopPlan.Visible,"Old atomic snapshot showed newer work")
planState("stool",6,"plan-current",1,60)
room.attrs.OwnerUserId=9;render();assert(not workshopPlan.Visible,"Foreign room exposed plan")
room.attrs.OwnerUserId=1;render();assert(workshopPlan.Visible)
-- Pending requests are independent. Changing, hiding or clearing the plan must
-- not revoke a sent abandonment or steal another card's focus/route selection.
local sentBefore=#cancelled
now=100
door.attrs.Phase="Inspect";door.attrs.CancelToken="plan-door"
lamp.attrs.Phase="Inspect";lamp.attrs.RouteAction="lampInspect";lamp.attrs.CancelToken="plan-lamp"
courier.attrs.Phase="Pickup";courier.attrs.RouteStage="Pickup";courier.attrs.CancelToken="plan-courier"
moving.attrs.Phase="Rent";moving.attrs.RouteStage="Rent";moving.attrs.CancelToken="plan-moving"
render()
abandon.click();confirm.click();lampAbandon.click();lampConfirm.click();courierAbandon.click();courierConfirm.click()
movingAbandon.click();movingConfirm.click();workAbandon.click();workConfirm.click()
assert(#cancelled==sentBefore+5 and workshopPlan.Visible and workKeep.Text==t("abandonClose"))
local lastSelection=#selected
bench.attrs.AssemblyPlan=nil;render()
assert(not workshopPlan.Visible and workKeep.Text==t("abandonClose") and not workConfirm.Active)
planState("stool",6,"plan-current",1,60)
assert(workshopPlan.Visible and workKeep.Text==t("abandonClose"))
workKeep.click();assert(not page.Visible and not workshopPlan.Visible)
open.click();workConfirm.click();assert(#cancelled==sentBefore+5 and workshopPlan.Visible and not workConfirm.Active)
for _,control in {keep,lampKeep,courierKeep,movingKeep}do assert(control.Text==t("abandonClose"))end
jobs.Visible=false;jobs.changed();assert(not page.Visible and not workshopPlan.Visible)
jobs.Visible=true;render();open.click()
assert(workshopPlan.Visible and #selected==lastSelection and not workConfirm.Active)
-- A fresh server attempt cannot inherit the old payload or cancellation.
bench.attrs.CancelToken="fresh-plan";render()
assert(not workshopPlan.Visible and not workConfirm.Visible)
planState("shelf",1,"fresh-plan",0,70)
assert(workshopPlan.Visible and planChild("Step1").Text:find(t("workPlanCurrent"),1,true)==1)
bench.attrs.AssemblyPlan=nil;bench.attrs.Phase="Offer";bench.attrs.CancelToken=nil;bench.attrs.Step=0;bench.attrs.Quote=nil;bench.attrs.RouteAction=nil
render();assert(not workshopPlan.Visible and not workAbandon.Visible)
for _,control in {keep,lampKeep,courierKeep,movingKeep}do assert(control.Text==t("abandonClose"))end
-- A paid handover must never present five completed rows under the next offer.
planState("cabinet",14,"paid-plan",0,90)
assert(planChild("Step5").Text:find(t("workPlanCurrent"),1,true)==1)
page:FindFirstChild("Back").click();assert(not page.Visible and not workshopPlan.Visible)
bench.attrs.Phase="Paid";bench.attrs.Step=15;render();assert(not page.Visible)
open.click();assert(not workshopPlan.Visible and not workConfirm.Visible and #selected==lastSelection)
bench.attrs.Phase="Offer";bench.attrs.Step=0;bench.attrs.CancelToken=nil;bench.attrs.Quote=nil;bench.attrs.RouteAction=nil;bench.attrs.AssemblyPlan=nil
door.attrs.Phase="Offer";door.attrs.CancelToken=nil
lamp.attrs.Phase="Offer";lamp.attrs.RouteAction=nil;lamp.attrs.CancelToken=nil
courier.attrs.Phase="Offer";courier.attrs.RouteStage="Offer";courier.attrs.CancelToken=nil
moving.attrs.Phase="Offer";moving.attrs.RouteStage="Offer";moving.attrs.CancelToken=nil
render()
local courierPlan=assert(card("CourierPlan"),"Missing passive courier frame")
local movingPlan=assert(card("MovingPlan"),"Missing passive moving frame")
assert(not courierPlan.Visible and not movingPlan.Visible,"Offer must not display an old route plan")
local function routeState(f,kind,token,phase,stage,flags,own)
 f.attrs.CancelToken=token;f.attrs.Phase=phase;f.attrs.RouteStage=stage
 f.attrs.Address=if kind=="Courier" then 104 else 201
 f.attrs.OfferPay=if kind=="Courier" then 45 else 120
 if kind=="Courier" then
  f.attrs.SortRequired=flags[1];f.attrs.Fragile=flags[2];f.attrs.AcrossStreet=false
 else
  f.attrs.Tall=flags[1];f.attrs.StrapsRequired=flags[2];f.attrs.Rent=if own then 0 else 30
  f.attrs.Template=if flags[1] then "move-wardrobe-v1" elseif flags[2] then "move-secured-v1" else "move-cabinet-v1"
 end
 f.attrs.RoutePlan=assert(RoutePlan.encode({
  token=token,kind=kind,phase=phase,stage=stage,address=f.attrs.Address,quote=f.attrs.OfferPay,
  rent=f.attrs.Rent,across=f.attrs.AcrossStreet,sortRequired=f.attrs.SortRequired,fragile=f.attrs.Fragile,
  tall=f.attrs.Tall,strapsRequired=f.attrs.StrapsRequired,template=f.attrs.Template,
 }),"Fixture route snapshot invalid")
 render()
end
local function checkPlan(block,kind,expected,count,current)
 assert(block.Visible and not block.Active and not block.Selectable and not block.click,"Route plan is unavailable or interactive")
 assert(block.Position.Y==card(kind).Position.Y+74,kind.." plan not attached to its card")
 local title=assert(block:FindFirstChild("Title"),"Missing plan title")
 assert(title.Text==t("workPlanTitle").." · "..string.format(t("workPlanStep"),current,count),"Wrong current step title")
 local bottom=title.Position.Y+title.Size.Y
 for i=1,7 do
  local row=assert(block:FindFirstChild("Step"..i),"Missing fixed plan row")
  assert(not row.Active and not row.Selectable and not row.click and row.Visible==(i<=count),"Row became interactive or was mis-sized")
  if i<=count then
   assert(row.Position.Y>=bottom,"Route rows overlap")
   bottom=row.Position.Y+row.Size.Y
   local status=if i<current then "Done" elseif i==current then "Current" else "Next"
   assert(row.Text:find(t("workPlan"..status),1,true)==1,"Wrong route milestone status")
   if i==current then assert(row.Text==t("workPlanCurrent").." · "..t(expected),"Wrong translated current route action") end
  end
 end
 assert(bottom<=block.Size.Y,"Plan clipped visible rows")
 local cancel=card(kind.."Abandon")
 assert(cancel.Position.Y==block.Position.Y+block.Size.Y+6 and cancel.SelectionOrder==card(kind).SelectionOrder+1,"Route plan overlaps cancellation or steals gamepad order")
 assert(cancel.Size.Y>=44 and list.CanvasSize.Y>=cancel.Position.Y+44,"Plan broke cancellation target/scroll extent")
end
local originalSelected,originalCancelled=#selected,#cancelled
local originalNodes=#nodes
for _,locale in {"en","ru"} do
 lang=locale
 for _,case in {
  {"Sort","Sort",{true,false},"courierPlanSortLift",5,1},
  {"Carry","Carry",{true,false},"courierStrap",5,2},
  {"Pickup","Pickup",{true,false},"courierPlanSortLift",5,1},
  {"Sort","Sort",{true,true},"courierSort",7,1},
  {"Pack","Pack",{true,true},"courierPack",7,2},
  {"Pickup","Pickup",{true,true},"courierPickup",7,3},
  {"Carry","OwnCarry",{true,true},"courierStrap",7,4},
  {"Loaded","OwnMount",{true,true},"courierPedal",7,5},
  {"Loaded","Ride",{true,true},"courierPedal",7,5},
  {"Loaded","Unload",{true,true},"courierUnload",7,6},
  {"Handover","Handover",{true,true},"courierSubmit",7,7},
 } do
  routeState(courier,"Courier","plan-post",case[1],case[2],case[3],false)
  checkPlan(courierPlan,"Courier",case[4],case[5],case[6])
 end
 for _,case in {
  {"Rent","Rent",{false,false},false,"moveSelect",6,1},
  {"Pickup","Pickup",{false,false},false,"movePickup",6,2},
  {"Carry","Carry",{false,false},false,"moveLoad",6,3},
  {"Loaded","Ride",{false,false},false,"moveRide",6,4},
  {"Loaded","Unload",{false,false},false,"moveUnload",6,5},
  {"Handover","Handover",{false,false},false,"moveSubmit",6,6},
  {"Carry","Tilt",{true,false},false,"moveTilt",7,3},
  {"Carry","Carry",{true,false},false,"moveLoad",7,4},
  {"Carry","Carry",{false,true},false,"moveLoad",7,3},
  {"Secure","Secure",{false,true},false,"moveSecure",7,4},
  {"Loaded","Mount",{false,true},false,"moveRide",7,5},
  {"Loaded","Unload",{false,true},false,"moveUnload",7,6},
  {"Handover","Handover",{false,true},false,"moveSubmit",7,7},
 } do
  routeState(moving,"Moving","plan-van",case[1],case[2],case[3],case[4])
  checkPlan(movingPlan,"Moving",case[5],case[6],case[7])
 end
end
assert(#nodes==originalNodes and #selected==originalSelected and #cancelled==originalCancelled,
 "Plan rendering created nodes or sent an interaction")
-- Personal Moving directions remain valid only when the actual garage asset exists.
local garage=child(room,"Folder","PersonalGarage")
local ownVan=child(garage,"Model","CompactVan")
local ownBay=child(ownVan,"BasePart","Bay");local ownDriver=child(ownVan,"VehicleSeat","Driver");ownDriver.attrs.CourierOwner=1;ownDriver.attrs.OfferSeatUnoccupied=true;ownVan.attrs.Kind="Compact"
for _,case in {{"Carry","OwnTilt","moveTilt",3},{"Carry","OwnCarry","moveLoad",4},{"Loaded","OwnMount","moveRide",5}} do
 routeState(moving,"Moving","own-plan",case[1],case[2],{true,false},true)
 checkPlan(movingPlan,"Moving",case[3],7,case[4])
end
ownDriver.Parent=nil;render();assert(not movingPlan.Visible and not card("Moving").Active,"Unavailable personal driver showed a plan/route")
ownDriver.Parent=ownVan;render();assert(movingPlan.Visible,"Personal driver recovery hid valid plan")
-- All three active plans can coexist with cancellation and sort controls.
planState("stool",6,"work-shared",0,75)
routeState(courier,"Courier","post-shared","Loaded","Ride",{false,false},false)
routeState(moving,"Moving","move-shared","Handover","Handover",{true,false},true)
sort.click();assert(workshopPlan.Visible and courierPlan.Visible and movingPlan.Visible,"Sorting lost one active plan")
sort.click();assert(courierPlan.Position.Y==card("Courier").Position.Y+74 and movingPlan.Position.Y==card("Moving").Position.Y+74,"Sort detached plans")
local previousPlan=courier.attrs.RoutePlan
local currentScroll2={Y=83};list.CanvasPosition=currentScroll2
courier.attrs.AcrossStreet=nil;render()
assert(not courierPlan.Visible and not card("Courier").Active and Sites.station(room,"Courier")==nil,"Missing across flag yielded wrong near recipient or plan")
courier.attrs.AcrossStreet=false;render();assert(courierPlan.Visible,"Correct public destination did not restore plan")
courier.attrs.AcrossStreet=true;render();assert(not courierPlan.Visible,"Mixed destination snapshot showed old route plan")
courier.attrs.AcrossStreet=false;render()
courier.attrs.RouteStage="Unload";render();assert(not courierPlan.Visible,"Mixed route-stage advanced plan")
courier.attrs.RouteStage="Ride";courier.attrs.OfferPay=nil;render();assert(not courierPlan.Visible,"Partial quote showed a plan")
courier.attrs.OfferPay=45;render();assert(courierPlan.Visible and list.CanvasPosition==currentScroll2,"Restored plan reset scroll")
courier.attrs.CancelToken="new-post";courier.attrs.RoutePlan=previousPlan;render()
assert(not courierPlan.Visible,"Old attempt snapshot leaked into new one")
routeState(courier,"Courier","post-shared","Loaded","Ride",{false,false},false)
room.attrs.OwnerUserId=9;render();assert(not courierPlan.Visible and not movingPlan.Visible and not workshopPlan.Visible,"Foreign room leaked route plans")
room.attrs.OwnerUserId=1;render()
-- Keep pending identities independent of both valid and absent snapshots.
door.attrs.Phase="Inspect";door.attrs.CancelToken="shared-door"
lamp.attrs.Phase="Inspect";lamp.attrs.RouteAction="lampInspect";lamp.attrs.CancelToken="shared-lamp"
render()
local beforePending=#cancelled
now=120
abandon.click();confirm.click();lampAbandon.click();lampConfirm.click();workAbandon.click();workConfirm.click()
courierAbandon.click();courierConfirm.click();movingAbandon.click();movingConfirm.click()
assert(#cancelled==beforePending+5 and courierPlan.Visible and movingPlan.Visible,"Plan changed the five independent confirmations")
moving.attrs.RoutePlan=nil;render()
assert(not movingPlan.Visible and movingKeep.Text==t("abandonClose") and not movingConfirm.Active,"Absent plan revoked pending request")
movingKeep.click();assert(not page.Visible and not courierPlan.Visible and not movingPlan.Visible,"Pending Close left plan on hidden list")
open.click();movingConfirm.click()
assert(#cancelled==beforePending+5 and courierPlan.Visible and movingKeep.Text==t("abandonClose"),"Plan bypassed retry cooldown")
routeState(moving,"Moving","move-shared","Handover","Handover",{true,false},true)
for _,control in {keep,lampKeep,workKeep,courierKeep,movingKeep} do assert(control.Text==t("abandonClose"),"Another pending state was cleared") end
jobs.Visible=false;jobs.changed();assert(not courierPlan.Visible and not movingPlan.Visible,"Phone close left logistics plans visible")
jobs.Visible=true;render();open.click();assert(courierPlan.Visible and movingPlan.Visible,"Reopening coherent active plans lost state")
ready=false;render();assert(not page.Visible and not movingPlan.Visible and not courierPlan.Visible,"Profile Saving left route plans active")
ready=true;render();open.click()
page:FindFirstChild("Back").click();assert(not courierPlan.Visible and not movingPlan.Visible,"Back left passive plans visible")
open.click()
courier.attrs.Phase="Offer";courier.attrs.RouteStage="Offer";courier.attrs.CancelToken=nil;render()
assert(not courierPlan.Visible and not courierAbandon.Visible and movingPlan.Visible,"Cancelled route showed old plan")
moving.attrs.Phase="Paid";moving.attrs.RouteStage="Paid";moving.attrs.CancelToken=nil;render()
assert(not movingPlan.Visible and not movingAbandon.Visible,"Paid/next offer showed old plan")
courier.attrs.RoutePlan=nil;moving.attrs.RoutePlan=nil;moving.attrs.Phase="Offer";moving.attrs.RouteStage="Offer"
door.attrs.Phase="Offer";door.attrs.CancelToken=nil;lamp.attrs.Phase="Offer";lamp.attrs.RouteAction=nil;lamp.attrs.CancelToken=nil
bench.attrs.Phase="Offer";bench.attrs.Step=0;bench.attrs.CancelToken=nil;bench.attrs.Quote=nil;bench.attrs.RouteAction=nil;bench.attrs.AssemblyPlan=nil
render()
local doorPlan=assert(card("DoorPlan"),"Jobs has no passive door plan")
local lampPlan=assert(card("LampPlan"),"Jobs has no passive lamp plan")
assert(not doorPlan.Visible and not lampPlan.Visible,"Repair plan shown on Offer")
local lampActions={Inspect="lampInspect",Diagnose="lampDiagnose",Replace="lampReplace",Low="lampLow",High="lampHigh",Submit="lampSubmit"}
local function repairState(f,kind,phase,token,round,paired,quote)
 f.attrs.Phase=phase;f.attrs.CancelToken=token;f.attrs.RepairRound=round
 f.attrs.Paired=paired;f.attrs.OfferPay=quote;if kind=="Door" then f.attrs.Precision=not paired and quote==85 end
 f.attrs.RouteAction=if kind=="Lamp" then lampActions[phase] else nil
 f.attrs.RepairPlan=assert(RepairPlan.encode({token=token,kind=kind,phase=phase,round=round,
  paired=paired,quote=quote,action=f.attrs.RouteAction}),"Fixture repair snapshot invalid")
 render()
end
local doorKeys={"doorPlanInspect","doorPlanDiagnose","doorPlanPart","doorPlanFasten","doorPlanOpen","doorPlanClose","doorPlanSubmit"}
local lampKeys={"lampPlanInspect","lampPlanDiagnose","lampPlanReplace","lampPlanLow","lampPlanHigh","lampPlanSubmit"}
local function checkRepair(block,kind,current,checked,checkTotal,quote,round,total)
 local isDoor=kind=="Repair"
 local keys=if isDoor then doorKeys else lampKeys
 assert(block.Visible and not block.Active and not block.Selectable and not block.click,"Repair plan unavailable or interactive")
 assert(block.Position.Y==card(kind).Position.Y+74)
 local title=assert(block:FindFirstChild("Title"))
 assert(title.Text==t(if isDoor then "doorRepairPlanTitle" else "lampRepairPlanTitle"))
 local bottom=title.Position.Y+title.Size.Y
 for i,key in keys do
  local row=assert(block:FindFirstChild("Step"..i))
  local repeated=isDoor and i>=2 and i<=6
  local required=if repeated then total else 1
  local done=(if repeated then round-1 else 0)+(if i<current then 1 else 0)
  local status=if i==current then "Current" elseif done==required then "Done" else "Next"
  local suffix=if required>1 then string.format(" · %d/%d",done,required) else ""
  assert(row.Text==t("workPlan"..status).." · "..t(key)..suffix,"Repair plan has a wrong or prematurely finished stage")
  assert(not row.Active and not row.Selectable and not row.click and row.Visible)
  assert(row.Position.Y>=bottom,"Repair rows overlap")
  bottom=row.Position.Y+row.Size.Y
  local caption=string.lower(row.Text)
  for _,answer in {"hinge","latch","emitter","control module","amber","blue","петл","защёлк","янтар","синий","управляющ","световой модуль"} do
   assert(not caption:find(answer,1,true),"Passive plan revealed the diagnosed fitting/module")
  end
 end
 local summary=assert(block:FindFirstChild("Summary"))
 assert(summary.Text==string.format(t(if isDoor then "doorRepairPlanSummary" else "lampRepairPlanSummary"),checked,checkTotal,quote))
 assert(summary.Position.Y>=bottom and summary.Position.Y+summary.Size.Y<=block.Size.Y,"Repair summary clipped")
 local cancel=card(kind.."Abandon")
 assert(cancel.Position.Y==block.Position.Y+block.Size.Y+6 and cancel.SelectionOrder==card(kind).SelectionOrder+1)
 assert(cancel.Size.Y>=44 and list.CanvasSize.Y>=cancel.Position.Y+44,"Repair plan broke cancellation or scroll extent")
end
local selectedBeforeRepair,cancelBeforeRepair,nodeBeforeRepair=#selected,#cancelled,#nodes
for _,locale in {"en","ru"} do
 lang=locale
 for _,quote in {65,85} do
  for i,phase in {"Inspect","Diagnose","Parts","Align","Open","Close","Submit"} do
   repairState(door,"Door",phase,"door-plan",1,false,quote)
   checkRepair(doorPlan,"Repair",i,if i==7 then 1 else 0,1,quote,1,1)
  end
 end
 for i,phase in {"Inspect","Diagnose","Parts","Align","Open","Close"} do
  repairState(door,"Door",phase,"door-pair",1,true,100)
  checkRepair(doorPlan,"Repair",i,0,2,100,1,2)
 end
 for i,phase in {"Diagnose","Parts","Align","Open","Close","Submit"} do
  repairState(door,"Door",phase,"door-pair",2,true,100)
  checkRepair(doorPlan,"Repair",i+1,if phase=="Submit" then 2 else 1,2,100,2,2)
 end
 for i,phase in {"Inspect","Diagnose","Replace","Low","High","Submit"} do
  repairState(lamp,"Lamp",phase,"lamp-plan",1,nil,90)
  checkRepair(lampPlan,"Lamp",i,if i<5 then 0 elseif i==5 then 1 else 2,2,90,1,1)
 end
end
assert(#nodes==nodeBeforeRepair and #selected==selectedBeforeRepair and #cancelled==cancelBeforeRepair)
card("Repair").click();card("Lamp").click()
assert(#selected==selectedBeforeRepair+2 and selected[#selected-1]=="Repair" and selected[#selected]=="Lamp")
sort.click();assert(doorPlan.Visible and lampPlan.Visible and doorPlan.Position.Y==card("Repair").Position.Y+74)
sort.click()
-- The same paired token and Diagnose phase can represent two different rounds.
repairState(door,"Door","Diagnose","repair-shared",1,true,100)
local oldRound=door.attrs.RepairPlan
repairState(door,"Door","Diagnose","repair-shared",2,true,100)
local newRound=door.attrs.RepairPlan
local currentScroll3={Y=91};list.CanvasPosition=currentScroll3
door.attrs.RepairPlan=oldRound;render()
assert(not doorPlan.Visible and lampPlan.Visible and list.CanvasPosition==currentScroll3,"Old paired round leaked")
door.attrs.RepairPlan=newRound;door.attrs.RepairRound=nil;render();assert(not doorPlan.Visible)
door.attrs.RepairRound=2;render();assert(doorPlan.Visible and list.CanvasPosition==currentScroll3)
door.attrs.OfferPay=65;render();assert(not doorPlan.Visible)
door.attrs.OfferPay=100;door.attrs.Paired=false;render();assert(not doorPlan.Visible)
door.attrs.Paired=true;render();assert(doorPlan.Visible)
door.attrs.CancelToken="repair-fresh";render();assert(not doorPlan.Visible,"Old token leaked repair plan")
repairState(door,"Door","Inspect","repair-fresh",1,true,100)
repairState(lamp,"Lamp","High","lamp-shared",1,nil,90)
lamp.attrs.RouteAction="lampLow";render();assert(not lampPlan.Visible and doorPlan.Visible)
lamp.attrs.RouteAction="lampHigh";render();assert(lampPlan.Visible)
lamp.attrs.RepairPlan=nil;render();assert(not lampPlan.Visible)
repairState(lamp,"Lamp","High","lamp-shared",1,nil,90)
room.attrs.OwnerUserId=9;render();assert(not lampPlan.Visible and not doorPlan.Visible,"Foreign room leaked repair plan")
room.attrs.OwnerUserId=1;render()
-- All five pending requests remain independent while valid plans are refreshed or hidden.
planState("stool",6,"repair-work",0,75)
routeState(courier,"Courier","repair-post","Loaded","Ride",{false,false},false)
routeState(moving,"Moving","repair-van","Handover","Handover",{false,false},false)
local sentRepair=#cancelled
now=140
abandon.click();confirm.click();lampAbandon.click();lampConfirm.click();workAbandon.click();workConfirm.click()
courierAbandon.click();courierConfirm.click();movingAbandon.click();movingConfirm.click()
assert(#cancelled==sentRepair+5 and doorPlan.Visible and lampPlan.Visible)
repairState(door,"Door","Diagnose","repair-fresh",2,true,100)
assert(keep.Text==t("abandonClose") and not confirm.Active and doorPlan.Visible)
door.attrs.RepairRound=nil;render()
assert(not doorPlan.Visible and keep.Text==t("abandonClose") and lampPlan.Visible)
door.attrs.RepairRound=2;render();assert(doorPlan.Visible)
lampKeep.click();assert(not page.Visible and not doorPlan.Visible and not lampPlan.Visible and not courierPlan.Visible and not movingPlan.Visible and not workshopPlan.Visible)
open.click();lampConfirm.click();confirm.click()
assert(#cancelled==sentRepair+5 and doorPlan.Visible and lampPlan.Visible)
for _,control in {keep,lampKeep,workKeep,courierKeep,movingKeep} do assert(control.Text==t("abandonClose"))end
jobs.Visible=false;jobs.changed();assert(not doorPlan.Visible and not lampPlan.Visible)
jobs.Visible=true;render();open.click();assert(doorPlan.Visible and lampPlan.Visible)
ready=false;render();assert(not doorPlan.Visible and not lampPlan.Visible and not page.Visible)
ready=true;render();open.click()
page:FindFirstChild("Back").click();assert(not doorPlan.Visible and not lampPlan.Visible)
open.click()
-- Offer/Paid and replacement tokens never show the old repair as completed.
door.attrs.Phase="Offer";door.attrs.CancelToken=nil;render()
assert(not doorPlan.Visible and not abandon.Visible and lampKeep.Visible)
repairState(door,"Door","Inspect","repair-restarted",1,true,100)
assert(not confirm.Visible and doorPlan.Visible)
lamp.attrs.Phase="Paid";lamp.attrs.CancelToken=nil;render()
assert(not lampPlan.Visible and not lampAbandon.Visible and doorPlan.Visible and courierKeep.Visible)
door.attrs.Phase="Offer";door.attrs.CancelToken=nil;door.attrs.RepairRound=nil;door.attrs.RepairPlan=nil
lamp.attrs.Phase="Offer";lamp.attrs.RouteAction=nil;lamp.attrs.CancelToken=nil;lamp.attrs.RepairRound=nil;lamp.attrs.RepairPlan=nil
bench.attrs.Phase="Offer";bench.attrs.Step=0;bench.attrs.CancelToken=nil;bench.attrs.Quote=nil;bench.attrs.RouteAction=nil;bench.attrs.AssemblyPlan=nil
courier.attrs.Phase="Offer";courier.attrs.RouteStage="Offer";courier.attrs.CancelToken=nil;courier.attrs.RoutePlan=nil
moving.attrs.Phase="Offer";moving.attrs.RouteStage="Offer";moving.attrs.CancelToken=nil;moving.attrs.RoutePlan=nil
render()
local studio=child(room,"Folder","Atelier");local studioRoom=child(studio,"Folder","StudioRoom")
local sign=child(studio,"BasePart","Brief")
local workPoint=child(studio,"BasePart","WorkPoint");workPoint.attrs.ActionKey="atelierFitSupplies"
local depot=child(child(studio,"BasePart","Depot"),"BasePart","Plate")
local delivery=child(studio,"BasePart","Delivery")
studio.attrs.OfferPay=325
for _,locale in {"en","ru"} do
 lang=locale
 for stage,info in {Offer={sign,"atelierAccept"},Assemble={workPoint,"atelierFitSupplies"},Pack={depot,"atelierPack"},Pickup={depot,"atelierLift"},Carry={delivery,"atelierStock"},Ready={sign,"atelierSubmit"},Completed={sign,"atelierReview"}} do
  studio.attrs.Phase=stage;render();local b=card("Atelier")
  assert(Sites.station(room,"Atelier")==info[1] and b.Active and b.Text:find(t(info[2]),1,true),b.Text)
  assert((b.Text:find("$325",1,true)~=nil)==(stage~="Completed"),b.Text)
  local before=#selected;b.click()
  if stage=="Offer" then assert(details.Visible and #selected==before,"Atelier offer skipped preview");details:FindFirstChild("Route").click() end
  assert(selected[#selected]=="Atelier" and #selected==before+1)
 end
end

-- Both solo projects reuse the passive renderer without borrowing ordinary or team state.
local nookPlan=assert(card("NookPlan"),"Jobs has no reading-nook work plan")
local atelierPlan=assert(card("AtelierPlan"),"Jobs has no atelier work plan")
local nookKeys={"nookPlanDeliver","nookPlanPaint","nookPlanFurnish","nookSubmit"}
local atelierKeys={"atelierPlanCabinet","atelierPlanSupplies","atelierSubmit"}
local function checkProject(block,kind,keys,current,currentKey)
 assert(block.Visible and not block.Active and not block.Selectable and not block.click,"Solo plan missing or interactive")
 assert(block.Position.Y==card(kind).Position.Y+74,"Solo plan detached from its card")
 local title=assert(block:FindFirstChild("Title"),"Missing solo plan title")
 assert(title.Text==t("workPlanTitle").." · "..string.format(t("workPlanStep"),current,#keys),"Incorrect solo milestone title")
 local bottom=title.Position.Y+title.Size.Y
 for i,key in keys do
  local row=assert(block:FindFirstChild("Step"..i),"Solo milestone missing")
  local status=if i<current then "Done" elseif i==current then "Current" else "Next"
  local label=if i==current then currentKey else key
  assert(t(label)~=label,"Missing localized solo stage: "..label)
  assert(row.Text==t("workPlan"..status).." · "..t(label),"Solo project inferred a milestone or wrong action: "..row.Text)
  assert(row.Visible and not row.Active and not row.Selectable and not row.click,"Solo milestone became a focus/interaction target")
  assert(row.Position.Y>=bottom,"Solo milestones overlap")
  bottom=row.Position.Y+row.Size.Y
 end
 assert(bottom<=block.Size.Y and list.CanvasSize.Y>=block.Position.Y+block.Size.Y,"Solo plan clipped or inaccessible")
 assert(card(kind).Size.Y>=44 and not card(kind.."Abandon"),"Solo plan changed route control or gave a complex project a cancel button")
end
local selectedBeforeProjects,cancelBeforeProjects,nodesBeforeProjects=#selected,#cancelled,#nodes
nook.attrs.Phase="Offer";studio.attrs.Phase="Offer";render()
assert(not nookPlan.Visible and not atelierPlan.Visible,"Unaccepted solo project showed a plan")
for _,locale in {"en","ru"} do
 lang=locale
 for _,case in {
  {"Collect",1,"nookPlanDeliver"},{"Carry",1,"nookPlanDeliver"},{"Collect",1,"nookPlanDeliver"},
  {"Delivered",2,"nookPlanPaint"},{"Busy",2,"nookBusy"},{"Painting",2,"nookPlanPaint"},
  {"Delivered",2,"nookPlanPaint"},{"Painting",2,"nookPlanPaint"},{"Painted",3,"nookPlanShelf"},
  {"LightTest",3,"nookPlanLight"},{"Furnished",4,"nookSubmit"},
 } do
  nook.attrs.Phase=case[1]
  shelfPoint.attrs.ActionKey=if case[1]=="LightTest" then "lampHigh" else "shelfLeft"
  render();checkProject(nookPlan,"Renovation",nookKeys,case[2],case[3])
  assert(card("Renovation").Text:find("$360",1,true),"Current project quote changed")
  if case[1]=="Busy" then assert(card("Renovation").Text:find(t("nookBusy"),1,true),"Other active painting was not explained") end
 end
 assert(nookPlan:FindFirstChild("Step3").Text==t("workPlanDone").." · "..t("nookPlanFurnish"),"Legacy furnished asserted a light check")
 for _,case in {
  {"Assemble",1,"atelierPlanCabinet"},{"Pack",2,"atelierPlanSupplies"},{"Pickup",2,"atelierPlanSupplies"},
  {"Carry",2,"atelierPlanSupplies"},{"Pack",2,"atelierPlanSupplies"},{"Ready",3,"atelierSubmit"},
 } do
  studio.attrs.Phase=case[1];render();checkProject(atelierPlan,"Atelier",atelierKeys,case[2],case[3])
  assert(card("Atelier").Text:find("$325",1,true),"Current atelier quote changed")
 end
 assert(nookPlan.Visible and atelierPlan.Visible,"Concurrent solo projects lost one plan")
end
assert(#selected==selectedBeforeProjects and #cancelled==cancelBeforeProjects and #nodes==nodesBeforeProjects,"Passive render allocated nodes or issued a command")
sort.click();checkProject(nookPlan,"Renovation",nookKeys,4,"nookSubmit");checkProject(atelierPlan,"Atelier",atelierKeys,3,"atelierSubmit")
sort.click();checkProject(atelierPlan,"Atelier",atelierKeys,3,"atelierSubmit")
local projectScroll={Y=72};list.CanvasPosition=projectScroll
nook.attrs.OfferPay=nil;render();assert(not nookPlan.Visible and atelierPlan.Visible and not card("Renovation").Active,"Partial quote leaked a solo plan")
for _,badQuote in {0,-1,1.5,math.huge,0/0,"360"} do
 nook.attrs.OfferPay=badQuote;render()
 assert(not nookPlan.Visible and not card("Renovation").Active and atelierPlan.Visible,"Invalid quote remained actionable")
end
nook.attrs.OfferPay=360;nook.attrs.Phase="Painted";render()
assert(nookPlan.Visible and list.CanvasPosition==projectScroll,"Valid project update reset current scrolling")
shelfPoint.Parent=nil;render();assert(not nookPlan.Visible and not card("Renovation").Active,"Missing current station still rendered plan")
shelfPoint.Parent=nook;nook.attrs.Phase="LightTest";render();assert(nookPlan.Visible,"Restored current station did not recover plan")
nook.attrs.Phase=nil;render();assert(not nookPlan.Visible and atelierPlan.Visible,"Partial phase exposed old plan")
nook.attrs.Phase="Unknown";render();assert(not nookPlan.Visible,"Unknown project phase exposed a plan")
nook.attrs.Phase="Carry";nook.Parent=nil;render();assert(not nookPlan.Visible and atelierPlan.Visible,"Missing project site exposed plan")
nook.Parent=room;render();assert(nookPlan.Visible,"Restored own project did not recover plan")
room.attrs.OwnerUserId=9;render();assert(not nookPlan.Visible and not atelierPlan.Visible,"Another player's project exposed a plan")
room.attrs.OwnerUserId=1;render()
-- Five ordinary confirmations, plans and two solo projects coexist without changing route flow.
planState("stool",6,"projects-work",0,75)
routeState(courier,"Courier","projects-post","Loaded","Ride",{false,false},false)
routeState(moving,"Moving","projects-van","Handover","Handover",{false,false},false)
repairState(door,"Door","Diagnose","projects-door",1,true,100)
repairState(lamp,"Lamp","High","projects-lamp",1,nil,90)
now=220;local sentProjects=#cancelled
abandon.click();confirm.click();lampAbandon.click();lampConfirm.click();workAbandon.click();workConfirm.click()
courierAbandon.click();courierConfirm.click();movingAbandon.click();movingConfirm.click()
assert(#cancelled==sentProjects+5 and nookPlan.Visible and atelierPlan.Visible and workshopPlan.Visible and doorPlan.Visible and lampPlan.Visible and courierPlan.Visible and movingPlan.Visible,"Independent ordinary or solo plans/confirmations were lost")
studio.attrs.Phase="Completed";render()
assert(not atelierPlan.Visible and card("Atelier").Active and not card("Atelier").Text:find("$",1,true),"Completed studio lost receipt route or kept active plan")
for _,control in {keep,lampKeep,workKeep,courierKeep,movingKeep} do assert(control.Text==t("abandonClose"),"Project update cleared ordinary pending confirmation") end
studio.attrs.Phase="Pack";render()
assert(atelierPlan.Visible and not confirm.Active and #cancelled==sentProjects+5,"Project update bypassed ordinary retry cooldown")
jobs.Visible=false;jobs.changed();assert(not nookPlan.Visible and not atelierPlan.Visible and not page.Visible,"Closing phone left solo plan visible")
jobs.Visible=true;render();open.click();assert(nookPlan.Visible and atelierPlan.Visible,"Reopening did not restore actual solo plans")
ready=false;render();assert(not nookPlan.Visible and not atelierPlan.Visible and not page.Visible,"Profile Saving left project plans visible")
ready=true;render();open.click()
page:FindFirstChild("Back").click();assert(not nookPlan.Visible and not atelierPlan.Visible,"Back left solo plan visible")
open.click()
nook.attrs.Phase="Completed";studio.attrs.Phase="Completed";render()
assert(not nookPlan.Visible and not atelierPlan.Visible and card("Renovation").Active and card("Atelier").Active,"Receipts became new active project plans")
assert(#cancelled==sentProjects+5,"Project render issued an abandon command")
door.attrs.Phase="Offer";door.attrs.CancelToken=nil;door.attrs.RepairRound=nil;door.attrs.RepairPlan=nil
lamp.attrs.Phase="Offer";lamp.attrs.RouteAction=nil;lamp.attrs.CancelToken=nil;lamp.attrs.RepairRound=nil;lamp.attrs.RepairPlan=nil
bench.attrs.Phase="Offer";bench.attrs.Step=0;bench.attrs.CancelToken=nil;bench.attrs.Quote=nil;bench.attrs.RouteAction=nil;bench.attrs.AssemblyPlan=nil
courier.attrs.Phase="Offer";courier.attrs.RouteStage="Offer";courier.attrs.CancelToken=nil;courier.attrs.RoutePlan=nil
moving.attrs.Phase="Offer";moving.attrs.RouteStage="Offer";moving.attrs.CancelToken=nil;moving.attrs.RoutePlan=nil
render()
count=#selected
room.attrs.OwnerUserId=9;card("Repair").click();render();assert(not card("Repair").Active)
room.attrs.OwnerUserId=1;door.attrs.OfferPay=nil;card("Repair").click();assert(#selected==count)
bench.attrs.Step=1;render();assert(not card("Workshop").Active)
local prompt=child(point,"ProximityPrompt","StoolAction");prompt.attrs.ActionKey="kitAccept";render();assert(not card("Workshop").Active,"Mixed offer phase and step remained actionable");bench.attrs.Step=0;render();assert(card("Workshop").Active)
local beforeMissing=#selected
bench.Parent=nil;actualRender();card("Workshop").click()
assert(not card("Workshop").Active and #selected==beforeMissing and not details.Visible,"Missing bench bypassed preview through desk/rates")
local wrongBench=child(room,"Folder","StoolBench");wrongBench.attrs=table.clone(bench.attrs)
actualRender();card("Workshop").click()
assert(not card("Workshop").Active and #selected==beforeMissing,"Malformed bench bypassed preview")
wrongBench.Parent=nil;bench.Parent=room;render()

for _,pair in {{"Courier",courier},{"Moving",moving}} do
 local k,m=pair[1],pair[2]
 local parent=m.Parent;m.Parent=nil
 local bogus=child(room,"Model",k);bogus.attrs=table.clone(m.attrs)
 local fakePickup=child(child(bogus,"Part","Pickup"),"BasePart","Plate")
 actualRender();card(k).click()
 assert(not card(k).Active and #selected==beforeMissing,"Malformed route station bypassed offer")
 bogus.Parent=nil;m.Parent=parent
end
courier.attrs.Phase="Offer";courier.attrs.RouteStage="Ride";actualRender();card("Courier").click()
assert(not card("Courier").Active and #selected==beforeMissing,"Mixed offer/active route allowed direct click")
courier.attrs.Phase="Loaded";courier.attrs.RouteStage="Pickup";actualRender();card("Courier").click()
assert(not card("Courier").Active and #selected==beforeMissing,"Impossible active phase/stage pair allowed direct route")
courier.attrs.Phase="Loaded";courier.attrs.RouteStage="Ride";actualRender();card("Courier").click()
assert(card("Courier").Active and #selected==beforeMissing+1 and selected[#selected]=="Courier","Real active route lost one-tap resume")
count=#selected
courier.attrs.Phase="Offer";courier.attrs.RouteStage="Offer";render()

ready=false;card("Workshop").click();render();assert(not page.Visible and #selected==count)
ready=true;render();open.click();page:FindFirstChild("Back").click();card("Workshop").click();assert(#selected==count)
open.click()
-- Explicit complete snapshots, then partial updates without fixture publication.
bench.attrs.Phase="Offer";bench.attrs.Step=0;bench.attrs.CancelToken=nil;bench.attrs.CommissionKit="shelf";bench.attrs.CommissionQuote=88
courier.attrs.Phase="Offer";courier.attrs.RouteStage="Offer";courier.attrs.CancelToken=nil;courier.attrs.AcrossStreet=true
courier.attrs.Address=304;courier.attrs.SortRequired=true;courier.attrs.Fragile=true;courier.attrs.OfferPay=65
moving.attrs.Phase="Offer";moving.attrs.RouteStage="Offer";moving.attrs.CancelToken=nil;moving.attrs.Tall=true
moving.attrs.StrapsRequired=false;moving.attrs.OfferPay=155;moving.attrs.Rent=30;moving.attrs.OwnVanEligible=true
room.attrs.CompactVanReady=true
render()
for _,locale in {"en","ru"} do
 lang=locale;actualRender()
 for _,k in {"Workshop","Courier","Moving"} do
  local before=#selected
  local savedScroll={Y=77};list.CanvasPosition=savedScroll
  GuiService.SelectedObject=card(k);card(k).click()
  assert(details.Visible and not list.Visible and #selected==before and GuiService.SelectedObject==details:FindFirstChild("Route"),
   "Details was not a route-only focused modal")
  local value=detailText()
  assert(value:find(t("offerAddress"),1,true) and value:find(t("offerExpectedPayout"),1,true) and value:find(t("offerRequirements"),1,true)
   and value:find(t("offerPlannedStages"),1,true) and value:find(t("offerAcceptAtStation"),1,true),"Missing localized prospective sections")
  assert(not value:find(t("workPlanDone"),1,true) and not value:find(t("workPlanCurrent"),1,true),"Prospective offer claimed active milestones")
  if k=="Workshop" then
   assert(value:find("$60",1,true) and value:find("$75",1,true) and value:find("$55",1,true) and value:find("$88",1,true)
    and value:find("$70",1,true) and value:find("$85",1,true),"Incorrect per-kit conditional quote")
  elseif k=="Courier" then
   assert(value:find("№304",1,true) and value:find(t("courierSort"),1,true) and value:find(t("courierPack"),1,true),"Incorrect postal stage/address")
  else
   assert(value:find("№201",1,true) and value:find("$155",1,true) and value:find("$185",1,true) and value:find("$30",1,true)
    and value:find(t("moveTilt"),1,true) and not value:find(t("moveSecure"),1,true),"Incorrect rental/own quote or stages")
  end
  for _,r in detailBody:GetChildren() do assert(not r.Active and not r.Selectable,"Passive offer label consumed focus") end
  assert(details:FindFirstChild("Route").Size.Y==44 and details:FindFirstChild("Back").Size.Y==44)
  details:FindFirstChild("Back").click();assert(not details.Visible and list.Visible and list.CanvasPosition==savedScroll and
   GuiService.SelectedObject==card(k) and #selected==before,"Back lost scroll/focus or changed route")
  card(k).click();routeAck=false;details:FindFirstChild("Route").click()
  assert(details.Visible and not list.Visible and #selected==before+1 and details:FindFirstChild("Route").Text==t("offerRouteRetry"),"Failed ack consumed coherent quote")
  actualRender();assert(details.Visible and #selected==before+1 and details:FindFirstChild("Route").Text==t("offerRouteRetry"),"Retry reset or followed automatically")
  routeAck=true;details:FindFirstChild("Route").click();details:FindFirstChild("Route").click()
  assert(#selected==before+2 and selected[#selected]==k and not details.Visible,"Explicit recovered route not acknowledged once")
 end
end
card("Moving").click();local beforeStale=#selected
moving.attrs.Address=202;details:FindFirstChild("Route").click()
assert(#selected==beforeStale and not details.Visible,"Stale offer click routed to a different delivery")
actualRender();assert(not card("Moving").Active and card("Moving").Text:find(t("offerDetailsLoading"),1,true),"Mixed address was not Unknown")
moving.attrs.Address=201;render();card("Moving").click()
moving.attrs.OfferPreviewKey="new-order";actualRender()
assert(not details.Visible and not card("Moving").Active,"Mixed generation opened details")
render();card("Courier").click();far.Parent=nil;actualRender()
assert(not details.Visible and not card("Courier").Active,"Missing destination did not dismiss preview")
far.Parent=courier:FindFirstChild("AcrossRecipient");render()
courier.attrs.OwnRideEligible=true;room.attrs.PersonalRideReady=true;render();card("Courier").click()
assert(details.Visible and detailText():find(t("offerBikeOption"),1,true),"Real optional ride was not visible")
local beforeBlocked=#selected
privateSeat.attrs.CourierOwner=999;details:FindFirstChild("Route").click()
assert(not details.Visible and #selected==beforeBlocked,"Stale own ride with foreign owner routed")
actualRender();card("Courier").click()
assert(details.Visible and not detailText():find(t("offerBikeOption"),1,true) and detailText():find(t("offerBikeProvided"),1,true),"Foreign own ride was advertised or service fallback lost")
details:FindFirstChild("Back").click();privateSeat.attrs.CourierOwner=1
for _,state in {"occupied","unobserved","leased","missing","wrongKind","wrongSeatClass"} do
 card("Courier").click();assert(details.Visible and detailText():find(t("offerBikeOption"),1,true),"Ready optional ride absent")
 local lease,wrongSeat
 if state=="occupied" then privateSeat.attrs.OfferSeatUnoccupied=false elseif state=="unobserved" then privateSeat.attrs.OfferSeatUnoccupied=nil elseif state=="leased" then lease=child(privateSeat,"BindableEvent","ParcelTravel")
 elseif state=="missing" then privateRack.Parent=nil elseif state=="wrongSeatClass" then
  privateSeat.Parent=nil;wrongSeat=child(personal,"BasePart","Saddle");wrongSeat.attrs.CourierOwner=1
 else personal.attrs.Kind="Compact" end
 actualRender()
 assert(not details.Visible and card("Courier").Active,"Changed own eligibility did not invalidate details or lost service offer")
 card("Courier").click();assert(details.Visible and not detailText():find(t("offerBikeOption"),1,true),"Unusable own ride was advertised")
 details:FindFirstChild("Back").click()
 privateSeat.Occupant=nil;privateSeat.attrs.OfferSeatUnoccupied=true;if lease then lease.Parent=nil end;if wrongSeat then wrongSeat.Parent=nil;privateSeat.Parent=personal end
 privateRack.Parent=personal;personal.attrs.Kind="Scooter";actualRender()
end
for _,state in {"occupied","unobserved","leased","missing","foreign","wrongKind"} do
 card("Moving").click();assert(details.Visible and detailText():find("$185",1,true),"Ready conditional own quote absent")
 local compact=ownDriver.Parent;local lease
 if state=="occupied" then ownDriver.attrs.OfferSeatUnoccupied=false elseif state=="unobserved" then ownDriver.attrs.OfferSeatUnoccupied=nil elseif state=="leased" then lease=child(ownDriver,"BindableEvent","ParcelTravel")
 elseif state=="missing" then ownDriver.Parent=nil elseif state=="foreign" then ownDriver.attrs.CourierOwner=999 else compact.attrs.Kind="Scooter" end
 actualRender();assert(not details.Visible and card("Moving").Active,"Stale own-van option did not invalidate details or lost rental offer")
 assert(card("Moving").Text:find(string.format(t("districtMoveQuote"),201,185,30,155),1,true) and not card("Moving").Text:find(string.format(t("offerOwnList"),201,185,155),1,true),"List still promised unusable own payout")
 card("Moving").click();assert(details.Visible and not detailText():find("$185",1,true) and detailText():find("$155",1,true),"Unusable own van was advertised")
 details:FindFirstChild("Back").click();ownDriver.Occupant=nil;ownDriver.attrs.OfferSeatUnoccupied=true;if lease then lease.Parent=nil end
 ownDriver.Parent=compact;ownDriver.attrs.CourierOwner=1;compact.attrs.Kind="Compact";actualRender()
end
courier.attrs.Phase="Paid";courier.attrs.RouteStage="Paid";render();card("Courier").click()
assert(details.Visible and details:FindFirstChild("Title").Text:find(t("offerNextOrder"),1,true),"Paid next offer mislabeled")
details:FindFirstChild("Back").click()
courier.attrs.Phase="Offer";courier.attrs.RouteStage="Offer";render()
door.attrs.Phase="Inspect";door.attrs.CancelToken="offer-test-pending";now=500;render();abandon.click();confirm.click()
local pendingCount=#cancelled
card("Workshop").click();assert(details.Visible);confirm.click()
assert(#cancelled==pendingCount,"Hidden pending control resent cancellation")
details:FindFirstChild("Back").click();assert(keep.Text==t("abandonClose") and not confirm.Active and #cancelled==pendingCount,"Preview cleared pending cooldown")
-- Fresh stationary details: no active state, no hidden solution, no auto route.
door.attrs.Phase="Paid";door.attrs.CancelToken=nil;door.attrs.Paired=true;door.attrs.Precision=false;door.attrs.OfferPay=100
lamp.attrs.Phase="Paid";lamp.attrs.CancelToken=nil;lamp.attrs.RouteAction=nil;lamp.attrs.OfferPay=90
nook.attrs.Phase="Offer";nook.attrs.OfferPay=360;studio.attrs.Phase="Offer";studio.attrs.OfferPay=325
render()
for _,locale in {"en","ru"} do
 lang=locale;actualRender()
 for _,case in {
  {"Repair","$100","offerDoorAddress",{"doorPlanInspect","doorPlanDiagnose","doorPlanPart","doorPlanFasten","doorPlanOpen","doorPlanClose","offerDoorRepeat","doorPlanSubmit"}},
  {"Lamp","$90","offerLampAddress",{"lampPlanInspect","lampPlanDiagnose","lampPlanReplace","lampPlanLow","lampPlanHigh","lampPlanSubmit"}},
  {"Renovation","$360","offerNookAddress",{"offerNookSupplies","offerNookPaint","offerNookShelfBuild","offerNookToneMount","offerNookLightRepair","lampPlanLow","lampPlanHigh","nookConfirmLight","nookSubmit"}},
  {"Atelier","$325","offerAtelierAddress",{"offerAtelierBuild","assemblyPlanCheck-cabinet","offerAtelierLayout","atelierPack","atelierLift","offerAtelierDeliverStock","atelierSubmit"}},
 } do
  local k,price,addressKey,steps=case[1],case[2],case[3],case[4]
  local before=#selected;local scroll={Y=77};list.CanvasPosition=scroll;GuiService.SelectedObject=card(k);card(k).click()
  assert(details.Visible and not list.Visible and #selected==before and GuiService.SelectedObject==details:FindFirstChild("Route"),"Station offer skipped route-only preview")
  local value=detailText()
  assert(value:find(price,1,true) and value:find(t(addressKey),1,true) and value:find(t("offerRequirements"),1,true)
   and value:find(t("offerPlannedStages"),1,true),"Missing real station quote, address or requirements")
  for i,key in steps do
   assert(t(key)~=key and value:find(tostring(i)..". "..t(key),1,true),"Missing truthful localized stage: "..key)
  end
  assert(not value:find(t("workPlanDone"),1,true) and not value:find(t("workPlanCurrent"),1,true)
   and not value:find("door-hinge-v1",1,true) and not value:find("door-latch-v1",1,true)
   and not value:find(t("doorPin"),1,true) and not value:find(t("doorPlate"),1,true)
   and not value:find(t("lampTraceEmitter"),1,true) and not value:find(t("lampTraceControl"),1,true),
   "Prospective details disclosed hidden fault or active completion")
  if k=="Repair" or k=="Lamp" then assert(details:FindFirstChild("Title").Text:find(t("offerNextOrder"),1,true),"Paid next offer mislabeled")
  else assert(value:find(t("offerWholeProject"),1,true),"Complex payout was not labeled as whole project") end
  local bottom=0
  for _,row in detailBody:GetChildren() do
   assert(not row.Active and not row.Selectable,"Prospective stage consumed focus")
   if row.Visible then assert(row.Position.Y>=bottom,"Overlapping prospective rows");bottom=row.Position.Y+row.Size.Y end
  end
  assert(detailBody.CanvasSize.Y>=bottom and details:FindFirstChild("Back").Size.Y==44 and details:FindFirstChild("Route").Size.Y==44,
   "Station prospective content or touch controls clipped")
  details:FindFirstChild("Back").click();assert(not details.Visible and list.Visible and list.CanvasPosition==scroll
   and GuiService.SelectedObject==card(k) and #selected==before,"Back lost focus or routed")
  card(k).click();routeAck=false;details:FindFirstChild("Route").click()
  assert(details.Visible and not list.Visible and #selected==before+1 and details:FindFirstChild("Route").Text==t("offerRouteRetry"),"Station failed ack consumed coherent quote")
  actualRender();assert(details.Visible and #selected==before+1 and details:FindFirstChild("Route").Text==t("offerRouteRetry"),"Station retry reset or followed automatically")
  routeAck=true;details:FindFirstChild("Route").click();details:FindFirstChild("Route").click()
  assert(#selected==before+2 and selected[#selected]==k and not details.Visible,"Station recovered route was not once")
 end
end
door.attrs.Phase="Offer";door.attrs.Paired=false;door.attrs.Precision=false;door.attrs.OfferPay=65;render();card("Repair").click()
assert(details.Visible and detailText():find("$65",1,true) and not detailText():find(t("offerDoorRepeat"),1,true),"Normal quote used paired plan")
details:FindFirstChild("Back").click()
door.attrs.Precision=true;door.attrs.OfferPay=85;render();card("Repair").click()
assert(details.Visible and detailText():find("$85",1,true) and detailText():find(t("doorPrecisionBrief"),1,true),"Precision quote lost actual requirement")
local staleCount=#selected;door.attrs.OrderId="door:new";details:FindFirstChild("Route").click()
assert(not details.Visible and #selected==staleCount,"Stale door order routed")
actualRender();assert(not card("Repair").Active,"Mixed order identity remained actionable")
render();card("Repair").click()
door.attrs.OrderId="door:1:next";door.attrs.OfferPreviewKey=door.attrs.OrderId
door.attrs.OfferPay=65;door.attrs.Precision=false
door.attrs.OfferPreview=assert(OfferPreview.encodeStation({kind="Repair",phase="Offer",stage="Offer",key=door.attrs.OrderId,
 orderId=door.attrs.OrderId,quote=65,paired=false,precision=false}))
details:FindFirstChild("Route").click()
assert(not details.Visible and #selected==staleCount,"Coherent new offer replaced the quoted route without consent")
render();card("Repair").click();doorPoint.Parent=nil;actualRender()
assert(not details.Visible and not card("Repair").Active,"Missing door stand offered")
doorPoint.Parent=door;render()
card("Lamp").click();lamp.attrs.OfferPay=91;details:FindFirstChild("Route").click()
assert(not details.Visible and #selected==staleCount,"Stale lamp quote routed");lamp.attrs.OfferPay=90;render()
card("Renovation").click();kit.Parent=nil;actualRender()
assert(not details.Visible and not card("Renovation").Active,"Missing KIT counter retained offer")
kit.Parent=nook:FindFirstChild("Depot");render()
card("Renovation").click();clientRoom.attrs.OwnerUserId=9;actualRender()
assert(not details.Visible and not card("Renovation").Active,"Foreign client room offered")
clientRoom.attrs.OwnerUserId=1;render()
card("Atelier").click();delivery.Parent=nil;actualRender()
assert(not details.Visible and not card("Atelier").Active,"Missing ART delivery marker retained offer")
delivery.Parent=studio;render()
card("Atelier").click();workPoint.Parent=nil;actualRender()
assert(not details.Visible and not card("Atelier").Active,"Missing studio work station retained offer")
workPoint.Parent=studio;render()
card("Atelier").click();studioRoom.Parent=nil;actualRender()
assert(not details.Visible and not card("Atelier").Active,"Missing real studio retained offer")
studioRoom.Parent=studio;render()
-- Completed complex projects keep the existing one-tap receipt route, never a new quote.
for _,entry in {{"Renovation",nook},{"Atelier",studio}} do
 local k,m=entry[1],entry[2];local beforeTransition=#selected;card(k).click();m.attrs.Phase="Completed"
 details:FindFirstChild("Route").click();actualRender()
 assert(#selected==beforeTransition,"Stale prospective click routed to a completed receipt")
 assert(not details.Visible and card(k).Active and not card(k).Text:find("$",1,true),"Completed project remained prospective")
 local before=#selected;card(k).click();assert(not details.Visible and #selected==before+1 and selected[#selected]==k,"Completed receipt no longer routed")
 m.attrs.Phase="Paid";actualRender();card(k).click();assert(#selected==before+1 and not card(k).Active,"Repeat project was invented")
 m.attrs.Phase="Offer";render()
end
door.attrs.Phase="Inspect";door.attrs.CancelToken="station-preview-pending";now=600;render();abandon.click();confirm.click()
local stationaryPending=#cancelled;card("Renovation").click();assert(details.Visible)
confirm.click();assert(#cancelled==stationaryPending,"Hidden pending control resent")
routeAck=false;details:FindFirstChild("Route").click();actualRender();assert(details.Visible and details:FindFirstChild("Route").Text==t("offerRouteRetry") and #cancelled==stationaryPending,"Failed route changed pending cancellation")
routeAck=true;details:FindFirstChild("Back").click();assert(keep.Text==t("abandonClose") and not confirm.Active and #cancelled==stationaryPending,"Complex preview retry reset ordinary pending")
card("Workshop").click();jobs.Visible=false;jobs.changed();assert(not details.Visible and not page.Visible)
"""
# Execute the actual client command mapper too; tests must not hide a wrong remote action.
job_client = (root / "src/client/JobController.luau").read_text()
callback_start = job_client.index("function(kind:", job_client.index('require("./DistrictJobsController").start('))
callback_end = job_client.index("\n\t\tend\n\t)", callback_start) + len("\n\t\tend")
checks = checks.replace("__ABANDON_CALLBACK__", job_client[callback_start:callback_end])
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=root / ".tools") as script:
    script.write(fixture + sites + "\n" + ui + "\n" + checks)
    script.flush()
    subprocess.run([str(root / ".tools/bin/luau"), script.name], check=True)
print("PASS district Jobs: native station availability, configured pay, local routes, EN/RU and stale clicks")

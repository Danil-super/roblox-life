#!/usr/bin/env python3
"""Execute actual inventory construction, render, filters and purchase navigation."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/client/HomeController.luau").read_text()
a = source.index("\tlocal paintRecord = text(")
construction = source[a:source.index("\n\tlocal returnButton", a)]
a = source.index("\tlocal function ownedRoom(")
helper = source[source.index('\tlocal function homeObjective('):source.index('\tlocal function thumbnail(')]
notice_state = source[source.index("\tlocal rentalObservation:"):source.index("\n\tlocal function button",source.index("\tlocal rentalObservation:"))]
notice = source[source.index("\tlocal function observeRental("):source.index("\tlocal function homeObjective(")]
events = source[source.index("\tevent.OnClientEvent:Connect("):source.index("\tlocal homeSync =") ]
scheduler = source[source.index("\tlocal homeSync ="):source.index("\tscreen.Destroying:Once(function()",source.index("\tlocal homeSync ="))]

catalog = source[source.index('\tlocal function firstProduct('):source.index('\n\tlocal function t(')]
render = source[a:source.index("\n\tfor _, entry in sections do", a)]
a = source.index("\tfor _, entry in sections do", a + len(render))
callbacks = source[a:source.index("\n\tplanner = RoomPlanner.start", a)]
a = source.index("\tfor _, back in { shopBack, inventoryBack, careerBack } do", source.index("\tplanner = RoomPlanner.start"))
back = source[a:source.index("\n\treturnButton.Activated", a)]
header = r'''
local Goals=require("../src/shared/NavigationGoal")
local Objective=require("../src/shared/HomeObjective")
local modal=false
local function signal()
 local callbacks={}
 local e={}
 function e:Connect(fn)
  table.insert(callbacks,fn)
  return {Disconnect=function()end}
 end
 function e:fire(...)for _,cb in callbacks do cb(...)end end
 return e
end
local modalChanged,enabledChanged,profileChanged=signal(),signal(),signal()
local frame=signal();local RunService={RenderStepped=frame};local syncAt=0
local screen={Enabled=true,SetAttribute=function(self,key,value)self[key]=value end,GetAttribute=function()return modal end}
function screen:GetAttributeChangedSignal(key)assert(key=="ModalOpen","Unexpected rental attribute subscription");return modalChanged end
function screen:GetPropertyChangedSignal(key)assert(key=="Enabled","Unexpected rental property subscription");return enabledChanged end
local rentalNotice={}
local event={OnClientEvent=signal()}
local syncRequests=0
local function send(action,value)
 assert(action=="sync" and value==nil,"Rental notice issued another server command")
 syncRequests+=1
end
local Inventory=require("../src/shared/FurnitureInventory")
local Strings=require("../src/shared/Strings")
local StoreFlow=require("../src/shared/StoreFlow")
local PurchaseFlow=require("../src/shared/PurchaseFlow")
local now=0;local os={clock=function()return now end}
local Vector2={zero={X=0,Y=0},new=function(x,y)return{X=x,Y=y}end}
local UDim2={fromOffset=function(x,y)return{X={Scale=0,Offset=x},Y={Scale=0,Offset=y}}end,new=function(xs,xo,ys,yo)return{X={Scale=xs,Offset=xo},Y={Scale=ys,Offset=yo}}end}
local function node(name)
 local n={Name=name,Visible=true,children={},CanvasPosition=Vector2.zero}
 function n:ClearAllChildren()self.children={}end
 function n:FindFirstChild(id)return self.children[id]end
 function n:GetChildren()return self.children end
 function n:GetDescendants()return{}end
 function n:IsA(kind)return kind=="Frame"or kind=="GuiObject"end
 return n
end
local Instance={new=function()return node("new")end}
local function text(parent,name,y,height)
 local n=node(name);n.Position=UDim2.fromOffset(16,y or 0);n.Size=UDim2.new(1,-32,0,height or 0)
 parent.children[name]=n;return n
end
local function button(parent,name)
 local b=text(parent,name);b.Activated={Connect=function(_,fn)b.fire=fn end};return b
end
local rows=0
local function row(parent,name,offset,catalogId)
 rows+=1;local n=text(parent,name);n.Position=UDim2.fromOffset(4,offset);n.previewId=catalogId;return n
end
local function renderShop()end
local shop,inventory=node("shop"),node("inventory")
local shopTitle,shopInfo,shopBody,shopBack=node("title"),node("info"),node("body"),button(shop,"back")
local inventoryTitle,inventoryInfo,inventoryBody,inventoryBack=node("title"),node("info"),node("body"),button(inventory,"back")
local career,careerTitle,careerInfo,careerBody,careerBack=node("Career"),node("title"),node("info"),node("body"),button(shop,"careerBack")
local workToast=button(career,"DistrictReward")
function workToast:GetAttribute()return true end
local seenCareer,toastUntil,lastWorkId=false,0,nil
career.Visible=false
local returnButton,routeButton,homePanel=node("return"),node("route"),node("home")
local lang,status="en","Ready"
local player={UserId=1,GetAttribute=function()return status end}
function player:GetAttributeChangedSignal(key)assert(key=="ProfileStatus","Unexpected profile subscription");return profileChanged end
local roomOwner, lampReady, projectStage=1,false,"Offer"
local roomAttrs,roomChildren={},{}
local room={GetAttribute=function(_,key)return if key=="OwnerUserId" then roomOwner else roomAttrs[key] end,
 FindFirstChild=function(_,key)return roomChildren[key] end}
local homes={FindFirstChild=function(_,name)return if name=="Home_1" then room else nil end}
local workspace={FindFirstChild=function() return homes end}
local site={CFrame={PointToWorldSpace=function()return {X=2,Y=0,Z=4} end}}
local Sites={
 station=function(_,kind)
  if kind=="Lamp" and not lampReady then return nil end
  return site, if kind=="Renovation" then projectStage else "Offer", {}
 end,
 deliveryStep=function()return nil end,
 workAction=function()return nil end,
}
local opens, exclusives=0,0
local function openJobs()opens+=1 end
local function exclusive()exclusives+=1 end
local builder={render=function()end,update=function()end,isActive=function()return false end}
local planner={render=function()end,isVisible=function()return false end}
local purchase,storing,purchasedItem,focus=nil,nil,nil,nil
local routeTarget,workshopStep,workshopGoal=nil,nil,nil
local homeRouteButton=node("walkHome")
local lastError,errorUntil=nil,0
local listKey=""
local inventoryFilter="All"
local state={available=true,onboarding="DONE",homeName="Home_1",nearHome=true,nearShop=false,dollars=70,revision=1,
 catalog={},items={
 {id="plant1",catalogId="floor-plant-v1",purchaseOperationId="buy1"},
 {id="plant2",catalogId="floor-plant-lagoon-v1",purchaseOperationId="buy2",placed={x=8,z=6,rotationY=345}},
 {id="lamp",catalogId="floor-lamp-v1",purchaseOperationId="buy3"}}}
local function language()return lang end
local function t(key)return Strings.text(lang,key)end
local function planBlocked()return purchase~=nil or storing~=nil or builder.isActive()or status~="Ready"end
local function buy()error("Filter bought furniture")end
local function storeItem()error("Filter stored furniture")end
local function hidePanels()inventory.Visible=false;shop.Visible=false;career.Visible=false end
local function show(tab)inventory.Visible=tab=="Furniture";shop.Visible=tab=="Shop";career.Visible=tab=="Career";listKey=""end
'''
checks = r'''

local function syncRental()
 event.OnClientEvent:fire(state)
end
local function hidden(value)
 screen.Enabled=not value;enabledChanged:fire()
end
local function modalOpen(value)
 modal=value;modalChanged:fire()
end
local function profile(value)
 status=value;profileChanged:fire()
end
local function rental(remaining,returned)
 state.rental={price=300,minutes=120,grace=3600,remaining=remaining,returned=returned}
 syncRental()
end
local function shown(key)
 assert(rentalNotice.Visible and rentalNotice.Text==t(key),"Missing confirmed rental notice: "..key)
end
hidden(true)
rental(3590,false)
assert(not rentalNotice.Visible,"Grace notice consumed its display time while HUD was disabled")
now=20;modalOpen(true);hidden(false)
assert(not rentalNotice.Visible,"Grace notice covered a modal")
now=40;modalOpen(false);shown("rentNoticeGrace")
now=45;modalOpen(true);assert(not rentalNotice.Visible,"Opening modal did not immediately hide notice")
now=59;frame:fire();assert(not rentalNotice.Visible,"Hidden notice resumed on existing frame sync")
now=60;modalOpen(false);shown("rentNoticeGrace")
now=66.99;frame:fire();shown("rentNoticeGrace")
local sentAtBoundary=syncRequests
now=67;frame:fire();assert(not rentalNotice.Visible,"Actual frame callback left notice visible beyond 12 visible seconds between syncs")
assert(syncRequests==sentAtBoundary,"Notice expiration introduced an extra server sync")
syncRental();assert(not rentalNotice.Visible,"Same confirmed phase rearmed an elapsed notice")

-- A previously started notice also pauses on disabled HUD, not just modal.
rental(3601,false);rental(3500,false);shown("rentNoticeGrace")
now=70;hidden(true);assert(not rentalNotice.Visible,"Disabled HUD retained active notice")
now=100;hidden(false);shown("rentNoticeGrace")
now=108.99;render();shown("rentNoticeGrace")
now=109;render();assert(not rentalNotice.Visible,"Hidden screen consumed or restarted display budget")

-- New confirmed phase replaces a hidden pending one; stale state on readiness does not.
rental(3601,false);modalOpen(true);rental(3500,false);rental(0,true)
assert(not rentalNotice.Visible,"Returned notice covered an open modal")
now=120;modalOpen(false);shown("rentNoticeReturned")
now=123;profile("Saving");assert(not rentalNotice.Visible,"Saving profile exposed a stale rental notice")
local sentBeforeReady=syncRequests
now=155;profile("Ready");assert(not rentalNotice.Visible,"Ready status re-used an unconfirmed old rental snapshot")
assert(syncRequests==sentBeforeReady+1,"Ready recovery did not retain the existing sync request")
syncRental();shown("rentNoticeReturned")
now=163.99;render();shown("rentNoticeReturned")
now=164;render();assert(not rentalNotice.Visible,"Unready profile consumed or restarted returned-notice budget")
syncRental();assert(not rentalNotice.Visible,"Returned notice duplicated")

-- Unknown/partial observations must pause rather than reset or show old status.
rental(3601,false);rental(3590,false);shown("rentNoticeGrace")
now=167;state.available=false;syncRental()
assert(not rentalNotice.Visible,"Unavailable HomeState showed stale grace")
now=187;state.available=true;state.rental=nil;syncRental()
assert(not rentalNotice.Visible,"Missing rental snapshot showed a previous phase")
now=202;state.rental={remaining=0,grace=3600,returned=nil};syncRental()
assert(not rentalNotice.Visible,"Incomplete returned flag guessed an outcome")
state.rental={remaining=0/0,grace=3600,returned=false};syncRental()
assert(not rentalNotice.Visible,"Nonfinite rental observation guessed an outcome")
now=222;rental(3580,false);shown("rentNoticeGrace")
now=230.99;render();shown("rentNoticeGrace")
now=231;render();assert(not rentalNotice.Visible,"Unavailable or malformed data consumed/reset the display budget")

-- Renewing while a notice is blocked cancels it; a subsequent actual grace can show.
rental(3601,false);modalOpen(true);rental(3000,false);rental(7200,false)
now=260;modalOpen(false);assert(not rentalNotice.Visible,"Renewed lease showed obsolete queued grace")
rental(3599,false);shown("rentNoticeGrace")
now=262;purchase={requestId="existing",catalogId="floor-plant-v1",retryAt=270};render();assert(not rentalNotice.Visible,"Blocked home action left notice visible")
now=290;purchase=nil;render();shown("rentNoticeGrace")
now=299.99;render();shown("rentNoticeGrace")
now=300;render();assert(not rentalNotice.Visible,"Pending home action consumed/reset grace budget")
modalOpen(true);rental(0,true);rental(7200,false)
now=330;modalOpen(false);assert(not rentalNotice.Visible,"New lease showed obsolete returned notice")
for _,locale in {"ru","en"}do
 lang=locale;rental(3601,false);rental(3590,false);shown("rentNoticeGrace")
 rental(0,true);shown("rentNoticeReturned")
end
state.rental=nil;syncRental();assert(not rentalNotice.Visible,"Missing rental left notice visible")
now=350
career.Visible=true;render();assert(not careerBody.Visible and careerInfo.Text==t("offerWaiting"))
state.career={xp=105,level=2,toNext=95,reputation=1,paintingXP=50,assemblyXP=15,repairXP=45,transportXP=50,paint=1,assembly=1,door=3,parcel=1,move=2,nook=true}
state.career.lastDistrict={id="parcel:1",kind="Courier",dollars=45,xp=10,next="Moving"}
render()
assert(not workToast.Visible and receiptLabel.Visible and receiptLabel.Text:find("+$45",1,true),"Rejoin replayed the toast or lost the receipt")
assert(nextWork.Active and nextWork.Text==t("careerGoMoving") and careerBody.CanvasSize.Y.Offset==764)
assert(careerBody:FindFirstChild("GarageGoal"),"Career has no optional garage investment goal")

local garageRow=careerBody:FindFirstChild("GarageGoal")
assert(not garageRow.Visible and not garageRow.Active and not garageRow.Selectable and not garageRow.fire,"Missing ownership field showed a goal or created an action")
local c=state.career
local oldReceipt=c.lastDistrict
local function marker(kind,attrs)
 local object={kind=kind,attrs=attrs or {},children={}}
 function object:IsA(class)return self.kind==class or (class=="BasePart" and (self.kind=="Part" or self.kind=="VehicleSeat"))end
 function object:FindFirstChild(name)return self.children[name]end
 function object:GetAttribute(key)return self.attrs[key]end
 return object
end
local garage=marker("Folder")
local moveSite=marker("Folder");local moveDepot=marker("Part")
moveDepot.children.Plate=marker("Part");moveSite.children.Pickup=moveDepot
local sale=marker("Part");local plate=marker("Part")
local offer=marker("ProximityPrompt",{Owner=1,ActionKey="garageBuy",CaptionKey="garagePrice",Number=503})
plate.children.TransportAction=offer;sale.children.Plate=plate;garage.children.Sale=sale
local van=marker("Model",{Kind="Compact"});local driver=marker("VehicleSeat",{CourierOwner=1})
van.children.Driver=driver
local beforeGarageSync=syncRequests
local function garageSync()event.OnClientEvent:fire(state)end
local function noGarage(message)
 garageSync();assert(not garageRow.Visible,message)
end
local function garageLayout(withReceipt)
 local offset=if withReceipt then 108 else 0
 assert(garageRow.Visible and garageRow.Position.Y.Offset==488+offset,"Garage cue overlapped transport/receipt controls")
 assert(projectRecord.Position.Y.Offset==582+offset and finishRecord.Position.Y.Offset==682+offset
  and careerActions.Renovation.Position.Y.Offset==630+offset
  and careerActions.Courier.Position.Y.Offset==434+offset and careerActions.Moving.Size.Y.Offset==44,
  "Garage cue shifted prior controls or clipped later career stages")
 assert(garageRow.Size.Y.Offset==84 and careerBody.CanvasSize.Y.Offset==750+offset,"Garage cue was not included in scrollable bounds")
 assert(not garageRow.Active and not garageRow.Selectable and not garageRow.fire,"Garage cue became a purchase or route button")
end
roomChildren.PersonalGarage=garage;roomChildren.Moving=moveSite
c.ownsCompact=false;c.move=0;noGarage("Before first move claimed a garage goal")
c.move=1;roomChildren.PersonalGarage=nil;noGarage("Missing sale scene invented a goal")
roomChildren.PersonalGarage=garage
moveDepot.children.Plate=nil;noGarage("Missing MOVE reference marker advertised a location")
moveDepot.children.Plate=marker("Part")
for _,locale in {"en","ru"} do
 lang=locale;state.dollars=70;garageSync();garageLayout(true)
 assert(garageRow.Text==string.format(t("garagePrice"),503).."\n"..string.format(t("careerGarageNeed"),433).."\n"..t("careerGarageLocation"),
   "Garage shortfall/price/location did not come from confirmed wallet and actual quote: "..garageRow.Text)
 state.dollars=503;garageSync()
 assert(garageRow.Text==string.format(t("garagePrice"),503).."\n"..t("careerGarageAffordable").."\n"..t("careerGarageLocation"),
   "Exact affordability boundary incorrectly required another dollar")
 state.dollars=700;garageSync();assert(garageRow.Text:find(t("careerGarageAffordable"),1,true),"Enough funds were shown as shortfall")
 assert(t("careerGarageLocation")~="careerGarageLocation" and t("careerGarageNeed")~="careerGarageNeed","Garage cue missing translation")
end
c.lastDistrict=nil;garageSync();garageLayout(false)
c.lastDistrict=oldReceipt;garageSync();garageLayout(true)
for _,bad in {0,-1,1.5,math.huge,0/0,"503"} do
 offer.attrs.Number=bad;noGarage("Invalid marker quote remained visible")
end
offer.attrs.Number=nil;noGarage("Partial quote invented a price");offer.attrs.Number=503
offer.attrs.Owner=9;noGarage("Foreign garage offer was exposed");offer.attrs.Owner=1
offer.attrs.ActionKey="garageRecall";noGarage("Wrong garage action showed a sale");offer.attrs.ActionKey="garageBuy"
offer.attrs.CaptionKey="garageOwn";noGarage("Wrong garage caption showed a sale");offer.attrs.CaptionKey="garagePrice"
sale.children.Plate=nil;noGarage("Missing plate showed a sale");sale.children.Plate=plate
c.ownsCompact=nil;noGarage("Old Career DTO without owned flag exposed a goal")
c.ownsCompact="false";noGarage("Malformed owned flag exposed a goal");c.ownsCompact=false
-- Other established HomeState fields require a numeric wallet, so probe the new
-- resolver itself for malformed values rather than claiming the whole UI decodes them.
for _,bad in {-1,1.5,math.huge,0/0,"700"}do state.dollars=bad;assert(garageGoal(state)==nil,"Invalid wallet showed affordability") end
state.dollars=nil;assert(garageGoal(state)==nil,"Unavailable wallet showed affordability");state.dollars=700
roomOwner=9;noGarage("Foreign home exposed garage");roomOwner=1
roomAttrs.CompactVanReady=true;noGarage("Partial ready flag was mistaken for a sale")
garage.children.CompactVan=van;noGarage("Old unowned snapshot plus owned model showed stale sale")
roomAttrs.CompactVanReady=nil;noGarage("Partially replicated owned model showed stale sale")
c.ownsCompact=true;noGarage("Owned DTO still had stale sale marker")
garage.children.Sale=nil;noGarage("Owned DTO without ready flag claimed the van")
roomAttrs.CompactVanReady=true;garage.children.CompactVan=nil;noGarage("Ready flag without a real owned model")
garage.children.CompactVan=van;driver.attrs.CourierOwner=9;noGarage("Foreign driver claimed an owned van")
driver.attrs.CourierOwner=1;van.attrs.Kind="Van";noGarage("Wrong vehicle classified as owned compact");van.attrs.Kind="Compact"
van.children.Driver=nil;noGarage("Missing driver claimed ownership");van.children.Driver=driver
for _,locale in {"en","ru"}do
 lang=locale;garageSync();garageLayout(true)
 assert(garageRow.Text==t("careerGarageOwned").."\n"..t("careerGarageBenefit"),"Owned cue claimed sale or unrestricted van availability")
end
state.available=false;noGarage("Unavailable snapshot retained owned cue")
state.available=true;garageSync();garageLayout(true)
profile("Saving");assert(not garageRow.Visible,"Profile Saving left stale garage cue visible")
profile("Ready");render();assert(not garageRow.Visible,"Ready status re-used an unconfirmed wallet/owned snapshot")
garageSync();garageLayout(true)
purchase={requestId="existing-garage-guard",catalogId="floor-plant-v1",retryAt=now+8}
render();assert(not garageRow.Visible,"Pending purchase showed unconfirmed affordability")
purchase=nil;render();garageLayout(true)
assert(syncRequests==beforeGarageSync+1 and routeTarget==nil and exclusives==0,"Passive garage cue added a route/command or bypassed existing profile sync")
roomChildren.PersonalGarage=nil;roomChildren.Moving=nil;roomAttrs.CompactVanReady=nil;c.ownsCompact=nil;c.move=2;state.dollars=70
c.lastDistrict=oldReceipt;garageSync()
assert(not garageRow.Visible and projectRecord.Position.Y.Offset==596 and careerBody.CanvasSize.Y.Offset==764,
 "Hiding optional garage cue left a blank row or offset")
seenCareer,toastUntil,lastWorkId=true,0,oldReceipt.id
lang="en"

modal=true;state.career.lastDistrict={id="door:1",kind="Repair",dollars=65,xp=15,next="Lamp"}
render()
assert(not workToast.Visible,"New payout toast covered a modal")
modal=false;now=now+1;render()
assert(workToast.Visible and workToast.Text:find("+$65",1,true) and not nextWork.Active,"Confirmed payout lost or opened an absent station")
now=now+12;render();assert(not workToast.Visible,"A repeated receipt restarted the toast")
state.career.lastDistrict=nil;render()
assert(not receiptLabel.Visible and not nextWork.Active and careerBody.CanvasSize.Y.Offset==656)
for _,locale in {"ru","en"} do lang=locale;render()
 for _,n in {0,2,3} do
  state.career.assemblyKinds=n;render()
  local detail=if n==3 then t("careerPressEarned") else string.format(t("careerPressGoal"),n)
  assert(assemblyRecord.Text==string.format(t("careerAssembly"),15,1)..string.char(10)..detail)
 end
 assert(careerBody.Visible and careerInfo.Text==string.format(t("careerLevel"),2,105,95,1))
 assert(paintRecord.Text==string.format(t("careerPaint"),1,50) and repairRecord.Text==string.format(t("careerRepair"),45,3))
 assert(transportRecord.Text==string.format(t("careerTransport"),50,1,2) and projectRecord.Text==t("careerNookDone") and finishRecord.Text==t("careerFinishEarned"))
end
state.onboarding="BUY";render()
assert(careerActions.Painting.Active and not careerActions.Workshop.Active,"District jobs opened during training")
careerActions.Workshop.fire();assert(routeTarget==nil)
state.onboarding="DONE";state.career.door=0;state.career.move=0;render()
assert(not careerActions.Lamp.Active and repairRecord.Text:find(t("lampUnlock"),1,true))
assert(transportRecord.Text:find(t("careerTryMoving"),1,true) and careerActions.Moving.Active)
state.career.door=1;state.career.lamps=2;state.career.repairXP=59;lampReady=true;projectStage="Painting";render()
assert(repairRecord.Text==string.format(t("careerRepairAndLamp"),59,1,2))
assert(careerActions.Lamp.Active and not careerActions.Renovation.Active and careerActions.Courier.Active)
storing={};careerActions.Lamp.fire();storing=nil;assert(career.Visible and routeTarget==nil)
roomOwner=9;careerActions.Lamp.fire();assert(career.Visible and routeTarget==nil,"Foreign station started a route");roomOwner=1
careerActions.Lamp.fire()
assert(not career.Visible and routeTarget=="Lamp" and workshopGoal.kind=="Lamp" and exclusives==1)
state.career.lastDistrict={id="door:4",kind="Repair",dollars=65,xp=15,next="Lamp"};render()
workToast.fire()
assert(career.Visible and not workToast.Visible and careerBody.CanvasPosition==Vector2.zero)
roomOwner=9;nextWork.fire();assert(career.Visible and exclusives==1)
roomOwner=1;render();nextWork.fire();assert(not career.Visible and routeTarget=="Lamp" and exclusives==2)
careerActions.Moving.fire();assert(routeTarget=="Lamp","Hidden action replaced route")
career.Visible=true;render();screen.Enabled=false;careerActions.Painting.fire()
assert(opens==0 and routeTarget=="Lamp")
screen.Enabled=true;careerActions.Painting.fire()
assert(opens==1 and routeTarget==nil and not career.Visible)
career.Visible=true;render()
status="Saving";render();assert(not careerBody.Visible,"Unconfirmed career visible");status="Ready";career.Visible=false;inventory.Visible=true
assert(not inventoryTitle.Visible and inventoryInfo.Position.Y.Offset==52 and inventoryInfo.Size.Y.Offset==54)
for _,b in filterButtons do
 for _,width in {320,374,666,1161}do
  local pixels=(math.min(600,width-24)-16)*b.Size.X.Scale+b.Size.X.Offset
  assert(pixels>=44 and filters.Size.Y.Offset==44,"Small inventory filter")
 end
end
render()
assert(filterButtons.All.Text=="✓ 3 · All"and filterButtons.Stored.Text=="2 · Stored"and filterButtons.Placed.Text=="1 · In room")
assert(inventoryBody.children.plant1 and inventoryBody.children.plant2 and inventoryBody.children.lamp)
local styled=inventoryBody.children.plant2
assert(styled.previewId=="floor-plant-lagoon-v1" and styled.children.Name.Text:find("Lagoon",1,true),"Inventory lost the owned finish")
inventoryBody.CanvasPosition=Vector2.new(0,100)
local before=rows;render();assert(rows==before and inventoryBody.CanvasPosition.Y==100,"Ordinary sync rebuilt/reset the list")
filterButtons.Stored.fire()
assert(inventoryFilter=="Stored"and inventoryBody.CanvasPosition.Y==0)
assert(inventoryBody.children.plant1 and inventoryBody.children.lamp and not inventoryBody.children.plant2)
assert(inventoryBody.CanvasSize.Y.Offset==216,"Canvas counted filtered-out items")
filterButtons.Placed.fire()
assert(inventoryBody.children.plant2 and not inventoryBody.children.plant1)
state.items[2].placed=nil;state.revision+=1;render()
assert(inventoryBody.children.Empty.Text==t("emptyInventoryPlaced")and inventoryBody.CanvasSize.Y.Offset==90)
lang="ru";render();assert(filterButtons.All.Text=="3 · Всё"and filterButtons.Placed.Text=="✓ 0 · В комнате")
focus={tab="Furniture",id="lamp"};render()
assert(inventoryFilter=="All"and focus==nil and inventoryBody.CanvasPosition.Y==216,"Plan target remained hidden by a section")
filterButtons.Stored.fire();inventoryBody.CanvasPosition=Vector2.new(0,50)
for _,blocked in {"purchase","store","build","profile","unavailable","hidden"}do
 purchase=if blocked=="purchase"then {}else nil
 storing=if blocked=="store"then {requestId="store1",itemId="plant1",retryAt=8}else nil
 builder.isActive=function()return blocked=="build"end
 status=if blocked=="profile"then "Error"else "Ready"
 state.available=blocked~="unavailable";inventory.Visible=blocked~="hidden"
 filterButtons.Placed.fire();assert(inventoryFilter=="Stored","Blocked callback changed section: "..blocked)
end
purchase=nil;storing={requestId="store1",itemId="plant1",retryAt=8};builder.isActive=function()return false end
status="Ready";state.available=true;inventory.Visible=true
render();assert(inventoryFilter=="All"and not filterButtons.Stored.Active,"Pending store was hidden")
local intent=storing;now=8;render();filterButtons.Placed.fire()
assert(storing==intent and storing.requestId=="store1"and inventoryFilter=="All","Filter replaced retry intent")
storing=nil;state.available=false;state.items={};render()
assert(filterButtons.All.Text=="✓ — · Всё"and not filterButtons.All.Active and inventoryBody.children.Empty.Text==t("offerWaiting"),"Unavailable shown as confirmed empty inventory")
state.available=true;state.items={{id="newplant",catalogId="floor-plant-v1",purchaseOperationId="newbuy"}}
inventoryFilter="Placed";purchasedItem="newplant";shopBack.fire()
assert(inventory.Visible and inventoryFilter=="All"and inventoryBody.children.newplant and purchasedItem==nil,"Purchase opened a filter hiding new furniture")
assert(state.dollars==70 and state.revision==2,"Filters mutated money or housing")
print("PASS InventoryUI: actual tabs/render/callbacks, counts, empty/unknown, focus, scroll and pending intent")
'''
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools") as script:
    script.write(header + catalog + notice_state + notice + helper + construction + render + callbacks + back + events + scheduler + checks)
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)

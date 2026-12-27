#!/usr/bin/env python3
"""Execute actual inventory construction, render, filters and purchase navigation."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/client/HomeController.luau").read_text()
a = source.index("\tlocal careerActions:")
construction = source[a:source.index("\n\tlocal returnButton", a)]
a = source.index("\tlocal function ownedRoom(")
helper = source[source.index('\tlocal function homeObjective('):source.index('\tlocal function thumbnail(')]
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
local screen={Enabled=true,SetAttribute=function(self,key,value)self[key]=value end,GetAttribute=function()return modal end}
local rentalNotice={};local rentalPhase="";local noticeUntil=0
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
local function text(parent,name)
 local n=node(name);parent.children[name]=n;return n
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
local paintRecord,assemblyRecord,repairRecord,transportRecord,projectRecord,finishRecord={},{},{},{},{},{}
local returnButton,routeButton,homePanel=node("return"),node("route"),node("home")
local lang,status="en","Ready"
local player={UserId=1,GetAttribute=function()return status end}
local roomOwner, lampReady, projectStage=1,false,"Offer"
local room={GetAttribute=function()return roomOwner end,FindFirstChild=function()return nil end}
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
local builder={render=function()end,isActive=function()return false end}
local planner={render=function()end}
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
state.rental={price=300,minutes=120,grace=3600,remaining=3590}
modal=true;render();assert(not rentalNotice.Visible)
now=20;modal=false;render();assert(rentalNotice.Visible and rentalNotice.Text==t("rentNoticeGrace"))
now=35;render();assert(not rentalNotice.Visible)
state.rental={price=300,minutes=120,grace=3600,remaining=0,returned=true}
render();assert(rentalNotice.Visible and rentalNotice.Text==t("rentNoticeReturned"))
state.rental=nil;now=48
career.Visible=true;render();assert(not careerBody.Visible and careerInfo.Text==t("offerWaiting"))
state.career={xp=105,level=2,toNext=95,reputation=1,paintingXP=50,assemblyXP=15,repairXP=45,transportXP=50,paint=1,assembly=1,door=3,parcel=1,move=2,nook=true}
state.career.lastDistrict={id="parcel:1",kind="Courier",dollars=45,xp=10,next="Moving"}
render()
assert(not workToast.Visible and receiptLabel.Visible and receiptLabel.Text:find("+$45",1,true),"Rejoin replayed the toast or lost the receipt")
assert(nextWork.Active and nextWork.Text==t("careerGoMoving") and careerBody.CanvasSize.Y.Offset==764)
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
    script.write(header + catalog + helper + construction + render + callbacks + back + checks)
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)

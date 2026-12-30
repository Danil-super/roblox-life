#!/usr/bin/env python3
"""AT-24 actual Directory -> Main adapter -> Home route resolver -> Map renderer.
Runs actual client route callbacks and map projection in Luau CLI with simulated Roblox UI/replication.
"""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
def read(path):
    return (root/path).read_text(encoding="utf-8")
sites=read("src/client/DistrictSites.luau").split("\nreturn Sites")[0]
district=read("src/client/DistrictJobsController.luau")
district=district[district.index("local District ="):district.rindex("\nreturn District")]
home=read("src/client/HomeController.luau")
job=read("src/client/JobController.luau")
main=read("src/client/Main.client.luau")
map_=read("src/client/MapController.luau")
existing=read("tests/DistrictJobsUI.test.py")
def section(s,start,end,offset=0):
    i=s.index(start,offset)
    return s[i:s.index(end,i)]
def raw(s,variable):
    i=s.index(variable+' = """')+len(variable+' = """')
    return s[i:s.index('"""',i)]
# Deliberately use the existing Directory fixture's real widget boundary,
# but replace vector and position emulation so map/route targets are distinguishable.
ui_header=raw(existing,"fixture")
ui_header=ui_header.replace('local Vector3={new=function(x,y,z)return {X=x,Y=y,Z=z} end}',r'''
local V={}
local vm={__index=function(v,k)
 if k=="Magnitude" then return math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z) end
end}
vm.__sub=function(a,b)return setmetatable({X=a.X-b.X,Y=a.Y-b.Y,Z=a.Z-b.Z},vm) end
vm.__add=function(a,b)return setmetatable({X=a.X+b.X,Y=a.Y+b.Y,Z=a.Z+b.Z},vm) end
function V.new(x,y,z)return setmetatable({X=x,Y=y,Z=z},vm) end
local Vector3=V
''')
assert "local V={}" in ui_header
geometry=r'''
local Goals=require("../src/shared/NavigationGoal")
local Math=require("../src/shared/MapMath")
local homes=child(workspace,"Folder","Homes")
local room=child(homes,"Model","Home_1");room.attrs.OwnerUserId=1
local courier=child(room,"Folder","Courier")
local function positioned(node,x,y,z)
 node.Position=Vector3.new(x,y,z)
 node.CFrame={PointToWorldSpace=function(_,offset)return node.Position+offset end}
 return node
end
local bench=child(room,"Model","StoolBench");bench.attrs.Step=0
local desk=positioned(child(room,"BasePart","Desk"),6,3,-4)
local pickup=positioned(child(child(courier,"Part","Pickup"),"BasePart","Plate"),10,3,20)
local bike=child(courier,"Model","CargoBike")
local rack=positioned(child(bike,"BasePart","Rack"),12,3,29)
local saddle=positioned(child(bike,"VehicleSeat","Saddle"),12,3,31)
local near=positioned(child(child(courier,"Model","Recipient"),"BasePart","Plate"),40,3,33)
local far=positioned(child(child(courier,"Model","AcrossRecipient"),"BasePart","Plate"),40,3,63)
near.attrs.RecipientAddress=104;far.attrs.RecipientAddress=304
local jobs=Instance.new("Frame");local heading=child(jobs,"TextLabel","Heading")
local rates=Instance.new("RemoteEvent");local stateEvent=rates
local EconomyConfig=Config
'''
server=read("src/server/JobService.luau")
rates=section(server,"\tlocal minPay, maxPay","\n\tlocal contexts:")
context=r'''
local player=Instance.new("Player");player.UserId=1
player.attrs.OnboardingStep="DONE";player.attrs.ProfileStatus="Ready"
local rootPart=positioned(Instance.new("BasePart"),0,3,0)
player.Character={FindFirstChild=function(_,name)return if name=="HumanoidRootPart" then rootPart else nil end}
local lang="en";local function t(k)return Strings.text(lang,k) end
local attrs={};local screen={SetAttribute=function(_,k,v)attrs[k]=v end}
local homePanel={Visible=true}
local jobsState={available=true}
local homeState={available=true,onboarding="DONE",homeName="Home_1",nearHome=false,nearShop=false,dollars=70}
local mode={purchase=false,storing=false,building=false}
local commandCount,exclusiveCount=0,0
local function noRemote(...)commandCount+=1;error("Route dispatched a gameplay command")end
local districtCommand={FireServer=noRemote}
local function clear()end
local builder={isActive=function()return mode.building end,stop=clear}
local function hidePanelsHome()end
local displayMap={hide=clear}
local results={Visible=false};local interaction={hide=clear};local guide={hide=clear}
local map=displayMap;local abandon=nil
'''
# The actual JobController's hidePanels is the exclusive callback installed by Main.
hide_jobs=section(job,"\tlocal function hidePanels(): ()","\n\tlocal function returnPhone()")
home_prelude=r'''
local jobHide=hidePanels
local function exclusive()
 exclusiveCount+=1;jobHide()
 -- Model Roblox property event delivery for the simulated Frame.
 if jobs.changed then jobs.changed() end
end
local function fakeHousing()
 local state=homeState
 local purchase,storing=nil,nil
 local routeTarget,workshopStep,workshopGoal=nil,nil,nil
 local hidePanels=hidePanelsHome
 local function show(tab)error("Unexpected non-district tab "..tab)end
'''
planblocked=section(home,"\tlocal function planBlocked(): boolean","\n\t-- Only a newly confirmed HomeState")
resolver=section(home,"\tlocal function ownedRoom(","\n\tlocal function render()")
render_prefix=section(home,"\tlocal function render(): ()","\n\t\tlocal cue =")
travel=section(home,"\t\ttravel = function(): Goals.Goal?","\n\t\trender = render,")
route_ack=section(home,"\t\trouteDistrict = function(kind: string): boolean","\n\t\tshow = function(tab: string):")
show=section(home,"\t\tshow = function(tab: string):","\n\t\thide = function():",home.index("\treturn {\n\t\tobjective ="))
home_tail=r'''
 local function setHome(s,blocked)
  state=s;purchase=if blocked=="purchase" then {requestId="untouched"} else nil
  storing=if blocked=="storing" then {requestId="untouched"} else nil
  mode.building=blocked=="building"
  render()
 end
 local api={
'''+travel+route_ack+show+r'''
  setHome=setHome,render=render,pending=function()return purchase,storing,mode.building end,
 }
 return api
end
local housing=fakeHousing()
'''
# Make Main's dedicated acknowledged route adapter and JobController readiness real.
main_route=section(main,'routeDistrict = function(kind: string): boolean','\nhideHousing = function(): ()')
job_ctor=section(job,"\tlocal renderDistrict = require(\"./DistrictJobsController\").start(","\n\tlocal painter =")
job_ctor=job_ctor.replace('require("./DistrictJobsController").start(','District.start(',1)
main_job=main.index("local jobs = JobController.start")
main_call=main.index("return routeDistrict(kind)",main_job)
main_begin=main.rindex("function(kind: string): boolean",main_job,main_call)
main_end=main.index("\nend)",main_call)+len("\nend")
main_wrapper=main[main_begin:main_end]
job_callbacks=r'''
local routeDistrict
''' + main_route + r'''
local function makeJobDirectory(routeDistrict)
 local state=jobsState
 local function acceptancePending()return false end
 local abandon=nil
''' + job_ctor + r'''
 return renderDistrict
end
local actualRender=makeJobDirectory(''' + main_wrapper + r''')
local page=jobs:FindFirstChild("DistrictPage")
local list=page:FindFirstChild("List")
local open=jobs:FindFirstChild("District")
local details=assert(page:FindFirstChild("OfferDetails"))
local detailRoute=details:FindFirstChild("Route")
local detailBody=details:FindFirstChild("Body")
local detailBack=details:FindFirstChild("Back")
local card=list:FindFirstChild("Courier")
'''
map_draw=section(map_,"\tlocal function draw(): ()","\n\tlocal function resize")
map_fixture=r'''
local function drawActualMap(goal)
 local state,home,root=goal,Vector3.new(0,0,0),rootPart
 local Players={LocalPlayer=player}
 local width,height=400,150
 local routePoints={};local routeIndex=1
 local house={BackgroundColor3="blue"};local playerDot={BackgroundColor3="gold"}
 local outline,homeLegendOutline={},{}
 local target,road={},{}
 local lines={};for i=1,128 do lines[i]={}end
 local follow,heading,back={},{},{}
 local youLabel,homeLabel,clientLabel={},{},{}
 local clientIcon,hint={},{}
'''+map_draw+r'''
 draw()
 local pos=target.Position
 return {marker=target.Visible,follow=follow.Active,position=pos,label=clientLabel.Text,hint=hint.Text}
end
local function assertDestination(x,y,z,area,addr)
 local goal=assert(housing.travel(),"No actual Home route was installed")
 assert(goal.kind=="Courier" and goal.available and goal.destination[1]==x and goal.destination[2]==y and goal.destination[3]==z,
  "Home resolver selected the wrong destination")
 assert(goal.areaKey==area and goal.address==addr,"Unexpected navigation area/address")
 assert(attrs.TravelState=="Courier:true:false","TravelState disagrees with active route")
 local actual=drawActualMap(goal)
 assert(actual.marker and actual.follow,"Map renderer did not publish actual destination")
 local bounds=Math.include(Math.bounds(0,0,x,z),rootPart.Position.X,rootPart.Position.Z)
 local tx,ty=Math.pixel(x,z,bounds,400,150)
 assert(actual.position.X==tx and actual.position.Y==ty,"Map coordinates disagree with Home route")
 return actual
end
local function publishOffer()
 local c=courier.attrs
 c.Phase="Offer";c.RouteStage="Offer";c.OfferPay=65;c.Address=304;c.AcrossStreet=true
 c.SortRequired=true;c.Fragile=true;c.OwnRideEligible=false;c.OfferPreviewKey="offer:across:304"
 c.OfferPreview=OfferPreview.encodeRoute({kind="Courier",phase=c.Phase,stage=c.RouteStage,key=c.OfferPreviewKey,
  address=c.Address,quote=c.OfferPay,across=c.AcrossStreet,sorted=c.SortRequired,fragile=c.Fragile,own=false})
 c.CancelToken=nil
end
local function showOffer()
 publishOffer()
 jobs.Visible=true;actualRender();if not page.Visible then open.click()end
 assert(page.Visible and list.Visible and card.Active,"Coherent courier offer unavailable")
 GuiService.SelectedObject=card;card.click();assert(details.Visible and not list.Visible,"Expected actual Details screen")
 local found=false
 for _,row in details:FindFirstChild("Body"):GetChildren() do if row.Visible and row.Text:find("№304",1,true) then found=true end end
 assert(found,"Preview did not display far recipient's correct address")
end
local function reset()
 housing.stopRoute()
 jobs.Visible=true
 if jobs.changed then jobs.changed() end
 housing.setHome(homeState)
 if details.Visible then details:FindFirstChild("Back").click()end
 if page.Visible then page:FindFirstChild("Back").click()end
 actualRender()
end
for _,locale in {"en","ru"} do
 lang=locale;reset();showOffer()
 local before=exclusiveCount
 assert(housing.travel()==nil,"Opening Details chose a route")
 local offerRaw=courier.attrs.OfferPreview
 detailRoute.click();detailRoute.click()
 assert(exclusiveCount==before+1 and not jobs.Visible and not details.Visible,"Positive click did not hand off exactly once")
 local pickupMap=assertDestination(10,3,22,"districtCourier",nil)
 assert(courier.attrs.Phase=="Offer" and courier.attrs.RouteStage=="Offer" and courier.attrs.OfferPreview==offerRaw and homeState.dollars==70 and commandCount==0,
  "Route accepted or changed wallet/offer")
 print("PASS "..locale..": prospective far address #304 routes to real pickup (10,3,22), actual map marker, no acceptance/pay")
 courier.attrs.Phase="Loaded";courier.attrs.RouteStage="Mount";courier.attrs.OfferPreview=nil;courier.attrs.OfferPreviewKey=nil
 housing.render();assertDestination(12,3,33,"cargoBike",nil)
 courier.attrs.RouteStage="Ride";courier.attrs.AcrossStreet=nil
 housing.render()
 assert(housing.travel()==nil and attrs.TravelState=="" and not drawActualMap(nil).marker,
  "Missing replicated destination silently routed to near post")
 -- Restore coherent observed loaded stage. The previous missing-target route was retired;
 -- require an explicit actual card click again, not a direct Home-route assignment.
 courier.attrs.AcrossStreet=true
 jobs.Visible=true;actualRender();open.click();assert(card.Active);card.click()
 local farMap=assertDestination(40,3,57,"parcelRecipient",304)
 assert(farMap.position.X~=pickupMap.position.X or farMap.position.Y~=pickupMap.position.Y)
 assert(courier.attrs.Phase=="Loaded" and homeState.dollars==70 and commandCount==0)
 print("PASS "..locale..": mount route resolved; unknown across flag hides route/marker; coherent true resumes actual far recipient (40,3,57)")
end
'''
negative=r'''
-- Independent Jobs and Home replication may disagree. Never erase a coherent
-- quote on rejection, auto-retry, or remove/mutate a pending Home operation.
for _,locale in {"en","ru"} do
 lang=locale
 local retryText=if locale=="en" then "No route\nRetry" else "Нет маршрута\nПовторить"
 assert(t("offerRouteRetry")==retryText,"Missing explicit localized feedback")
 for _,reason in {"missingHome","unavailableHome","foreignHome","purchase","storing","building"} do
  reset();showOffer()
  local s=if reason=="missingHome" then nil elseif reason=="unavailableHome" or reason=="foreignHome" then table.clone(homeState) else homeState
  if reason=="unavailableHome" then s.available=false elseif reason=="foreignHome" then s.homeName="Home_999" end
  housing.setHome(s,reason)
  local savedScroll={Y=49};detailBody.CanvasPosition=savedScroll
  local buy,store,building=housing.pending()
  actualRender()
  assert(details.Visible and detailRoute.Active and GuiService.SelectedObject==detailRoute,"Ready Jobs preview disappeared before route click")
  local before=exclusiveCount
  detailRoute.click()
  local buyAfter,storeAfter,buildAfter=housing.pending()
  assert(buy==buyAfter and store==storeAfter and building==buildAfter,"Route lost a Home pending operation")
  assert(housing.travel()==nil and not drawActualMap(nil).marker and attrs.TravelState=="" and exclusiveCount==before and commandCount==0 and homeState.dollars==70,
   "Blocked Home should not bypass readiness or charge")
  assert(details.Visible and page.Visible and jobs.Visible and not list.Visible and detailRoute.Active and detailBack.Active,
   "AT-24 failed route silently consumed a valid offer: "..locale.." "..reason)
  assert(detailRoute.Text==retryText and detailRoute.TextSize==14 and detailRoute.Size.Y==44 and detailBack.Size.Y==44,
   "Retry did not display localized recoverable feedback with 44 px controls")
  assert(detailBody.CanvasPosition==savedScroll and GuiService.SelectedObject==detailRoute,"Failure reset scroll or gamepad focus")
  detailRoute.click() -- A second explicit attempt may fail; no remote or progress.
  actualRender();actualRender()
  assert(details.Visible and detailRoute.Text==retryText and exclusiveCount==before and detailBody.CanvasPosition==savedScroll,"Periodic render erased retry or auto-routed")
  housing.setHome(homeState)
  actualRender()
  assert(details.Visible and not housing.travel() and attrs.TravelState=="" and exclusiveCount==before,"Home recovery must not auto-retry or close the offer")
  detailRoute.click();detailRoute.click()
  assert(not details.Visible and exclusiveCount==before+1,"Recovered retry did not hand off exactly once")
  assertDestination(10,3,22,"districtCourier",nil)
  print("PASS "..locale.." "..reason..": retained quote, localized Retry, pending/scroll/focus intact, explicit one-shot recovery")
 end
 -- If the quoted offer changed while the player waited, retain existing stale guard.
 reset();showOffer();housing.setHome(nil);detailRoute.click()
 assert(details.Visible and detailRoute.Text==retryText)
 courier.attrs.OfferPreviewKey="new-offer";housing.setHome(homeState)
 local before=exclusiveCount;detailRoute.click()
 assert(not details.Visible and housing.travel()==nil and exclusiveCount==before,"Stale retry routed a replacement quote")
 -- Back clears retry latch; an ordinary newly opened quote has ordinary Route.
 reset();showOffer();assert(detailRoute.Text==t("districtDirections"))
 housing.setHome(nil);detailRoute.click();assert(detailRoute.Text==retryText)
 detailBack.click();assert(not details.Visible and list.Visible and GuiService.SelectedObject==card,"Back lost original focus")
 housing.setHome(homeState);card.click();assert(detailRoute.Text==t("districtDirections"),"Old retry leaked into reopened quote")
 detailBack.click()
end
-- Generic legacy Home.show still selects a workshop. A blocked directory handoff
-- must not clobber that installed route (or the pending Home operation).
reset();housing.show("Workshop")
local previous=assert(housing.travel());assert(previous.kind=="Workshop" and attrs.TravelState=="Workshop:true:false")
assert(not housing.routeDistrict("Unknown") and housing.travel()==previous)
showOffer();housing.setHome(homeState,"purchase");previous=assert(housing.travel())
local pending=housing.pending();local before=exclusiveCount;detailRoute.click()
assert(details.Visible and housing.travel()==previous and housing.pending()==pending and attrs.TravelState=="Workshop:true:false" and exclusiveCount==before,
 "Rejected directory intent replaced legacy route or Home operation")
-- A fixture-level replica read race: station exists during the availability gate,
-- not during actual resolution. A failed ack never hides UI or replaces old goal.
housing.setHome(homeState);previous=assert(housing.travel())
local group=pickup.Parent;local originalFind=group.FindFirstChild;local reads=0
function group:FindFirstChild(n)
 if n=="Plate" then reads+=1;if reads>1 then return nil end end
 return originalFind(self,n)
end
assert(not housing.routeDistrict("Courier") and housing.travel()==previous and attrs.TravelState=="Workshop:true:false" and exclusiveCount==before,
 "Availability alone acknowledged an unresolved destination or discarded prior route")
group.FindFirstChild=originalFind
assert(housing.routeDistrict("Courier") and exclusiveCount==before+1,"Restored destination did not acknowledge a real route")
assertDestination(10,3,22,"districtCourier",nil)
assert(commandCount==0 and homeState.dollars==70,"Route handed off to a mutating action")
print("PASS AT-24: exact route acknowledgments, all 12 blocked Home cases, stale/Back/focus, previous route and resolver race")
'''
assembled=ui_header+"\n"+sites+"\n"+district+"\n"+geometry+rates+context+hide_jobs+home_prelude+planblocked+resolver+render_prefix+"\nend\n"+home_tail+job_callbacks+map_fixture+negative
with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".luau", dir=root / ".tools") as script:
    script.write(assembled);script.flush()
    subprocess.run([str(root / ".tools/bin/luau"), script.name], cwd=root, check=True)

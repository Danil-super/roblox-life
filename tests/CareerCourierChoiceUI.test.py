#!/usr/bin/env python3
"""Exercise the actual receipt layout and routes after first delivery or assembly."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/client/HomeController.luau").read_text(encoding="utf-8")

def section(first: str, end: str) -> str:
    start = source.index(first)
    return source[start:source.index(end, start)]

factory = section("\tlocal function button(", "\tlocal workToast")
init = section("\tlocal garageSnapshot:", "\tinventoryTitle.Visible")
gates = section("\tlocal function ownedRoom(", "\tlocal function updateWorkshop(")
layout = section("\t\t\tcareerTitle.Text, careerBack.Text", "\n\t\t\tif record then\n\t\t\t\tcareerInfo")
buttons = section("\tnextWork.Activated:Connect(", "\tplanner = RoomPlanner.start")
fixture = r'''
local Strings = require("../src/shared/Strings")
local language = "en"
local function t(key) return Strings.text(language, key) end
local function rect(xs, x, ys, y) return { X={Scale=xs,Offset=x}, Y={Scale=ys,Offset=y} } end
local UDim2 = { new=rect, fromOffset=function(x,y) return rect(0,x,0,y) end }
local Instance = { new=function()
    local b = {SelectionOrder=0}
    b.Activated = { Connect=function(_,fn) b.tap=fn end }
    return b
end }
local Color3 = { fromRGB=function() return {} end }
local Enum = { Font={GothamBold="Bold"} }
local function round() end
local function text() return {} end
local screen, career, homePanel = {Enabled=true}, {Visible=true}, {Visible=true}
local careerBody, careerTitle, careerBack = {}, {}, {}
local original = UDim2.fromOffset(16, 0)
local row = {Position=original}
local careerPositions = {[row]=original}
local status, blocked, owner = "Ready", false, 7
local player = { UserId=7, GetAttribute=function() return status end }
local function planBlocked() return blocked end
local routeTarget, workshopStep
local routed = 0
local function exclusive() routed+=1 end
local function hidePanels() career.Visible=false end
local function render() end
local function offer(stage, fragile, pay)
    local attrs = { Phase=stage, RouteStage=stage, OfferPay=pay, Fragile=fragile }
    return {attrs=attrs, station={}, GetAttribute=function(_,k) return attrs[k] end}
end
local courier, moving = offer("Paid", true, 65), offer("Offer", false, 120)
local nina = offer("Offer", false, 480)
local workshop = {station={}, step=18, offered=true} -- A paid stool still has an offer.
local sites = {Courier=courier, Moving=moving, Renovation=nina, Workshop=workshop}
local room = { FindFirstChild=function(_,key) return sites[key] end,
    GetAttribute=function() return owner end }
local homes = { FindFirstChild=function() return room end }
local workspace = { FindFirstChild=function() return homes end }
local Sites = { station=function(home,kind)
    local depot = home:FindFirstChild(kind)
    if not depot then return nil end
    return depot.station, if kind=="Workshop" then depot.step else depot.attrs.RouteStage
end, canStart=function(home,kind)
    local depot = home:FindFirstChild(kind)
    assert(kind=="Workshop")
    return depot~=nil and depot.station~=nil and depot.offered
end }
local state = {available=true, onboarding="DONE", homeName="A", career={
    parcel=1, lastDistrict={kind="Courier", next="Moving", dollars=45, xp=10},
}}
'''
checks = r'''
local function sync() update(state, if status=="Ready" and state.available then state.career else nil) end
local function pixelWidth(item, width) return item.Size.X.Scale*width + item.Size.X.Offset end
sync()
assert(nextAlternative and nextAlternative.Visible and nextAlternative.Active, "First paid parcel must offer both existing paths")
assert(routeTarget==nil and routed==0, "Rendering must not start a route")
assert(not garageRecord.Visible, "Legacy first-receipt fixture exposed a garage goal without a confirmed snapshot")
for _,locale in {"en","ru"} do
    language=locale; sync()
    assert(nextWork.Text==(if locale=="en" then "Try a move" else "К переезду"))
    assert(nextAlternative.Text==(if locale=="en" then "Pack\nceramics" else "К упаковке\nкерамики"))
    assert(nextWork.TextWrapped and nextAlternative.TextWrapped)
    assert(nextWork.Size.Y.Offset==44 and nextAlternative.Size.Y.Offset==44)
    assert(pixelWidth(nextWork,240)==100 and pixelWidth(nextAlternative,240)==100)
    assert(nextWork.Position.X.Offset+pixelWidth(nextWork,240) < 120+nextAlternative.Position.X.Offset)
    assert(nextAlternative.SelectionOrder==nextWork.SelectionOrder+1)
    assert(row.Position.Y.Offset==108 and careerBody.CanvasSize.Y.Offset==764)
end
courier.attrs.Phase="Offer"; courier.attrs.RouteStage="Offer"; sync()
assert(nextAlternative.Active, "A fresh quote after rejoin is also eligible")
courier.attrs.Fragile=false -- Replica changed after render and before input.
nextAlternative.tap(); nextWork.tap()
assert(routed==0 and routeTarget==nil and career.Visible, "Both choices must recheck the live offers")
sync()
assert(not nextAlternative.Visible and not nextAlternative.Active and not nextAlternative.Selectable)
assert(pixelWidth(nextWork,240)==208 and nextWork.Active)
assert(careerBody.CanvasSize.Y.Offset==764 and row.Position.Y.Offset==108)
courier.attrs.Fragile=true
local function unavailable(test, key, value)
    local before=test[key]; test[key]=value; sync()
    assert(not nextAlternative.Visible, key .. " should suppress the choice")
    test[key]=before
end
unavailable(courier.attrs,"OfferPay",0)
unavailable(courier.attrs,"OfferPay",math.huge)
unavailable(courier.attrs,"RouteStage","Pack")
unavailable(courier.attrs,"Phase","Paid")
unavailable(courier,"station",nil)
unavailable(moving.attrs,"OfferPay",nil)
unavailable(moving.attrs,"RouteStage","Rent")
unavailable(state.career,"parcel",2)
unavailable(state.career.lastDistrict,"kind","Repair")
owner=8; sync(); assert(not nextAlternative.Visible and not nextWork.Active); owner=7
blocked=true; sync(); assert(not nextAlternative.Visible and not nextWork.Active); blocked=false
status="Saving"; sync(); assert(not nextAlternative.Visible and not nextWork.Active); status="Ready"
sync(); nextAlternative.tap()
assert(routeTarget=="Courier" and routed==1 and not career.Visible and not homePanel.Visible)
career.Visible=true; sync(); nextWork.tap()
assert(routeTarget=="Moving" and routed==2 and not career.Visible)

-- The first paid stand-alone furniture order offers a second, separate project.
career.Visible=true
local paidParcel = state.career.lastDistrict
local paidAssembly = {id="assembly:7:stool:1", kind="Workshop", next="Workshop", dollars=75, xp=15}
state.career.assembly=1; state.career.nook=false; state.career.lastDistrict=paidAssembly
routeTarget=nil
sync()
assert(nextAlternative.Visible and nextAlternative.Active, "First paid assembly must offer the available Nina project")
assert(nextWork.Active and routeTarget==nil and routed==2)
for _, locale in {"en","ru"} do
    language=locale; sync()
    assert(nextWork.Text==(if locale=="en" then "Route to workshop" else "К верстаку"))
    assert(nextAlternative.Text==(if locale=="en" then "Nina’s\nreading nook" else "Уголок\nНины"))
    assert(nextWork.Size.Y.Offset==44 and nextAlternative.Size.Y.Offset==44)
    assert(pixelWidth(nextWork,240)==100 and pixelWidth(nextAlternative,240)==100)
end
assert(receiptLabel.Text==string.format(t("districtReceipt"),t("districtReceiptWorkshop"),75,15))
nina.attrs.RouteStage="Collect"; nina.attrs.Phase="Collect"
nextAlternative.tap(); nextWork.tap()
assert(routeTarget==nil and routed==2, "Both choices must recheck the assembly and Nina offers")
sync()
assert(not nextAlternative.Visible and pixelWidth(nextWork,240)==208 and nextWork.Active)
nina.attrs.RouteStage="Paid"; nina.attrs.Phase="Paid"; sync()
assert(not nextAlternative.Visible, "Nina's project must be a fresh offer, not paid")
nina.attrs.RouteStage="Offer"; nina.attrs.Phase="Offer"
unavailable(nina.attrs,"OfferPay",0)
unavailable(nina.attrs,"OfferPay",math.huge)
unavailable(nina,"station",nil)
unavailable(sites,"Renovation",nil)
unavailable(workshop,"offered",false)
unavailable(workshop,"station",nil)
unavailable(state.career,"assembly",0)
unavailable(state.career,"assembly",2)
unavailable(state.career,"nook",true)
unavailable(state.career.lastDistrict,"next","Lamp")
unavailable(state,"onboarding","PLACE")
owner=8; sync(); assert(not nextAlternative.Visible and not nextWork.Active); owner=7
blocked=true; sync(); assert(not nextAlternative.Visible and not nextWork.Active); blocked=false
status="Saving"; sync(); assert(not nextAlternative.Visible and not nextWork.Active); status="Ready"
sync()
state.career.lastDistrict=paidParcel -- Change receipts before clicking the old button.
nextAlternative.tap(); nextWork.tap()
assert(routeTarget==nil and routed==2 and career.Visible, "Stale Nina buttons must not open courier routes")
state.career.lastDistrict=paidAssembly
sync(); nextAlternative.tap()
assert(routeTarget=="Renovation" and routed==3 and not career.Visible and not homePanel.Visible)
career.Visible=true; sync(); nextWork.tap()
assert(routeTarget=="Workshop" and routed==4 and not career.Visible)
assert(state.career.lastDistrict==paidAssembly and paidAssembly.dollars==75 and paidAssembly.xp==15)
'''
with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".luau", dir=ROOT / ".tools") as script:
    script.write(fixture + factory + init + gates + "\nlocal function update(s, record)\n"
                 + "local receipt = if record then record.lastDistrict else nil\n"
                 + layout + "\nend\n" + buttons + checks)
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)
print("PASS first delivery and assembly choices: live offers, 44 px compact row, EN/RU and route-only taps")

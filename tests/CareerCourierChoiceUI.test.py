#!/usr/bin/env python3
"""Exercise the actual Career receipt layout and route buttons after a first parcel."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/client/HomeController.luau").read_text(encoding="utf-8")

def section(first: str, end: str) -> str:
    start = source.index(first)
    return source[start:source.index(end, start)]

factory = section("\tlocal function button(", "\tlocal workToast")
init = section("\tlocal receiptLabel = ", "\tinventoryTitle.Visible")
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
local room = { FindFirstChild=function(_,key) return if key=="Courier" then courier else moving end,
    GetAttribute=function() return owner end }
local homes = { FindFirstChild=function() return room end }
local workspace = { FindFirstChild=function() return homes end }
local Sites = { station=function(home,kind)
    local depot = home:FindFirstChild(kind)
    return depot.station, depot.attrs.RouteStage
end }
local state = {available=true, onboarding="DONE", homeName="A", career={
    parcel=1, lastDistrict={kind="Courier", next="Moving", dollars=45, xp=10},
}}
'''
checks = r'''
local function sync() update(state, if status=="Ready" and state.available then state.career else nil) end
local function pixelWidth(item, width) return item.Size.X.Scale*width + item.Size.X.Offset end
sync()
assert(nextCeramics and nextCeramics.Visible and nextCeramics.Active, "First paid parcel must offer both existing paths")
assert(routeTarget==nil and routed==0, "Rendering must not start a route")
for _,locale in {"en","ru"} do
    language=locale; sync()
    assert(nextWork.Text==(if locale=="en" then "Try a move" else "К переезду"))
    assert(nextCeramics.Text==(if locale=="en" then "Pack\nceramics" else "К упаковке\nкерамики"))
    assert(nextWork.TextWrapped and nextCeramics.TextWrapped)
    assert(nextWork.Size.Y.Offset==44 and nextCeramics.Size.Y.Offset==44)
    assert(pixelWidth(nextWork,240)==100 and pixelWidth(nextCeramics,240)==100)
    assert(nextWork.Position.X.Offset+pixelWidth(nextWork,240) < 120+nextCeramics.Position.X.Offset)
    assert(nextCeramics.SelectionOrder==nextWork.SelectionOrder+1)
    assert(row.Position.Y.Offset==108 and careerBody.CanvasSize.Y.Offset==764)
end
courier.attrs.Phase="Offer"; courier.attrs.RouteStage="Offer"; sync()
assert(nextCeramics.Active, "A fresh quote after rejoin is also eligible")
courier.attrs.Fragile=false -- Replica changed after render and before input.
nextCeramics.tap(); nextWork.tap()
assert(routed==0 and routeTarget==nil and career.Visible, "Both choices must recheck the live offers")
sync()
assert(not nextCeramics.Visible and not nextCeramics.Active and not nextCeramics.Selectable)
assert(pixelWidth(nextWork,240)==208 and nextWork.Active)
assert(careerBody.CanvasSize.Y.Offset==764 and row.Position.Y.Offset==108)
courier.attrs.Fragile=true
local function unavailable(test, key, value)
    local before=test[key]; test[key]=value; sync()
    assert(not nextCeramics.Visible, key .. " should suppress the choice")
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
owner=8; sync(); assert(not nextCeramics.Visible and not nextWork.Active); owner=7
blocked=true; sync(); assert(not nextCeramics.Visible and not nextWork.Active); blocked=false
status="Saving"; sync(); assert(not nextCeramics.Visible and not nextWork.Active); status="Ready"
sync(); nextCeramics.tap()
assert(routeTarget=="Courier" and routed==1 and not career.Visible and not homePanel.Visible)
career.Visible=true; sync(); nextWork.tap()
assert(routeTarget=="Moving" and routed==2 and not career.Visible)
'''
with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".luau", dir=ROOT / ".tools") as script:
    script.write(fixture + factory + init + gates + "\nlocal function update(s, record)\n"
                 + "local receipt = if record then record.lastDistrict else nil\n"
                 + layout + "\nend\n" + buttons + checks)
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)
print("PASS first delivery choice: live offer, 44 px compact row, EN/RU and route-only taps")

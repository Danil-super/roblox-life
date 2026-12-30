#!/usr/bin/env python3
"""Exercise the actual local mount prompt controller on a hybrid device."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/client/StoolPrompts.luau").read_text(encoding="utf-8")
fixture = r'''
local function signal()
    local listeners = {}
    local event = {}
    function event:Connect(fn)
        listeners[fn] = true
        return { Disconnect = function() listeners[fn] = nil end }
    end
    function event:Once(fn)
        local connection
        connection = self:Connect(function()
            connection.Disconnect()
            fn()
        end)
        return connection
    end
    function event:fire(...)
        for fn in listeners do fn(...) end
    end
    function event:count() local n=0;for _ in listeners do n+=1 end;return n end
    function event:callbacks() local r={};for fn in listeners do table.insert(r,fn)end;return r end
    return event
end
local Enum = { PreferredInput = {
    KeyboardAndMouse = "keyboard", Touch = "touch",
    Gamepad = "gamepad", MicroGamepad = "micro",
} }
local inputChanged = signal()
local UIS = { PreferredInput = Enum.PreferredInput.KeyboardAndMouse }
function UIS:GetPropertyChangedSignal(key) assert(key == "PreferredInput"); return inputChanged end
local function input(value)
    UIS.PreferredInput = Enum.PreferredInput[value]
    inputChanged:fire()
end
local function prompt(name, owner, action, caption, number)
    local attrs = { Owner = owner, ActionKey = action, CaptionKey = caption, Number = number }
    local object = {
        Name = name,
        IsA = function(_, class) return class == "ProximityPrompt" end,
        GetAttribute = function(_, key) return attrs[key] end,
        AttributeChanged = signal(),
    }
    function object:SetAttribute(key,value)
        if attrs[key]==value then return end
        attrs[key]=value
        self.AttributeChanged:fire(key)
    end
    return object
end
local own = prompt("CourierAction", 7, "courierMount", "courierRideHint", 301)
local foreign = prompt("CourierAction", 8, "courierMount", "courierRideHint", 905)
local unload = prompt("CourierAction", 7, "courierUnload", "courierDock", 301)
local malformed = prompt("CourierAction", 7, "courierMount", "courierRideHint", nil)
local homes = { DescendantAdded = signal(), DescendantRemoving = signal() }
function homes:GetDescendants() return { own, foreign, unload, malformed } end
local workspace = { WaitForChild = function(_, key) assert(key == "Homes"); return homes end }
local status, modal, language = "Ready", false, "en"
local statusChanged, modalChanged, hudChanged, visitChanged = signal(), signal(), signal(), signal()
local currentVisit=nil
local player = { UserId = 7, GetAttribute = function() return status end }
function player:GetAttributeChangedSignal(key) assert(key == "ProfileStatus"); return statusChanged end
local screen = { Enabled = true, Destroying = signal(), GetAttribute = function(_,key) return if key=="VisitingOwnerId"then currentVisit else modal end }
function screen:GetAttributeChangedSignal(key) assert(key == "ModalOpen" or key == "VisitingOwnerId");return if key=="VisitingOwnerId"then visitChanged else modalChanged end
function screen:GetPropertyChangedSignal(key) assert(key == "Enabled"); return hudChanged end
local services = {
    Players = { LocalPlayer = player },
    ReplicatedStorage = { Shared = { Strings = "../src/shared/Strings" } },
    UserInputService = UIS,
}
local game = { GetService = function(_, key) return assert(services[key]) end }
'''
cases = r'''
local render = Controller.start(screen, function() return language end)
assert(own.Enabled and not foreign.Enabled and unload.Enabled)
assert(own.ObjectText == "Ride to №301 · W/S + A/D", own.ObjectText)
-- Actual DescendantAdded before attributes and late owner changes, no unrelated
-- modal, locale, input or ProfileStatus event. Current source must fail red.
local late=prompt("StoolAction",nil,nil,nil,nil)
homes.DescendantAdded:fire(late)
assert(not late.Enabled,"Partial owner prompt enabled")
late:SetAttribute("Owner",7);assert(not late.Enabled,"Owner without action/caption enabled")
late:SetAttribute("ActionKey","kitAccept");late:SetAttribute("CaptionKey","kitOffer");assert(not late.Enabled,"Missing Number enabled")
late:SetAttribute("Number",60);assert(not late.Enabled,"Missing required Extra fabricated clean bonus")
late:SetAttribute("Extra",10)
local revoked=prompt("DoorAction",7,"doorAlignMarks","doorHintAlign",1)
revoked:SetAttribute("Extra",3);homes.DescendantAdded:fire(revoked)
assert(revoked.Enabled,"Complete owner repair prompt not enabled")
revoked:SetAttribute("Owner",8)
print("REPLICATION OBSERVED lateEnabled="..tostring(late.Enabled).." revokedEnabled="..tostring(revoked.Enabled).." lateCaption="..tostring(late.ObjectText))
assert(late.Enabled and late.ObjectText=="Stool · $60 + $10 for a clean build","Late own assembly prompt remained disabled or untranslated")
assert(not revoked.Enabled,"Revoked owner retained repair prompt")
late:SetAttribute("Owner","7");assert(not late.Enabled,"Malformed string owner enabled prompt")
late:SetAttribute("Owner",7);assert(late.Enabled,"Valid owner did not recover")
late:SetAttribute("ActionKey","");assert(not late.Enabled,"Empty action enabled prompt")
late:SetAttribute("ActionKey","kitAccept");assert(late.Enabled)
late:SetAttribute("CaptionKey","");assert(not late.Enabled,"Empty caption enabled prompt")
late:SetAttribute("CaptionKey","kitOffer");assert(late.Enabled)
-- Partial money metadata cannot fabricate zero or retain a stale visible quote.
local moving=prompt("CourierAction",7,"moveSelect","moveOffer",104)
moving:SetAttribute("Extra",120);moving:SetAttribute("Gross",150)
homes.DescendantAdded:fire(moving);assert(not moving.Enabled,"Missing Rent fabricated a moving quote")
moving:SetAttribute("Rent",30);assert(moving.Enabled and moving.ObjectText=="№104 · net $120 ($150 less $30 hire)",moving.ObjectText)
moving:SetAttribute("Rent",0);assert(moving.Enabled and moving.ObjectText=="№104 · net $120 ($150 less $0 hire)","Actual genuine zero hire did not update")
moving:SetAttribute("Gross",nil);assert(not moving.Enabled,"Missing Gross retained visible quote")
moving:SetAttribute("Gross",150);assert(moving.Enabled)
moving:SetAttribute("Extra","bad");assert(not moving.Enabled,"Malformed Extra enabled prompt")
moving:SetAttribute("Extra",120);assert(moving.Enabled)
moving:SetAttribute("Gross","bad");assert(not moving.Enabled,"Malformed Gross enabled prompt")
moving:SetAttribute("Gross",150);assert(moving.Enabled)
moving:SetAttribute("Rent","bad");assert(not moving.Enabled,"Malformed Rent enabled prompt")
moving:SetAttribute("Rent",0);assert(moving.Enabled)
for _,value in {0/0,math.huge,-math.huge,1.5,9007199254740992} do
    moving:SetAttribute("Number",value);assert(not moving.Enabled,"Malformed numeric field enabled prompt")
end
moving:SetAttribute("Number",104);assert(moving.Enabled)
moving:SetAttribute("CaptionKey",nil);assert(not moving.Enabled,"Missing caption retained prompt")
moving:SetAttribute("CaptionKey","moveOffer");assert(moving.Enabled and moving.ObjectText=="№104 · net $120 ($150 less $0 hire)")
moving:SetAttribute("ActionKey",123);assert(not moving.Enabled,"Invalid action enabled prompt")
moving:SetAttribute("ActionKey","moveSelect");assert(moving.Enabled)
-- Unused optional nil arguments remain valid and complete ordinary prompt behavior remains unchanged.
local wear=prompt("WorkwearAction",7,"workwearBuy","workwearPrice",120)
homes.DescendantAdded:fire(wear);assert(wear.Enabled and wear.ObjectText=="Work apron · $120","Unused Extra/Gross/Rent incorrectly required")
assert(late.AttributeChanged:count()==1,"Missing or duplicate prompt observer")
homes.DescendantAdded:fire(late);assert(late.AttributeChanged:count()==1,"Duplicate DescendantAdded leaked observer")
late.ObjectText="untouched"
late:SetAttribute("Unrelated",1);assert(late.ObjectText=="untouched","Unrelated attribute caused repaint")
late:SetAttribute("Number",61);assert(late.ObjectText=="Stool · $61 + $10 for a clean build","Changed required operand not localized")
local ignored=prompt("ScrapeOldFinish",7,"kitAccept","kitOffer",60)
ignored.Enabled=true;homes.DescendantAdded:fire(ignored);ignored:SetAttribute("Owner",8)
assert(ignored.Enabled and ignored.AttributeChanged:count()==0,"Prompt family widened")
local visitorExit=prompt("HomePortalExit",8,"homePortalExit","homePortalDoor",0)
local visitorEntry=prompt("HomePortalEntry",8,"homePortalEnter","homePortalDoor",0)
homes.DescendantAdded:fire(visitorExit);homes.DescendantAdded:fire(visitorEntry)
assert(not visitorExit.Enabled and not visitorEntry.Enabled,"Unadmitted guest saw entry/exit")
currentVisit=8;visitChanged:fire()
assert(visitorExit.Enabled and not visitorEntry.Enabled and visitorExit.ActionText=="Leave room","Private visit hint should enable only guest exit")
currentVisit=nil;visitChanged:fire();assert(not visitorExit.Enabled,"Revoked guest retained visible exit")
local originalUnload, originalForeign = unload.ObjectText, foreign.ObjectText
local mountAction = own.ActionText
input("Touch")
assert(own.ObjectText == "To №301 · use the touch stick", own.ObjectText)
assert(own.ActionText == mountAction and own.Enabled and not foreign.Enabled)
assert(unload.ObjectText == originalUnload and foreign.ObjectText == originalForeign)
assert(not malformed.Enabled and malformed.ObjectText == nil, "An address that has not replicated must not fabricate a cue")
malformed:SetAttribute("Number",212)
assert(malformed.Enabled and malformed.ObjectText=="To №212 · use the touch stick","Late mount number did not refresh current Touch caption")

language = "ru"; render()
assert(own.ObjectText == "К №301 · экранный джойстик", own.ObjectText)
assert(own.ActionText == "Сесть на велосипед")
local nextMount = prompt("CourierAction", 7, "courierMount", "courierRideHint", 104)
homes.DescendantAdded:fire(nextMount)
assert(nextMount.Enabled and nextMount.ObjectText == "К №104 · экранный джойстик")
assert(moving.ObjectText=="№104 · итого $120 ($150 минус $0 аренды)",moving.ObjectText)
modal = true; modalChanged:fire()
revoked:SetAttribute("Owner",7);assert(not revoked.Enabled,"Replicated owner bypassed modal")
revoked:SetAttribute("Owner",8);assert(not revoked.Enabled)
late:SetAttribute("Number",62);assert(not late.Enabled and late.ObjectText=="Табурет · $62 и $10 без ошибок","Modal attr update lost translation or enabled prompt")
for _, mode in { "Gamepad", "MicroGamepad" } do
    input(mode)
    assert(own.ObjectText == "Езжай к №301", own.ObjectText)
    assert(not own.Enabled and not nextMount.Enabled and not foreign.Enabled)
end
modal = false; modalChanged:fire()
input("KeyboardAndMouse")
assert(own.ObjectText == "К адресу №301 · W/S и A/D", own.ObjectText)
assert(own.Enabled and nextMount.Enabled and late.Enabled and not revoked.Enabled and not foreign.Enabled)
local oldCallback=nextMount.AttributeChanged:callbacks()[1]
assert(oldCallback and nextMount.AttributeChanged:count()==1,"Prompt observer missing")
homes.DescendantRemoving:fire(nextMount)
assert(not nextMount.Enabled and nextMount.AttributeChanged:count()==0,"Removed prompt observer leaked")
input("Touch")
nextMount:SetAttribute("Number",109);oldCallback("Number")
assert(not nextMount.Enabled and nextMount.ObjectText == "К адресу №104 · W/S и A/D", "Removed prompt was repainted")
homes.DescendantAdded:fire(nextMount)
assert(nextMount.AttributeChanged:count()==1 and nextMount.Enabled and nextMount.ObjectText=="К №109 · экранный джойстик","Reparented exact prompt did not acquire fresh observer")
nextMount.ObjectText="new watcher"
oldCallback("Number");assert(nextMount.ObjectText=="new watcher","Queued stale watcher mutated reparented prompt")
nextMount:SetAttribute("Number",110);assert(nextMount.ObjectText=="К №110 · экранный джойстик","Fresh watcher failed")
status="Saving";statusChanged:fire();late:SetAttribute("Number",63);assert(not late.Enabled,"Attribute bypassed Saving")
status="Ready";statusChanged:fire();assert(late.Enabled and late.ObjectText=="Табурет · $63 и $10 без ошибок","Ready did not restore exact caption")
screen.Enabled=false;hudChanged:fire();late:SetAttribute("Number",64);assert(not late.Enabled,"Attribute bypassed disabled screen")
screen.Enabled=true;hudChanged:fire();assert(late.Enabled and late.ObjectText=="Табурет · $64 и $10 без ошибок","Screen restore lost latest exact caption")
local stoppedCallback=late.AttributeChanged:callbacks()[1]
screen.Destroying:fire(); input("Gamepad")
assert(not own.Enabled and not unload.Enabled and not nextMount.Enabled and late.AttributeChanged:count()==0 and moving.AttributeChanged:count()==0 and nextMount.AttributeChanged:count()==0,"Stop leaked prompt observer")
late:SetAttribute("Number",100);stoppedCallback("Number");render()
assert(not late.Enabled and late.ObjectText=="Табурет · $64 и $10 без ошибок","Stopped prompt revived/repainted")
assert(own.ObjectText == "К №301 · экранный джойстик", "Listener survived HUD destruction")
'''
with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".luau", dir=ROOT / ".tools") as script:
    script.write(fixture + "\nlocal Controller = (function()\n" + source + "\nend)()\n" + cases)
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)
print("PASS courier mount hint: live keyboard/touch/gamepad, EN/RU and prompt lifecycle")
print("PASS district prompt replication: late owner and required operands, revoke, safe formatting, dedup/reparent/stop and modal/Ready")

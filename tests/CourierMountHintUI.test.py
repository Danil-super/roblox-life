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
    return {
        Name = name,
        IsA = function(_, class) return class == "ProximityPrompt" end,
        GetAttribute = function(_, key) return attrs[key] end,
    }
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
assert(malformed.ObjectText == nil, "An address that has not replicated must not fabricate a cue")

language = "ru"; render()
assert(own.ObjectText == "К №301 · экранный джойстик", own.ObjectText)
assert(own.ActionText == "Сесть на велосипед")
local nextMount = prompt("CourierAction", 7, "courierMount", "courierRideHint", 104)
homes.DescendantAdded:fire(nextMount)
assert(nextMount.Enabled and nextMount.ObjectText == "К №104 · экранный джойстик")
modal = true; modalChanged:fire()
for _, mode in { "Gamepad", "MicroGamepad" } do
    input(mode)
    assert(own.ObjectText == "Езжай к №301", own.ObjectText)
    assert(not own.Enabled and not nextMount.Enabled and not foreign.Enabled)
end
modal = false; modalChanged:fire()
input("KeyboardAndMouse")
assert(own.ObjectText == "К адресу №301 · W/S и A/D", own.ObjectText)
assert(own.Enabled and nextMount.Enabled and not foreign.Enabled)
homes.DescendantRemoving:fire(nextMount)
input("Touch")
assert(nextMount.ObjectText == "К адресу №104 · W/S и A/D", "Removed prompt was repainted")
screen.Destroying:fire(); input("Gamepad")
assert(not own.Enabled and not unload.Enabled)
assert(own.ObjectText == "К №301 · экранный джойстик", "Listener survived HUD destruction")
'''
with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".luau", dir=ROOT / ".tools") as script:
    script.write(fixture + "\nlocal Controller = (function()\n" + source + "\nend)()\n" + cases)
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)
print("PASS courier mount hint: live keyboard/touch/gamepad, EN/RU and prompt lifecycle")

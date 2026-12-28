#!/usr/bin/env python3
"""Check the real district receipt renderer with an owned lamp stand and both locales."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/client/HomeController.luau").read_text()
start = source.index("\tlocal function ownedRoom(")
route = source[start:source.index("\n\tlocal function followDistrict(", start)]
start = source.index("\t\tlocal ready = s ~= nil")
render = source[start:source.index("\n\t\tif career.Visible then", start)]
start = source.index("\tworkToast.Activated:Connect(")
activate = source[start:source.index("\n\tnextWork.Activated:Connect(", start)]
header = r'''
local Strings = require("../src/shared/Strings")
local language = "en"
local function t(key) return Strings.text(language, key) end
local now = 0
local os = { clock = function() return now end }
local attrs = { Fits = true }
local status, blocked, lamp, owner = "Ready", false, false, 7
local function planBlocked() return blocked end
local player = { UserId = 7, GetAttribute = function() return status end }
local room = { GetAttribute = function() return owner end }
local homes = { FindFirstChild = function(_, name) return if name == "A" then room else nil end }
local workspace = { FindFirstChild = function(_, name) return if name == "Homes" then homes else nil end }
local Sites = { station = function(instance, kind)
    assert(instance == room and kind == "Lamp", "expected the owned lamp stand")
    return if lamp then {} else nil, if lamp then "Offer" else nil
end }
local rentalNotice = { Visible = false }
local screen = { Enabled = true, GetAttribute = function(_, key) return attrs[key] end }
local workToast = { Visible = false, GetAttribute = screen.GetAttribute }
local onTap, render
workToast.Activated = { Connect = function(_, listener) onTap = listener end }
local tab
local function show(key) tab = key end
local careerBody = { CanvasPosition = "previous" }
local Vector2 = { zero = {} }
local seenCareer, toastUntil, lastWorkId = false, 0, nil
'''
checks = r'''
local scenario = { available = true, homeName = "A", onboarding = "DONE", career = { door = 0 } }
local record = scenario.career
local function sync() update(scenario) end
render = sync
local function reward(id, kind, nextKind, doors)
    record.door = doors
    record.lastDistrict = { id = id, kind = kind, next = nextKind, dollars = 65, xp = 15 }
end
local expected = {
    en = "+$65 · +15 XP · Career\nNew: lamp diagnostics",
    ru = "+$65 · +15 XP · Карьера\nНовое: диагностика лампы",
}
local function ordinary()
    assert(workToast.Visible)
    assert(workToast.Text == string.format(t("districtReceiptToast"), 65, 15), workToast.Text)
end

sync()
assert(not workToast.Visible and tab == nil)
reward("door-1", "Repair", "Lamp", 1)
sync(); ordinary() -- Confirmed payment arrived before the replicated stand.
lamp = true
for _, locale in { "en", "ru" } do
    language = locale
    sync()
    assert(workToast.Visible and workToast.Text == expected[locale], workToast.Text)
end
assert(tab == nil, "A receipt must not open work automatically")
owner = 8; sync(); ordinary()
owner = 7; attrs.Fits = false; sync()
assert(not workToast.Visible, "No new toast on a viewport where the existing one does not fit")
onTap(); assert(tab == nil)
attrs.Fits = true; attrs.ModalOpen = true; sync()
assert(not workToast.Visible)
attrs.ModalOpen = false; blocked = true; sync()
assert(not workToast.Visible)
blocked = false; sync(); onTap()
assert(tab == "Career" and careerBody.CanvasPosition == Vector2.zero)
assert(not workToast.Visible, "Opening Career must dismiss the toast")

tab = nil
reward("door-2", "Repair", "Lamp", 2)
sync(); ordinary() -- Same server next route; only the first paid door introduces it.
reward("door-3", "Repair", "Repair", 1)
sync(); ordinary() -- Neither similar copies nor door count override the server next route.
reward("parcel-1", "Courier", "Moving", 1)
sync(); ordinary()
now = 11
sync()
assert(not workToast.Visible, "Duplicate snapshot must not rearm the ten-second toast")

seenCareer, toastUntil, lastWorkId = false, 0, nil
reward("old-door", "Repair", "Lamp", 1)
sync()
assert(not workToast.Visible and tab == nil, "An old receipt on rejoin is not a new unlock")
'''
with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".luau", dir=ROOT / ".tools") as script:
    script.write(header + route + "\nlocal function update(s)\n" + render + "\nend\n" + activate + checks)
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)
print("PASS DistrictReward UI")

#!/usr/bin/env python3
"""Exercise Nina's actual server prompts and saved stages with a simulated Roblox engine."""
import ast
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
decor = ast.parse((ROOT / "tests/ClientDecorModels.test.py").read_text())
geometry = next(
    ast.literal_eval(node.value) for node in decor.body
    if isinstance(node, ast.Assign) and any(
        isinstance(target, ast.Name) and target.id == "header" for target in node.targets
    )
)

# Keep the server module bodies real. Replace Roblox services and engine events only.
def module(filename, first, name):
    source = (ROOT / "src/server" / filename).read_text()
    body = source[source.index(first):]
    return f"\nlocal {name} = (function()\n{body}\nend)()\n"

fixture = r'''
local Profile = require("../src/server/Domain/Profile")
local Store = require("../src/server/Domain/ProfileStore")
local Economy = require("../src/server/Domain/Economy")
local Config = require("../src/server/Domain/EconomyConfig")
local Assembly = require("../src/server/Domain/StoolAssembly")
local Lamp = require("../src/server/Domain/LampRepair")
local Jobs = require("../src/server/Domain/Jobs")
local Painting = require("../src/server/Domain/Painting")
local PaintConfig = require("../src/shared/PaintConfig")
local Move = require("../src/server/Domain/MovingJob")

local function signal()
    local event = { handlers = {} }
    function event:Connect(fn)
        local entry = { fn = fn, active = true }
        table.insert(self.handlers, entry)
        return { Disconnect = function() entry.active = false end }
    end
    function event:Once(fn)
        local connection
        connection = self:Connect(function(...)
            connection:Disconnect()
            fn(...)
        end)
        return connection
    end
    function event:fire(...)
        for _, entry in self.handlers do
            if entry.active then entry.fn(...) end
        end
    end
    return event
end

local vector = Vector3.new
local vectorType = {}
function Vector3.new(x, y, z) return setmetatable(vector(x, y, z), vectorType) end
vectorType.__add = function(a,b) return Vector3.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
vectorType.__sub = function(a,b) return Vector3.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
vectorType.__mul = function(a,b) return Vector3.new(a.X*b,a.Y*b,a.Z*b) end
vectorType.__index = function(v,key)
    if key == "Magnitude" then return math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z) end
end
Vector3.one = Vector3.new(1,1,1)
function meta:PointToWorldSpace(v)
    return (self * CFrame.new(v)).Position
end
function meta:ToObjectSpace(other)
    local inverse = CFrame.new()
    for i=1,3 do
        for j=1,3 do
            inverse.r[i][j] = self.r[j][i]
            inverse.p[i] -= self.r[j][i]*self.p[j]
        end
    end
    return inverse * other
end
function meta:PointToObjectSpace(v) return self:ToObjectSpace(CFrame.new(v)).Position end
meta.__index = function(frame,key)
    if key == "Position" then return Vector3.new(table.unpack(frame.p)) end
    if key == "Rotation" then
        local rotation = CFrame.new()
        rotation.r = frame.r
        return rotation
    end
    return meta[key]
end

Enum.Material.Fabric, Enum.Material.Metal, Enum.Material.Wood, Enum.Material.Neon = 2,3,4,5
Enum.PartType.Cylinder = 2
Enum.NormalId = { Front=1, Back=2 }
Enum.Font = { GothamBold=1 }
Enum.KeyCode, Enum.GamepadKeyCode = { F="F" },{ ButtonY="Y" }
Enum.RaycastFilterType = { Exclude=1 }
Enum.EasingStyle, Enum.EasingDirection = { Quad=1 },{ Out=1 }
local TweenInfo = { new=function(...) return {...} end }
local Vector2 = { new=function(...) return {...} end }
local UDim2 = { fromScale=function(...) return {...} end }
local RaycastParams = { new=function() return {} end }
local baseInstance = Instance.new
Instance.new = function(kind)
    local obj = baseInstance(kind)
    local destroy = obj.Destroy
    function obj:Destroy()
        if self.dead then return end
        self.Destroying:fire()
        destroy(self)
    end
    function obj:IsA(class)
        return class == self.ClassName or (class == "BasePart" and self.ClassName == "Part")
    end
    function obj:GetAttribute(key) return self.attributes[key] end
    function obj:FindFirstChild(name)
        for _, child in self:GetChildren() do if child.Name == name then return child end end
    end
    function obj:FindFirstChildOfClass(class)
        for _, child in self:GetChildren() do if child.ClassName == class then return child end end
    end
    function obj:IsDescendantOf(ancestor)
        local parent = self.Parent
        while parent do
            if parent == ancestor then return true end
            parent = parent.Parent
        end
        return false
    end
    obj.Destroying = signal()
    if kind == "ProximityPrompt" then
        obj.PromptButtonHoldBegan, obj.Triggered = signal(), signal()
    end
    return setmetatable(obj, {
        __index=function(self,key)
            if key == "Position" and self.CFrame then return self.CFrame.Position end
        end,
        __newindex=function(self,key,value)
            if key == "Position" then rawset(self,"CFrame",CFrame.new(value))
            else rawset(self,key,value) end
        end,
    })
end

local Players = {}
local workspace = Instance.new("Folder")
local blocked = false
function workspace:Raycast()
    if blocked then return {} end
end
local seen = {}
local review = Instance.new("RemoteEvent")
function review:FireClient(player, payload, pieces)
    table.insert(seen, { owner=player, payload=payload, pieces=pieces })
end
local serial = 0
local HttpService = { GenerateGUID=function()
    serial += 1
    return "nook-action-" .. serial
end }
local game = { GetService=function(_,service)
    assert(service == "ReplicatedStorage")
    return { WaitForChild=function(_,name) assert(name == "NookReview"); return review end }
end }
local now = 0
local os = { clock=function() return now end, time=function() return 1000+math.floor(now) end }
'''

checks = r'''
local record, loseResponse, attempts = nil, false, 0
local storageNow, leaseSeconds = 1000, 60
local adapter = { update=function(key, transform)
    assert(key == "player:7")
    local value = transform(record)
    if value then record = value end
    if loseResponse then return false, nil end
    return true, value
end }

local function newSession(token)
    return Store.new(adapter,7,token,function() return storageNow end,leaseSeconds)
end

local function spawn(token,fresh)
    local session = newSession(token)
    assert(session.load())
    -- This scenario starts after the tutorial has been completed.
    if fresh then
        assert(session.transact(function(saved)
            saved.onboarding = {completed=true, step="DONE"}
            return true
        end))
    end
    local owner = { UserId=7, Parent=Players, CharacterRemoving=signal() }
    function owner:GetAttribute() return session.status() end
    local function character()
        local char = Instance.new("Model"); char.Parent = workspace
        local root = Instance.new("Part"); root.Name, root.Parent = "HumanoidRootPart", char
        local hum = Instance.new("Humanoid"); hum.Health, hum.Parent = 100, char
        owner.Character = char
        return root
    end
    local home = { model=Instance.new("Model"), origin=Vector3.new(0,0,0) }
    local room = { model=Instance.new("Model"), origin=Vector3.new(32,0,0) }
    home.model.Parent, room.model.Parent = workspace, workspace
    local wall = Instance.new("Part")
    wall.Name, wall.Size, wall.CFrame, wall.Parent =
        "ReadingNookWall", Vector3.new(6,6,.25), CFrame.new(43,3,-8), room.model
    local root = character()
    local site, sync
    local function publish()
        local saved = session.read()
        if saved and sync then sync(saved) end
    end
    local profiles = {
        home=function(player) return if player == owner then home else nil end,
        read=function(player) return if player == owner then session.read() else nil end,
        change=function(player, mutate, guard)
            assert(player == owner)
            attempts += 1
            local ok, reason = session.transact(mutate, guard)
            publish()
            return ok, reason
        end,
    }
    sync = Renovation.attach(profiles,owner,home,room)
    site = assert(home.model:FindFirstChild("Renovation"))
    publish()
    local function destroyScene()
        owner.Character:Destroy()
        home.model:Destroy()
        room.model:Destroy()
    end
    return {
        session=session, owner=owner, site=site, publish=publish,
        walk=function(p) root.CFrame = CFrame.new(p.Parent.Position) end,
        respawn=function()
            owner.CharacterRemoving:fire(owner.Character)
            owner.Character:Destroy()
            root = character()
        end,
        close=function()
            assert(session.close())
            destroyScene()
        end,
        abandon=destroyScene,
    }
end

local function prompt(object,key)
    if object:IsA("ProximityPrompt") and object:GetAttribute("ActionKey") == key then
        return object
    end
    for _, child in object:GetChildren() do
        local result = prompt(child,key)
        if result then return result end
    end
end
local function use(server,key,actor)
    local p = assert(prompt(server.site,key), key)
    server.walk(p)
    p.PromptButtonHoldBegan:fire(actor or server.owner)
    now += .4
    p.Triggered:fire(actor or server.owner)
    return p
end
local function phase(server,expected)
    assert(server.site:GetAttribute("Phase") == expected, "Expected phase " .. expected)
end
local player = spawn("first",true)
phase(player,"Offer")
assert(prompt(player.site,"nookAccept").Parent.Name == "Brief")
use(player,"nookAccept",{})
phase(player,"Offer")
blocked = true
use(player,"nookAccept")
blocked = false
phase(player,"Offer")
use(player,"nookAccept")
phase(player,"Collect")
use(player,"nookLift")
phase(player,"Carry")
local oldBox = assert(player.site:FindFirstChild("MaterialKit"))
player.respawn()
phase(player,"Collect")
assert(oldBox.dead and not prompt(player.site,"nookDeliver"), "Respawn kept the old delivery")
use(player,"nookLift")
use(player,"nookDeliver")
phase(player,"Delivered")
use(player,"nookStartPaint")
phase(player,"Painting")
local profile = assert(player.session.read())
local active = assert(profile.jobs.active)
assert(active.templateId == "paint-nook-v1")
-- Use the real painting and settlement domain at the boundary of the job service.
local work = Painting.new(active.id,"nook-wall",0,PaintConfig,{primary="mint"},{{width=6,height=6}})
assert(Painting.step(work,"inspect",nil,0,true) and Painting.step(work,"prepare",nil,0,true))
assert(Painting.step(work,"choose","mint",0,true))
local seq = 0
for row=0,7 do
    for col=0,11 do
        seq += 1
        assert(Painting.batch(work,seq,{{u=(col+.5)/12,v=(row+.5)/8}},col==0,seq*.5,true))
    end
end
assert(Painting.step(work,"review",nil,49,true))
assert(player.session.transact(function(saved) return Jobs.submit(saved,work,os.time(),true) end))
player.publish()
phase(player,"Painted")
assert(player.session.read().wallet.dollars == 0 and not prompt(player.site,"nookSubmit"))
for _, key in {
    "kitUnpack","shelfPlan","shelfLeft","shelfSeat","kitHex",
    "shelfRight","shelfSeat","kitHex","shelfPlank","shelfSlide","kitHex","shelfTest",
    "nookSwitchLight","nookKeepCool","nookMountShelf",
} do
    use(player,key)
end
phase(player,"LightTest")
profile = player.session.read()
assert(profile.nookLightTested == false and profile.readingLight == "Cool")
assert(profile.wallet.dollars == 0 and not prompt(player.site,"nookSubmit"), "Mounted shelf bypassed light tests")
assert(player.site:FindFirstChild("MountedShelf") and not player.site:FindFirstChild("ShelfKit"))
use(player,"lampInspect")
use(player,"lampTraceEmitter")
use(player,"lampFitEmitter")
use(player,"lampLow")
assert(prompt(player.site,"lampHigh") and not prompt(player.site,"nookConfirmLight"))
player.close()

player = spawn("after-install")
phase(player,"LightTest")
assert(prompt(player.site,"lampInspect") and not prompt(player.site,"lampHigh"),
    "Rejoin should restart a partial diagnostic while keeping the fitted shelf")
profile = player.session.read()
assert(profile.nookLightTested == false and profile.readingLight == "Cool")
local mounted = assert(player.site:FindFirstChild("MountedShelf"))
local strip = assert(mounted:FindFirstChild("ReadingLight"))
local light = assert(strip:FindFirstChildOfClass("PointLight"))
assert(not light.Enabled)
use(player,"lampInspect")
use(player,"lampTraceControl")
assert(prompt(player.site,"lampTraceEmitter").ObjectText == "lampWrongSignal")
for _, key in { "lampTraceEmitter","lampFitEmitter","lampLow","lampHigh","nookConfirmLight" } do
    use(player,key)
end
phase(player,"Furnished")
assert(light.Enabled and light.Brightness == 1.2 and player.session.read().wallet.dollars == 0)
assert(not prompt(player.site,"nookConfirmLight"))
local previous = attempts
loseResponse = true
local submit = use(player,"nookSubmit")
assert(attempts == previous+1 and player.session.status() == "Uncertain")
assert(player.session.read() == nil and #seen == 0, "Lost response must not show unconfirmed pay")
local committed = record.profile
local operationId = assert(committed.renovationReceipt).operationId
assert(committed.wallet.dollars == 360 and committed.progression.xp == 90)
loseResponse = false

local expectedReviews = 0
if abandonPending then
    -- Abrupt server exit: no recovery loop and no lease release from the old session.
    local commitId, fence = record.commitId, record.fence
    player.abandon()
    assert(player.session.status() == "Uncertain")
    storageNow = record.leaseUntil - 1
    local ok, reason = newSession("before-expiry").load()
    assert(not ok and reason == "Locked", "A different server acquired the unexpired lease")
    assert(record.commitId == commitId and record.fence == fence)
    storageNow += 1
else
    assert(player.session.retry())
    player.publish()
    phase(player,"Completed")
    assert(#seen == 1 and seen[1].owner == player.owner)
    assert(seen[1].payload.operationId == operationId
        and seen[1].payload.dollars == 360 and seen[1].payload.xp == 90)
    assert(seen[1].payload.finish.masks[1] == committed.renovationMask and #seen[1].pieces > 0)
    submit.PromptButtonHoldBegan:fire(player.owner)
    now += .4
    submit.Triggered:fire(player.owner)
    assert(attempts == previous+1 and not prompt(player.site,"nookSubmit"))
    player.close()
    expectedReviews = 1
end

player = spawn("after-payment")
phase(player,"Completed")
assert(#seen == expectedReviews and not prompt(player.site,"nookSubmit"), "Rejoin repeated the payment UI")
local paid = assert(player.session.read())
assert(paid.wallet.dollars == 360 and paid.progression.xp == 90 and paid.progression.paintingXP == 0,
    "Rejoin did not preserve the one settled payout")
assert(paid.nookLightTested and paid.readingLight == "Cool")
assert(paid.renovationMask == string.rep("1",96))
assert(#paid.recentOperations == 1 and paid.revision == committed.revision)
assert(paid.renovationReceipt.operationId == operationId)
use(player,"nookReviewResult")
assert(attempts == previous+1 and #seen == expectedReviews+1)
local reopened = seen[expectedReviews+1]
assert(reopened.owner == player.owner and reopened.payload.operationId == operationId)
assert(reopened.payload.dollars == 360 and reopened.payload.xp == 90)
assert(reopened.payload.finish.masks[1] == paid.renovationMask and #reopened.pieces > 0)
assert(player.session.read().wallet.dollars == 360 and player.session.read().progression.xp == 90)
player.close()
print(if abandonPending
    then "PASS Nina service: new server recovered one settled payout after the old lease expired"
    else "PASS Nina service: real prompts, respawn, shelf/light restoration, one confirmed payout and rejoin review")
'''

modules = [
    ("OwnerPrompt.luau", "local OwnerPrompt = {}", "OwnerPrompt"),
    ("CourierScene.luau", "local Scene = {}", "Scene"),
    ("CabinetBench.luau", "local Cabinet = {}", "Cabinet"),
    ("ShelfBench.luau", "local Shelf = {}", "Shelf"),
    ("StoolBench.luau", "local Bench = {}", "Bench"),
    ("NookShelf.luau", "local Shelf = {}", "NookShelf"),
    ("RenovationService.luau", "local Service = {}", "Renovation"),
]
harness = geometry + fixture + "".join(module(*spec) for spec in modules)
for abandon_pending in (False, True):
    with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools", encoding="utf-8") as script:
        script.write(harness + f"\nlocal abandonPending = {str(abandon_pending).lower()}\n" + checks)
        script.flush()
        subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)

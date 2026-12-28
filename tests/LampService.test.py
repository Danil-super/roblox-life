#!/usr/bin/env python3
"""Exercise the real lamp and owner prompts with the real bilingual caption renderer."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def load_module(filename, marker, name):
    source = (ROOT / 'src/server' / filename).read_text()
    return f'\nlocal {name} = (function()\n{source[source.index(marker):]}\nend)()\n'


renderer = (ROOT / 'src/client/StoolPrompts.luau').read_text()
renderer = renderer[renderer.index('\tlocal function isBikeHint'):renderer.index('\tlocal function paint')]
fixture = r'''
local Profile = require("../src/server/Domain/Profile")
local Economy = require("../src/server/Domain/Economy")
local Config = require("../src/server/Domain/EconomyConfig")
local Lamp = require("../src/server/Domain/LampRepair")
local Strings = require("../src/shared/Strings")
local locale = "en"
local function language() return locale end
local now = 0
local os = { clock=function() return now end, time=function() return 1000+math.floor(now) end }
local function signal()
    local handlers = {}
    return {
        Connect=function(_,fn) table.insert(handlers,fn) end,
        fire=function(_,...) for _,fn in handlers do fn(...) end end,
    }
end
local vector = {}
local function point(x,y,z)
    return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},vector)
end
vector.__add = function(a,b) return point(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
vector.__sub = function(a,b) return point(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
vector.__mul = function(a,b) return point(a.X*b,a.Y*b,a.Z*b) end
local Vector3 = {new=point,one=point(1,1,1)}
local Vector2 = {new=function(x,y) return {X=x,Y=y} end}
local Color3 = {fromRGB=point}
local Enum = {Material={Metal=1,Neon=2},KeyCode={F="F"},GamepadKeyCode={ButtonY="Y"},
    RaycastFilterType={Exclude=1}}
local RaycastParams = {new=function() return {} end}
local objects = {}
local Instance = {new=function(class)
    local obj = {Name=class,attributes={}}
    table.insert(objects,obj)
    function obj:SetAttribute(key,val) self.attributes[key]=val end
    function obj:GetAttribute(key) return self.attributes[key] end
    function obj:IsA(key) return class==key or (class=="Part" and key=="BasePart") end
    function obj:FindFirstChild(name)
        for _,child in objects do if child.Parent==self and child.Name==name then return child end end
    end
    function obj:FindFirstChildOfClass(key)
        for _,child in objects do if child.Parent==self and child:IsA(key) then return child end end
    end
    function obj:IsDescendantOf(parent)
        local ancestor=self.Parent
        while ancestor do
            if ancestor==parent then return true end
            ancestor=ancestor.Parent
        end
        return false
    end
    function obj:ClearAllChildren()
        for _,child in objects do if child.Parent==self then child.Parent=nil end end
    end
    if class=="ProximityPrompt" then
        obj.PromptButtonHoldBegan,obj.Triggered=signal(),signal()
    end
    return obj
end}
local workspace = Instance.new("Folder")
function workspace:Raycast() return nil end
local char = Instance.new("Model"); char.Parent = workspace
local root = Instance.new("Part"); root.Name,root.Parent = "HumanoidRootPart",char
local hum = Instance.new("Humanoid"); hum.Health,hum.Parent = 100,char
local owner = {UserId=18,Character=char,GetAttribute=function() return "Ready" end}
local Players = {GetPlayers=function() return {owner} end}; owner.Parent = Players
local home = {model=Instance.new("Model"),origin=point(0,0,0)}; home.model.Parent=workspace
local data=Profile.new(18); data.onboarding={completed=true,step="DONE"}
local calls=0
local profiles
profiles = {
    changed=signal(),
    home=function(player) return if player==owner then home else nil end,
    read=function(player) return if player==owner then data else nil end,
    change=function(player,mutate,guard)
        assert(player==owner and guard() and mutate(data), "Valid lamp handover did not settle")
        calls+=1
        profiles.changed:fire(owner)
    end,
}
'''
checks = r'''
Service.start(profiles)
assert(not home.model:FindFirstChild("LampBench"), "Lamp unlocked before first door handover")
assert(Economy.repairDoor(data,1,1), "Fixture could not confirm first door handover")
profiles.changed:fire(owner)
local bench=assert(home.model:FindFirstChild("LampBench"))
local station=assert(bench:FindFirstChild("WorkPoint"));root.Position=station.Position
local light=assert(bench:FindFirstChild("Lens"):FindFirstChildOfClass("PointLight"))
local function use(key)
    local prompt
    for _,obj in objects do
        if obj.Parent==station and obj:GetAttribute("ActionKey")==key then prompt=obj;break end
    end
    assert(prompt, "Missing lamp action: "..key)
    prompt.PromptButtonHoldBegan:fire(owner);now+=0.4;prompt.Triggered:fire(owner)
    return prompt
end
local function cue(first,second,cause,signalName,reason)
    local n=0
    for _,prompt in objects do
        if prompt.Parent==station then
            local action=prompt:GetAttribute("ActionKey")
            assert(action==first or action==second, "Retry changed the available choices")
            n+=1
            for _,id in {"en","ru"} do
                locale=id
                localize(prompt)
                local idx=if id=="en" then 1 else 2
                local text=prompt.ObjectText
                local function contains(chunk) return string.find(text,chunk[idx],1,true)~=nil end
                assert(contains(cause) and (if reason then contains(reason) else contains(signalName)),
                    "Retry lost the written cue or error in "..id..": "..text)
            end
        end
    end
    assert(n==2, "Diagnosis or module selection lost one of its choices")
end
for sequence=1,2 do
    local before,xp=data.wallet.dollars,data.progression.xp
    local first=sequence==1
    local cause=if first then {"light module","световой модуль"} else {"control module","модуль управления"}
    local signalName=if first then {"Amber","Янтарный"} else {"Blue","Синий"}
    use("lampAccept");use("lampInspect")
    assert(bench:GetAttribute("Phase")=="Diagnose", "Lamp did not reach diagnosis")
    cue("lampTraceEmitter","lampTraceControl",cause,signalName)
    use(if first then "lampTraceControl" else "lampTraceEmitter")
    assert(bench:GetAttribute("Phase")=="Diagnose", "Wrong check advanced work")
    cue("lampTraceEmitter","lampTraceControl",cause,signalName,{"Wrong check","Не та проверка"})
    use(if first then "lampTraceEmitter" else "lampTraceControl")
    use(if first then "lampFitControl" else "lampFitEmitter")
    assert(bench:GetAttribute("Phase")=="Replace", "Wrong part advanced work")
    cue("lampFitEmitter","lampFitControl",cause,signalName,{"Wrong part","Не та деталь"})
    use(if first then "lampFitEmitter" else "lampFitControl")
    assert(not light.Enabled and bench:GetAttribute("Phase")=="Low", "Lamp skipped low test")
    use("lampLow")
    assert(light.Enabled and light.Brightness==0.7 and bench:GetAttribute("Phase")=="High", "Low test failed")
    use("lampHigh")
    assert(light.Enabled and light.Brightness==2 and bench:GetAttribute("Phase")=="Submit", "High test failed")
    assert(data.wallet.dollars==before and data.progression.xp==xp and calls==sequence-1, "Tests paid before handover")
    local submit=use("lampSubmit")
    submit.PromptButtonHoldBegan:fire(owner);now+=0.4;submit.Triggered:fire(owner)
    assert(bench:GetAttribute("Phase")=="Paid" and calls==sequence and data.lampsRepaired==sequence,
        "Lamp was not handed over exactly once")
    assert(data.wallet.dollars==before+90 and data.progression.xp==xp+22, "Unexpected payout for lamp")
end
print("PASS lamp service: unlock, bilingual retry cues on both faults, low/high and one payout each")
'''
modules = load_module('OwnerPrompt.luau', 'local OwnerPrompt = {}', 'OwnerPrompt') + load_module(
    'LampService.luau', 'local Service = {}', 'Service'
)
with tempfile.NamedTemporaryFile('w', suffix='.luau', dir=ROOT / '.tools', encoding='utf-8') as script:
    script.write(fixture + renderer + modules + checks)
    script.flush()
    subprocess.run([str(ROOT / '.tools/bin/luau'), script.name], cwd=ROOT, check=True)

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
local WorkPlan = require("../src/shared/RepairWorkPlan")
local OfferPreview = require("../src/shared/DistrictOfferPreview")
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
local status = "Ready"
local owner = {UserId=18,Character=char,GetAttribute=function() return status end}
local Players = {GetPlayers=function() return {owner} end, PlayerRemoving=signal()}; owner.Parent = Players
local remote = {OnServerEvent=signal(),IsA=function(_,kind) return kind=="RemoteEvent" end}
local RS = {WaitForChild=function(_,name) assert(name=="DistrictJobCommand");return remote end}
local tokens = 0
local Http = {GenerateGUID=function(_,braces) assert(not braces);tokens+=1;return "lamp-attempt-"..tokens end}
local home = {model=Instance.new("Model"),origin=point(0,0,0)}; home.model.Parent=workspace
local data=Profile.new(18); data.onboarding={completed=true,step="DONE"}
local calls=0
local available, loseAcknowledgement = true, false
local duringChange
local profiles
profiles = {
    changed=signal(),
    home=function(player) return if player==owner then home else nil end,
    read=function(player) return if player==owner and available then data else nil end,
    change=function(player,mutate,guard)
        if duringChange then duringChange() end
        assert(player==owner and guard() and mutate(data), "Valid lamp handover did not settle")
        calls+=1
        if loseAcknowledgement then
            available=false
        else
            profiles.changed:fire(owner)
        end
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
local function findPrompt(key)
    for _,obj in objects do
        if obj.Parent==station and obj:GetAttribute("ActionKey")==key then return obj end
    end
    error("Missing lamp action: "..key)
end
local function checkPlan()
    local phase=bench:GetAttribute("Phase")
    if phase=="Offer" or phase=="Paid" then
        assert(not bench:GetAttribute("RepairPlan") and not bench:GetAttribute("RepairRound"),"Terminal lamp retained an active plan")
        local preview=assert(OfferPreview.evaluate({raw=bench:GetAttribute("OfferPreview"),kind="Lamp",phase=phase,stage=phase,
            key=bench:GetAttribute("OfferPreviewKey"),quote=bench:GetAttribute("OfferPay"),token=bench:GetAttribute("CancelToken")}),
            "Actual lamp did not publish a neutral prospective quote")
        assert(preview.quote==Config.lampPay.dollars and preview.steps[4]=="lampPlanLow" and preview.steps[5]=="lampPlanHigh"
            and preview.steps[6]=="lampPlanSubmit","Lamp prospective stages mismatch")
        assert(not preview.raw:find("emitter",1,true) and not preview.raw:find("control",1,true),"Offer disclosed hidden lamp fault")
        return
    end
    assert(not bench:GetAttribute("OfferPreview") and not bench:GetAttribute("OfferPreviewKey"),"Active lamp retained prospective details")
    return assert(WorkPlan.evaluate({raw=bench:GetAttribute("RepairPlan"),token=bench:GetAttribute("CancelToken"),
        kind="Lamp",phase=phase,round=bench:GetAttribute("RepairRound"),paired=nil,quote=bench:GetAttribute("OfferPay"),
        action=bench:GetAttribute("RouteAction")}),"Active lamp snapshot disagrees with actual station")
end
checkPlan()
local function use(key)
    local prompt=findPrompt(key)
    prompt.PromptButtonHoldBegan:fire(owner);now+=0.4;prompt.Triggered:fire(owner)
    checkPlan()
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
    local before,xp,reputation=data.wallet.dollars,data.progression.xp,data.progression.reputation
    local first=sequence==1
    local cause=if first then {"light module","световой модуль"} else {"control module","модуль управления"}
    local signalName=if first then {"Amber","Янтарный"} else {"Blue","Синий"}
    use("lampAccept");assert(type(bench:GetAttribute("RepairPlan"))=="string","Active lamp has no coherent repair plan");use("lampInspect")
    assert(bench:GetAttribute("Phase")=="Diagnose", "Lamp did not reach diagnosis")
    cue("lampTraceEmitter","lampTraceControl",cause,signalName)
    local diagnosisPlan=bench:GetAttribute("RepairPlan")
    use(if first then "lampTraceControl" else "lampTraceEmitter")
    assert(bench:GetAttribute("RepairPlan")==diagnosisPlan,"Wrong signal advanced plan")
    assert(bench:GetAttribute("Phase")=="Diagnose", "Wrong check advanced work")
    cue("lampTraceEmitter","lampTraceControl",cause,signalName,{"Wrong check","Не та проверка"})
    use(if first then "lampTraceEmitter" else "lampTraceControl")
    local partPlan=bench:GetAttribute("RepairPlan")
    use(if first then "lampFitControl" else "lampFitEmitter")
    assert(bench:GetAttribute("RepairPlan")==partPlan,"Wrong module advanced plan")
    assert(bench:GetAttribute("Phase")=="Replace", "Wrong part advanced work")
    cue("lampFitEmitter","lampFitControl",cause,signalName,{"Wrong part","Не та деталь"})
    use(if first then "lampFitEmitter" else "lampFitControl")
    assert(not light.Enabled and bench:GetAttribute("Phase")=="Low", "Lamp skipped low test")
    assert(checkPlan().checked==0,"Fitting module was counted as light test")
    use("lampLow")
    assert(checkPlan().checked==1 and checkPlan().current==5,"Low test must not complete high test")
    assert(light.Enabled and light.Brightness==0.7 and bench:GetAttribute("Phase")=="High", "Low test failed")
    use("lampHigh")
    assert(checkPlan().checked==2 and checkPlan().current==6,"Two light tests still require separate handover")
    assert(light.Enabled and light.Brightness==2 and bench:GetAttribute("Phase")=="Submit", "High test failed")
    assert(data.wallet.dollars==before and data.progression.xp==xp and data.progression.reputation==reputation and calls==sequence-1, "Tests paid before handover")
    local submit=use("lampSubmit")
    submit.PromptButtonHoldBegan:fire(owner);now+=0.4;submit.Triggered:fire(owner)
    assert(bench:GetAttribute("Phase")=="Paid" and calls==sequence and data.lampsRepaired==sequence,
        "Lamp was not handed over exactly once")
    assert(data.wallet.dollars==before+90 and data.progression.xp==xp+22 and data.progression.reputation==reputation+1, "Lamp must award reputation with confirmed payout, without penalizing corrected diagnosis")
end
print("PASS lamp service: unlock, bilingual retry cues on both faults, low/high and one payout each")

assert(bench:GetAttribute("CancelToken")==nil, "Paid lamp still exposed an abandonment token")
local baseline=Profile.copy(data)
local function unchanged()
    assert(calls==2 and data.wallet.dollars==baseline.wallet.dollars
        and data.progression.xp==baseline.progression.xp
        and data.progression.reputation==baseline.progression.reputation
        and data.lampsRepaired==baseline.lampsRepaired and data.schemaVersion==baseline.schemaVersion
        and data.revision==baseline.revision and #data.recentOperations==#baseline.recentOperations,
        "An abandonment changed the confirmed profile")
    for i,receipt in baseline.recentOperations do
        assert(receipt.operationId==data.recentOperations[i].operationId, "A receipt changed")
    end
end
local actions={"lampAccept","lampInspect","lampTraceEmitter","lampFitEmitter","lampLow","lampHigh"}
local stages={"Inspect","Diagnose","Replace","Low","High","Submit"}
local lastToken
local function abandon(actor, token, action)
    remote.OnServerEvent:fire(actor,action or "abandonLamp",token)
end
for target,stage in stages do
    for i=1,target do use(actions[i]) end
    local token=bench:GetAttribute("CancelToken")
    assert(bench:GetAttribute("Phase")==stage and type(token)=="string" and token~=lastToken,
        "An active lamp attempt must publish a fresh token")
    local nextPrompt=findPrompt(if target<#actions then actions[target+1] else "lampSubmit")
    abandon(owner,lastToken);abandon({},token);abandon(owner,token,"abandonDoor")
    abandon(owner,{token=token});abandon(owner,string.rep("x",100))
    status="Saving";abandon(owner,token);status="Ready"
    available=false;abandon(owner,token);available=true
    hum.Health=0;abandon(owner,token);hum.Health=100
    home.model.Parent=nil;bench.Parent=nil;abandon(owner,token);home.model.Parent=workspace;bench.Parent=home.model
    assert(bench:GetAttribute("Phase")==stage and bench:GetAttribute("CancelToken")==token,
        "An invalid, stale, unavailable or foreign request changed the attempt")
    unchanged()
    nextPrompt.PromptButtonHoldBegan:fire(owner)
    -- The phone intentionally works away from the workbench, not from a prompt.
    root.Position=station.Position+Vector3.new(25,0,0)
    abandon(owner,token)
    assert(not bench:GetAttribute("RepairPlan") and not bench:GetAttribute("RepairRound"),"Canceled lamp retained old plan")
    assert(bench:GetAttribute("Phase")=="Offer" and bench:GetAttribute("CancelToken")==nil
        and bench:GetAttribute("RouteAction")==nil and findPrompt("lampAccept") and not light.Enabled
        and bench:FindFirstChild("Lens").Material==Enum.Material.Metal,
        "Cancellation did not restore the idle lamp without a leftover route or light")
    root.Position=station.Position
    now+=0.4;nextPrompt.Triggered:fire(owner)
    abandon(owner,token)
    assert(bench:GetAttribute("Phase")=="Offer", "An old hold or repeated cancel restarted work")
    lastToken=token
    unchanged()
end
for _,action in actions do use(action) end
local token=bench:GetAttribute("CancelToken")
duringChange=function()
    -- Block the same token even if the profile happens to be exposed before Save yields.
    abandon(owner,token)
    assert(bench:GetAttribute("Phase")=="Submit", "An overlapping cancel reset a settling handover")
end
loseAcknowledgement=true
local paidPrompt=use("lampSubmit")
duringChange=nil
assert(not available and calls==3 and data.lampsRepaired==3
    and bench:GetAttribute("Phase")=="Submit", "Fixture must leave the handover outcome unconfirmed")
abandon(owner,token)
assert(bench:GetAttribute("Phase")=="Submit", "Missing acknowledgement was treated as a failed payment")
available=true
abandon(owner,token)
assert(not bench:GetAttribute("RepairPlan") and not bench:GetAttribute("RepairRound"),"Recovered paid lamp retained plan")
assert(bench:GetAttribute("Phase")=="Paid" and bench:GetAttribute("CancelToken")==nil
    and data.wallet.dollars==baseline.wallet.dollars+90 and data.progression.xp==baseline.progression.xp+22
    and data.progression.reputation==baseline.progression.reputation+1 and #data.recentOperations==#baseline.recentOperations+1 and calls==3,
    "Cancel raced a confirmed payout instead of reconciling Paid")
paidPrompt.PromptButtonHoldBegan:fire(owner);now+=0.4;paidPrompt.Triggered:fire(owner)
assert(calls==3 and bench:GetAttribute("Phase")=="Paid" and data.progression.reputation==baseline.progression.reputation+1, "Old payout prompt ran again")
use("lampAccept");local fourth=bench:GetAttribute("CancelToken")
assert(fourth~=token and bench:GetAttribute("Phase")=="Inspect")
Players.PlayerRemoving:fire(owner);abandon(owner,fourth)
assert(bench:GetAttribute("Phase")=="Inspect", "Removed player's handler stayed active")
print("PASS lamp abandonment: all active phases, old prompts/tokens, no wallet writes and paid recovery")
'''
modules = load_module('OwnerPrompt.luau', 'local OwnerPrompt = {}', 'OwnerPrompt') + load_module(
    'LampService.luau', 'local Service = {}', 'Service'
)
with tempfile.NamedTemporaryFile('w', suffix='.luau', dir=ROOT / '.tools', encoding='utf-8') as script:
    script.write(fixture + renderer + modules + checks)
    script.flush()
    subprocess.run([str(ROOT / '.tools/bin/luau'), script.name], cwd=ROOT, check=True)

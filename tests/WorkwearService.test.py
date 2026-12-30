#!/usr/bin/env python3
"""Exercise the actual workwear station, OwnerPrompt and model on a local engine fixture."""
from pathlib import Path
import json
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
settings = json.loads((ROOT / "default.project.json").read_text())["tree"]["ServerStorage"]["DevelopmentSettings"]
assert settings["WorkwearSalesEnabled"]["$properties"]["Value"] is False, "Sale writer enabled in standard build"


def wrap(path, marker, name):
    source = (ROOT / path).read_text()
    return f"\nlocal {name} = (function()\n{source[source.index(marker):]}\nend)()\n"


fixture = r'''
local Profile = require("../src/server/Domain/Profile")
local Catalog = require("../src/server/Domain/WorkwearCatalog")
local Workwear = require("../src/server/Domain/Workwear")
local Strings = require("../src/shared/Strings")
local clock, blocked = 0, false
local locale = "en"
local function language() return locale end
local os = { clock=function() return clock end, time=function() return 1000 end }
local function signal()
    local callbacks = {}
    return {
        Connect=function(_,fn)
            callbacks[fn]=true
            return {Disconnect=function() callbacks[fn]=nil end}
        end,
        Fire=function(_,...) for fn in table.clone(callbacks) do if callbacks[fn] then fn(...) end end end,
    }
end
local v = {}
local function point(x,y,z)
    return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},v)
end
v.__add=function(a,b) return point(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
v.__sub=function(a,b) return point(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
local Vector3, Vector2 = {new=point}, {new=point}
local Color3 = {fromRGB=point}
local frames = {}
frames.__mul=function(a,b) return setmetatable({p=a.p+b.p},frames) end
local CFrame = {new=function(p) return setmetatable({p=p},frames) end}
local RaycastParams = {new=function() return {} end}
local Enum = {Material={Fabric="Fabric", Metal="Metal"},RaycastFilterType={Exclude="Exclude"}}
local objects = {}
local Instance = {new=function(class)
    local obj = setmetatable({Name=class,attrs={},ChildAdded=signal(),ChildRemoved=signal()},{
        __index=function(self,key) if key=="Parent" then return rawget(self,"parent") end end,
        __newindex=function(self,key,value)
            if key~="Parent" then rawset(self,key,value); return end
            local before=rawget(self,"parent")
            rawset(self,"parent",value)
            if before then before.ChildRemoved:Fire(self) end
            if value then value.ChildAdded:Fire(self) end
        end,
    })
    table.insert(objects,obj)
    function obj:SetAttribute(key,val) self.attrs[key]=val end
    function obj:GetAttribute(key) return self.attrs[key] end
    function obj:IsA(key) return key==class or (key=="BasePart" and class=="Part") end
    function obj:GetChildren()
        local children={}
        for _,child in objects do if child.Parent==self then table.insert(children,child) end end
        return children
    end
    function obj:FindFirstChild(name)
        for _,child in self:GetChildren() do if child.Name==name then return child end end
    end
    function obj:FindFirstChildOfClass(key)
        for _,child in self:GetChildren() do if child:IsA(key) then return child end end
    end
    function obj:IsDescendantOf(ancestor)
        local at=self.Parent
        while at do if at==ancestor then return true end; at=at.Parent end
        return false
    end
    function obj:Destroy()
        for _,child in self:GetChildren() do child:Destroy() end
        self.Parent=nil
        self.destroyed=true
    end
    if class=="ProximityPrompt" then
        obj.Triggered, obj.PromptButtonHoldBegan = signal(),signal()
    end
    return obj
end}
local workspace=Instance.new("Folder")
function workspace:Raycast() return if blocked then {} else nil end
local function newCharacter(torsoName)
    local char=Instance.new("Model"); char.Parent=workspace
    local body=Instance.new("Part")
    body.Name,body.Size,body.CFrame,body.Parent=torsoName,point(2,2,1),CFrame.new(point(0,0,0)),char
    local hum=Instance.new("Humanoid"); hum.Health,hum.Parent=100,char
    local root=Instance.new("Part"); root.Name,root.Position,root.Parent="HumanoidRootPart",point(0,0,0),char
    local shirt=Instance.new("Shirt"); shirt.Name,shirt.ShirtTemplate,shirt.Parent="OriginalShirt","original",char
    return char,body,root,shirt
end
local character, torso, root, shirt = newCharacter("UpperTorso")
local owner={UserId=41,Character=character,CharacterAdded=signal(),CharacterRemoving=signal(),
    CharacterAppearanceLoaded=signal(),GetAttribute=function() return "Ready" end}
local foreign={UserId=42}
local Players={GetPlayers=function()return {owner} end,PlayerAdded=signal(),PlayerRemoving=signal()}
owner.Parent,foreign.Parent=Players,Players
local home={origin=point(0,0,0),model=Instance.new("Model")}
home.model.Parent=workspace
local playerData=Profile.new(41)
local writes=0
local changed=signal()
local profiles={
    changed=changed,
    home=function(player) return if player==owner then home else nil end,
    read=function(player) return if player==owner then Profile.copy(playerData) else nil end,
    change=function(player,mutate,guard)
        assert(player==owner,"Foreign profile mutation")
        if not guard() then return false end
        local draft=Profile.copy(playerData)
        if not mutate(draft) then return false end
        playerData=Profile.copy(draft)
        writes+=1
        changed:Fire(player)
        return true
    end,
}
local function ready()
    playerData.onboarding={step="DONE",completed=true}
    playerData.wallet.dollars=200
end
local function locker()
    return home.model:FindFirstChild("WorkwearLocker")
end
local function currentPrompt()
    return assert(locker()):FindFirstChild("ApronLocker"):FindFirstChild("WorkwearAction")
end
local function hold(prompt, actor, elapsed)
    prompt.PromptButtonHoldBegan:Fire(actor)
    clock+=elapsed or .35
    prompt.Triggered:Fire(actor)
end
local function inspectApron(char, expectedTorso)
    local result
    for _,child in char:GetChildren() do
        if child.Name=="NeighborhoodWorkwear" then
            assert(not result,"Workwear duplicated on one avatar")
            result=child
            assert(#child:GetChildren()==7,"Unexpected wearable mesh part count")
            for _,part in child:GetChildren() do
                local weld=part:FindFirstChildOfClass("WeldConstraint")
                assert(weld and weld.Part0==expectedTorso and weld.Part1==part,"Wearable welded to wrong body part")
                assert(part.Massless and not part.CanCollide and not part.CanTouch and not part.CanQuery
                    and not part.Anchored,"A cosmetic changes avatar physics")
            end
        end
    end
    return result
end
'''
normal = r'''
Service.start(profiles,true)
assert(not locker(),"Workwear must not distract during onboarding")
ready()
playerData.wallet.dollars=40
profiles.changed:Fire(owner)
local prompt=currentPrompt()
root.Position=prompt.Parent.Position
localize(prompt)
assert(prompt.ActionText=="Buy apron" and prompt.ObjectText=="Need $80 more","Price shortfall not rendered")
hold(prompt,owner)
assert(writes==0 and playerData.wallet.dollars==40,"Unaffordable sale changed profile")
playerData.wallet.dollars=200
profiles.changed:Fire(owner)
prompt=currentPrompt()
root.Position=prompt.Parent.Position
locale="ru";localize(prompt)
assert(prompt.ActionText=="Купить фартук" and prompt.ObjectText=="Рабочий фартук · $120", "Missing RU garment price")
hold(prompt,foreign)
hold(prompt,owner,.1)
blocked=true;hold(prompt,owner);blocked=false
local near=root.Position
root.Position=point(50,5,50);hold(prompt,owner);root.Position=near
assert(writes==0,"Ownership/hold/distance/wall checks did not guard payment")
hold(prompt,owner)
assert(writes==1 and playerData.wallet.dollars==80 and playerData.workwear and not playerData.workwear.equipped)
hold(prompt,owner)
assert(writes==1,"A stale purchase prompt charged again")
assert(not inspectApron(character,torso),"Purchase silently equipped the apron")
prompt=currentPrompt()
locale="en";localize(prompt)
assert(prompt.ActionText=="Put on apron")
hold(prompt,owner)
assert(writes==2 and playerData.wallet.dollars==80 and playerData.workwear.equipped)
local first=assert(inspectApron(character,torso))
owner.CharacterAppearanceLoaded:Fire(character)
profiles.changed:Fire(owner)
assert(inspectApron(character,torso)==first and writes==2,"Unchanged profile reconstructed or charged for the apron")
local before=locker()
home={origin=point(0,0,0), model=Instance.new("Model")};home.model.Parent=workspace
profiles.changed:Fire(owner)
assert(before.destroyed and locker() and inspectApron(character,torso)==first,"Room change stranded a locker or replaced the apron")
assert(shirt.Parent==character and shirt.ShirtTemplate=="original","Avatar clothing was overwritten")
owner.CharacterRemoving:Fire(character)
profiles.changed:Fire(owner) -- lease refresh before Roblox clears the old Character property
assert(not inspectApron(character,torso) and shirt.Parent==character)
local newChar,newTorso,newRoot,newShirt=newCharacter("Torso")
owner.Character=newChar
owner.CharacterAdded:Fire(newChar)
owner.CharacterAppearanceLoaded:Fire(newChar)
local equipped=assert(inspectApron(newChar,newTorso),"R6 respawn lost the outfit")
assert(writes==2,"R6 respawn wrote the profile")
owner.CharacterRemoving:Fire(character)
assert(inspectApron(newChar,newTorso)==equipped and writes==2,"Late removal of the old avatar detached new workwear")
newRoot.Position=currentPrompt().Parent.Position
hold(currentPrompt(),owner)
assert(writes==3 and not inspectApron(newChar,newTorso) and newShirt.Parent==newChar
    and newShirt.ShirtTemplate=="original" and not playerData.workwear.equipped,
    "Unequip changed base avatar, caused double writes or lost ownership")
Players.PlayerRemoving:Fire(owner)
assert(not locker(),"Locker left behind on disconnect")
'''
disabled = r'''
ready()
Service.start(profiles,false)
assert(not locker() and playerData.schemaVersion==3,"Disabled sales created an unowned station or upgraded schema")
assert(Workwear.buy(playerData,1000) and Workwear.setEquipped(playerData,true),"Missing previously saved fixture")
playerData=Profile.copy(playerData)
profiles.changed:Fire(owner)
assert(inspectApron(character,torso) and playerData.wallet.dollars==80,"Disabling sales lost saved outfit")
local prompt=currentPrompt()
assert(prompt:GetAttribute("ActionKey")=="workwearRemove","Disabled sales stopped use of an owned item")
root.Position=prompt.Parent.Position
hold(prompt,owner)
assert(not inspectApron(character,torso) and not playerData.workwear.equipped and playerData.wallet.dollars==80)
hold(currentPrompt(),owner)
assert(inspectApron(character,torso) and playerData.workwear.equipped and writes==2
    and playerData.wallet.dollars==80,"Disabled sales must permit putting on an owned item without buying")
'''
renderer = (ROOT / "src/client/StoolPrompts.luau").read_text()
renderer = renderer[renderer.index("\tlocal function isBikeHint"):renderer.index("\tlocal function paint")]
body = (
    fixture
    + wrap("src/server/OwnerPrompt.luau", "local OwnerPrompt = {}", "OwnerPrompt")
    + wrap("src/server/WorkwearModel.luau", "local Model = {}", "Model")
    + wrap("src/server/WorkwearService.luau", "type Locker", "Service")
    + renderer
)
for case in (normal, disabled):
    with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools") as script:
        script.write(body + "\n" + case)
        script.flush()
        subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)
print("PASS WorkwearService: real prompt path, bilingual display, wear/remove, avatar isolation, respawn and disabled sales")

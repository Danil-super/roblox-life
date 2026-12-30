#!/usr/bin/env python3
"""Exercise actual cover adapter with real configured client-chair geometry and prompt callbacks."""
from pathlib import Path
import ast
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
tree = ast.parse((ROOT / "tests/ClientDecorModels.test.py").read_text())
header = next(ast.literal_eval(n.value) for n in tree.body if isinstance(n, ast.Assign)
              and any(isinstance(t, ast.Name) and t.id == "header" for t in n.targets))
header += r'''
local Painting=require("../src/server/Domain/Painting")
local Config=require("../src/shared/PaintConfig")
local Rules=require("../src/server/Domain/RoomRules")
local Players={};local now=0
local os={clock=function()return now end}
local function signal()local e={fn=function()end};function e:Connect(fn)self.fn=fn end;return e end
local vm={};vm.__sub=function(a,b)return Vector3.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
vm.__index=function(v,k)if k=="Magnitude"then return math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z)end end
Vector3.new=function(x,y,z)return setmetatable({X=x,Y=y,Z=z},vm)end
meta.__index={
 PointToObjectSpace=function(cf,v)local d={v.X-cf.p[1],v.Y-cf.p[2],v.Z-cf.p[3]};local p={0,0,0};for i=1,3 do for j=1,3 do p[i]+=cf.r[j][i]*d[j]end end;return Vector3.new(table.unpack(p))end,
}
local baseNew=Instance.new
Instance.new=function(kind)
 local n=baseNew(kind)
 n.PromptButtonHoldBegan,n.PromptButtonHoldEnded,n.Triggered=signal(),signal(),signal()
 function n:IsA(k)return self.ClassName==k or(k=="BasePart"and (self.ClassName=="Part"or self.ClassName=="Seat"))end
 function n:GetAttribute(k)return self.attributes[k]end
 function n:FindFirstChild(name)for _,o in self:GetChildren()do if o.Name==name then return o end end end
 function n:IsDescendantOf(root)local p=self.Parent;while p do if p==root then return true end;p=p.Parent end;return false end
 function n:GetPivot()return self.pivot end
 function n:FindFirstChildOfClass(k)for _,o in self:GetChildren()do if o.ClassName==k then return o end end end
 setmetatable(n,{__index=function(o,k)if k=="Position"and o.CFrame then return Vector3.new(table.unpack(o.CFrame.p))end end})
 return n
end
Enum.Material.Fabric=2;Enum.Material.Wood=3;Enum.Material.WoodPlanks=4
Enum.Material.Leather=5;Enum.PartType.Cylinder=2
Enum.RaycastFilterType={Exclude=1}
local blocked=false
local workspace=Instance.new("Model")
function workspace:Raycast()return if blocked then {}else nil end
local RaycastParams={new=function()return{}end}
'''
factory = (ROOT / "src/assets/FurnitureModels.luau").read_text()
# Actual model factory with inventory finish dependency intact (using the pure module).
factory = factory[factory.index("local Models = {}"):factory.rindex("return Models")]
header += 'local Finishes=require("../src/shared/FurnitureFinishes")\n'
scene = (ROOT / "src/server/PaintFurnitureCover.luau").read_text()
scene = scene[scene.index("local Scene = {}"):scene.rindex("\nreturn Scene")]
checks = r'''
assert(Scene.validConfiguration(),"Existing qualified client style no longer has the chair")
local room=Instance.new("Model");room.Parent=workspace;room:SetAttribute("OwnerUserId",7)
room:SetAttribute("ClientStyle","sunroom")
local floor=Instance.new("Part");floor.Name,floor.Size,floor.CFrame,floor.Parent="Floor",Vector3.new(32,1,24),CFrame.new(64,-.5,128)*CFrame.Angles(0,math.pi,0),room
local decor=Instance.new("Folder");decor.Name,decor.Parent="ClientDecor",room
local frame=floor.CFrame*CFrame.new(0,.5,0)
local spec=Styles.sunroom.furniture[2]
local chair=assert(Models.create(spec.id),"Actual chair construction failed")
chair.Name="Decor2";chair:PivotTo(frame*CFrame.new(spec.x,0,spec.z));chair.Parent=decor
local staleChair=chair
local function character()
 local char=Instance.new("Model");char.Parent=workspace
 local hum=Instance.new("Humanoid");hum.Health=100;hum.Parent=char
 local root=Instance.new("Part");root.Name,root.CFrame,root.Parent="HumanoidRootPart",frame, char
 return char,hum,root
end
local char,hum,root=character()
local owner={UserId=7,Parent=Players,Character=char,GetAttribute=function()return "Ready"end}
local foreign={UserId=8,Parent=Players,Character=char,GetAttribute=function()return "Ready"end}
local function newWork(enabled,id)
 local w=Painting.new("job",id,0,Config,{primary="mint",secondary="rose"},nil,true,enabled)
 assert(Painting.step(w,"inspect",nil,0,true),"Inspect failed")
 for i=1,3 do
  assert(Painting.beginPreparation(w,i,2*i,true),"Scrape begin")
  assert(Painting.finishPreparation(w,i,2*i+1,true),"Scrape finish")
 end
 return w
end
local work=newWork(false,"off")
local allowed,changes=true,0
local api;api=Scene.attach(room,owner,function()return if allowed then work else nil end,function()changes+=1;api.update(work,work.phase,true)end)
api.update(work,"Prepare",true)
assert(not room:FindFirstChild("FurnitureProtection"),"OFF feature created scene")
work=newWork(true,"on")
api.update(work,"Prepare",true)
local folder=assert(room:FindFirstChild("FurnitureProtection"),"No cover scene")
assert(#folder:GetChildren()==7,"Unbounded or missing cloth geometry")
local pack=folder:FindFirstChild("ClothPack")
local marker=folder:FindFirstChild("ChairCoverPoint")
local take=pack:FindFirstChild("PickupCoverCloth")
local cover=marker:FindFirstChild("CoverClientChair")
assert(take.Enabled and not cover.Enabled and pack.Transparency==0 and marker.Transparency==1,"Cover exposed before pickup")
local count=#pool;api.update(work,"Prepare",true);assert(#pool==count,"Sync recreated geometry")
for _,p in folder:GetChildren()do
 assert(p.Anchored and not p.CanCollide and not p.CanTouch and not p.CanQuery and not p.CastShadow,"Decor affects physics")
 if p.Name:sub(1,5)=="Cloth" and p~=pack then assert(p.Transparency==1,"Cover prematurely visible")end
end
local function stand(target)root.CFrame=target.CFrame*CFrame.new(0,2,1)end
stand(pack)
now=8
take.PromptButtonHoldBegan.fn(foreign);now=9;take.Triggered.fn(foreign)
take.Triggered.fn(owner);assert(changes==0,"Foreign or unheld pickup advanced")
take.PromptButtonHoldBegan.fn(owner);now=9.1;take.Triggered.fn(owner);assert(changes==0,"Instant pickup advanced")
now=9.2;take.PromptButtonHoldBegan.fn(owner);now=9.3;take.PromptButtonHoldEnded.fn(owner)
now=10;take.Triggered.fn(owner);assert(changes==0,"Early-aborted pickup accepted a delayed trigger")

now=10;take.PromptButtonHoldBegan.fn(owner);allowed=false;now=11;take.Triggered.fn(owner);allowed=true
assert(changes==0,"Unavailable pickup advanced")
now=12;take.PromptButtonHoldBegan.fn(owner);blocked=true;now=13;take.Triggered.fn(owner);blocked=false
assert(changes==0,"Obstructed pickup advanced")
now=14;take.PromptButtonHoldBegan.fn(owner);root.CFrame=CFrame.new(900,3,900);now=15;take.Triggered.fn(owner)
assert(changes==0,"Distant actor picked up cloth");stand(pack)
now=16;take.PromptButtonHoldBegan.fn(owner);local otherChar=character();owner.Character=otherChar;now=17;take.Triggered.fn(owner);owner.Character=char
assert(changes==0,"New character inherited pickup")
now=18;take.PromptButtonHoldBegan.fn(owner);hum.Health=0;now=19;take.Triggered.fn(owner);hum.Health=100
assert(changes==0,"Dead character took cloth")
now=20;take.PromptButtonHoldBegan.fn(owner);now=20.1;take.PromptButtonHoldEnded.fn(foreign)
now=20.8;take.PromptButtonHoldEnded.fn(owner);take.Triggered.fn(owner)
assert(changes==1 and Painting.coverStage(work)=="Cover"and not take.Enabled and cover.Enabled and pack.Transparency==1 and marker.Transparency<1,"Confirmed pickup wrong")
assert(not Painting.step(work,"prepare",nil,21,true),"Holding cloth skipped cover")
take.Triggered.fn(owner);assert(changes==1,"Repeated pickup advanced")
stand(marker)
now=22;cover.PromptButtonHoldBegan.fn(owner);now=27;cover.Triggered.fn(owner);assert(changes==1,"Expired cover advanced")
now=28;cover.PromptButtonHoldBegan.fn(owner);chair.Parent=nil;now=29;cover.Triggered.fn(owner);chair.Parent=decor
assert(changes==1,"Removed target accepted")
now=30;cover.PromptButtonHoldBegan.fn(owner);work.workId="changed";now=31;cover.Triggered.fn(owner);work.workId="on";assert(changes==1,"Stale work cover advanced")
now=32;cover.PromptButtonHoldBegan.fn(owner);now=32.1;cover.PromptButtonHoldEnded.fn(owner)
now=32.8;cover.Triggered.fn(owner);assert(changes==1,"Early-aborted cover accepted a delayed trigger")
now=33;cover.PromptButtonHoldBegan.fn(owner);now=33.1;cover.PromptButtonHoldEnded.fn(foreign)
now=33.8;cover.PromptButtonHoldEnded.fn(owner);cover.Triggered.fn(owner)
assert(changes==2 and Painting.coverStage(work)=="Covered"and not cover.Enabled and marker.Transparency==1,"Confirmed cover failed")
local chairFrame=chair:GetPivot()
for _,p in folder:GetChildren()do
 if p~=pack and p~=marker then
  assert(p.Transparency==0,"Completed cloth invisible")
  local v=chairFrame:PointToObjectSpace(p.Position)
  assert(math.abs(v.X)<=2 and v.Y>1 and v.Y<4 and math.abs(v.Z)<2,"Cloth not placed on actual chair")
 end
end
assert(chair==staleChair and chair.Parent==decor and chair:FindFirstChild("Seat").Disabled,"Cover modified actual furniture")
cover.Triggered.fn(owner);assert(changes==2,"Repeated cover advanced")
assert(Painting.step(work,"prepare",nil,34,true),"Completed preparation did not unlock")
api.update(work,work.phase,true);assert(folder:FindFirstChild("ClothSeat").Transparency==0,"Cover disappeared before painting")
api.update(work,"SurfaceReady",true);assert(folder:FindFirstChild("ClothSeat").Transparency==0,"First check lost cover")
api.update(work,"Completed",true);assert(folder.dead and not room:FindFirstChild("FurnitureProtection"),"Completion retained cover")
cover.Triggered.fn(owner);assert(changes==2,"Old callback changed new work")
work=newWork(true,"new");chair.Parent=nil
api.update(work,"Prepare",true);assert(not room:FindFirstChild("FurnitureProtection"),"Missing chair invented a target")
chair.Parent=decor
api.update(work,"Prepare",true);assert(room:FindFirstChild("FurnitureProtection") and Painting.coverStage(work)=="Pickup","New work inherited cover")
api.update(nil,"Inspect",false);assert(not room:FindFirstChild("FurnitureProtection"),"Death/release retained cover")
print("PASS PaintFurnitureCover: actual chair, two holds, owner/phase/time/LOS/character/stale guards, visible cloth and cleanup")
'''
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools") as f:
    f.write(header + factory + scene + checks)
    f.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), f.name], cwd=ROOT, check=True)

# Verify the actual JobService creation branch passes the same feature predicate to the
# work and its profile/character-specific callback, rather than only testing the helper.
job_source = (ROOT / "src/server/JobService.luau").read_text()
ensure = job_source[job_source.index("\tlocal function ensure("):
                    job_source.index("\n\tlocal function phaseOf(")]
ensure_header = r"""
local Painting=require("../src/server/Domain/Painting")
local Config=require("../src/shared/PaintConfig")
local Jobs=require("../src/server/Domain/Jobs")
local Profile=require("../src/server/Domain/Profile")
local EconomyConfig=require("../src/server/Domain/EconomyConfig")
local Geometry=require("../src/shared/PaintGeometry")
local Color3={fromRGB=function()return{}end,new=function()return{}end}
local serial=0
local HttpService={GenerateGUID=function()serial+=1;return "work-"..serial end}
local os={clock=function()return 0 end}
local function wall(size)return {Size={X=size.width,Y=size.height},IsA=function()return true end}end
local cloth={IsA=function()return true end}
local existingWall=wall({width=12,height=8})
local room={model={FindFirstChild=function(_,name)if name=="PaintableWall" then return existingWall elseif name=="Protection" then return cloth end end}}
local home={}
local World={createWorkplace=function()return room end}
local PaintWorksite={attach=function()return {}end}
local PaintWallFinish=PaintWorksite
local PaintPreparation={attach=function()return{}end}
local attachCount=0;local coverRead
local PaintFurnitureCover={attach=function(_,_,read)
 attachCount+=1;coverRead=read;return {update=function()return true end}
end}
local function decoration()return {prompt={Triggered={Connect=function()end}},apply=function()end}end
local ClientScene={create=decoration,configureWalls=function(_,_,id)
 local result={};for _,size in Geometry.layout(id) do table.insert(result,wall(size))end;return result
end}
local Renovation={attach=function()return function()end end};local Atelier=Renovation
local profile=Profile.new(3);profile.progression.paintingXP=470
profile.onboarding={step="DONE",completed=true}
assert(Jobs.accept(profile,"job","paint-sunroom-v1"),"Accept fixture failed")
local player={Character={}}
local profiles={read=function()return profile end,home=function()return home end}
local ctx={saving=false}
local contexts={[player]=ctx}
local function talk()end
local function preparationChanged()end
local advancedCover=false
-- Old wall proximity is deliberately false: the actual client chair is farther away.
local function eligible()return false end
"""
ensure_checks = r"""
ensure(player,ctx)
assert(attachCount==0 and Painting.coverStage(ctx.work)==nil,"Disabled flag created gated work")
ctx={saving=false};contexts[player]=ctx;advancedCover=true
ensure(player,ctx)
local work=ctx.work
assert(attachCount==1 and Painting.coverStage(work)=="Scrape","Enabled real advanced work missing")
assert(coverRead()==work,"Cover callback incorrectly required wall proximity")
ctx.saving=true;assert(coverRead()==nil,"Saving profile acted");ctx.saving=false
ctx.reviewing=true;assert(coverRead()==nil,"Reviewing profile acted");ctx.reviewing=false
local prior=player.Character;player.Character={};assert(coverRead()==nil,"New character inherited old hold");player.Character=prior
local priorProfile=profile;profile=nil;assert(coverRead()==nil,"Unavailable profile acted");profile=priorProfile
profile.jobs.active.status="Abandoned";assert(coverRead()==nil,"Abandoned order acted")
assert(Jobs.accept(profile,"different","paint-mint-v1"),"Alternate fixture accept failed")
assert(coverRead()==nil,"Prior work attached to a different accepted ID")
ensure(player,ctx)
assert(Painting.coverStage(ctx.work)==nil,"Unrelated offer gained cover")
profile=Profile.new(4);profile.progression.paintingXP=470
assert(Jobs.accept(profile,"novice","paint-sunroom-v1"),"High XP fixture before onboarding failed")
ensure(player,ctx);assert(Painting.coverStage(ctx.work)==nil,"Feature modified pre-onboarding high-XP player")
print("PASS PaintFurnitureCover JobService: actual ensure, flag-off baseline, qualified work and scoped callback")
"""
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools") as f:
    f.write(ensure_header + ensure + ensure_checks)
    f.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), f.name], cwd=ROOT, check=True)

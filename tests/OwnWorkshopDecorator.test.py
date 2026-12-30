#!/usr/bin/env python3
"""Run actual detached renderer, shape, workshop and furniture against engine fixture."""
import ast
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
# Reuse the original actual model fixture's CFrame and Instance API support.
base = ast.parse((ROOT / "tests/ClientDecorModels.test.py").read_text())
header = next(ast.literal_eval(n.value) for n in base.body if isinstance(n, ast.Assign)
              and any(isinstance(t, ast.Name) and t.id == "header" for t in n.targets))
scene = ast.parse((ROOT / "tests/OwnWorkshopScene.test.py").read_text())
header += next(ast.literal_eval(n.value) for n in scene.body if isinstance(n, ast.AugAssign)
               and isinstance(n.target, ast.Name) and n.target.id == "header")
header += r'''
-- Exact Parent assignment callback injection (single-flight/race fixture).
-- Indexed children avoid quadratically scanning every previously retired cell.
local rawNew=Instance.new
local children={}
local onParent=nil
Instance.new=function(kind)
 local node=rawNew(kind)
 children[node]={}
 function node:GetChildren()
  local result={};for child in children[self] do if not child.dead then table.insert(result,child) end end;return result
 end
 setmetatable(node,{
  __index=function(self,key) if key=="Parent" then return rawget(self,"_parent") end end,
  __newindex=function(self,key,value)
   if key~="Parent" then rawset(self,key,value);return end
   local old=rawget(self,"_parent")
   if old then children[old][self]=nil end
   rawset(self,"_parent",value)
   if value then children[value][self]=true end
   if onParent then onParent(self,value,old) end
  end,
 })
 return node
end
local Codec=require("../src/server/Domain/OwnWorkshopCodec")
local Profile=require("../src/server/Domain/Profile")
local Furniture=require("../src/server/Domain/Furniture")
local Plan=require("../src/server/Domain/OwnWorkshopDecorPlan")
local F=require("../tests/fixtures/OwnWorkshopDecorFixture")
local Finishes=require("../src/shared/FurnitureFinishes")
'''

def wrap(path, start, name):
    s=(ROOT / path).read_text()
    return "\nlocal " + name + "=(function()\n" + s[s.index(start):] + "\nend)()\n"

modules = (wrap("src/server/OwnWorkshopShape.luau","local Shape =","Shape")
           + wrap("src/server/OwnWorkshopScene.luau","local Scene =","Scene")
           + wrap("src/assets/ClientDecorModels.luau","local Models =","Decor")
           + wrap("src/assets/FurnitureModels.luau","local Models =","Models")
           + wrap("src/server/OwnWorkshopDecorator.luau","local Decorator =","Decorator"))
# Actual HomeService's reconciliation, with unrelated paint/light/door hooks
# disabled (the witness uses an ordinary floor plant, not those features).
source = (ROOT / "src/server/HomeService.luau").read_text()
body = source[source.index("\tlocal function reconcile("):source.index("\tlocal function send(")]
modules += r'''
local function homeReconcile(home, p)
 local profiles={home=function()return {model=home,origin=Vector3.zero}end}
 local FinishScene={apply=function()end}
 local World={returnHome=function()error("Unexpected route")end}
 local DividerDoor={apply=function()error("Unexpected door")end}
 local HomeLights={attach=function()end}
 local function atHome() return false end
''' + body + r'''
 reconcile({UserId=p.userId},p)
end
'''
checks = r'''
local function home(p)
 local root=Instance.new("Model");root:SetAttribute("OwnerUserId",p.userId)
 homeReconcile(root,p)
 local folder=assert(root:FindFirstChild("Furniture"),"Actual HomeService made no Folder")
 return root,folder
end
local function bind(p,slot,layout,homeRoot,homeFolder)
 local view=assert(Scene.create(slot,layout),"Actual scene factory failed")
 local scope=assert(Decorator.scope(p.userId,F.history,F.templateId,layout,slot,homeRoot,homeFolder),"Synthetic server scope failed")
 local h=assert(Decorator.bind(view,scope,p),"Canonical view binding failed")
 return view,scope,h
end
local function setup()
 local p=F.make();F.place(p,"a","floor-plant-coral-v1",8.125,7.5,-26.125);F.housing(p,"home")
 local root,folder=home(p)
 local view,s,h=bind(p,1,"Assembly",root,folder)
 return p,root,folder,view,s,h
end
local function render(view,s,h,p)
 assert(Decorator.reconcile(h,s,p)=="Rendered","Expected actual Rendered")
 return assert(view.model:FindFirstChild("OwnedWorkshopFurniture"),"Render has no owned folder")
end
local function gone(view,folder)
 assert(folder.dead and view.model:FindFirstChild("OwnedWorkshopFurniture")==nil,"Old render remained available")
end
local function retire(root,view,s,h)
 assert(Decorator.close(h,s)=="Closed" and Decorator.close(h,s)=="Closed","Cleanup not idempotent")
 assert(view.model.Parent==nil and view.model:FindFirstChild("OwnedWorkshopFurniture")==nil and not view.model.dead,"Cleanup destroyed/published shell")
 root:Destroy();view.model:Destroy()
end
local function bounds(node)
 local low={math.huge,math.huge,math.huge};local high={-math.huge,-math.huge,-math.huge}
 for _,x in {-1,1}do for _,y in {-1,1}do for _,z in {-1,1}do
  local v=(node.CFrame*CFrame.new(x*node.Size.X/2,y*node.Size.Y/2,z*node.Size.Z/2)).p
  for i=1,3 do low[i]=math.min(low[i],v[i]);high[i]=math.max(high[i],v[i]) end
 end end end
 return low,high
end
local function overlap(a,b,c,d)
 for i=1,3 do if a[i]>=d[i]-.002 or b[i]<=c[i]+.002 then return false end end
 return true
end
local function verify(view,folder,p)
 local baseParts,baseLights,added=0,0,0
 local base={}
 for _,node in view.model:GetDescendants()do
  if node:IsDescendantOf(folder) then if node:IsA("Part")then added+=1 end
  elseif node:IsA("Part")then baseParts+=1;table.insert(base,node)
  elseif node:IsA("PointLight")then baseLights+=1 end
 end
 assert(baseParts==99 and baseLights==2 and added<=99 and view.model.Parent==nil,"Actual detached part/light budget drift")
 for _,model in folder:GetChildren()do
  local id=model.Name;local item=p.inventory[id];local pose=F.workshop(p).placements[id]
  assert(item and pose and model:GetAttribute("OwnerUserId")==p.userId and model:GetAttribute("CatalogId")==item.catalogItemId and model:GetAttribute("ModelVersion")==item.modelVersion,"Actual model identity changed")
  local frame=CFrame.new(view.origin+Vector3.new(pose.x,pose.y,pose.z))*CFrame.Angles(0,math.rad(pose.rotationY),0)
  for i=1,3 do assert(math.abs(model.PrimaryPart.CFrame.p[i]-frame.p[i])<.001,"Exact saved pivot changed") end
  for i=1,3 do for j=1,3 do assert(math.abs(model.PrimaryPart.CFrame.r[i][j]-frame.r[i][j])<.001,"Exact saved rotation changed")end end
  for _,part in model:GetDescendants()do
   assert(part:IsA("Part") and part.Anchored and part.CanTouch==false,"Actual dynamic/forbidden furniture attached")
   if part.Name:find("Leaves") then assert(not part.CanCollide,"Plant leaves gained collision")end
   if part~=model.PrimaryPart then
    local lo,hi=bounds(part)
    for _,fixture in base do
     if fixture.CanCollide or fixture.Transparency<1 then
      local a,b=bounds(fixture)
      assert(not overlap(lo,hi,a,b),"Actual visible/solid fixture overlap: "..fixture.Name)
     end
    end
    -- Center/bench sweep: actual 2.4-stud avatar-width protected corridors.
    local ox,oz=view.origin.X,view.origin.Z
    local dx=view.desk.CFrame.Position.X
    assert(not overlap(lo,hi,{ox-1.2,0,oz-2.5},{ox+1.2,6,oz+11.3}),"Center passage blocked")
    assert(not overlap(lo,hi,{math.min(ox,dx)-1.2,0,oz-3.7},{math.max(ox,dx)+1.2,6,oz-1.3}),"Bench spur blocked")
    local layout=view.model:GetAttribute("WorkshopLayout")
    local rx,rz=(if layout=="Assembly"then -10 else 9.5)+ox,(if layout=="Assembly"then -8 else -7)+oz+2.35
    local cx,cz=(if layout=="Assembly"then -11 else 11)+ox,oz+4.5+2.65
    assert(not overlap(lo,hi,{math.min(ox,rx)-1.2,0,rz-1.2},{math.max(ox,rx)+1.2,6,rz+1.2}),"Supply rack spur blocked")
    assert(not overlap(lo,hi,{math.min(ox,cx)-1.2,0,cz-1.2},{math.max(ox,cx)+1.2,6,cz+1.2}),"Supply cabinet spur blocked")
   end
  end
 end
end
-- All actual scene origins/layouts and actual current retained factory models.
for _,layout in {"Assembly","Supplies"}do
 for slot=1,16 do
  local p=F.make();local sign=if layout=="Assembly" then 1 else -1
  F.place(p,"a","side-table-v1",8*sign,3.5)
  F.place(p,"b","bookcase-v1",12*sign,8.5)
  F.place(p,"c",({"floor-plant-v1","floor-plant-coral-v1","floor-plant-lagoon-v1"})[(slot-1)%3+1],5.5*sign,8.5)
  local root,homeFolder=home(p);local view,s,h=bind(p,slot,layout,root,homeFolder)
  local owned=render(view,s,h,p);verify(view,owned,p)
  assert(#owned:GetChildren()==3,"Actual partial renderer")
  local model=owned:FindFirstChild("c");local variant=Finishes.variants[p.inventory.c.catalogItemId]
  if variant then local pot=model:FindFirstChild("Pot");local rgb=Finishes.colors[variant.accent];assert(pot.Color[1]==rgb[1] and pot.Color[2]==rgb[2] and pot.Color[3]==rgb[3],"Wrong actual variant color") end
  retire(root,view,s,h)
 end
end
-- Empty snapshots and exceeding the detached Part budget must not create any furniture.
local empty=F.make();local eroot,efolder=home(empty);local ev,es,eh=bind(empty,1,"Assembly",eroot,efolder)
local eo=render(ev,es,eh,empty);assert(#eo:GetChildren()==0,"Empty snapshot made a fake asset")
local large=F.advance(empty);for i,pos in {{6,1},{11,1},{6,5},{11,5}}do F.place(large,"book"..i,"bookcase-v1",pos[1],pos[2])end
local beforeAlloc=#pool
assert(Decorator.reconcile(eh,es,large)=="Unavailable" and #pool==beforeAlloc,"Overbudget placement allocated actual model or fallback folder")
gone(ev,eo);retire(eroot,ev,es,eh)
-- Different authentic owner scopes may legitimately have the same legacy local ID.
local p1,p2=F.make(),F.make(312);F.place(p1,"same","floor-plant-v1",8,7.5);F.place(p2,"same","floor-plant-v1",-8,7.5)
local r1,f1=home(p1);local r2,f2=home(p2);local v1,s1,h1=bind(p1,1,"Assembly",r1,f1);local v2,s2,h2=bind(p2,2,"Supplies",r2,f2)
local m1,m2=render(v1,s1,h1,p1),render(v2,s2,h2,p2)
assert(m1:FindFirstChild("same")~=m2:FindFirstChild("same") and Decorator.reconcile(h1,s2,p2)=="Unavailable","Scopes/local IDs incorrectly shared")
assert(Decorator.reconcile(h1,table.clone(s1),p1)=="Unavailable","Copied scope accepted")
retire(r1,v1,s1,h1);assert(not m2.dead,"Other owner's asset destroyed");retire(r2,v2,s2,h2)
-- Actual HomeService model lacks ModelVersion but is exact active ownership.
local p,root,homeFolder,view,s,h=setup()
local homeModel=assert(homeFolder:FindFirstChild("home"));assert(homeModel:GetAttribute("ModelVersion")==nil,"Unexpected home ModelVersion contract")
local before=Profile.copy(p,F.history)
local owned=render(view,s,h,p);verify(view,owned,p)
local model=owned:FindFirstChild("a");local poolCount=#pool
assert(render(view,s,h,p)==owned and owned:FindFirstChild("a")==model and #pool==poolCount,"Equal snapshot recreated owned asset")
local ordinary=Profile.copy(p,F.history);ordinary.revision+=1;ordinary.wallet.dollars=2
assert(render(view,s,h,ordinary)==owned and #pool==poolCount,"Unrelated profile revision rebuilt asset")
assert(Decorator.reconcile(h,s,p)=="Stale","Old profile revision not fenced")
local moved=F.advance(ordinary);F.workshop(moved).placements.a.x=9
local busy=0
onParent=function(node,parent,old)
 if node.Name=="OwnedWorkshopFurniture" then
  assert(Decorator.reconcile(h,s,moved)=="Busy" and Decorator.close(h,s)=="Busy","Reentrant structural operation not fenced")
  busy+=1
 end
end
local replacement=render(view,s,h,moved);onParent=nil
assert(busy>=2 and owned.dead and model.dead and replacement~=owned,"Swap did not retire exactly old tree")
assert(Plan.equal(p,before) and not homeModel.dead and homeModel.Parent==homeFolder,"Renderer mutated profile/home")
assert(Decorator.reconcile(h,s,moved)=="Rendered" and view.model:FindFirstChild("OwnedWorkshopFurniture")==replacement,"Same changed snapshot was not idempotent")
retire(root,view,s,h)
print("PASS OwnWorkshopDecorator: actual 16x2 layouts and five retained model variants, protected geometry, actual HomeService witness, exact pose/idempotent swap and reentrant busy")
-- Accepted newer trusted failures fence lower snapshots and not stale/foreign.
for _,kind in {"geometry","retired","home","base","stage"}do
 local p,root,hf,view,s,h=setup();local old=render(view,s,h,p)
 local newer=F.advance(p)
 local realCreate=Models.create
 local restore=function()end
 local stagedPart,stagedFolder=nil,nil
 if kind=="geometry" then F.workshop(newer).placements.a.x=0
 elseif kind=="retired" then F.place(newer,"a","retired-fixture",8,7.5)
 elseif kind=="home" then local child=hf:FindFirstChild("home");child:SetAttribute("CatalogId","foreign");restore=function()child:SetAttribute("CatalogId","floor-plant-v1")end
 elseif kind=="base" then local details=view.model:FindFirstChild("WorkshopDetails");local peg=details:FindFirstChild("Pegboard");local cf=peg.CFrame;peg.CFrame=cf*CFrame.new(0,0,1);restore=function()peg.CFrame=cf end
 elseif kind=="stage" then
  F.place(newer,"z","side-table-v1",12,3.5)
  Models.create=function(id)if id=="side-table-v1"then error("Injected later factory failure")end;local model=realCreate(id);stagedPart=model;return model end
  onParent=function(node,parent)if node==stagedPart and parent and parent.Name=="OwnedWorkshopFurniture"then stagedFolder=parent end end
  restore=function()Models.create=realCreate;onParent=nil end
 end
 assert(Decorator.reconcile(h,s,newer)=="Unavailable","Expected whole-new-snapshot render failure: "..kind)
 gone(view,old)
 if kind=="stage"then assert(stagedPart and stagedPart.dead and stagedFolder and stagedFolder.dead,"Known partial stage orphaned on later factory failure")end
 assert(Decorator.reconcile(h,s,p)=="Stale","Failed newer trusted snapshot did not advance watermark: "..kind)
 local highOld=Profile.copy(p,F.history);highOld.revision+=2
 assert(Decorator.reconcile(h,s,highOld)=="Stale","Mixed newer profile/older workshop passed")
 local changed=Profile.copy(newer,F.history);changed.wallet.dollars=123
 assert(Decorator.reconcile(h,s,changed)=="Unavailable","Equal pair but different canonical snapshot accepted")
 restore()
 if kind=="home" or kind=="base" or kind=="stage" then render(view,s,h,newer)
 else local next=F.advance(newer);F.place(next,"a","floor-plant-v1",8,7.5);render(view,s,h,next);newer=next end
 local latest=view.model:FindFirstChild("OwnedWorkshopFurniture")
 local foreign=F.make(312);foreign.revision=999;F.workshop(foreign).revision=999
 local malformed=Profile.copy(newer,F.history);malformed.revision=999;malformed.ownWorkshop=nil
 local spoof=Profile.copy(newer,F.history);spoof.revision=999;F.workshop(spoof).revision=999;local deed=table.clone(F.workshop(spoof).deed);deed.requestId="different";F.workshop(spoof).deed=deed
 assert(Decorator.reconcile(h,s,foreign)=="Unavailable" and Decorator.reconcile(h,s,malformed)=="Unavailable" and Decorator.reconcile(h,s,spoof)=="NotOwner","Untrusted observation was not rejected")
 assert(render(view,s,h,newer)==latest,"Foreign/malformed/deed response poisoned valid render")
 retire(root,view,s,h)
end
print("PASS OwnWorkshopDecorator: reader-valid failure high-water, exact retry, foreign/malformed/deed/stale no poisoning and no partial stage")
-- Entire physical Home Folder witness; each ordinary unrelated mismatch fails.
for _,kind in {"duplicateFolder","wrongClass","nestedFolder","wrongOwner","wrongSKU","missing","duplicateId","staleHeld","extraStored","malformed","wrongOrdinaryId","missingOwner"}do
 local p,root,hf,view,s,h=setup();local current=render(view,s,h,p)
 local model=hf:FindFirstChild("home")
 local extra=nil
 if kind=="duplicateFolder"or kind=="wrongClass" then extra=Instance.new(if kind=="wrongClass"then "Part"else "Folder");extra.Name="Furniture";extra.Parent=root
 elseif kind=="nestedFolder"then extra=Instance.new("Folder");extra.Parent=root;hf.Parent=extra
 elseif kind=="wrongOwner"then model:SetAttribute("OwnerUserId",312)
 elseif kind=="wrongSKU"then model:SetAttribute("CatalogId","side-table-v1")
 elseif kind=="missing"then model.Parent=nil
 elseif kind=="missingOwner"then model:SetAttribute("OwnerUserId",nil)
 elseif kind=="wrongOrdinaryId"then model.Name="another"
 else
  extra=Instance.new(if kind=="malformed"then "Part"else "Model")
  extra.Name=if kind=="duplicateId"then "home"elseif kind=="staleHeld"then "a"else "ordinary"
  extra:SetAttribute("OwnerUserId",p.userId);extra:SetAttribute("CatalogId","floor-plant-v1");extra.Parent=hf
 end
 assert(Decorator.reconcile(h,s,p)=="Unavailable","Ambiguous physical witness accepted: "..kind)
 gone(view,current);assert(not model.dead and (not extra or not extra.dead),"Renderer deleted home object")
 if kind=="nestedFolder"then hf.Parent=root end
 if extra then extra:Destroy()end
 model.Parent=hf;model.Name="home";model:SetAttribute("OwnerUserId",p.userId);model:SetAttribute("CatalogId","floor-plant-v1")
 render(view,s,h,p);retire(root,view,s,h)
end
print("PASS OwnWorkshopDecorator: exact registered direct home Folder, complete active map and no foreign mutation")
local function copyPart(old)
 local fake=Instance.new("Part")
 for _,key in {"Name","Size","CFrame","Anchored","CanCollide","CanQuery","CanTouch","CastShadow","Color","Material","MaterialVariant","Transparency","Shape","TopSurface","BottomSurface","LeftSurface","RightSurface","FrontSurface","BackSurface","Reflectance","CollisionGroup","LocalTransparencyModifier","PivotOffset","CustomPhysicalProperties","Massless","RootPriority","Locked","Archivable"}do fake[key]=old[key] end
 for key,value in old:GetAttributes()do fake:SetAttribute(key,value)end
 return fake
end
-- Complete canonical base provenance (including non-solid same-count mutation).
for _,kind in {"peg","carton","pull","light","marker","copy","replace","extra","root","collision"}do
 local p=F.make();local root,hf=home(p);local v=assert(Scene.create(1,"Assembly"));local s=assert(Decorator.scope(p.userId,F.history,F.templateId,"Assembly",1,root,hf))
 local details=v.model:FindFirstChild("WorkshopDetails")
 if kind=="peg"then local part=details:FindFirstChild("Pegboard");part.CFrame=part.CFrame*CFrame.new(0,0,1)
 elseif kind=="carton"then details:FindFirstChild("TopCarton1").Transparency=.5
 elseif kind=="pull"then details:FindFirstChild("DrawerPull1").Size=Vector3.new(9,1,1)
 elseif kind=="light"then details:FindFirstChild("TaskLamp"):GetChildren()[1].Enabled=false
 elseif kind=="marker"then v.exit.Parent=details
 elseif kind=="copy"then assert(not Decorator.bind(table.clone(v),s,p),"Copied View was accepted");v.model:Destroy();root:Destroy();continue
 elseif kind=="replace"then local part=details:FindFirstChild("Pegboard");local fake=copyPart(part);part.Parent=nil;fake.Parent=details
 elseif kind=="extra"then local foreign=Instance.new("Folder");foreign.Parent=details
 elseif kind=="root"then v.model.PrimaryPart=v.desk
 else v.leaf.CanCollide=false end
 assert(not Decorator.bind(v,s,p),"Mutated factory base passed exact bind: "..kind)
 v.model:Destroy();root:Destroy()
end
-- Contaminated owned/staged subtree must never be destroyed or moved indirectly.
for _,depth in {"folder","model","part","replacement","staged"}do
 local p,root,hf,view,s,h=setup();local old=render(view,s,h,p);local model=old:FindFirstChild("a")
 local foreign=Instance.new("Folder");local target,stagedModel,stagedFolder=nil,nil,nil
 if depth=="folder"then target=old elseif depth=="model"then target=model elseif depth=="part"then target=model.PrimaryPart
 elseif depth=="replacement"then local oldLeaf=model:FindFirstChild("Leaves1");foreign=copyPart(oldLeaf);oldLeaf.Parent=nil;target=model
 else
  onParent=function(node,parent)
   if node.Name=="a" and parent and parent~=old and parent.Name=="OwnedWorkshopFurniture" then stagedModel=node;stagedFolder=parent;target=node.PrimaryPart;foreign.Parent=target end
  end
 end
 if target then foreign.Parent=target end
 local next=F.advance(p);F.workshop(next).placements.a.x=9
 assert(Decorator.reconcile(h,s,next)=="Unavailable","Foreign descendant admitted: "..depth);onParent=nil
 assert(target and not foreign.dead and foreign.Parent==target and not target.dead,"Cascade destroyed or moved an unknown descendant")
 if depth=="staged"then assert(stagedModel.Parent==stagedFolder and stagedFolder.Parent==nil,"Contaminated staged ancestor was moved")
 else assert(old.Parent==view.model and model.Parent==old and model.PrimaryPart.Parent==model,"Contaminated prior ancestor was moved")end
 assert(Decorator.close(h,s)=="Unavailable" and not Decorator.bind(view,s,next),"Quarantine was bypassed")
 assert(not foreign.dead and foreign.Parent==target,"Quarantine close touched foreign subtree")
 -- Fixture-owned contamination may be disposed by this fixture, not renderer.
 foreign:Destroy();root:Destroy();view.model:Destroy()
end
-- Between initial preflight and commit, both complete base and complete home witness are rechecked.
for _,kind in {"baseRace","homeRace"}do
 local p,root,hf,view,s,h=setup();local old=render(view,s,h,p)
 local peg=view.model:FindFirstChild("WorkshopDetails"):FindFirstChild("Pegboard");local frame=peg.CFrame
 local homeModel=hf:FindFirstChild("home")
 local changed,published=false,false
 onParent=function(node,parent)
  if node.Name=="OwnedWorkshopFurniture" and parent==view.model then published=true end
  if not changed and node.Name=="a" and parent and parent~=old and parent.Name=="OwnedWorkshopFurniture"then
   changed=true
   if kind=="baseRace"then peg.CFrame=frame*CFrame.new(0,0,1)else homeModel:SetAttribute("OwnerUserId",312)end
  end
 end
 local next=F.advance(p);F.workshop(next).placements.a.x=9
 assert(Decorator.reconcile(h,s,next)=="Unavailable" and changed and not published,"Stage callback mutated current witness but renderer published a stage")
 onParent=nil;gone(view,old)
 assert(Decorator.reconcile(h,s,p)=="Stale","Late failed stage did not fence prior")
 peg.CFrame=frame;homeModel:SetAttribute("OwnerUserId",p.userId);render(view,s,h,next);retire(root,view,s,h)
end
-- Live/parented detached View is never cleaned or admitted by this adapter.
local p,root,hf,view,s,h=setup();local old=render(view,s,h,p);local world=Instance.new("Folder");view.model.Parent=world
local latest=F.advance(p)
assert(Decorator.reconcile(h,s,latest)=="Unavailable" and Decorator.close(h,s)=="Unavailable" and old.Parent==view.model and not old.dead,"Adapter mutated a parented cell")
assert(Decorator.reconcile(h,s,p)=="Stale","Parented render failure suppressed trusted watermark")
world:Destroy();root:Destroy()
-- A callback cannot re-bless changed static pose/color/collision after PivotTo.
for _,kind in {"collision","color","position"}do
 local p,root,hf,view,s,h=setup();local old=render(view,s,h,p);local realCreate=Models.create
 Models.create=function(id)
  local model=realCreate(id);local realPivot=model.PivotTo
  model.PivotTo=function(self,frame)
   realPivot(self,frame)
   local leaf=self:FindFirstChild("Leaves1")
   if kind=="collision"then leaf.CanCollide=true elseif kind=="color"then leaf.Color=Color3.fromRGB(1,2,3)else leaf.CFrame=leaf.CFrame*CFrame.new(.01,0,0)end
  end
  return model
 end
 local next=F.advance(p);F.workshop(next).placements.a.x=9
 assert(Decorator.reconcile(h,s,next)=="Unavailable","Re-blessed mutated transformed model: "..kind)
 Models.create=realCreate
 assert(Decorator.close(h,s)=="Unavailable" and Decorator.reconcile(h,s,p)=="Stale","Tampered stage bypassed quarantine/freshness")
 root:Destroy();view.model:Destroy()
end
print("PASS OwnWorkshopDecorator: full static canonical base, foreign nested subtree quarantine, intended-transform verification")
-- R4b pure proposed snapshots do not touch the actual detached stage. Only this
-- synthetic host explicitly feeds a predicted snapshot as an externally confirmed
-- fixture after checking the renderer remains unchanged. No Store/entry integration.
local Edit=require("../src/server/Domain/OwnWorkshopEditPlan")
local p,root,hf,view,s,h=setup()
local owned=render(view,s,h,p);local original=owned:FindFirstChild("a");local originalFrame=original.PrimaryPart.CFrame
local editor=assert(Edit.open(p.userId,"fixture-edit-1",F.history,F.templateId,1,"Assembly",p),"Pure fixture editor failed")
local count=#pool
local probe={action="probe",editorId=editor.context.editorId,itemId="a",profileRevision=p.revision,workshopRevision=F.workshop(p).revision,sequence=1,pose={x=9,z=7.5,rotationY=-26.125,mode="Free"}}
local next,reply=Edit.evaluate(editor,editor.context,p.userId,probe,p)
assert(reply.kind=="ProbeAllowed" and next==editor and not reply.proposal,"Probe falsely proposed mutation")
local packet={action="place",editorId=editor.context.editorId,requestId="move",itemId="a",profileRevision=p.revision,workshopRevision=F.workshop(p).revision,pose=probe.pose}
local movedState,move=Edit.evaluate(editor,editor.context,p.userId,packet,p)
assert(move.kind=="Proposed" and movedState.pending and move.proposal,"Pure change proposal failed")
assert(#pool==count and view.model:FindFirstChild("OwnedWorkshopFurniture")==owned and owned:FindFirstChild("a")==original and original.PrimaryPart.CFrame==originalFrame and not original.dead,"Synthetic proposal moved/allocated actual model before confirmation")
assert(F.workshop(p).placements.a.x==8.125 and p.revision==10 and F.workshop(p).revision==3,"Original profile advanced before confirmation")
local rp,repeatReply=Edit.evaluate(movedState,movedState.context,p.userId,packet,p)
assert(rp==movedState and repeatReply.kind=="ReplayPending" and not repeatReply.proposal and #pool==count,"Pending retry altered actual model")
-- This is deliberately not a real Store transaction. The synthetic host alone
-- supplies its explicit confirmed profile after the preceding no-mutation assertions.
local moved=Profile.copy(move.proposal.profile,F.history)
local replacement=render(view,s,h,moved)
assert(owned.dead and original.dead and #replacement:GetChildren()==1 and replacement:FindFirstChild("a"):GetAttribute("CatalogId")==p.inventory.a.catalogItemId,"Confirmed same-ID move duplicated/mismatched model")
verify(view,replacement,moved)
local movedObserved,status=Edit.evaluate(movedState,movedState.context,p.userId,packet,moved)
assert(status.kind=="CurrentState" and movedObserved.pending,"Observation falsely unlocked unresolved pure intent")
-- Host explicitly models terminal settlement outside reducer, opens new epoch.
local second=assert(Edit.open(p.userId,"fixture-edit-2",F.history,F.templateId,1,"Assembly",moved))
local store={action="store",editorId=second.context.editorId,requestId="withdraw",itemId="a",profileRevision=moved.revision,workshopRevision=F.workshop(moved).revision}
count=#pool
local nextStored,withdraw=Edit.evaluate(second,second.context,p.userId,store,moved)
assert(nextStored.pending and withdraw.kind=="Proposed" and withdraw.proposal and #pool==count and not replacement.dead,"Withdrawal proposal altered stage before confirmed")
local verifiedStored=Profile.copy(withdraw.proposal.profile,F.history)
assert(Plan.equal(verifiedStored.inventory,moved.inventory) and Plan.equal(verifiedStored.recentOperations,moved.recentOperations),"Withdrawal changed owned inventory/receipt")
local emptyOwned=render(view,s,h,verifiedStored)
assert(replacement.dead and #emptyOwned:GetChildren()==0 and render(view,s,h,verifiedStored)==emptyOwned,"Confirmed withdrawal retained model or duplicate folder")
assert(hf:FindFirstChild("home") and not hf:FindFirstChild("home").dead,"Workshop edit touched actual home model")
retire(root,view,s,h)
print("PASS OwnWorkshopEditPlan: actual detached stage unchanged through probe/proposal/retry, exact same-ID move and stored withdrawal only after external synthetic confirmed read")

'''

with tempfile.NamedTemporaryFile("w",suffix=".luau",dir=ROOT/".tools") as script:
    script.write(header+modules+checks)
    script.flush()
    subprocess.run([str(ROOT/".tools/bin/luau"),script.name],cwd=ROOT,check=True)

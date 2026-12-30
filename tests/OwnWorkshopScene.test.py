#!/usr/bin/env python3
"""Execute the unparented authored scene, current model factories and real assembly views."""
import ast
import json
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
# Preserve the existing project's complete CFrame rotation multiplication mock.
tree = ast.parse((ROOT / "tests/ClientDecorModels.test.py").read_text())
header = next(ast.literal_eval(n.value) for n in tree.body if isinstance(n, ast.Assign)
              and any(isinstance(t, ast.Name) and t.id == "header" for t in n.targets))
header += r'''
local Geometry=require("../src/server/Domain/OwnWorkshopGeometry")
local Rules=require("../src/server/Domain/RoomRules")
local Assembly=require("../src/server/Domain/StoolAssembly")
local Config=require("../src/server/Domain/EconomyConfig")
local Street=require("../src/shared/StreetLayout")
local vm={}
vm.__add=function(a,b)return Vector3.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
vm.__sub=function(a,b)return Vector3.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
vm.__mul=function(a,n)return Vector3.new(a.X*n,a.Y*n,a.Z*n)end
Vector3.new=function(x,y,z)return setmetatable({X=x,Y=y,Z=z},vm)end
Vector3.one=Vector3.new(1,1,1)
Vector3.zero=Vector3.new(0,0,0)
meta.__index=function(f,k)
 if k=="Position" then return Vector3.new(f.p[1],f.p[2],f.p[3])end
 if k=="PointToWorldSpace"then return function(self,v)return (self*CFrame.new(v)).Position end end
end
local function inverse(f)
 local out=CFrame.new()
 for i=1,3 do
  for j=1,3 do out.r[i][j]=f.r[j][i] end
  out.p[i]=0;for j=1,3 do out.p[i]-=out.r[i][j]*f.p[j]end
 end
 return out
end
local priorIndex=meta.__index
meta.__index=function(f,k)
 if k=="PointToObjectSpace" then return function(self,v)return (inverse(self)*CFrame.new(v)).Position end end
 return priorIndex(f,k)
end
local oldNew=Instance.new
Instance.new=function(kind)
 local o=oldNew(kind)
 o.Name=kind;o.Archivable=true
 if kind=="Part" then
  o.Transparency=0;o.CanCollide=true;o.CanQuery=true;o.CanTouch=true;o.CastShadow=true
  o.Reflectance=0;o.CollisionGroup="Default";o.LocalTransparencyModifier=0
  o.PivotOffset=CFrame.identity;o.Shape="Block"
 end
 if kind=="PointLight" then o.Enabled=true end
 function o:GetAttributes()return table.clone(self.attributes)end
 function o:GetAttribute(k)return self.attributes[k]end
 function o:GetScale()return 1 end
 function o:IsDescendantOf(root)local parent=self.Parent;while parent do if parent==root then return true end;parent=parent.Parent end;return false end
 local callbacks={}
 o.Destroying={Once=function(_,fn)table.insert(callbacks,fn)end}
 local oldDestroy=o.Destroy
 function o:Destroy()
  if self.dead then return end
  for _,fn in callbacks do fn() end
  oldDestroy(self)
 end
 function o:IsA(k)return kind==k or (k=="BasePart" and kind=="Part")end
 function o:GetDescendants()
  local all={}
  local function walk(parent)
   for _,child in parent:GetChildren()do table.insert(all,child);walk(child)end
  end
  walk(self);return all
 end
 function o:FindFirstChild(n)for _,ch in self:GetChildren()do if ch.Name==n then return ch end end end
 function o:PivotTo(frame)
  local prev=self.WorldPivot or (self.PrimaryPart and self.PrimaryPart.CFrame) or CFrame.identity
  local movement=frame*inverse(prev)
  for _,c in self:GetDescendants()do if c:IsA("BasePart")then c.CFrame=movement*c.CFrame end end
  self.WorldPivot=frame
 end
 return o
end
Enum.Material=setmetatable({},{__index=function(_,k)return k end})
Enum.EasingStyle={Quad="Quad"};Enum.EasingDirection={Out="Out"}
Enum.NormalId={Front="Front",Back="Back"};Enum.Font={GothamBold="GothamBold"}
Enum.HighlightDepthMode={Occluded="Occluded"}
Enum.PartType={Ball="Ball"}
local TweenInfo={new=function(...)return {...}end}
local TweenService={Create=function(_,part,_,target)return{Play=function()for k,v in target do part[k]=v end end}end}
local Vector2={new=function(...)return {...}end}
local UDim2={fromScale=function(...)return {...}end}
'''
def wrap(path, start, name):
    s=(ROOT / path).read_text()
    return "\nlocal " + name + "=(function()\n" + s[s.index(start):] + "\nend)()\n"

models=wrap("src/assets/ClientDecorModels.luau","local Models =","Prop")
cabinet=wrap("src/server/CabinetBench.luau","local Cabinet =","Cabinet")
shelf=wrap("src/server/ShelfBench.luau","local Shelf =","Shelf")
bench=wrap("src/server/StoolBench.luau","local Bench =","Bench")
shape=wrap("src/server/OwnWorkshopShape.luau","local Shape =","Shape")
workshop=wrap("src/server/OwnWorkshopScene.luau","local Scene =","Workshop")
cargo_source=(ROOT/"src/server/CourierScene.luau").read_text()
cargo_part=cargo_source[cargo_source.index("local function part("):cargo_source.index("function Scene.parcel(")]
cargo_post=cargo_source[cargo_source.index("function Scene.post("):cargo_source.index("function Scene.bike(")]
cargo='\nlocal Cargo=(function()\nlocal Scene={}\nlocal green=Color3.fromRGB(42,126,107)\nlocal gold=Color3.fromRGB(246,188,72)\n'+cargo_part+cargo_post+'\nreturn Scene\nend)()\n'
# Execute actual Lev construction and its cabinet/supply scenes, not a second
# authored mock of its positions. Only owner prompt binding is stubbed.
source=(ROOT/"src/server/AtelierService.luau").read_text()
lev=source[source.index("\tlocal site = Instance.new("):source.index("\tlocal function pieces(")]
lev_build='\nlocal function lev(home,chosen)\n local OwnerPrompt={bind=function()return nil,nil end}\n local profiles,owner=nil,nil\n'+lev+'\nshowCabinet(chosen)\nsupplies(site,position(chosen)*CFrame.new(0,1.84,0))\nreturn site\nend\n'

# Current map limits and authored room templates, with serialized CFrame
# orientation accounted for. Fail closed if its exact map or room allocation changes.
project=json.loads((ROOT/"default.project.json").read_text())["tree"]
def parts(node):
    if not isinstance(node,dict):
        return
    p=node.get("$properties",{})
    if "Size" in p and "CFrame" in p:
        yield p
    for value in node.values():
        if isinstance(value,dict):
            yield from parts(value)
def z_extent(node):
    limits=[]
    for p in parts(node):
        cf=p["CFrame"];size=p["Size"]
        dz=sum(abs(cf[9+i])*size[i]/2 for i in range(3))
        limits.append((cf[2]-dz,cf[2]+dz))
    assert limits
    return min(a for a,b in limits),max(b for a,b in limits)
map_min,map_max=z_extent(project["Workspace"])
assert map_min==-64 and map_max==512, "World envelope changed: re-audit off-map allocation"
dorm=z_extent(project["ServerStorage"]["StarterDormTemplate_v1"])
client=z_extent(project["ServerStorage"]["ClientApartmentTemplate_v1"])
world=(ROOT/"src/server/World.luau").read_text()
assert "home.origin + Vector3.new(0, 0, 68)" in world and "math.pi" in world
road=(ROOT/"src/server/RoadDrive.luau").read_text()
assert "math.clamp(pos.Z, 33, 43)" in road, "Vehicle extent changed: re-audit cells"
existing=f'\nlocal mapMax={map_max}\nlocal dormMax={dorm[1]}\nlocal clientMin={client[0]}\n'
checks=r'''
local function aabb(p)
 local low={math.huge,math.huge,math.huge}
 local high={-math.huge,-math.huge,-math.huge}
 for _,sx in {-1,1}do for _,sy in {-1,1}do for _,sz in {-1,1}do
  local q=p.CFrame*CFrame.new(sx*p.Size.X/2,sy*p.Size.Y/2,sz*p.Size.Z/2)
  for k=1,3 do low[k]=math.min(low[k],q.p[k]);high[k]=math.max(high[k],q.p[k])end
 end end end
 return low,high
end
local function intersects(a,b,c,d)
 for k=1,3 do if a[k]>=d[k] or b[k]<=c[k]then return false end end
 return true
end
local function rayHit(from,to,lo,hi)
 local t0,t1=0,1
 for k=1,3 do
  local delta=to[k]-from[k]
  if math.abs(delta)<1e-8 then
   if from[k]<lo[k] or from[k]>hi[k]then return false end
  else
   local p,q=(lo[k]-from[k])/delta,(hi[k]-from[k])/delta
   t0=math.max(t0,math.min(p,q));t1=math.min(t1,math.max(p,q))
   if t0>t1 then return false end
  end
 end
 return true
end
local function detached(view)
 local model=view.model
 assert(model.Parent==nil and model.PrimaryPart.Name=="Floor","Factory published/registered a workshop")
 assert(model.attributes.OwnerUserId==nil and model.attributes.WorkshopLayout~=nil,"Factory bestowed ownership")
end
local maxParts=0
local live={}
-- Establish the exact old world boundary using the serialized roads/grounds,
-- actual old room slots, rotated client room template and generated street sites.
for _,group in Street.create()do for _,site in group do
 assert(site.z+8<=mapMax,"Existing street scenery exceeds the known map")
end end
local oldMax=mapMax
for i=1,Rules.SLOTS do
 local _,z=Rules.origin(i)
 oldMax=math.max(oldMax,z+dormMax,z+68-clientMin,z+43+10)
 for _,chosen in {"Easel","Supplies"}do
  local x=Rules.origin(i)
  local home={model=Instance.new("Model"),origin=Vector3.new(x,0,z)}
  local actual=lev(home,chosen)
  for _,p in actual:GetDescendants()do if p:IsA("BasePart")then
   local lo,hi=aabb(p);oldMax=math.max(oldMax,hi[3])
  end end
  home.model:Destroy()
 end
end
assert(oldMax==mapMax,"Actual Lev, room or vehicle geometry extends beyond the existing map")
local count=#pool
assert(Workshop.create(0,"Assembly")==nil and Workshop.create(1,"Invalid")==nil and #pool==count,"Invalid inputs allocated a model")
for _,layout in {"Assembly","Supplies"}do
 local envelopes={}
 for i=1,Rules.SLOTS do
  local view=assert(Workshop.create(i,layout),"Valid model failed")
  detached(view)
  local plan=assert(Geometry.plan(i,layout))
  local ox,oz=view.origin.X,view.origin.Z
  local structural={}
  for _,box in plan.boxes do structural[box.name]=box end
  local solids,all={},0
  local minZ=math.huge;local maxZ=-math.huge
  local minX=math.huge;local maxX=-math.huge
  for _,p in view.model:GetDescendants()do
   assert(not p:IsA("SpawnLocation") and not p:IsA("ProximityPrompt") and not p:IsA("RemoteEvent") and not p:IsA("Script") and not p:IsA("LocalScript"),"Model contains runtime entry/writer")
   if p:IsA("BasePart")then
    all+=1;assert(p.Anchored and not p.CanTouch,"Dynamic or touch-sensitive asset")
    local lo,hi=aabb(p)
    minZ,maxZ=math.min(minZ,lo[3]),math.max(maxZ,hi[3])
    minX,maxX=math.min(minX,lo[1]),math.max(maxX,hi[1])
    assert(lo[1]>=ox-17.001 and hi[1]<=ox+17.001 and lo[2]>=-2.001 and hi[2]<=10.501 and lo[3]>=oz-13.501 and hi[3]<=oz+18.501,"Part leaves separated cell envelope: "..p.Name)
    if p.CanCollide then
     local exact=assert(structural[p.Name],"Unplanned colliding object: "..p.Name)
     assert(p.CanQuery and p.Transparency==0,"Structural part is not opaque/queryable")
     local c=p.CFrame.Position
     assert(c.X==ox+exact.center.x and c.Y==exact.center.y and c.Z==oz+exact.center.z and p.Size.X==exact.size.x and p.Size.Y==exact.size.y and p.Size.Z==exact.size.z,"Actual geometry diverged from plan")
     structural[p.Name]=nil;table.insert(solids,{part=p,lo=lo,hi=hi})
    else assert(not p.CanQuery and not p.CastShadow,"Decor affects gameplay raycasts")end
   end
  end
  assert(next(structural)==nil and all<=100,"Missing structure or exceeded anchored Part budget: "..all)
  assert(minZ>oldMax+100,"Workshop collides with existing world/roads/homes/Lev")
  maxParts=math.max(maxParts,all)
  table.insert(envelopes,{minX, maxX, minZ, maxZ})
  assert(view.entry.Transparency==1 and view.exit.Transparency==1 and view.deskApproach.Transparency==1,"Marker became a visible obstacle")
  assert(view.leaf.Name=="OpaqueLeaf" and view.leaf.CanCollide and view.leaf.CanQuery and view.leaf.Transparency==0,"Sealed doorway absent")
  -- Test ordinary outside lines of sight to the center and workbench through
  -- actual opaque, solid model parts. This is geometry, not client secrecy.
  for _,x in {-13,0,13}do for _,y in {2,5,8}do
   for _,tx in {0,plan.desk.x}do
    local hit=false
    for _,s in solids do
     if rayHit({ox+x,y,oz+18},{ox+tx,3,oz-6},s.lo,s.hi)then hit=true;break end
    end
    assert(hit,"Visible gap into the sealed workshop")
   end
  end end
  for n=1,#plan.passage-1 do
   local a,b=plan.passage[n],plan.passage[n+1]
   for k=0,24 do
    local x=ox+a.x+(b.x-a.x)*k/24
    local z=oz+a.z+(b.z-a.z)*k/24
    for _,s in solids do assert(not intersects({x-1.2,0.25,z-1.2},{x+1.2,5.45,z+1.2},s.lo,s.hi),"Actual solid blocks walking passage: "..s.part.Name)end
   end
  end
  local from={ox+plan.deskApproach.x,3,oz+plan.deskApproach.z}
  local to={ox+plan.desk.x,plan.desk.y+1,oz+plan.desk.z}
  assert(math.sqrt((from[1]-to[1])^2+(from[2]-to[2])^2+(from[3]-to[3])^2)<8,"Desk outside real near radius")
  for _,s in solids do if s.part~=view.desk then assert(not rayHit(from,to,s.lo,s.hi),"Desk approach obstructed by "..s.part.Name)end end
  assert(view.model:FindFirstChild("Desk")==view.desk and view.desk.Size.X==6 and view.desk.Size.Y==0.4 and view.desk.Size.Z==3,"Real bench tabletop missing")
  assert(view.model:FindFirstChild("StoolBench")==nil,"Factory installed an actual paid station")
  -- Test the actual existing three kit renderers on each available desk. Each
  -- draw is local visual fixture only; no service, prompts or payout are run.
  for _,kit in {"stool","shelf","cabinet"}do
   local b=Bench.create(view.desk,kit)
   assert(b.model.Parent==view.model and b.model.Name=="StoolBench","Real assembly factory is incompatible with the new Desk")
   for step=0,Assembly.checkStep(kit)+2 do
    local aim=b.draw(step,true,step==4,kit=="stool" and (step==3 or step==4))
    assert(aim.Parent==view.desk and aim.Name=="WorkPoint","Actual kit aim did not attach to Desk")
    local pos=aim.WorldPosition
    assert(math.sqrt((pos.X-from[1])^2+(pos.Y-from[2])^2+(pos.Z-from[3])^2)<8,"Kit stage exceeds usable desk reach")
    for _,p in b.model:GetDescendants()do if p:IsA("BasePart")then
     assert(p.Anchored and not p.CanCollide and not p.CanQuery and not p.CanTouch,"Kit geometry blocks physical access")
     if p.Transparency==0 then
      local lo,hi=aabb(p)
      assert(lo[1]>ox-15 and hi[1]<ox+15 and lo[3]>oz-11 and hi[3]<oz+11 and lo[2]>=2.9 and hi[2]<9,"Kit stage exceeds usable room")
     end
    end end
   end
   b.model:Destroy()
   assert(view.desk:FindFirstChild("WorkPoint")==nil,"Factory teardown retained stale aim")
  end
  detached(view)
  table.insert(live,view)
 end
 for i,a in envelopes do for j=i+1,#envelopes do
  local b=envelopes[j]
  assert(a[2]<b[1]or b[2]<a[1]or a[4]<b[3]or b[4]<a[3],"Actual two workshop cell instances overlap")
 end end
 -- Reusing isolated slot numbers for alternative layouts is deliberate; only
 -- one layout can later be allocated per owner/server slot.
 for _,view in live do view.model:Destroy()end
 table.clear(live)
end
local left=assert(Workshop.create(1,"Assembly"));local right=assert(Workshop.create(2,"Supplies"))
assert(left.desk.CFrame.Position.X-left.origin.X~=right.desk.CFrame.Position.X-right.origin.X,"Layout did not physically change")
left.model:Destroy()
assert(not right.model.dead and not right.desk.dead,"Factory shared mutable scene objects")
right.model:Destroy()
print("PASS OwnWorkshopScene: actual sealed opaque 16-slot model per layout, old world/Lev clearance, three real kit renderers, Part budget "..maxParts)
'''
with tempfile.NamedTemporaryFile("w",suffix=".luau",dir=ROOT/".tools") as script:
    script.write(header+models+cabinet+shelf+bench+cargo+lev_build+shape+workshop+existing+checks)
    script.flush()
    subprocess.run([str(ROOT/".tools/bin/luau"),script.name],cwd=ROOT,check=True)

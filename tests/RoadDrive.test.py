"""Exercise actual RoadDrive callbacks under a deterministic clock and flat roadway."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / "src/server/RoadDrive.luau").read_text()
source = source.replace("(seat.Position - previous).Magnitude", "vector.magnitude(seat.Position - previous)")  # CLI vectors lack Roblox property aliases.
source = source[source.index("local Drive = {}"):source.rindex("return Drive")]
fixture = """
local VanMotion=require("../src/server/Domain/VanMotion")
local function signal()
 local s={}
 function s:Connect(cb)
  self.cb=cb
  return {Disconnect=function()self.cb=nil end}
 end
 s.Once=s.Connect
 function s:fire(...)if self.cb then self.cb(...) end end
 return s
end
local now=0
local os={clock=function()return now end}
local RunService={Heartbeat=signal()}
local remote={OnServerEvent=signal()}
local Instance={new=function(class)assert(class=="RemoteEvent");return remote end}
local Vector3={new=vector.create}
local frameMeta={__mul=function(a,b)return {Position=a.Position,LookVector=b.LookVector}end}
local CFrame={
 new=function(p)return setmetatable({Position=p},frameMeta) end,
 Angles=function(_,y,_)return {LookVector=vector.create(-math.sin(y),0,-math.cos(y))}end
}
"""
checks = """
local function trial(minX,maxX,speed,van)
 local occupant=signal()
 local owner={UserId=1, Character={}, status="Ready",GetAttribute=function(self)return self.status end}
 local attrs={RoadVan=van}
 local seat={Destroying=signal(),SetAttribute=function(_,key,value)attrs[key]=value end,GetAttribute=function(_,key)return attrs[key] end,
  GetPropertyChangedSignal=function()return occupant end}
 local base=vector.create(0,0,128)
 seat.CFrame={Position=base+vector.create(5,2.02,35),LookVector=vector.create(1,0,0)}
 setmetatable(seat,{__index=function(self,k)if k=="Position" then return self.CFrame.Position end end})
 local loaded,steps,travel=true,0,0
 Drive.bind(owner,seat,base,minX,maxX,speed,function()return loaded end,function(distance)steps+=1;travel+=distance end,nil)
 assert(attrs.OfferSeatUnoccupied==true,"Server did not publish actual initial vacancy")
 local function tick(dt)now+=dt;RunService.Heartbeat:fire(dt)end
 local function input(actor,f,t)remote.OnServerEvent:fire(actor,f,t)end
 local hum={Parent=owner.Character,Health=100}
 seat.Occupant=hum;occupant:fire()
 assert(attrs.OfferSeatUnoccupied==false,"Server vacancy stayed true for occupied vehicle")
 input({},1,0);tick(.1);input(owner,0/0,0);tick(.1);input(owner,1,2);tick(.1)
 assert(steps==0,"Foreign or invalid input moved vehicle")
 input(owner,1,0);tick(.1)
 local first=if van then .085 else .1*speed
 assert(steps==1 and math.abs(travel-first)<.001 and math.abs(seat.Position.X-(5+first))<.001,"Speed mismatch")
 if van then
  for _=1,7 do input(owner,1,0);tick(.1) end
  local beforeCoast=travel
  input(owner,0,0);tick(.1)
  assert(travel>beforeCoast,"Van stopped instantly after neutral input")
 end
 local beforeTimeout=steps
 tick(.55);assert(steps==beforeTimeout,"Stale input moved vehicle")
 loaded=false;input(owner,1,0);tick(.1);assert(steps==beforeTimeout,"Job condition ignored")
 loaded=true;owner.status="Saving";input(owner,1,0);tick(.1);assert(steps==beforeTimeout,"Saving profile drove")
 owner.status="Ready";local before=seat.Position.Z;input(owner,1,1);tick(.1);assert(seat.Position.Z~=before,"Steering ignored")
 for _=1,250 do input(owner,1,0);tick(.1) end
 assert(seat.Position.X<=maxX and seat.Position.Z>=base.Z+33 and seat.Position.Z<=base.Z+43,"Escaped road bounds")
 seat.Occupant={Parent={},Health=100,Sit=true};occupant:fire()
 assert(not seat.Occupant.Sit and not RunService.Heartbeat.cb and attrs.OfferSeatUnoccupied==false,"Foreign rider controls remained live or advertised free seat")
 seat.Occupant=nil;occupant:fire()
 assert(attrs.OfferSeatUnoccupied==true,"Released seat did not publish vacancy")
 seat.Occupant=hum;occupant:fire();seat.Destroying:fire()
 assert(not RunService.Heartbeat.cb,"Vehicle retained heartbeat after destruction")
end
trial(1,54,14)
trial(-53,245,22)
trial(1,54,14,true)
"""
with tempfile.NamedTemporaryFile("w",suffix=".luau",dir=root / ".tools") as script:
    script.write(fixture + source + checks)
    script.flush()
    subprocess.run([str(root / ".tools/bin/luau"),script.name],check=True)
print("PASS road driving: owner, live profile, cargo gate, van coasting, steering, bounds and cleanup")

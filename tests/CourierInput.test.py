"""Run the real seated courier input controller with delayed replication events."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/client/CourierInput.luau").read_text()
body = source[source.index("local Input = {}"):].removesuffix("return Input\n")
fixture = r'''
local function signal()
    local s = {tasks={}}
    function s:Connect(fn)
        local entry = {fn=fn, live=true}
        table.insert(self.tasks, entry)
        return {Disconnect=function() entry.live=false end}
    end
    function s:Once(fn)
        local c
        c=self:Connect(function(...) c.Disconnect();fn(...) end)
        return c
    end
    function s:fire(...)
        for _,entry in table.clone(self.tasks) do
            if entry.live then entry.fn(...) end
        end
    end
    function s:count()
        local n=0
        for _,entry in self.tasks do if entry.live then n+=1 end end
        return n
    end
    return s
end
local heart=signal()
local player={UserId=7, CharacterAdded=signal(), CharacterRemoving=signal()}
local Players={LocalPlayer=player}
local RunService={Heartbeat=heart}
local task={spawn=function(fn, ...)fn(...)end}
local screen={Parent={},Enabled=true,Destroying=signal(),modal=false}
function screen:GetAttribute(name)
    assert(name=="ModalOpen")
    return self.modal
end
local function character()
    local hum={SeatPart=nil, changed=signal(), IsA=function(_, c) return c=="Humanoid" end}
    function hum:GetPropertyChangedSignal(k)
        assert(k=="SeatPart")
        return self.changed
    end
    function hum:sit(seat) self.SeatPart=seat; self.changed:fire() end
    return {WaitForChild=function(_,name) assert(name=="Humanoid");return hum end},hum
end
local function vehicle()
    local seat={owner=nil, ownerChanged=signal(), ChildAdded=signal(), ChildRemoved=signal(),
        ThrottleFloat=0.8, SteerFloat=-0.6}
    function seat:IsA(k) return k=="VehicleSeat" end
    function seat:GetAttribute(k) assert(k=="CourierOwner");return self.owner end
    function seat:GetAttributeChangedSignal(k) assert(k=="CourierOwner");return self.ownerChanged end
    function seat:FindFirstChild(k) assert(k=="RideInput");return self.remote end
    function seat:assign(owner) self.owner=owner;self.ownerChanged:fire() end
    function seat:install(child) self.remote=child;self.ChildAdded:fire(child) end
    function seat:remove() local child=self.remote;self.remote=nil;self.ChildRemoved:fire(child) end
    return seat
end
local function remote()
    local r={Name="RideInput", sent={}}
    function r:IsA(k) return k=="RemoteEvent" end
    function r:FireServer(throttle,steer) table.insert(self.sent,{throttle,steer}) end
    return r
end
local function assertDetached(seat)
    assert(seat.ownerChanged:count()==0 and seat.ChildAdded:count()==0 and seat.ChildRemoved:count()==0,
        "An old seat still has listeners")
end
'''
checks = r'''
local char,hum=character()
player.Character=char
Input.start(screen)

-- SeatPart arrives first; neither the owner attribute nor input remote has replicated yet.
local first,r=vehicle(),remote()
hum:sit(first)
heart:fire(.11)
assert(#r.sent==0 and heart:count()==0,"Incomplete seat sent drive input")
first:assign(7)
heart:fire(.11)
assert(#r.sent==0 and heart:count()==0,"Seat sent without RideInput")
first:install(r)
heart:fire(.11)
assert(#r.sent==1 and heart:count()==1,"RideInput arrived while seated but was never attached")
assert(r.sent[1][1]==0.8 and r.sent[1][2]==-0.6,"Vehicle axes changed")
first.ChildAdded:fire({Name="Decoration"})
heart:fire(.11)
assert(#r.sent==2 and heart:count()==1,"Another child interrupted or duplicated input")
screen.modal=true; heart:fire(.11)
assert(#r.sent==3 and r.sent[3][1]==0 and r.sent[3][2]==0,"Modal did not send neutral input")
screen.modal=false

-- Removing/replacing a remote from the same seat must not leave the old sender enabled.
first:remove(); heart:fire(.11)
assert(#r.sent==3 and heart:count()==0,"Removed RideInput was still used")
local r2=remote()
first:install(r2); heart:fire(.11)
assert(#r2.sent==1 and heart:count()==1,"Replacement did not resume input")
hum:sit(nil)
assertDetached(first)
first:assign(7);first:install(remote());heart:fire(.11)
assert(#r2.sent==1 and heart:count()==0,"Dismounted seat resumed input")

-- Remote arrives first; foreign ownership does not enable input, current owner does.
local second,r3=vehicle(),remote()
second:install(r3)
hum:sit(second)
second:assign(8);heart:fire(.11)
assert(#r3.sent==0 and heart:count()==0,"Foreign seat accepted input")
second:assign(7);heart:fire(.11)
assert(#r3.sent==1 and heart:count()==1,"Late owner was not recognized")
second:assign(8);heart:fire(.11)
assert(#r3.sent==1 and heart:count()==0,"Owner change left old sender active")

player.CharacterRemoving:fire(char)
assertDetached(second)
assert(hum.changed:count()==0 and heart:count()==0,"Removed character kept input listeners")
local third,hum2=character()
player.Character=third;player.CharacterAdded:fire(third)
local complete,r4=vehicle(),remote()
complete:assign(7);complete:install(r4);hum2:sit(complete)
heart:fire(.11)
assert(#r4.sent==1 and heart:count()==1,"Already replicated seat regressed after respawn")
screen.Enabled=false;heart:fire(.11)
assert(r4.sent[2][1]==0 and r4.sent[2][2]==0,"Disabled screen did not send neutral input")
screen.Destroying:fire()
assertDetached(complete)
assert(hum2.changed:count()==0 and player.CharacterAdded:count()==0 and
    player.CharacterRemoving:count()==0 and heart:count()==0,"Destroyed UI kept input listeners")
'''
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools", encoding="utf-8") as script:
    script.write(fixture + body + checks)
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)
print("PASS courier input: delayed owner and remote, seat transitions, neutral input and cleanup")

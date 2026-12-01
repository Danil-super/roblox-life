"""Exercise the whole server visit adapter and World membership across simulated players."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
world = (root / "src/server/World.luau").read_text()
memberships = world[world.index("function World.guestHome"):world.index("\nreturn World")]
source = (root / "src/server/VisitService.luau").read_text()
service = source[source.index("local Service = {}"):source.index("\nreturn Service")]
fixture = """
local Profile=require("../src/server/Domain/Profile")
local Access=require("../src/server/Domain/RoomAccess")
local Rules=require("../src/server/Domain/RoomRules")
local now=100
local os={clock=function()return now end}
local function event()
 local callbacks={}
 return {Connect=function(_,cb)table.insert(callbacks,cb);return {Disconnect=function()end} end,Fire=function(_,...)for _,cb in callbacks do cb(...) end end}
end
local mt={}
local function vec(x,y,z)return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},mt)end
mt.__sub=function(a,b)return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
mt.__add=function(a,b)return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
local Vector3={new=vec};local CFrame={new=function(v)return {Position=v}end}
local Enum={Material={},RaycastFilterType={}}
local Color3={fromRGB=function(...)return {...}end}
local RaycastParams={new=function()return {}end}
local blocked=false
local workspace={Raycast=function()return if blocked then {} else nil end}
local queued={};local task={delay=function(_,cb)table.insert(queued,cb)end}
local history={};local remote={OnServerEvent=event(),IsA=function()return true end,FireClient=function(_,p,state)table.insert(history,{target=p,state=state});p.snapshot=state end}
local RS={WaitForChild=function()return remote end}
local id=0;local HttpService={GenerateGUID=function()id+=1;return "token-"..id end}
local buildParts={};local Instance={new=function(class)
 local obj={IsA=function(_,check)return check=="BasePart"end,IsDescendantOf=function(self,wanted)return self.Parent==wanted end,Triggered=event()}
 if class=="ProximityPrompt" then table.insert(buildParts,obj) end
 return obj
end}
local Players={PlayerRemoving=event()};local members={}
function Players:GetPlayers()return members end
function Players:GetPlayerByUserId(id)for _,p in members do if p.UserId==id and p.Parent==self then return p end end end
local World={};local rooms,visits={},{};local ended=event();World.visitEnded=ended
function World.moveCharacter(p,frame)
 if not p.Character or not p.alive then return false end
 p.root.Position=frame.Position
 return true
end
local changed=event();local profiles={changed=changed,read=function(p)return if p.ready then p.profile else nil end,home=function(p)return p.home end}
function profiles.change(p,mutate,guard)
 if not guard() or not mutate(p.profile) then return false end
 p.profile=Profile.copy(p.profile);changed:Fire(p);return true
end
for i=1,5 do
 local p={UserId=i,DisplayName="Player"..i,Parent=Players,ready=true,alive=true,profile=Profile.new(i),status=event()}
 p.profile.onboarding={step="DONE",completed=true}
 local model={Parent=workspace,FindFirstChild=function()end}
 p.home={model=model,ownerId=i,origin=vec((i-1)*64,0,0),acceptsVisits=true,spawn={CFrame=0}}
 rooms[model]=p.home
 p.root={Position=vec(2,3,14),IsA=function()return true end}
 p.Character={FindFirstChild=function()return p.root end}
 function p:GetAttribute()return if self.ready then "Ready" else "Error" end
 function p:GetAttributeChangedSignal()return self.status end
 function p:IsFriendsWithAsync()if self.friendCallback then self.friendCallback() end;return self.friend or false end
 members[i]=p
end
"""
checks = """
Service.start(profiles)
local host,guest,other,third,fourth=table.unpack(members)
local bell=buildParts[1]
local function command(p,action,arg)now+=1;remote.OnServerEvent:Fire(p,action,arg)end
local function ring(p)now+=1;bell.Triggered:Fire(p)end
local outside=vec(2,3,14)
assert(not bell.Enabled and host.snapshot.mode=="Private")
ring(guest);assert(not World.guestHome(guest.UserId),"Private visit accepted")
command(host,"policy","Public");assert(bell.Enabled and host.snapshot.mode=="Public")
guest.root.Position=vec(40,3,14);ring(guest);assert(not World.guestHome(2),"Distant request entered")
guest.root.Position=outside;blocked=true;ring(guest);blocked=false;assert(not World.guestHome(2),"Obstructed request entered")
assert(World.isIntruding(vec(0,3,8),host.home,2),"Public policy bypassed physical admission")
ring(guest);assert(World.guestHome(2)==host.home and guest.snapshot.visiting==1 and not World.isPrivateIntrusion(guest.root.Position,2),"Valid guest did not enter")
assert(World.isPrivateIntrusion(vec(128,3,0),2),"Access applied to a different property")
ring(other);ring(third);ring(fourth);assert(#host.snapshot.guests==3 and fourth.snapshot.notice=="visitFull")
command(other,"kick",2);assert(World.guestHome(2)==host.home,"A guest kicked another guest")
command(host,"kick",2);assert(not World.guestHome(2) and guest.root.Position.Z>12,"Kick failed to move to the street")
command(other,"leave");assert(not World.guestHome(3) and other.root.Position.Z>12)
third.root.Position=vec(0,3,18);World.updateVisit(third.root.Position,4);assert(#host.snapshot.guests==0,"Walking out retained membership")
command(host,"policy","Friends");guest.root.Position=outside;ring(guest);assert(not World.guestHome(2))
guest.friend=true;guest.friendCallback=function()command(host,"policy","Private")end
ring(guest);assert(not World.guestHome(2),"Stale friend check bypassed a newer closed policy")
guest.friendCallback=nil;command(host,"policy","Friends");ring(guest);assert(World.guestHome(2)==host.home,"Confirmed friend did not enter")
command(host,"policy","InviteOnly");assert(not World.guestHome(2) and not bell.Enabled)
command(host,"invite",2);local saved=guest.snapshot.invite.id
assert(not other.snapshot.invite and not host.snapshot.invite,"Invitation leaked to other players")
command(other,"accept",saved);assert(not World.guestHome(3),"Other player reused an invitation")
command(guest,"accept",saved);assert(World.guestHome(2)==host.home and not guest.snapshot.invite)
command(guest,"leave");command(guest,"accept",saved);assert(not World.guestHome(2),"Invitation could be reused")
command(host,"invite",2);local expired=guest.snapshot.invite.id;now+=91;queued[#queued]()
command(guest,"accept",expired);assert(not World.guestHome(2) and guest.snapshot.notice=="visitExpired","Expired invitation could enter")
command(host,"invite",2);command(guest,"accept",guest.snapshot.invite.id)
Players.PlayerRemoving:Fire(host);host.Parent=nil
assert(not World.guestHome(2) and guest.root.Position.Z>12 and #World.guestIds(host.home)==0,"Host exit stranded a guest")
assert(guest.profile.housing.access==nil and guest.profile.wallet.dollars==0 and host.profile.housing.access=="InviteOnly","Visit changed other player's profile or lost policy")
"""
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=root / ".tools") as temp:
    temp.write(fixture + memberships + service + checks)
    temp.flush()
    subprocess.run([str(root / ".tools/bin/luau"), temp.name], check=True)
print("PASS visits: real adapter, private/friend/public/invited, live capacity, revocation, departure and read-only guests")

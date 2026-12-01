"""Use the real team coordinator with three simulated players and persisted journal records."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / "src/server/TeamService.luau").read_text()
service = source[source.index("type Link ="):source.index("\nreturn Service")]
fixture = """
local Team=require("../src/server/Domain/TeamProject")
local Journal=require("../src/server/Domain/TeamStore")
local Profile=require("../src/server/Domain/Profile")
local Economy=require("../src/server/Domain/Economy")
local now=100;local os={clock=function()return now end,time=function()return now end}
local tick
local task={
 spawn=function(fn,...)local co=coroutine.create(fn);local ok,why=coroutine.resume(co,...);assert(ok,why);if coroutine.status(co)=="suspended" then tick=co end end,
 wait=function()coroutine.yield()end,
}
local function event()
 local subscribers={}
 return {Connect=function(_,callback)table.insert(subscribers,callback)end,Fire=function(_,...)for _,f in subscribers do f(...) end end}
end
local Room={SLOTS=16}
local closeServer
local game={BindToClose=function(_,callback)closeServer=callback end}
local Players={PlayerRemoving=event()}
local players={}
function Players:GetPlayers()return players end
function Players:GetPlayerByUserId(id)for _,p in players do if p.UserId==id and p.Parent==self then return p end end end
local command={OnServerEvent=event(),IsA=function()return true end,FireClient=function(_,p,state)p.state=state end}
local review={IsA=function()return true end,FireClient=function(_,p,proof,after,before,layout)
 assert(p.data.team==nil and layout=="team","Unconfirmed result shown as paid")
 p.review=proof
end}
local RS={WaitForChild=function(_,name)return if name=="TeamCommand"then command else review end}
local serial=0;local HttpService={GenerateGUID=function()serial+=1;return string.format("%032x",serial)end}
local records={}
local Storage={teamJournal=function()return {update=function(key,transform)
 local nextValue=transform(records[key]);if nextValue then records[key]=nextValue end
 return true,nextValue
end}end}
local World={moveCharacter=function(p,_)p.entered=true;return true end,forgetVisit=function()end}
local perform,rendered
local Site={create=function(_,_,press)
 perform=press
 return {model={Destroy=function()end},entry={},before={},pieces=function()return {}end,render=function(project)rendered=project end}
end}
local changed=event()
local profiles={
 changed=changed,
 read=function(p)return if p.Parent==Players then Profile.copy(p.data) else nil end,
 home=function()return nil end,
 change=function(p,mutate,guard)
  local copy=Profile.copy(p.data)
  if p.Parent~=Players or not mutate(copy) or (guard and not guard()) then return false,"Rejected" end
  p.data=Profile.copy(copy)
  changed:Fire(p)
  return true
 end,
}
for i=1,3 do
 local profile=Profile.new(i);profile.onboarding={step="DONE",completed=true}
 players[i]={Parent=Players,UserId=i,data=profile,DisplayName="P"..i,GetAttribute=function()return "Ready" end}
end
"""
checks = """
Service.start(profiles)
local founder,member,stranger=table.unpack(players)
local function send(p,action,...)now+=1;command.OnServerEvent:Fire(p,action,...)end
local function run()
 local ok,reason=coroutine.resume(tick)
 assert(ok,reason)
end
send(founder,"create",1);run()
assert(founder.state.project.phase=="Lobby" and founder.state.project.leader==1)
send(founder,"invite",2)
local invitation=assert(member.state.invite)
assert(not stranger.state.invite and invitation.name=="P1","Invitation disclosed to a stranger")
send(stranger,"accept",invitation.id);assert(not stranger.data.team)
send(member,"accept",invitation.id);run()
assert(#member.state.project.members==2 and #founder.state.project.members==2)
send(member,"start",Team.template);assert(founder.state.project.phase=="Lobby","Non-leader started the contract")
send(founder,"start",Team.template)
assert(rendered and founder.state.project.phase=="Work")
send(stranger,"enter");assert(not stranger.entered)
send(member,"enter");assert(member.entered)
send(founder,"claim","Assembly");send(member,"claim","Lamp")
assert(rendered.assembly.worker==1 and rendered.lamp.worker==2)
send(member,"kitUnpack",1);assert(rendered.assembly.step==1,"Remote performed a world action")
perform(founder,"Assembly",1,"kitUnpack",function()return false end)
assert(rendered.assembly.step==1,"World performed action without physical guard")
perform(founder,"Assembly",1,"kitUnpack",function()return true end)
assert(rendered.assembly.step==2)
founder.Parent=nil;Players.PlayerRemoving:Fire(founder);run()
assert(rendered.leader==2 and rendered.assembly.worker==nil and rendered.members[1].units==1)
member.Parent=nil;Players.PlayerRemoving:Fire(member);run()
local saved=records["team:"..member.data.team.id]
assert(saved.phase=="Paused" and saved.assembly.step==2 and saved.lamp.worker==nil)
member.Parent=Players;changed:Fire(member);run()
assert(rendered.phase=="Work" and rendered.assembly.step==2 and rendered.leader==2)
send(member,"claim","Lamp")
while not Team.ready(rendered) do
 local station=if rendered.lamp.step<Team.lampEnd then "Lamp" else "Assembly"
 local track=Team.track(rendered,station)
 if not track.worker then send(member,"claim",station) end
 local first,second=Team.actions(rendered,station)
 local step=track.step
 perform(member,station,step,first,function()return true end)
 if second and Team.track(rendered,station).step==step then
  perform(member,station,step,second,function()return true end)
 end
 assert(Team.track(rendered,station).step==step+1,"Unable to complete restored station")
end
local old=perform
perform(member,nil,1,"teamFinish",function()return true end)
run()
assert(member.data.wallet.dollars==228 and member.data.progression.xp==38 and member.review.dollars==228)
assert(founder.data.wallet.dollars==0 and founder.data.team,"Offline contributor was paid into unowned session")
old(member,nil,1,"teamFinish",function()return true end)
founder.Parent=Players;changed:Fire(founder);run()
assert(founder.data.wallet.dollars==12 and not founder.data.team and member.data.wallet.dollars==228)
assert(stranger.data.wallet.dollars==0,"Idle stranger received a team share")
send(stranger,"create",1);run()
send(stranger,"start",Team.template)
send(stranger,"claim","Lamp")
perform(stranger,"Lamp",1,"lampInspect",function()return true end)
closeServer()
local shutdown=records["team:"..stranger.data.team.id]
assert(shutdown.phase=="Paused" and shutdown.lamp.step==2 and shutdown.members[1].units==1,"Shutdown lost verified progress")
"""
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=root / ".tools") as temp:
    temp.write(fixture + service + checks)
    temp.flush()
    subprocess.run(["luau", temp.name], check=True)
print("PASS team service: invites/guards, parallel work, pause/resume, handover and offline contributor settlement")

#!/usr/bin/env python3
"""Run the actual Service.start body against deterministic lifecycle dependencies."""
from pathlib import Path
import argparse
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument('--source', type=Path, default=ROOT/'src/server/ProfileService.luau')
args = parser.parse_args()
source = args.source.read_text()
assert source.startswith('--!strict'), 'Runtime source must remain strict'

header = r'''
local scenario = SCENARIO
local RealStore = require("../src/server/Domain/ProfileStore")
local RealProfile = require("../src/server/Domain/Profile")
local RealRental = require("../src/server/Domain/Rental")
local RentalRules = require("../src/server/Domain/RentalRules")
local rentalRejoin = scenario=="rental_rejoin"
local queue, time = {}, 0
local function schedule(fn, at) table.insert(queue, {co=coroutine.create(fn), at=at}) end
local task = {}
function task.spawn(fn, ...) local args=table.pack(...); schedule(function() fn(table.unpack(args,1,args.n)) end,time) end
function task.defer(fn, ...) task.spawn(fn, ...) end
function task.wait(seconds) return coroutine.yield(seconds or 0.01) end
function task.delay(seconds, fn) schedule(fn,time+seconds) end
local wallOffset=100
local os = {clock=function() return time end,time=function() return math.floor(wallOffset+time) end}
local math = table.clone(math)
math.random=function() return 0 end
local signal = {Connect=function() end}
local attrs = {}
local Players = {PlayerAdded=signal,PlayerRemoving=signal,RespawnTime=5}
local added, removing, shutdown
Players.PlayerRemoving={Connect=function(_,fn) removing=fn end}
local player = {UserId=1,Parent=Players,CharacterAdded={Connect=function(_,fn) added=fn end}}
function player:SetAttribute(key,value) attrs[key]=value end
function player:GetAttribute(key) return attrs[key] end
local spawnCount, homeCount, visitRevocations, kicks = 0, 0, 0, 0
local humanoid
function player:Kick()
    kicks+=1
    self.Parent=nil
    removing(self)
end
function player:LoadCharacterAsync()
    spawnCount+=1
    if scenario=="spawn_retry" then
        if spawnCount==1 then error("Avatar temporarily unavailable") end
        task.wait(4)
    end
    if scenario=="avatar_delayed" or scenario=="avatar_exit" then task.wait(20) end
    if scenario=="avatar_usable" then task.wait(14) end
    humanoid={Health=100}
    humanoid.IsA=function() return true end
    humanoid.Died={Once=function(_,fn)
        if scenario=="respawn" and spawnCount==1 then schedule(function() humanoid.Health=0;fn() end,26) end
    end}
    local thisHumanoid=humanoid
    self.Character={
        WaitForChild=function(_,name) return if name=="Humanoid" then thisHumanoid else nil end,
        FindFirstChild=function(_,name) return if name=="Humanoid" then thisHumanoid elseif scenario=="avatar_usable" and name=="HumanoidRootPart" then {IsA=function()return true end} else nil end,
        FindFirstChildOfClass=function() return thisHumanoid end,
        IsDescendantOf=function() return true end,
    }
    added(self.Character)
    if scenario=="avatar_usable" then task.wait(6) end
end
function Players:GetPlayers() return {player} end
local remote={OnServerEvent=signal,IsA=function() return true end}
local profileCommand
local profileRemote={OnServerEvent={Connect=function(_,fn)profileCommand=fn end},IsA=function()return true end}
local ReplicatedStorage={WaitForChild=function(_,name) return if name=="ProfileCommand" then profileRemote else remote end}
local tokenCount=0
local HttpService={GenerateGUID=function()
    if rentalRejoin then tokenCount+=1;return "token-"..tokenCount end
    return "token"
end}
local phase, storeBusy, attempts="Loading",false,0
local observed, destroyed, releases=0,0,0
local wallet={onboarding={step="INTRO"},wallet={dollars=0},progression={paintingXP=0},housing={roomTemplateId="StarterDormTemplate_v1",roomTemplateVersion=1}}
local consumed={}
if scenario=="rental" then
 wallet.housing.lease={remaining=100}
 schedule(function()humanoid.Health=0 end,10)
 schedule(function()humanoid.Health=100 end,20)
 schedule(function()player.Parent=nil;removing(player)end,43)
end
local session={
    transact=function(mutate) return mutate(wallet) end,
    close=function() phase="Closed";return true end,
    load=function() phase=if scenario=="late_load" then "Uncertain" else "Ready";return phase=="Ready" end,
    status=function() return phase end,
    retry=function() attempts+=1;if attempts>=4 then phase="Ready";return true end;return false end,
    renew=function() storeBusy=true;task.wait(10);storeBusy=false;return true end,
    read=function() return if phase=="Ready" and not storeBusy then wallet else nil end,
}
local joining = scenario=="leave_before_commit" or scenario=="leave_after_commit"
local exiting = joining or scenario=="shutdown_during_save" or rentalRejoin
local stored, writes=nil,0
local blockNext=false
local adapter={update=function(_,transform)
    writes+=1
    if writes==1 and scenario=="leave_before_commit" then task.wait(24) end
    local nextValue=transform(stored)
    if nextValue then stored=nextValue end
    if (writes==1 and scenario=="leave_after_commit") or blockNext then
        blockNext=false
        task.wait(24)
    end
    return true,nextValue
end}
local Store=if exiting then RealStore else {new=function() return session end}
local Profile=if rentalRejoin then RealProfile else {integer=function() return true end}
local RoomRules={SLOTS=16}
local Storage={create=function() return adapter end,preview=not exiting,name="CloudStub"}
local World={
    createHome=function() homeCount+=1;return {model={Destroy=function() destroyed+=1 end},ownerId=1,spawn={}} end,
    isIntruding=function() return false end,
    isPrivateIntrusion=function() return false end,
    updateVisit=function() end,
    returnHome=function() return true end,
    forgetVisit=function(userId) assert(userId==player.UserId);visitRevocations+=1 end,
}
local Instance={new=function(_,class) return {Event=signal,Fire=function() end} end}
local services={Players=Players,HttpService=HttpService,ReplicatedStorage=ReplicatedStorage}
local game={BindToClose=function(_,fn) shutdown=fn end,GetService=function(_,name) assert(services[name],name);return services[name] end}
local dependencies={
 ["./Domain/Rental"]=if rentalRejoin then RealRental else {consume=function(profile,seconds)
  assert(scenario=="rental","Unexpected rental charge")
  table.insert(consumed,seconds);profile.housing.lease.remaining-=seconds;return true
 end},["./Domain/ProfileStore"]=Store,["./Domain/Profile"]=Profile,["./Domain/RoomRules"]=RoomRules,
 ["./Storage"]=Storage,["./World"]=World,
 ["./Diagnostics"]={emit=function(event,_,entry,ok)
  if exiting and event=="profile_release" then
   assert(entry=="close" and ok and stored.leaseOwner=="","Reported an unconfirmed release")
   releases+=1
  end
 end,observe=function(_,_,profile)
  if not exiting then assert(phase=="Ready" and not storeBusy and profile==wallet,"Diagnostics received unconfirmed state") end
  observed+=1;return nil
 end},
 ["./Domain/ProfileRecovery"]={action=function(status)return if status=="Uncertain" then "retry" else nil end,code=function()return "Unavailable" end},
}
local function require(path) assert(dependencies[path],path);return dependencies[path] end
local warn=print
'''
footer = r'''
local api=serviceModule.start()
local finishedClose=false
local beforeRelease
if rentalRejoin then
    schedule(function()
        assert(api.change(player,function(p)
            p.onboarding={step="DONE",completed=true}
            p.wallet.dollars=900
            return RealRental.pay(p,p.housing.revision)
        end),"Could not establish a confirmed rental")
        assert(api.read(player).housing.lease.remaining==RentalRules.term+RentalRules.grace)
    end,2)
    schedule(function()beforeRelease=api.read(player).housing.lease.remaining end,42.9)
    schedule(function()player.Parent=nil;removing(player);shutdown()end,43)
elseif joining then
    schedule(function()player.Parent=nil;removing(player)end,1)
elseif exiting then
    schedule(function()
        blockNext=true
        assert(api.change(player,function(p)p.wallet.dollars=250;return true end),"Saved mutation was lost")
    end,2)
    schedule(function()shutdown();finishedClose=true end,3)
    schedule(function()
        assert(api.read(player)==nil and api.home(player)==nil,"Shutdown exposed the departing profile")
        assert(not api.change(player,function()error("Shutdown ran a new mutation")end),"Shutdown accepted a new write")
        assert(destroyed==1,"Shutdown kept a room until the network reply")
    end,4)
end
if scenario=="spawn_retry" then
 schedule(function() assert(attrs.ProfileStatus=="Error","Engine failure was not represented") end,1)
 schedule(function() assert(attrs.ProfileStatus=="Ready" and not player.Character and spawnCount==2,"A retry with a confirmed profile stayed on the old error") end,4)
 schedule(function() assert(attrs.ProfileStatus=="Ready" and player.Character and spawnCount==2,"Successful avatar retry waited for the 30s storage heartbeat") end,8)
end
if scenario=="avatar_delayed" or scenario=="avatar_exit" or scenario=="avatar_usable" then
 schedule(function()
  profileCommand(player,"exit")
  assert(kicks==0 and spawnCount==1 and attrs.AvatarLoadDelayed~=true,"Standard wait allowed early exit or duplicate spawn")
 end,3)
 schedule(function()
  assert(attrs.ProfileStatus=="Ready" and attrs.AvatarLoadDelayed==true and spawnCount==1,"Slow avatar did not report the active attempt")
  if scenario=="avatar_exit" then profileCommand(player,"exit") end
 end,13)
 if scenario=="avatar_delayed" then
  schedule(function()
   assert(attrs.AvatarLoadDelayed~=true and player.Character and spawnCount==1,"Finished attempt left a slow banner")
   profileCommand(player,"exit")
   assert(kicks==0, "Expired avatar exit kicked a playable character")
  end,22)
 end
 if scenario=="avatar_usable" then
  schedule(function()
   assert(attrs.AvatarLoadDelayed==true and player.Character,"Playable avatar fixture lost pending API call")
   profileCommand(player,"exit")
   assert(kicks==0,"Late exit kicked a playable character while the API was still finishing")
  end,15)
 end
end
while #queue>0 do
    table.sort(queue,function(a,b) return a.at<b.at end)
    local item=table.remove(queue,1)
    if item.at>45 then break end
    time=item.at
    local ok,duration=coroutine.resume(item.co)
    assert(ok,tostring(duration))
    if coroutine.status(item.co)~="dead" then table.insert(queue,{co=item.co,at=time+duration}) end
end
if rentalRejoin then
    assert(stored.leaseOwner=="" and releases==1 and destroyed==1,"Rental session did not release safely")
    local persisted=stored.profile.housing.lease.remaining
    local expected=RentalRules.term+RentalRules.grace
    assert(persisted>0 and expected-persisted>=38 and expected-persisted<=42,
        "Release did not count the actual online interval: "..tostring(expected-persisted))
    assert(beforeRelease>persisted,"Release failed to persist seconds since the last visible snapshot")
    assert(stored.profile.wallet.dollars==600,"Rental was charged again before rejoin")
    -- A new server has a new monotonic clock. Advance only wall time by more
    -- than the full rental + grace interval, then observe its first Ready state.
    table.clear(queue);time=0;wallOffset+=expected+86400
    player.Parent=Players;player.Character=nil;attrs={}
    local fresh=serviceModule.start()
    while #queue>0 do
        table.sort(queue,function(a,b)return a.at<b.at end)
        local item=table.remove(queue,1)
        if item.at>0.1 then break end
        time=item.at
        local ok,duration=coroutine.resume(item.co)
        assert(ok,tostring(duration))
        if coroutine.status(item.co)~="dead" then table.insert(queue,{co=item.co,at=time+duration}) end
    end
    assert(attrs.ProfileStatus=="Ready" and homeCount==2,"Rejoin did not publish a new confirmed home")
    local loaded=fresh.read(player)
    assert(loaded and loaded.wallet.dollars==600 and loaded.housing.lease.remaining==persisted,
        "Offline wall time consumed rental or changed wallet")
    print("PASS lifecycle rental: persisted release",persisted,"first Ready after offline jump",loaded.housing.lease.remaining)
    return
end
if exiting then
    if joining then
        assert(homeCount==0 and spawnCount==0 and observed==0,"Departed join published game state")
    end
    if scenario=="leave_before_commit" then
        assert(stored==nil and writes==1 and releases==0,"Departed join acquired a new lease")
    else
        assert(stored.leaseOwner=="" and releases==1,"Long in-flight operation stranded a lease")
    end
    if scenario=="shutdown_during_save" then
        assert(finishedClose and destroyed==1 and writes==3,"Shutdown did not wait for one release")
    end
    local rejoined=RealStore.new(adapter,1,"rejoined",os.time,120)
    assert(rejoined.load(),"A new server could not load without waiting for lease expiry")
    assert(rejoined.read().wallet.dollars==(if joining then 0 else 250),"Rejoin loaded the wrong wallet")
    print("PASS lifecycle",scenario,"immediate rejoin")
    return
end
if scenario=="avatar_exit" then
 assert(kicks==1 and phase=="Closed" and spawnCount==1,"Slow exit did not close the same profile or started a second avatar request")
 print("PASS lifecycle delayed avatar exit releases its confirmed session")
 return
end
if scenario=='rental' then
 assert(phase=='Closed' and #consumed==2 and consumed[1]>=18 and consumed[1]<=20 and consumed[2]>=11 and consumed[2]<=13,table.concat(consumed,','))
 print('PASS lifecycle rental: paused while dead, saved online time at heartbeat and on disconnect')
 return
end
assert(phase=="Ready" and not storeBusy,"Scenario did not finish in confirmed Ready state")
assert(attrs.ProfileStatus=="Ready","Ready state was not published")
assert(observed>0,"Confirmed publish did not initialize diagnostics")
assert(homeCount==1,"Recovered profile must create exactly one home; actual="..homeCount)
local expectedSpawns=if scenario=="late_load" or scenario=="avatar_delayed" or scenario=="avatar_usable" then 1 else 2
assert(spawnCount==expectedSpawns,"Character must eventually spawn; expected="..expectedSpawns..", actual="..spawnCount)
assert(visitRevocations==(if scenario=="respawn" then 1 else 0),"Death did not immediately release the visit")
print("PASS lifecycle",scenario,"homes",homeCount,"character loads",spawnCount)
'''
failed = False
for scenario in (
    'late_load', 'respawn', 'rental', 'spawn_retry', 'avatar_delayed', 'avatar_exit', 'avatar_usable',
    'leave_before_commit', 'leave_after_commit', 'shutdown_during_save', 'rental_rejoin',
):
    script = '--!strict\n' + header.replace('SCENARIO', '"'+scenario+'"') + '\nlocal serviceModule=(function()\n' + source + '\nend)()\n' + footer
    with tempfile.NamedTemporaryFile('w', suffix='.luau', dir=ROOT / ".tools") as f:
        f.write(script)
        f.flush()
        print(f'Running {scenario} using {args.source}', flush=True)
        result = subprocess.run(['luau', f.name], cwd=ROOT, timeout=30)
        failed |= result.returncode != 0
raise SystemExit(1 if failed else 0)

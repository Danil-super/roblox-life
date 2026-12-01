"""Exercise the server transport against three simulated online users and a durable journal."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / "src/server/GiftService.luau").read_text()
service = source[source.index("type Live ="):source.index("\nreturn Service")]
fixture = """
local Profile=require("../src/server/Domain/Profile")
local Gifts=require("../src/server/Domain/Gifts")
local Config=require("../src/server/Domain/EconomyConfig")
local now=100;local os={clock=function()return now end,time=function()return now end}
local tick
local task={
 spawn=function(fn)local co=coroutine.create(fn);local ok,why=coroutine.resume(co);assert(ok,why);if coroutine.status(co)=="suspended" then tick=co end end,
 wait=function()coroutine.yield()end,
}
local function event()
 local subscribers={}
 return {Connect=function(_,callback)table.insert(subscribers,callback)end,Fire=function(_,...)for _,f in subscribers do f(...) end end}
end
local Players={PlayerRemoving=event()}
local players={}
function Players:GetPlayers()return players end
function Players:GetPlayerByUserId(id)for _,p in players do if p.UserId==id and p.Parent==self then return p end end end
local command={OnServerEvent=event(),IsA=function()return true end,FireClient=function(_,p,state)p.state=state end}
local RS={WaitForChild=function()return command end}
local serial=0
local HttpService={GenerateGUID=function()serial+=1;return string.format("%032x",serial)end}
local decisions,fail={},false
local journal={
 update=function(key,transform)
  local nextValue=transform(decisions[key])
  if nextValue then decisions[key]=nextValue end
  if fail then fail=false;return false,"Lost result"end
  return true,nextValue
 end,
}
local Storage={giftJournal=function()return journal end}
local changed=event()
local profiles={
 changed=changed,
 read=function(p)return if p.online then Profile.copy(p.data) else nil end,
 change=function(p,mutate,guard)
  local copy=Profile.copy(p.data)
  if not p.online or not mutate(copy) or (guard and not guard()) then return false,"Rejected" end
  p.data=Profile.copy(copy)
  changed:Fire(p)
  return true
 end,
}
for i=1,3 do
 local profile=Profile.new(i)
 profile.onboarding={step="DONE",completed=true}
 profile.wallet.dollars=500
 players[i]={Parent=Players,UserId=i,data=profile,online=true}
end
"""
checks = """
Service.start(profiles)
local sender,receiver,bystander=table.unpack(players)
local function send(p,action,...)now+=1;command.OnServerEvent:Fire(p,action,...)end
local function run()
 local ok,reason=coroutine.resume(tick)
 assert(ok,reason)
end
send(sender,"send","side-table-v1",999,1)
assert(sender.data.wallet.dollars==500 and sender.state.notice=="giftUnavailable")
send(sender,"send","cozy-sofa-v1",2,1)
assert(sender.data.wallet.dollars==500 and sender.state.notice=="giftCannotBuy")
send(sender,"send","side-table-v1",2,1)
local offer=assert(receiver.state.offer)
assert(sender.data.wallet.dollars==380 and not bystander.state.offer and offer.recipient==2)
send(bystander,"accept",offer.id)
assert(not bystander.data.giftIncoming and not decisions["gift:"..offer.id])
send(bystander,"send","side-table-v1",2,1)
assert(bystander.data.wallet.dollars==500 and receiver.state.offer.id==offer.id)
send(receiver,"accept",offer.id)
assert(receiver.data.giftIncoming and not next(receiver.data.inventory))
send(receiver,"decline",offer.id)
fail=true
run()
assert(decisions["gift:"..offer.id]=="Accepted" and not next(receiver.data.inventory))
run()
run()
assert(receiver.data.inventory["gift:"..offer.id] and sender.data.wallet.dollars==380 and not sender.data.giftOutgoing)
send(receiver,"accept",offer.id);send(sender,"send","side-table-v1",2,1)
assert(sender.data.wallet.dollars==380 and not sender.data.giftOutgoing and not receiver.data.giftIncoming)
send(sender,"send","floor-plant-v1",2,2)
local declined=assert(receiver.state.offer)
send(receiver,"decline",declined.id)
run()
assert(sender.data.wallet.dollars==380 and not receiver.data.inventory["gift:"..declined.id])
send(sender,"send","floor-plant-v1",2,3)
local expiring=assert(receiver.state.offer)
now=expiring.expires
send(receiver,"accept",expiring.id)
run()
assert(sender.data.wallet.dollars==380 and not receiver.data.inventory["gift:"..expiring.id])
send(sender,"send","floor-plant-v1",2,4)
assert(sender.data.giftOutgoing)
receiver.Parent=nil
Players.PlayerRemoving:Fire(receiver)
run()
assert(sender.data.wallet.dollars==380 and not sender.data.giftOutgoing)
"""
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=root / ".tools") as temp:
    temp.write(fixture + service + checks)
    temp.flush()
    subprocess.run(["luau", temp.name], check=True)
print("PASS gift service: authoritative sender, recipient and price, replay, loss, refunds and departure")

#!/usr/bin/env python3
"""Run the real HomeCommand adapter with real furniture rules, isolated storage."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/server/HomeService.luau").read_text()
a = source.index("\tcommand.OnServerEvent:Connect")
b = source.index("\nend\nreturn Service", a)
body = source[a:b]
a = source.index("\tlocal function syncEditorLayout(")
editor_layout = source[a:source.index("\n\tlocal function root(", a)]
header = r'''
local Profile=require("../src/server/Domain/Profile")
local Furniture=require("../src/server/Domain/Furniture")
local Economy=require("../src/server/Domain/Economy")
local Rental=require("../src/server/Domain/Rental")
local p=Profile.new(1)
p.wallet.dollars=250
assert(Economy.purchase(p,"buy-one","floor-plant-v1","plant",0))
local Players={}
local player={Parent=Players,Character={}}
local c={tokens=24,lastAt=0,saving=false,editorId="editor"}
local contexts={[player]=c}
local function context()return c end
local now=0
local os={clock=function() now+=1;return now end,time=function()return 0 end}
local home=true
local shop=false
local function atHome()return home end
local function atShop()return shop end
local generated=0
local Http={GenerateGUID=function()generated+=1;return "fixture-id-"..generated end}
local writes,reconciles=0,0
local available=true
local profiles={read=function() return if available then p else nil end,change=function(_,mutate,guard)
    assert(guard());local candidate=Profile.copy(p)
    if not mutate(candidate)then return false,"Rejected"end
    writes+=1;p=candidate;return true,nil
end}
local function reconcile()reconciles+=1 end
local replies={}
local function send(_,reason,ack,_,placementAck,storeAck)
    table.insert(replies,{error=reason,ack=ack,placementAck=placementAck,storeAck=storeAck})
end
local handler
local command={OnServerEvent={Connect=function(_,fn)handler=fn end}}
local preview={FireClient=function()end}
local function packet(id,rev,x)
    return {action="place",requestId=id,editorId="editor",itemId="plant",revision=rev,
        pose={x=x,z=3,rotationY=0,mode="Grid"}}
end
'''
cases={
    "rent_uses_server_terms_and_only_charges_once": r'''
p.wallet.dollars=400
local d={action="rent",editorId="editor",revision=0}
handler(player,d)
assert(replies[#replies].error=="RentTraining" and writes==0)
p.onboarding={completed=true,step="DONE"}
home=false;handler(player,d);assert(replies[#replies].error=="GoHome" and writes==0)
home=true;d.price=1;handler(player,d);assert(writes==0,"Client rent price accepted")
d.price=nil;handler(player,d);handler(player,d)
assert(writes==1 and p.wallet.dollars==100 and p.housing.lease and p.housing.revision==1)
handler(player,packet("before-rent",0,5))
assert(writes==1 and replies[#replies].error=="StaleRevision")
handler(player,packet("new-revision-old-editor",1,5))
assert(writes==1 and replies[#replies].error=="StaleRevision" and
    replies[#replies].placementAck=="new-revision-old-editor","A fresh revision revived the old editor")
local current=packet("new-revision-new-editor",1,5)
current.editorId=c.editorId
handler(player,current)
assert(writes==2 and replies[#replies].placementAck=="new-revision-new-editor" and
    replies[#replies].error==nil and p.housing.placements.plant.x==5,
    "The current apartment editor could not install an owned item")
''',
    "buy_ack_away_with_old_editor_after_room_change": r'''
p.onboarding={completed=true,step="DONE"}
p.wallet.dollars=900
handler(player,{action="rent",editorId="editor",revision=0})
assert(writes==1 and p.wallet.dollars==600,"Fixture rent failed")
home=false;shop=true
handler(player,{action="buy",editorId="editor",requestId="shop-buy",catalogId="floor-plant-v1"})
assert(c.editorId~="editor" and writes==2 and p.wallet.dollars==420,"Room transition blocked a shop purchase")
assert(replies[#replies].ack=="shop-buy" and replies[#replies].error==nil,"Purchase ack disappeared")
''',
    "indigo_uses_confirmed_general_xp": r'''
p.onboarding={completed=true,step="DONE"}
p.progression.xp=99
local d={action="finish",finishId="wallIndigo",revision=0,editorId="editor",xp=100,level=2}
handler(player,d)
assert(#replies==0 and writes==0)
d.xp=nil;d.level=nil;handler(player,d)
assert(replies[#replies].error=="FinishLocked" and writes==0)
p.progression.xp=100
handler(player,d);handler(player,d)
assert(writes==1 and p.housing.wallFinish=="wallIndigo" and p.progression.xp==100)
assert(p.wallet.dollars==70 and p.housing.revision==1)
''',
    "finish_checks_owner_location_revision_and_repeat": r'''
p.onboarding={completed=true,step="DONE"}
local d={action="finish",finishId="wallClay",revision=0,editorId="editor"}
home=false;handler(player,d);assert(replies[#replies].error=="GoHome" and writes==0)
home=true;d.editorId="expired";handler(player,d);assert(replies[#replies].error=="StaleRevision" and writes==0)
d.editorId="editor";handler(player,d);handler(player,d)
assert(writes==1 and reconciles==1 and p.housing.wallFinish=="wallClay" and p.housing.revision==1)
d.finishId="wallNina";handler(player,d);assert(replies[#replies].error=="FinishLocked" and writes==1)
d.finishId="floorSlate";handler(player,d);assert(replies[#replies].error=="StaleRevision" and writes==1)
d.revision=1;handler(player,d);assert(writes==2 and p.housing.floorFinish=="floorSlate" and p.wallet.dollars==70)
''',
    "store_retry_no_write_and_stale_after_replacement": r'''
handler(player,packet("place-one",0,5))
local d={action="store",requestId="store-one",editorId="editor",itemId="plant",revision=1}
handler(player,d)
assert(writes==2 and p.housing.revision==2 and p.housing.placements.plant==nil,"Store failed")
assert(replies[#replies].storeAck=="store-one" and replies[#replies].error==nil,"Store ack missing")
for _=1,4 do handler(player,d)end
assert(writes==2 and reconciles==2,"Store retry rewrote profile")
handler(player,packet("place-two",2,8))
handler(player,d)
assert(writes==3 and p.housing.placements.plant.x==8,"Old store removed a newer placement")
assert(replies[#replies].storeAck=="store-one" and replies[#replies].error=="StaleRevision")
assert(p.wallet.dollars==70 and p.inventory.plant~=nil,"Store changed money or ownership")
''',
    "store_requires_valid_identity_and_context": r'''
handler(player,packet("place-one",0,5));local before=writes
handler(player,{action="store",editorId="editor",itemId="plant",revision=1})
assert(writes==before and p.housing.placements.plant~=nil,"Missing ID was accepted")
home=false;handler(player,{action="store",requestId="store-one",editorId="editor",itemId="plant",revision=1})
assert(replies[#replies].storeAck=="store-one" and replies[#replies].error=="GoHome")
assert(writes==before and p.housing.placements.plant~=nil,"Away store changed placement")
''',

    "duplicate_no_write_and_stale_replay": r'''
local first=packet("place-one",0,5)
handler(player,first)
assert(writes==1 and reconciles==1 and p.housing.revision==1)
assert(replies[#replies].placementAck=="place-one" and not replies[#replies].error)
for _=1,5 do handler(player,first)end
assert(writes==1 and reconciles==1,"Retry wrote/recreated confirmed furniture")
handler(player,packet("place-two",1,8))
assert(writes==2 and p.housing.placements.plant.x==8 and p.housing.revision==2)
handler(player,first)
assert(writes==2 and p.housing.placements.plant.x==8,"Late old operation moved furniture backwards")
assert(replies[#replies].placementAck=="place-one" and replies[#replies].error=="StaleRevision")
assert(p.wallet.dollars==70)
''',
    "malformed_foreign_and_blocked_requests": r'''
local d=packet("place-one",0,5);d.requestId=nil;handler(player,d)
d=packet("place-one",0,5);d.pose.x=0/0;handler(player,d)
assert(replies[#replies].placementAck=="place-one" and replies[#replies].error=="InvalidPose")
d=packet("place-two",0,0);handler(player,d)
assert(replies[#replies].placementAck=="place-two" and replies[#replies].error=="Blocked")
d=packet("place-three",0,5);d.editorId="foreign";handler(player,d)
assert(replies[#replies].error=="StaleRevision")
assert(writes==0 and next(p.housing.placements)==nil and p.wallet.dollars==70)
''',
    "busy_unknown_and_location_refusals": r'''
c.saving=true;handler(player,packet("place-one",0,5));assert(#replies==0)
c.saving=false;available=false;handler(player,packet("place-one",0,5))
assert(replies[#replies].placementAck=="place-one" and replies[#replies].error=="Unavailable")
available=true;home=false;handler(player,packet("place-one",0,5))
assert(replies[#replies].placementAck=="place-one" and replies[#replies].error=="GoHome")
assert(writes==0)
''',
}
for name,checks in cases.items():
    with tempfile.NamedTemporaryFile("w",suffix=".luau",dir=ROOT/".tools")as f:
        f.write(header+editor_layout+body+checks);f.flush()
        subprocess.run([str(ROOT/".tools/bin/luau"),f.name],cwd=ROOT,check=True)
    print("PASS PlacementAdapter:",name)

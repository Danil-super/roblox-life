#!/usr/bin/env python3
"""Run the real purchase callback: duplicate clicks and timeout retain one intent."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/client/HomeController.luau").read_text()
start = source.index("\tlocal function buy(")
finish = source.index("\n\tlocal function render()", start)
body = source[start:finish]
header = '''
local PurchaseFlow = require("../src/shared/PurchaseFlow")
local now, generated = 0, 0
local os = {clock = function() return now end}
local Http = {GenerateGUID = function() generated += 1;return "request-"..generated end}
local function t(key) return key end
local state = {available=true, nearShop=true,items={}}
local profileStatus = "Ready"
local player = {UserId=7,GetAttribute=function(_,key)assert(key=="ProfileStatus");return profileStatus end}
local purchaseRevision
local purchase, storing = nil, nil
local lastError, errorUntil, listKey = nil, 0, ""
local sent = {}
local function send(action, packet)
    assert(action == "buy")
    table.insert(sent, packet)
end
local product = {id="floor-plant-v1",dollars=180}
'''
cases = {
    "pending_store_blocks_purchase": '''storing={requestId="store-one"};buy(product);assert(#sent==0,"Store allowed concurrent purchase")''',

    "rapid_clicks": '''
buy(product);buy(product);buy(product)
assert(#sent==1,"Busy purchase sent another request")
assert(generated==1,"Busy purchase generated another payment ID")
''',
    "timeout_same_intent": '''
buy(product);now=20;buy({id="floor-lamp-v1",dollars=220})
assert(#sent==1,"Unknown result allowed a different purchase")
buy(product)
assert(#sent==2 and sent[1].requestId==sent[2].requestId,"Retry created another payment")
buy(product);assert(#sent==2,"Retry did not enter busy state")
''',
    "away_or_unavailable": '''
state.nearShop=false;buy(product);assert(#sent==0)
state.nearShop=true;state.available=false;buy(product);assert(#sent==0)
''',
    "exact_pending_v29_away_retry_only": r'''
buy(product);now=9;state.nearShop=false;state.profileRevision=7;purchaseRevision=7
local id=purchase.requestId
buy(product,id,true)
assert(#sent==2 and sent[2].requestId==id and generated==1,"Away retry minted a new ID or failed exact existing request")
buy(product,id,true);assert(#sent==2,"Away retry bypassed delay")
now=20;profileStatus="Saving";buy(product,id,true);assert(#sent==2,"Saving client retried")
profileStatus="Ready";state.available=false;buy(product,id,true);assert(#sent==2,"Unavailable snapshot retried")
state.available=true;purchaseRevision=8;buy(product,id,true);assert(#sent==2,"Stale same-housing-revision header retried")
state.profileRevision=8;purchaseRevision=nil;buy(product,id,true);assert(#sent==2,"No watermark retried")
purchaseRevision=8;buy(product,"wrong-rendered-id",true);assert(#sent==2,"Stale same SKU closure retried different request")
buy({id="floor-lamp-v1"},id,true);assert(#sent==2,"Away button changed SKU")
purchase=nil;buy(product,id,true);assert(#sent==2 and generated==1,"Old away closure minted a new request")
state.nearShop=true;buy(product,id,true);assert(#sent==2 and generated==1,"Stale away-rendered callback authorized a new near-shop purchase")
buy(product);assert(#sent==3 and generated==2,"Ordinary near-shop path changed")
''',
}
for name, assertions in cases.items():
    with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools") as script:
        script.write(header + body + "\n" + assertions)
        script.flush()
        subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)
    print("PASS PurchaseUI:", name)

# Execute the actual confirmation branch, not an imitation of the state update.
a = source.index("\t\tlocal nextPurchase, outcome, itemId, observedRevision =")
b = source.index("\n\t\tif s.openShop", a)
observe_body=source[a:b]
confirmation_fixture=r'''
local PurchaseFlow=require("../src/shared/PurchaseFlow")
local Strings=require("../src/shared/Strings")
local profileStatus="Ready"
local player={UserId=311,GetAttribute=function()return profileStatus end}
local os={clock=function()return 100 end}
local purchase=PurchaseFlow.request(nil,"floor-plant-v1","held-buy",0)
local purchaseRevision,purchasedItem,lastError,errorUntil=nil,"previous-home-item",nil,0
local routeTarget="Home"
local focus={tab="Furniture",id="prior-focus"}
local sent=0
local function send()sent+=1 end
local function observe(s)
ACTUAL_CONFIRMATION
end
local s={available=true,revision=1,profileRevision=7,items={},ack="held-buy",heldPurchaseProof={
 requestId="held-buy",ownerUserId=311,location="Workshop",profileRevision=7,workshopRevision=2,modelVersion=1,
 receipt={operationId="purchase:held-buy",kind="Purchase",subjectId="floor-plant-v1",itemInstanceId="held",dollarsDelta=-180,xpDelta=0,at=0}
}}
observe(s)
assert(purchase==nil and purchaseRevision==7 and purchasedItem==nil and lastError=="AlreadyInWorkshop" and errorUntil==104,
 "Actual held confirmation failed to clear pending or stale home shortcut")
assert(routeTarget=="Home" and focus.id=="prior-focus" and sent==0,"Held confirmation changed route/focus or sent a new command")
assert(Strings.text("en","homeError"..lastError)=="Already in your workshop. No second charge."
 and Strings.text("ru","homeError"..lastError)=="Предмет уже в твоей мастерской. Повторного списания нет.","Held status not truthful/localized")
observe(s)
assert(purchase==nil and purchasedItem==nil and routeTarget=="Home","Duplicate proof changed state")
purchase=PurchaseFlow.request(nil,"floor-plant-v1","ordinary",0)
profileStatus="Saving"
observe({available=true,profileRevision=9,revision=1,items={}})
assert(purchase and purchaseRevision==9,"Actual Saving event failed to advance confirmed profile watermark")
profileStatus="Ready"
observe({available=true,profileRevision=8,revision=1,items={{id="home",catalogId="floor-plant-v1",purchaseOperationId="purchase:ordinary"}}})
assert(purchase and purchaseRevision==9 and purchasedItem==nil,"Actual older ordinary positive settled after Saving watermark")
observe({available=true,items={},ack="ordinary",error="GoShop"})
assert(purchase and purchaseRevision==9,"Actual unversioned terminal error settled version-aware pending")
observe({available=true,profileRevision=9,items={{id="home",catalogId="floor-plant-v1",purchaseOperationId="purchase:ordinary"}}})
assert(purchase==nil and purchasedItem=="home" and lastError=="Bought" and routeTarget==nil,"Ordinary fresh confirmation changed")
'''
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools") as script:
    script.write(confirmation_fixture.replace("ACTUAL_CONFIRMATION",observe_body))
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)
print("PASS PurchaseUI: actual held confirmation clears stale home shortcut, no route/focus/send; ordinary confirmation retained")

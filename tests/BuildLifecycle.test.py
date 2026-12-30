#!/usr/bin/env python3
"""Run actual editor cleanup with its actual housing exit callback."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/client/BuildController.luau").read_text()
housing = (ROOT / "src/client/HomeController.luau").read_text()
start = source.index("\tlocal function stop(")
stop = source[start:source.index("\n\tlocal function change()", start)]
start = source.index("\tplayer.CharacterRemoving:Connect")
removal = source[start:source.index('\n\tlocal event =', start)]
start = source.index("update = function(s: Types.Snapshot)")
update = "local " + source[start:source.index("\n\t\tend,", start) + len("\n\t\tend")]
start = housing.index("\tlocal builder = Build.start(")
exit_callback = housing[start:housing.index("\n\tlocal function thumbnail", start)]
start = source.index("\t\tdeathConnection = humanoid.Died:Once")
death_hook = source[start:source.index("\n\t\tmouseHeld = false", start)]
header = r'''
local active, waiting, valid, touch = true, true, true, {}
local mouseHeld=true
local pending = {requestId="place-old"}
local bar = {Visible=true}
local attributes = {}
local screen = {SetAttribute=function(_,key,value) attributes[key]=value end}
local send, language = function() end, function() return "en" end
local inventory, homePanel = {Visible=false}, {Visible=false}
local exits=0
local function show() inventory.Visible=true;exits+=1 end
local function hidePanels() inventory.Visible=false;exits+=1 end
local onExit
local Build={start=function(_,_,_,fn) onExit=fn;return {} end}
local unbound, disconnected = 0, 0
local CAS={UnbindAction=function() unbound+=1 end}
local camera={CameraType="Scriptable"}
local workspace={CurrentCamera=camera}
local oldType, oldSubject, oldFrame, oldFov = "Custom",{Parent=true},"saved",70
local altered, visibility = {}, {}
local destroyed=0
local ghost={Destroy=function() destroyed+=1 end}
local guideDestroyed=0
local guides={destroy=function()guideDestroyed+=1 end}
local item, floor = {}, {}
local deathConnection={Disconnect=function() disconnected+=1 end}
local died
local humanoid={Died={Once=function(_,fn)
    died=fn
    return {Disconnect=function() disconnected+=1 end}
end}}
local removed
local player={CharacterRemoving={Connect=function(_,fn) removed=fn end}}
local snapshot={editorId="old",homeName="Home_1",nearHome=true}
'''
cases = {
    "cancel_returns_inventory": '''
stop()
assert(inventory.Visible and exits==1,"Cancel should return to inventory")
assert(not active and not bar.Visible and destroyed==1 and unbound==1)
assert(camera.CameraType=="Custom" and attributes.Building==false and pending==nil,"Cancel retained an old intent")
''',
    "removal_returns_exploration": '''
removed()
assert(not inventory.Visible and not homePanel.Visible,"Death reopened a modal and hid touch controls")
assert(not active and destroyed==1 and camera.CameraType=="Custom" and pending==nil,"Death retained an old intent")
''',
    "nonce_change_returns_exploration": '''
update({editorId="new",homeName="Home_1",nearHome=true,available=false,items={}})
assert(not active and not inventory.Visible,"Stale editor reopened inventory")
''',
    "left_home_returns_exploration": '''
update({editorId="old",homeName="Home_1",nearHome=false,available=true,items={}})
assert(not active and not inventory.Visible,"Invalid location reopened inventory")
''',
    "repeated_cleanup_is_safe": '''
removed();removed();stop()
assert(destroyed==1 and unbound==1 and exits==1,"Cleanup repeated side effects")
assert(guideDestroyed==1 and guides==nil,"Repeated cleanup retained or destroyed guides twice")
''',
    "death_signal_returns_exploration": '''
died()
assert(not active and not inventory.Visible,"Died signal reopened inventory")
assert(disconnected==1,"Death listener was not released")
''',
    "cancel_releases_listener": '''
stop();died()
assert(inventory.Visible and exits==1 and disconnected==1,"Old death callback affected a closed editor")
''',
}
for name, checks in cases.items():
    with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools") as script:
        script.write(header + exit_callback + stop + "\n" + removal + "\n" + update + "\n" + death_hook + "\n" + checks)
        script.flush()
        subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)
    print("PASS BuildLifecycle:", name)

start = source.index("\tscreen.Destroying:Once(function()")
hook = source[start:source.index("\n\treturn {", start)]
destroy_setup = '''
local disposed=false
local focusDisconnected=0
local focusConnection={Disconnect=function()focusDisconnected+=1 end}
local destroyHud
screen.Destroying={Once=function(_,fn)destroyHud=fn end}
local cameraUnbound=0
local RunService={UnbindFromRenderStep=function(_,name)
 assert(name=="FurnitureView","Wrong binding released");cameraUnbound+=1
end}
'''
destroy_checks = '''
destroyHud()
assert(disposed and not active and not inventory.Visible and not bar.Visible,"Destroyed HUD retained editor")
assert(guideDestroyed==1 and guides==nil and destroyed==1 and cameraUnbound==1,"Destroyed HUD retained guides or camera binding")
assert(camera.CameraType=="Custom" and pending==nil,"Destroyed HUD retained camera or placement")
assert(focusDisconnected==1 and not mouseHeld,"Destroyed HUD retained focus observer or drag")
'''
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools") as script:
    script.write(header + exit_callback + stop + destroy_setup + hook + destroy_checks)
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)
print("PASS BuildLifecycle: HUD destruction removes guides, clears placement and releases camera binding")

# Exercise the exact server snapshot and command editor guards around real rental
# transitions, then deliver that snapshot to the existing client cleanup path.
server = (ROOT / "src/server/HomeService.luau").read_text()
a = server.index("\tlocal contexts:")
context_code = server[a:server.index("\n\tlocal function root(", a)]
a = server.index("\t\tlocal c = context(player)", server.index("\tlocal function send("))
snapshot_code = server[a:server.index("\n\t\tlocal items:", a)]
command_start = server.index('if action == "sync" then')
a = server.index("\t\tlocal p = profiles.read(player)", command_start)
command_gate = server[a:server.index('\n\t\tif action == "probe"', a)]
rental_setup = r'''
local Profile=require("../src/server/Domain/Profile")
local Rental=require("../src/server/Domain/Rental")
local Terms=require("../src/server/Domain/RentalRules")
local Economy=require("../src/server/Domain/Economy")
local Furniture=require("../src/server/Domain/Furniture")
local Held=require("../src/server/Domain/HeldPurchaseProof")
local p=Profile.new(7)
p.onboarding={step="DONE",completed=true}
p.wallet.dollars=1200
player.Character={}
local available=true
local profiles={read=function()return if available then p else nil end,home=function()return {} end}
local seq=0
local Http={GenerateGUID=function()seq+=1;return "editor-"..seq end}
local reply
local function send(_,reason)reply=reason end
'''
rental_cases = r'''
local initial=roomSnapshot().editorId
assert(Economy.purchase(p,"bought-plant","floor-plant-v1","plant",1),"Fixture purchase failed")
local dorm={x=8,z=6,rotationY=0,mode="Grid"}
local alcove={x=-10,z=-6,rotationY=0,mode="Grid"}
assert(Furniture.place(p,"plant",dorm,p.housing.revision),"Fixture dorm placement failed")
assert(roomSnapshot().editorId==initial,"Ordinary furniture placement invalidated its layout")

-- Command arrives after the profile's rental transaction but before HomeService
-- reconciles its models or sends its next snapshot. A newer revision isn't enough.
assert(Rental.pay(p,p.housing.revision),"Could not rent the apartment")
assert(not mayEdit("place",initial) and reply=="StaleRevision",
    "An old dorm editor accepted the apartment revision before the next snapshot")
local apartment=roomSnapshot().editorId
assert(apartment~=initial and mayEdit("place",apartment),"Apartment editor missing")
assert(mayEdit("buy",initial),"Shop purchase unexpectedly required the current room editor")
assert(Furniture.place(p,"plant",alcove,p.housing.revision),"Fixture apartment placement failed")
assert(roomSnapshot().editorId==apartment,"Same-layout placement invalidated the apartment editor")

-- Losing a read, moving through the timer, or renewing inside the grace period
-- must not disrupt an open apartment editor.
available=false
assert(roomSnapshot().editorId==apartment,"Unavailable profile invented a room change")
available=true
assert(Rental.consume(p,1) and roomSnapshot().editorId==apartment,"Ordinary tick closed the editor")
assert(Rental.consume(p,Terms.term-1) and roomSnapshot().editorId==apartment,"Entering grace closed the editor")
assert(Rental.pay(p,p.housing.revision) and roomSnapshot().editorId==apartment,"Renewal closed the editor")
snapshot=roomSnapshot()
assert(Rental.consume(p,Terms.term+Terms.grace),"Could not expire the apartment")
local free=roomSnapshot()
assert(free.homeName==snapshot.homeName and free.revision~=snapshot.revision,
    "The lease did not change layouts inside the same World home")
assert(free.editorId~=apartment and not mayEdit("place",apartment) and reply=="StaleRevision",
    "An old apartment editor accepted the new dorm revision")
update(free)
assert(not active and pending==nil and not bar.Visible and camera.CameraType=="Custom",
    "Expiry left the apartment preview or pending placement open in the dorm")
assert(destroyed==1 and guideDestroyed==1 and unbound==1 and not inventory.Visible,
    "Layout change retained guides or blocked exploration")
assert(mayEdit("probe",free.editorId) and p.housing.placements.plant.x==8,
    "New dorm editor or its original furniture did not return")

assert(Rental.pay(p,p.housing.revision),"Could not rent again")
local returned=roomSnapshot().editorId
assert(returned~=free.editorId and returned~=apartment and mayEdit("place",returned),
    "Renting again allowed a previous layout's editor")
assert(p.housing.placements.plant.x==-10,"Retiring the editor changed archived furniture")
'''
snapshot = """
local function roomSnapshot()
""" + snapshot_code + """
 return {editorId=c.editorId,homeName="Home_1",available=p~=nil,nearHome=true,revision=if p then p.housing.revision else 0}
end
"""
gate = """
local function mayEdit(action, editorId)
 local c=context(player)
 local d={editorId=editorId,revision=p.housing.revision}
""" + command_gate + """
 return true
end
"""
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools") as script:
    script.write(header + exit_callback + stop + "\n" + update + "\n" + rental_setup
                 + context_code + snapshot + gate + rental_cases)
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)
print("PASS BuildLifecycle: confirmed room changes retire old editors and preserve renewed leases")

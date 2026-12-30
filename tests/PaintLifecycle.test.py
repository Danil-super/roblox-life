#!/usr/bin/env python3
"""Execute the actual painting cleanup and death/removal hooks."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/client/PaintController.luau").read_text()
start = source.index("\tlocal function stop(): ()")
stop = source[start:source.index("\n\tlocal function flush()", start)]
start = source.index("\t\tdeathConnection = humanoid.Died")
hook = source[start:source.index("\n\t\twall = target", start)]
start = source.index("\tlocal removingConnection = player.CharacterRemoving:Connect")
removal = source[start:source.index("\n\tlocal beganConnection = UIS.InputBegan", start)]
header = r'''
local active,held,touch = true,true,{}
local cameraReady=true
local disposed=false
local missing,manualGaps=true,true
local queue,current,inflight,inspectPending = {{points={1}}},{},7,true
local reviewRequestId,syncSent,reviewTimedOut="review",true,true
local toolbar={Visible=true}
local unbound,disconnected,destroyed,inkDestroyed=0,0,0,0
local ink={destroy=function()inkDestroyed+=1 end}
local CAS={UnbindAction=function() unbound+=1 end}
local camera={CameraType="Scriptable"}
local workspace={CurrentCamera=camera}
local Enum={CameraType={Custom="Custom"}}
local previousCameraType,previousSubject,previousFrame,previousFov=nil,{Parent=true},"saved",70
local part={Parent=true,LocalTransparencyModifier=1}
local altered={[part]=0.3}
local surface={Destroy=function() destroyed+=1 end}
local roller={destroy=function() destroyed+=1 end}
local sound={}
local strokes={1}
local gui={Visible=false,IsA=function() return true end}
local onDestroy,viewUnbound,inputDisconnected=nil,0,0
local screen={FindFirstChild=function() return gui end,Destroying={Once=function(_,fn)onDestroy=fn end}}
local RunService={UnbindFromRenderStep=function()viewUnbound+=1 end}
local beganConnection={Disconnect=function()inputDisconnected+=1 end}
local changedConnection=beganConnection
local endedConnection=beganConnection
local focusConnection=beganConnection
local effectsDisconnected=0
local effectsConnection={Disconnect=function()effectsDisconnected+=1 end}
local motionConnection=effectsConnection
local died,removed,deathConnection
local humanoid={Died={Once=function(_,fn)
    died=fn;return {Disconnect=function() disconnected+=1 end}
end}}
local player={CharacterRemoving={Connect=function(_,fn) removed=fn;return {Disconnect=function()inputDisconnected+=1 end}end}}
'''
cases = {
    "death_clears_input_and_effects": '''
died()
assert(not active and not held and touch==nil and #queue==0 and current==nil and inflight==nil)
assert(not toolbar.Visible and not inspectPending and reviewRequestId==nil and not syncSent and not reviewTimedOut)
assert(destroyed==2 and disconnected==1 and inkDestroyed==1 and ink==nil)
assert(not missing and not manualGaps,"Gap guide leaked into another work session")
''',
    "camera_and_visibility_restored": '''
stop()
assert(camera.CameraType=="Custom" and camera.CameraSubject==previousSubject)
assert(camera.CFrame=="saved" and camera.FieldOfView==70 and gui.Visible)
assert(not cameraReady,"Stopped view retained camera readiness")
assert(part.LocalTransparencyModifier==0.3 and #strokes==0 and inkDestroyed==1)
''',
    "removal_fallback": '''
removed();assert(not active and not toolbar.Visible and unbound==1)
''',
    "repeated_close_is_safe": '''
stop();died();removed();stop()
assert(destroyed==2 and disconnected==1 and unbound==1 and inkDestroyed==1,"Cleanup repeated")
''',
    "camera_removed_during_cleanup": '''
workspace.CurrentCamera=nil;died()
assert(not active and destroyed==2 and gui.Visible,"Missing camera prevented cleanup")
''',
}
start = source.index("\tscreen.Destroying:Once(")
finish = source.index("\n\treturn {", start)
teardown = source[start:finish]
start=source.index("\tlocal function enter(")
finish=source.index("\n\t\tlocal camera = workspace.CurrentCamera",start)
entry_guard=source[start:finish]+"\n entered+=1\nend\n"
cases["screen_destroy_releases_surface_and_input"] = '''
onDestroy()
local entered=0
'''+entry_guard+'''
enter({},{});assert(entered==0 and disposed,"Late callback recreated destroyed painting view")
assert(not active and inkDestroyed==1 and destroyed==2 and viewUnbound==1 and inputDisconnected==5,"Destroyed HUD retained paint graphics or service input")
assert(effectsDisconnected==2,"Destroyed HUD retained preference subscriptions")
'''
for name, checks in cases.items():
    with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools") as script:
        script.write(header + stop + "\n" + hook + "\n" + removal + "\n" + teardown + "\n" + checks)
        script.flush()
        subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)
    print("PASS PaintLifecycle:", name)


# Actual guard + update + stop + flush. The fixture stubs only the camera's later
# entry work, not the guard or work termination path.
start=source.index("\tlocal coatContext:")
access=source[start:source.index("\n\tlocal function paintColor()",start)]
start=source.index("\t\tupdate = function(s: Types.Snapshot): ()")
end=source.index("\n\t\tend,",start)
update=source[start:end].replace("update = function","local update = function",1)+"\nend\n"
start=source.index("\tlocal function flush()")
flush=source[start:source.index("\n\tlocal function finishStroke(",start)]
extra=r'''
local Coats=require("../src/shared/FinishCoats")
local Config=require("../src/shared/PaintConfig")
local sentAt,sequence,sends,finished,renders=0,7,0,0,0
local function send()sends+=1 end
local function finishStroke()finished+=1 end
local function render()renders+=1 end
local function state(pass)
 return {phase="Painting",paintPass=pass,available=true,jobId="job",workId="one",sequence=7,
  wallId="wall-b",contractId="paint-sunroom-v1",surfaceIndex=2,surfaceTotal=2,requiredColorId="mint",
  count=0,mask=string.rep("0",96),offers={{id="paint-sunroom-v1",secondCoatWall=2}}}
end
local snapshot=state("Coat1")
local entered=0
'''
checks=r'''
assert(coatAllowed(snapshot),"Valid original coat rejected")
local invalid=state("Coat1");invalid.available=false;invalid.sequence=8
update(invalid)
assert(not active and not held and touch==nil and #queue==0 and current==nil and inflight==nil and ink==nil and finished==0,"Busy same-ID coat retained input or predictions")
flush();assert(sends==0 and renders==1,"Busy same-ID coat emitted stored packet")
enter({},invalid);assert(entered==0,"Busy direct entry admitted")
invalid.available=true;invalid.count=1
enter({},invalid);assert(entered==0,"Malformed direct entry admitted")
local missing=state(nil);missing.offers=nil
update(missing);enter({},missing);assert(entered==0 and sends==0,"Missing same-ID coat reopened normal paint")
local changed=state("Coat2");update(changed);enter({},changed)
assert(entered==0,"Same-ID pass change admitted")
local valid=state("Coat1");update(valid)
assert(not active and entered==0,"Recovery unexpectedly reopened camera")
enter({},valid);assert(entered==1,"Explicit valid recovery blocked")
local fresh=state("Coat2");fresh.workId="two";update(fresh);enter({},fresh)
assert(entered==2,"Fresh second pass blocked")
local primer={phase="Painting",paintPass="Primer",jobId="another",workId="primer"}
update(primer);enter({},primer);assert(entered==3,"Primer changed")
local normal={phase="Painting",jobId="another",workId="normal"}
update(normal);enter({},normal);assert(entered==4,"OFF normal entry changed")
local legacy=state(nil);legacy.workId="legacy";legacy.touchingUp=true
update(legacy);enter({},legacy);assert(entered==5,"Legacy checked touch-up blocked")
'''
with tempfile.NamedTemporaryFile('w',suffix='.luau',dir=ROOT/'.tools') as script:
    script.write(header+extra+access+stop+"\n"+flush+"\n"+entry_guard+update+checks)
    script.flush()
    subprocess.run([str(ROOT/'.tools/bin/luau'),script.name],cwd=ROOT,check=True)
print("PASS PaintLifecycle: malformed/busy same-coat snapshot stops actual input/queue/predictions, explicit valid reentry, normal and primer preserved")

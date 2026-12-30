#!/usr/bin/env python3
"""Execute actual paint feedback: predictions never become confirmed progress."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/client/PaintController.luau").read_text()
start = source.index("\tlocal function render(): ()")
render = source[start:source.index("\n\tlocal function enter(", start)]
header = '''
local View=require("../src/shared/PaintView")
local Config=require("../src/shared/PaintConfig")
local PrimerZones=require("../src/shared/PrimerZones")
local Coats=require("../src/shared/FinishCoats")
local snapshot={count=0,mask=string.rep("0",96),error=nil,phase="Painting"}
local function language()return "en"end
local profileStatus="Ready"
local player={GetAttribute=function()return profileStatus end}
local Strings={text=function(_,key)
    return if key=="coatOneProgress" then "coat 1 %d/%d" elseif key=="coatOneCheckReady" then "check coat 1 %d/%d" elseif key=="primerProgress" then "primer %d/%d" elseif key=="primerCheckReady" then "check primer %d/%d" elseif key=="paintProgress" then "%s · %d%% / %d%%" elseif key=="paintOptional"then "optional %d%%"elseif key=="paintExcellent"then "excellent %d%%"elseif key=="paintPerfect"then "perfect %d%%"elseif key=="surfaceProgress" then "Wall %d / %d" elseif key=="paintGapsShow"then "show %d"elseif key=="paintGapsHide"then "hide %d"else key
end}
local UDim2={fromScale=function(x,y)return {x=x,y=y}end}
local title,review,leave,fill,threshold={},{},{},{},{}
local cells,strokes={},{}
for i=1,96 do cells[i]={};strokes[i]={}end
local receivedMask=nil
local ink={update=function(mask)receivedMask=mask end,step=function()end}
local missing=false
local disposed=false
local active,manualGaps=true,false
local cameraReady=true
local toggle
local gaps={Activated={Connect=function(_,fn)toggle=fn end}}
local queue,current,inflight,sequence,inspectPending={17},{23},7,7,false
local reviewTimedOut=false
local held,touch=true,{}
local sends=0
local function send()sends+=1 end
'''
checks = '''
cameraReady=false;render()
assert(not review.Active and not gaps.Active,"Moving camera enabled work controls")
cameraReady=true
render()
assert(fill.Size.x==0 and receivedMask==snapshot.mask,"Visual layer invented confirmed area")
assert(threshold.Visible and threshold.Position.x==Config.threshold,"Normal finish target changed")
for _,s in strokes do assert(not s.Enabled,"Grid shown during normal painting")end
snapshot.count=76;snapshot.mask=string.rep("1",76)..string.rep("0",20);missing=true
render()
assert(title.Text=="paintMissing · 79% / 80%","Missing area instruction unclear")
for i=1,96 do assert(strokes[i].Enabled==(i>76),"Wrong gap highlighted")end
snapshot.count=77;snapshot.mask=string.rep("1",77)..string.rep("0",19)
render()
assert(title.Text=="optional 80%" and fill.Size.x==77/96,"Threshold readiness missing")
for _,s in strokes do assert(not s.Enabled,"Unnecessary exact-coverage demand")end
manualGaps=true;render()
assert(gaps.Text=="hide 19"and gaps.Active,"Optional gap guide unavailable above acceptance threshold")
for i=1,96 do assert(strokes[i].Enabled==(i>77),"Optional guide lost the remaining accepted-wall gaps")end
manualGaps=false;render()
snapshot.error="Drying";render()
assert(title.Text=="paintWait · 80% / 80%","Covered wall falsely asks for more paint")
assert(snapshot.count==77 and snapshot.error=="Drying" and receivedMask==snapshot.mask,"Rendering changed authoritative state")
snapshot.error=nil;render();assert(title.Text:find("optional",1,true))
snapshot.count=91;render();assert(title.Text=="optional 94%","Excellent goal reached early")
snapshot.count=92;render();assert(title.Text=="excellent 95%","Excellent goal missing")
snapshot.count=96;snapshot.mask=string.rep("1",96);render();assert(fill.Size.x==1,"Full bar failed")
assert(gaps.Text=="paintNoGaps"and not gaps.Active,"Full wall still asks for repairs")
snapshot.surfaceIndex=2;snapshot.surfaceTotal=2;render()
assert(title.Text=="Wall 2 / 2 · perfect 100%","Two-wall toolbar lost current surface")
inspectPending=true;render()
assert(not review.Active and review.Text=="paintChecking","Review wait has no visible state")
profileStatus="Saving";render()
assert(not review.Active and review.Text=="paintSavingWall","Storage wait has no visible state")
profileStatus="Ready"
inspectPending=false;reviewTimedOut=true;render()
assert(review.Active and review.Text=="paintCheckAgain","Timed-out review cannot be retried")
snapshot.error="ReviewSave";render()
assert(title.Text:find("jobErrorReviewSave",1,true) and review.Active,"Definite save failure removed retry guidance")
snapshot.error=nil
'''
start = source.index("\tgaps.Activated:Connect(")
toggle_body = source[start:source.index("\n\treview.Activated:Connect(", start)]
toggle_checks = '''
local originalTouch,originalQueue,originalCurrent=touch,queue,current
snapshot.count=77;snapshot.mask=string.rep("1",77)..string.rep("0",19)
missing=true;manualGaps=false;render()
toggle();assert(manualGaps and not missing and gaps.Text=="hide 19","Cannot opt into the last 20%")
for i,s in strokes do assert(s.Enabled==(i>77),"Guide differs from confirmed mask")end
toggle();assert(not manualGaps and gaps.Text=="show 19","Optional guide cannot be hidden")
snapshot.count=10;snapshot.mask=string.rep("1",10)..string.rep("0",86);missing=true;render()
assert(gaps.Text=="hide 86","Automatic Coverage-error guide missing")
toggle();assert(not manualGaps and not missing and gaps.Text=="show 86","Explicit hide did not override automatic guide")
toggle();render();render();assert(manualGaps and gaps.Text=="hide 86","Sync/render reset the user's choice")
for i,s in strokes do assert(s.Enabled==(i>10),"Guide highlighted already confirmed paint")end
assert(snapshot.count==10 and snapshot.mask==receivedMask and snapshot.phase=="Painting" and snapshot.error==nil,"Guide wrote server state")
assert(held and touch==originalTouch and queue==originalQueue and current==originalCurrent and inflight==7 and sequence==7 and sends==0,"Guide changed a gesture or sent a work command")
local function blocked(label)
 manualGaps=false;missing=false;toggle();assert(not manualGaps and not missing,label)
end
active=false;blocked("Inactive renderer accepted a late toggle");active=true
disposed=true;blocked("Destroyed renderer accepted a late toggle");disposed=false
inspectPending=true;blocked("Pending review toggled guide");inspectPending=false
snapshot.phase="SurfaceReady";blocked("Ready surface still allows editing");snapshot.phase="Painting"
snapshot.count=96;blocked("Full wall requested repairs")
local previous=snapshot;snapshot=nil;blocked("Missing snapshot accepted a toggle");snapshot=previous
local target=assert(PrimerZones.target(12,8))
local all=string.sub(target.mask,1,70).."0"..string.sub(target.mask,72)
snapshot={phase="Painting",paintPass="Primer",surfaceIndex=1,surfaceTotal=2,count=32,mask="1"..string.sub(all,2),primerTargetMask=target.mask,primerTargetCount=32,primerCovered=31}
manualGaps=true;reviewTimedOut=false;render()
assert(title.Text=="Wall 1 / 2 · primer 31/32" and fill.Size.x==31/32 and review.Text=="primerCheck","Primer credited non-target stroke or showed final grade")
for i,stroke in strokes do assert(stroke.Enabled==(i==71),"Primer guide highlighted a non-target cell") end
assert(gaps.Text=="hide 1" and gaps.Active,"Missing repaired-area guide unavailable")
assert(threshold.Visible and threshold.Position.x==1,"Primer displayed the lower final coat threshold")
toggle();assert(not manualGaps,"Primer guide could not be hidden")
snapshot.primerCovered=32;render()
assert(title.Text=="Wall 1 / 2 · primerWaiting" and not review.Active and not gaps.Active and not threshold.Visible,"Inconsistent primer snapshot enabled review or showed target")
snapshot.mask=target.mask;render()
assert(title.Text=="Wall 1 / 2 · check primer 32/32" and fill.Size.x==1 and not gaps.Active,"Exact repair check not available")
snapshot.available=false;render()
assert(not review.Active and title.Text=="Wall 1 / 2 · primerWaiting","Busy primer snapshot displayed false final paint")
snapshot.available=true
inspectPending=true;profileStatus="Saving";render()
assert(review.Text=="primerChecking" and not review.Active,"Volatile primer misrepresented as data saving")
inspectPending=false;reviewTimedOut=true;render()
assert(review.Text=="primerCheckAgain" and review.Active,"Primer retry missing")
snapshot={phase="Painting",count=77,mask=string.rep("1",77)..string.rep("0",19)}
reviewTimedOut=false;render()
assert(threshold.Visible and threshold.Position.x==Config.threshold and title.Text=="optional 80%","Final coat retained primer threshold")
snapshot={phase="Painting",paintPass="Coat1",contractId="paint-sunroom-v1",wallId="wall-b",surfaceIndex=2,surfaceTotal=2,requiredColorId="mint",jobId="job",workId="first",available=true,sequence=0,count=95,mask=string.rep("1",95).."0"}
manualGaps=true;render()
assert(title.Text=="Wall 2 / 2 · coat 1 95/96" and fill.Size.x==95/96 and threshold.Position.x==1 and threshold.Visible and review.Text=="coatOneCheck","First coat displayed final grade or lower threshold")
assert(strokes[96].Enabled and gaps.Active,"95/96 lost required gap")
snapshot.count=96;render()
assert(not review.Active and not threshold.Visible and title.Text=="Wall 2 / 2 · coatWaiting","Malformed count claimed first check")
snapshot.mask=string.rep("1",96);render()
assert(review.Active and title.Text=="Wall 2 / 2 · check coat 1 96/96" and not gaps.Active,"Full first coverage did not defer final grade")
inspectPending=true;profileStatus="Saving";render()
assert(review.Text=="coatOneChecking" and not review.Active,"First coat misrepresented as data saving")
inspectPending=false;reviewTimedOut=true;render()
assert(review.Text=="coatOneCheckAgain" and review.Active,"First coat retry missing")
snapshot.available=false;render();assert(not review.Active and not threshold.Visible,"Busy first coat enabled review")
snapshot.available=true;snapshot.paintPass="Coat2";snapshot.workId="second";snapshot.count=77;snapshot.mask=string.rep("1",77)..string.rep("0",19)
reviewTimedOut=false;render()
assert(title.Text=="Wall 2 / 2 · coatTwoLabel · optional 80%" and threshold.Position.x==Config.threshold and review.Text=="inspectResult","Second coat failed normal threshold/grade")
snapshot.wallId="wall-a";render();assert(not review.Active and not gaps.Active and not threshold.Visible,"Wrong wall enabled second coat")
'''
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools") as script:
    script.write(header + render + toggle_body + checks + toggle_checks)
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)
print("PASS PaintFeedbackUI: confirmed progress, optional gaps below/above threshold, real toggle, guards and unchanged input/packet/server state")

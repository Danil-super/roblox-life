#!/usr/bin/env python3
"""Execute real dialogue render/activation with deterministic GUI boundaries."""
from pathlib import Path
import subprocess
import tempfile
ROOT=Path(__file__).resolve().parents[1]
source=(ROOT/'src/client/ClientInteractionController.luau').read_text()
a=source.index('\tlocal function render(');b=source.index('\n\taction.Activated:',a)
render=source[a:b]
a=b+1;b=source.index('\n\tlocal shown',a);activation=source[a:b]
header='''
local Dialogue=require("../src/shared/ClientDialogue")
local Strings=require("../src/shared/Strings")
local Config=require("../src/shared/PaintConfig")
local Types={}
local state,previous,token=nil,nil,nil
local started,opens=0,0
local os={clock=function()return 1 end}
local body={CanvasPosition=0}
local Vector2={zero=0}
local UDim2={new=function()return 0 end}
local panel={Visible=false}
local heading,line,details,back={},{},{},{}
local clicked
local action={Activated={Connect=function(_,fn)clicked=fn end}}
local repairClick
local touchUp={Activated={Connect=function(_,fn)repairClick=fn end}}
local requests={}
local function act(a)table.insert(requests,a)end
local function open()opens+=1 end
local function hide()panel.Visible=false;token=nil end
local lang="en"
local function t(k)return Strings.text(lang,k)end
'''
checks='''
local s={available=true,canTalk=true,jobId="a",workId="1",phase="Inspect",clientKey="residentNina",requiredColorId="mint",reward=300,conversation=Dialogue.describe("residentNina","Inspect")}
render(s);assert(panel.Visible and opens==1 and details.Text:find("Mint",1,true),"Valid talk did not open with requested colour")
hide();render(s);assert(not panel.Visible and opens==1,"Language redraw reopened consumed conversation")
s=table.clone(s);s.conversation=nil;render(s);assert(not panel.Visible,"Sync reopened closed dialogue")
s=table.clone(s);s.conversation=Dialogue.describe("residentNina","Inspect");render(s)
clicked();clicked();assert(#requests==1 and requests[1]=="inspect" and not panel.Visible,"Dialogue duplicated inspection")
s=table.clone(s);render(s);assert(panel.Visible)
s=table.clone(s);s.conversation=nil;s.workId="2";render(s);assert(not panel.Visible,"Respawn retained stale dialogue")
s=table.clone(s);s.conversation=Dialogue.describe("residentNina","Inspect");render(s)
s=table.clone(s);s.conversation=nil;s.available=false;render(s);assert(not panel.Visible,"Profile failure retained dialogue")
s.available=true;s.canTalk=true;s.conversation=Dialogue.describe("residentNina","Inspect");s=table.clone(s);render(s)
s=table.clone(s);s.conversation=nil;s.canTalk=false;render(s);assert(not panel.Visible,"Departed player retained dialogue")
s=table.clone(s);s.canTalk=true;s.phase="Completed";s.conversation=Dialogue.describe("residentNina","Completed");render(s)
clicked();assert(panel.Visible and not action.Visible and #requests==1,"Thank-you dialogue could award again")
s=table.clone(s);s.phase="SurfaceReady";s.count=84;s.near=true;s.conversation=Dialogue.describe("residentMila","SurfaceReady");render(s)
assert(details.Text:find("1 / 2",1,true) and not details.Text:find("Requested colour",1,true),"Intermediate dialogue advertised old colour as next task")
clicked();clicked();assert(#requests==2 and requests[2]=="nextSurface" and not panel.Visible,"Intermediate dialogue duplicated transition or paid reward")
s=table.clone(s);s.phase="Ready";render(s);assert(touchUp.Visible and touchUp.Active and action.Active and line.Text:find("12",1,true))
s.contractId="paint-nook-v1";s.count=96;render(s)
assert(line.Text:find("sign off",1,true) and details.Text:find("whole project",1,true),"Project inspection advertised a separate payout")
s.phase="Inspect";render(s);assert(line.Text:find("books",1,true),"Project brief lost on sync")
s.phase="Ready";s.count=84
s.reward=350;s.contractId="rose";s.surfaceTotal=1
s.offers={{id="other",reward=350,perfectBonus=900},{id="rose",reward=350,perfectBonus=70}}
for _,language in {"ru","en"} do
 lang=language;render(s)
 assert(details.Text:find("$350",1,true) and details.Text:find("$420",1,true) and not details.Text:find("$1250",1,true))
end
lang="en";s.surfaceTotal=2;s.phase="SurfaceReady";render(s)
assert(details.Text:find("every wall",1,true) and details.Text:find("$70",1,true) and not details.Text:find("$420",1,true))
s.phase="Ready";s.contractId="unknown";render(s);assert(not details.Text:find("$70",1,true))
s.contractId="rose";s.offers[2].perfectBonus=0;render(s);assert(not details.Text:find("tip",1,true))
repairClick();repairClick();assert(#requests==3 and requests[3]=="touchUp")
s=table.clone(s);s.count=96;render(s);assert(not touchUp.Visible);repairClick();assert(#requests==3)
'''
with tempfile.NamedTemporaryFile('w',suffix='.luau',dir=ROOT/'.tools')as f:
    f.write(header+render+'\n'+activation+checks);f.flush()
    subprocess.run([str(ROOT/'.tools/bin/luau'),f.name],cwd=ROOT,check=True)
print('PASS ClientDialogueUI: one-shot display, sync/language, action dedup, respawn, profile, distance and completed state')

jobs_source=(ROOT/'src/client/JobController.luau').read_text()
a=jobs_source.index('interaction = ClientInteraction.start(screen, language, function()')+len('interaction = ClientInteraction.start(screen, language, function()')
b=jobs_source.index('\n\tend, function',a)
opening=jobs_source[a:b]
checks='''
local inventoryVisible,building,stops=true,true,0
local guideVisible=true
local shopRouteSelected=true
local function stopTravel()shopRouteSelected=false end
local guide={hide=function()guideVisible=false end}
local jobs,results,homePanel={Visible=true},{Visible=true},{Visible=true}
local mapVisible=true
local map={hide=function()mapVisible=false end}
local painter={stop=function()stops+=1 end}
local function hideHousing()inventoryVisible=false;building=false end
local function openDialogue()
'''+opening+'''
end
openDialogue()
assert(not inventoryVisible and not building and not guideVisible,"Conversation retained housing mode")
assert(not shopRouteSelected,"Conversation retained the shop route instead of work")
assert(not jobs.Visible and not results.Visible and not homePanel.Visible and not mapVisible and stops==1,"Conversation stacked another modal or painter")
'''
with tempfile.NamedTemporaryFile('w',suffix='.luau',dir=ROOT/'.tools')as f:
    f.write(checks);f.flush()
    subprocess.run([str(ROOT/'.tools/bin/luau'),f.name],cwd=ROOT,check=True)
print('PASS ClientDialogueUI: opening releases housing, painter and other modals')

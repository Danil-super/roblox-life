#!/usr/bin/env python3
"""Exercise actual server identity, wall routing and next-surface command branches."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / 'src/server/JobService.luau').read_text()
a = source.index('\t\tif\n\t\t\twork == nil')
b = source.index('\n\t\tif action == "cancel"', a)
identity = source[a:b]
a = source.index('\t\tlocal valid = eligible(player, ctx)')
b = source.index('\n\t\telseif action == "tool"', a)
routing = source[a:b] + '\nend\n'
header = '''
local Painting=require("../src/server/Domain/Painting")
local Config=require("../src/shared/PaintConfig")
local work=Painting.new("job","first",0,Config,{primary="mint",secondary="rose"})
local job={status="Accepted"}
local player,ctx={},{}
local near,ensures,now=true,0,20
local function eligible()return near end
local function ensure()ensures+=1 end
local HttpService={GenerateGUID=function()return "second" end}
local reasons={}
local function send(_,_,reason)table.insert(reasons,reason)end
local function request(action,data)
'''
checks = '''
request("nextSurface",{jobId="foreign",workId="first"})
request("nextSurface",{jobId="job",workId="old"})
assert(ensures==0 and work.workId=="first" and #reasons==2,"Stale identity advanced wall")
request("nextSurface",{jobId="job",workId="first"})
assert(ensures==0,"Unreviewed wall advanced")
work.phase="Ready";work.count=96
for i=1,96 do work.cells[i]=true end
near=false
request("nextSurface",{jobId="job",workId="first"})
assert(ensures==0,"Distant actor advanced wall")
near=true
request("nextSurface",{jobId="job",workId="first"})
assert(ensures==1 and work.workId=="second" and work.count==0 and work.seq==0)
request("nextSurface",{jobId="job",workId="first"})
request("nextSurface",{jobId="job",workId="second"})
assert(ensures==1 and Painting.surface(work)==2,"Replay skipped or recreated wall")
assert(Painting.step(work,"choose","rose",21,true));now=23
request("stroke",{jobId="job",workId="first",wallId="wall-a",sequence=1,points={{u=.5,v=.5}},starts=true})
request("stroke",{jobId="job",workId="second",wallId="wall-a",sequence=1,points={{u=.5,v=.5}},starts=true})
assert(work.count==0 and work.seq==0,"Old nonce/wall painted second surface")
request("stroke",{jobId="job",workId="second",wallId="wall-b",sequence=1,points={{u=.5,v=.5}},starts=true})
assert(work.count>0 and work.seq==1,"Assigned second wall rejected")
work=Painting.new("job","checked",0,Config,{primary="mint",secondary="rose"})
job.checkpoint={columns=12,rows=8,masks={string.rep("1",84)..string.rep("0",12)}}
assert(Painting.restore(work,job.checkpoint))
near=false;request("touchUp",{jobId="job",workId="checked"})
assert(work.phase=="Ready","Distant actor reopened the wall")
near=true;request("touchUp",{jobId="foreign",workId="checked"})
assert(work.phase=="Ready","Different job reopened the wall")
request("touchUp",{jobId="job",workId="checked"})
assert(work.phase=="Painting" and work.workId=="second" and work.count==84,"Touch-up lost checked progress")
request("touchUp",{jobId="job",workId="checked"})
request("stroke",{jobId="job",workId="checked",wallId="wall-a",sequence=1,points={{u=.5,v=.5}},starts=true})
assert(work.seq==0 and work.count==84,"Old work accepted commands after touch-up")
local acceptedMask=Painting.mask(work)
local before=#reasons
request("submit",{jobId="job",workId="checked"})
request("review",{jobId="job",workId="checked"})
assert(#reasons==before+2 and reasons[#reasons]=="Stale","Old handover or review survived reopening")
assert(Painting.mask(work)==acceptedMask and work.count==84,"Stale command changed accepted coverage")
'''
with tempfile.NamedTemporaryFile('w', suffix='.luau', dir=ROOT / '.tools') as f:
    f.write(header + identity + routing + '\nend\n' + checks)
    f.flush()
    subprocess.run([str(ROOT / '.tools/bin/luau'), f.name], cwd=ROOT, check=True)
print('PASS PaintScopeAdapter: actual stale/phase/distance guards, next dedup and per-wall stroke identity')

# Execute the review command's validation, state transition and acknowledgement.
a = source.index('\t\tif action == "review" then', source.index('\t\tif action == "cancel"'))
b = source.index('\n\tend)\nend\nreturn Service', a)
review_handler = source[a:b]
a = source.index('\tlocal function commitGuard(')
b = source.index('\n\tlocal function ensure(', a)
guard = source[a:b]
header = '''
local Painting=require("../src/server/Domain/Painting")
local Profile=require("../src/server/Domain/Profile")
local Jobs=require("../src/server/Domain/Jobs")
local Config=require("../src/shared/PaintConfig")
local work=Painting.new("job","wall-work",0,Config,{primary="mint",secondary="rose"})
work.phase="Painting"
local p=Profile.new(1);p.progression.paintingXP=210
assert(Jobs.accept(p,"job","paint-duo-v1"))
local job=p.jobs.active
local actor={}
local player,ctx={Character=actor},{work=work}
local contexts={[player]=ctx}
local near,now=true,30
local denyCommit=false
local changes=0
local function eligible()return near end
local function ensure()
    if job.checkpoint and work.phase=="Painting" then Painting.restore(work,job.checkpoint) end
end
local profiles={change=function(_,mutate,guard)
    assert(ctx.reviewing and ctx.saving)
    changes+=1
    if denyCommit then player.Character={};assert(not guard());player.Character=actor;return false end
    assert(guard())
    return mutate(p)
end}
local replies={}
local function send(_,_,reason,_,_,reviewAck)
    table.insert(replies,{reason=reason,id=reviewAck,phase=work.phase})
end
'''
checks = '''
local function review(id,workId)
    request({jobId="job",workId=workId or "wall-work",requestId=id})
end
review("old","old-work")
assert(replies[1].reason=="Stale" and replies[1].id==nil and work.phase=="Painting")
review("");review(123);review(string.rep("a",81))
assert(#replies==1,"Malformed review was processed")
review("coverage")
assert(replies[2].id=="coverage" and replies[2].reason=="Coverage")
work.count=84
for i=1,84 do work.cells[i]=true end
near=false;review("distance")
assert(replies[3].id=="distance" and replies[3].reason=="TooFar" and work.phase=="Painting")
near=true;denyCommit=true;review("interrupted")
assert(replies[4].id=="interrupted" and replies[4].reason=="ReviewSave" and work.phase=="Painting" and not job.checkpoint)
denyCommit=false;review("accepted")
assert(replies[5].id=="accepted" and replies[5].reason==nil and work.phase=="Ready" and job.checkpoint)
near=false;review("retry-after-success")
assert(replies[6].id=="retry-after-success" and replies[6].reason==nil and work.phase=="Ready")
assert(Painting.surface(work)==1 and work.count==84 and work.seq==0 and changes==2 and p.wallet.dollars==0 and not ctx.reviewing,"Review replay changed the work")
near=true
assert(Painting.touchUp(work,job.checkpoint,"refine",30))
review("stale-during-touch-up")
assert(replies[7].reason=="Stale" and work.phase=="Painting")
review("unchanged","refine")
assert(replies[8].id=="unchanged" and replies[8].reason==nil and work.phase=="Ready" and work.count==84)
assert(changes==2 and work.touchUpBase==nil,"Rechecking unchanged touch-up wrote progress")
'''
with tempfile.NamedTemporaryFile('w', suffix='.luau', dir=ROOT / '.tools') as f:
    f.write(header + guard + '\nlocal function request(data)\n local action="review"\n'
            + identity + review_handler + '\nend\n' + checks)
    f.flush()
    subprocess.run([str(ROOT / '.tools/bin/luau'), f.name], cwd=ROOT, check=True)
print('PASS PaintScopeAdapter: actual review validation, correlated refusals and idempotent replay')

# Wallet changes from the same command path still need the same work and character at commit.
header = '''
local Profile=require("../src/server/Domain/Profile")
local Economy=require("../src/server/Domain/Economy")
local Jobs=require("../src/server/Domain/Jobs")
local Painting=require("../src/server/Domain/Painting")
local Config=require("../src/shared/PaintConfig")
local p=Profile.new(1)
p.wallet.dollars,p.progression.paintingXP=900,210
p.onboarding={step="DONE",completed=true}
assert(Jobs.accept(p,"job","paint-mint-v1"))
local job=p.jobs.active
local work=Painting.new("job","work",0,Config,{primary="mint"})
local player={Character={}}
local ctx={work=work}
local contexts={[player]=ctx}
local near,newCharacter,calls=true,false,0
local function eligible()return near end
local function send()end
local profiles={change=function(actor,mutate,guard)
 assert(actor==player and ctx.saving)
 calls+=1
 if newCharacter then actor.Character={} end
 return guard() and mutate(p)
end}
local function request(action,data)
'''
checks = '''
request("rentRoller",{jobId="job",workId="work"})
assert(calls==0,"Inspection allowed a charge")
work.phase="ChooseMaterial"
request("rentRoller",{jobId="job",workId="stale"})
near=false
request("rentRoller",{jobId="job",workId="work"})
assert(calls==0 and p.wallet.dollars==900,"Stale work or distance bypassed guard")
near,newCharacter=true,true
request("rentRoller",{jobId="job",workId="work"})
assert(calls==1 and p.wallet.dollars==900 and not ctx.saving,"Respawned character was charged")
newCharacter=false
request("rentRoller",{jobId="job",workId="work",price=0})
request("buyRoller",{jobId="job",workId="work"})
assert(job.proRental and p.wallet.dollars==855 and not p.ownsProRoller,"Charge used client price or double charged")
'''
with tempfile.NamedTemporaryFile('w', suffix='.luau', dir=ROOT / '.tools') as f:
    f.write(header + identity + routing + '\nend\n' + checks)
    f.flush()
    subprocess.run([str(ROOT / '.tools/bin/luau'), f.name], cwd=ROOT, check=True)
print('PASS PaintScopeAdapter: roller wallet checks actual phase, IDs, distance and character at commit')

# The real client resolves the server-assigned wall and flushes that wall's identifier.
client=(ROOT/'src/client/JobController.luau').read_text()
a=client.index('\tlocal function currentWall()');b=client.index('\n\tlocal function activate()',a)
wall=client[a:b]
painter=(ROOT/'src/client/PaintController.luau').read_text()
a=painter.index('\tlocal function flush()');b=painter.index('\n\tlocal function render()',a)
flush=painter[a:b]
header='''
local Types={}
local Config=require("../src/shared/PaintConfig")
local primary={IsA=function()return true end}
local secondary={IsA=function()return true end}
local room={FindFirstChild=function(_,name)return if name=="PaintableWallB" then secondary elseif name=="PaintableWall" then primary else nil end}
local folder={FindFirstChild=function(_,name)return if name=="own"then room else nil end}
local workspace={FindFirstChild=function()return folder end}
local state={location="own",wallName="PaintableWallB"}
local snapshot={wallId="wall-b"}
local active,inflight,sequence,sentAt,inspectPending,syncSent=true,nil,0,0,false,false
local queue={{points={{u=.5,v=.5}},starts=true}}
local current=nil
local packets={}
local function send(action,data)table.insert(packets,{action=action,data=data})end
'''
checks='''
assert(currentWall()==secondary,"Client still aims at first wall")
state.wallName=nil;assert(currentWall()==primary,"Legacy snapshot lost wall")
state.location="foreign";assert(currentWall()==nil,"Client used another room")
flush();assert(#packets==1 and packets[1].data.wallId=="wall-b" and packets[1].data.sequence==1,"Second wall emitted first wall ID")
flush();assert(#packets==1,"Inflight packet repeated")
'''
with tempfile.NamedTemporaryFile('w', suffix='.luau', dir=ROOT/'.tools')as f:
    f.write(header+wall+'\n'+flush+'\n'+checks);f.flush()
    subprocess.run([str(ROOT/'.tools/bin/luau'),f.name],cwd=ROOT,check=True)
print('PASS PaintScopeAdapter: actual client wall selection, packet wall identity and inflight guard')

# Respawning restores saved walls and discards unreviewed paint.
a=source.index('\t\tlocal old = ctx.work')
b=source.index('\n\tend\n\tlocal function phaseOf',a)
recovery=source[a:b]
header='''
local Painting=require("../src/server/Domain/Painting")
local Jobs=require("../src/server/Domain/Jobs")
local Config=require("../src/shared/PaintConfig")
local oldCharacter,newCharacter={},{}
local ctx={work=Painting.new("job","first",0,Config,{primary="mint",secondary="rose"}),character=oldCharacter}
ctx.work.phase="Ready";ctx.work.count=96
for i=1,96 do ctx.work.cells[i]=true end
assert(Painting.nextSurface(ctx.work,"second",1))
assert(Painting.step(ctx.work,"choose","rose",2,true))
assert(Painting.batch(ctx.work,1,{{u=.5,v=.5}},true,3,true))
local player={Character=newCharacter}
local job={id="job",templateId="paint-duo-v1"}
local contract={colorId="mint",secondaryColorId="rose",minXP=210}
local Profile=require("../src/server/Domain/Profile")
local p=Profile.new(1);p.progression.paintingXP=470;p.onboarding={step="DONE",completed=true}
local primerTarget=require("../src/shared/PrimerZones").target(12,8)
local advancedPrimer=false
local advancedSecondCoat=false
local cloth={Transparency=.35,IsA=function()return true end}
local room={model={FindFirstChild=function()return cloth end}}
local walls={{Color="mint",Size={X=16,Y=8}},{Color="partial rose",Size={X=8,Y=8}}}
local HttpService={GenerateGUID=function()return "respawn"end}
local os={clock=function()return 100 end}
local Color3={fromRGB=function()return "grey"end}
local function ensure()
'''
checks='''
ensure()
assert(ctx.work.preparationRequired==3 and Painting.preparedCount(ctx.work)==0,"Advanced respawn skipped clearing")
assert(ctx.character==newCharacter and ctx.wall==walls[1],"Respawn retained second active surface")
assert(ctx.work.workId=="respawn" and ctx.work.phase=="Inspect" and ctx.work.count==0 and #ctx.work.completedMasks==0,"Respawn inherited first wall or partial paint")
assert(walls[1].Color=="grey" and walls[2].Color=="grey" and cloth.Transparency==1,"Respawn retained misleading accepted wall")
assert(ctx.work.sizes[1].width==16 and ctx.work.sizes[2].width==8,"Recovery lost actual surface geometry")
local work=ctx.work;ensure();assert(ctx.work==work,"Sync reset live work")
local checked=string.rep("1",84)..string.rep("0",12)
job.checkpoint={columns=12,rows=8,masks={checked}}
player.Character={}
ensure()
assert(ctx.work.phase=="Ready" and ctx.work.count==84 and Painting.mask(ctx.work)==checked and cloth.Transparency==.35)
assert(Painting.preparedCount(ctx.work)==3 and ctx.wall==walls[1],"Saved wall restored at the wrong step")
assert(Painting.touchUp(ctx.work,job.checkpoint,"refine",101))
ctx.work.cells[85]=true;ctx.work.count=85
ensure();ensure()
assert(ctx.work.phase=="Painting" and ctx.work.count==85 and ctx.work.workId=="refine","Ordinary sync closed a touch-up")
job.checkpoint.masks[1]=Painting.mask(ctx.work)
ensure()
assert(ctx.work.phase=="Ready" and ctx.work.touchUpBase==nil and ctx.work.count==85,"New confirmed mask was ignored")
assert(Painting.nextSurface(ctx.work,"second-after-rejoin",102))
assert(Painting.step(ctx.work,"choose","rose",103,true))
local second=ctx.work
ensure()
assert(ctx.work==second and second.phase=="Painting" and second.count==0 and ctx.wall==walls[2],"Sync rewound unchecked wall")
job.checkpoint.masks[2]=string.rep("1",96)
ensure()
assert(ctx.work==second and Painting.allReady(second) and second.count==96 and second.config.colorId=="rose","Confirmed delayed checkpoint did not reconcile onto the active wall")
advancedPrimer=true;job.templateId="paint-atelier-v1";job.checkpoint=nil
contract.colorId,contract.secondaryColorId,contract.minXP="rose","warm-white",470
walls[1].Size.X,walls[1].Size.Y=8,9;walls[2].Size.X,walls[2].Size.Y=16,6
player.Character={};ensure()
local active=ctx.work
assert(active.primerState=="Pending"and active.phase=="Inspect","Eligible Atelier did not require primer")
assert(Painting.step(active,"inspect",nil,100,true))
for i=1,3 do assert(Painting.beginPreparation(active,i,100+i*2,true));assert(Painting.finishPreparation(active,i,101+i*2,true))end
assert(Painting.beginPrimer(active,"primer",108,true));assert(Painting.batch(active,1,{{u=.5,v=.5}},true,110,true))
player.Character={};ensure()
assert(ctx.work~=active and ctx.work.primerState=="Pending"and ctx.work.count==0 and ctx.work.phase=="Inspect","Respawn restored unchecked primer")
job.checkpoint={columns=12,rows=8,masks={checked}}
player.Character={};ensure()
assert(ctx.work.primerState=="Verified"and ctx.work.phase=="Ready"and ctx.work.count==84,"Respawn refused old checked wall")
advancedPrimer=false;advancedSecondCoat=true;job.templateId="paint-sunroom-v1"
contract.colorId,contract.secondaryColorId,contract.minXP="warm-white","mint",330
walls[1].Size.X,walls[1].Size.Y=16,6;walls[2].Size.X,walls[2].Size.Y=10,8
player.Character={};ensure()
assert(ctx.work.secondCoatState=="Pending"and ctx.work.phase=="Ready"and ctx.work.count==84,"Old wall1 checkpoint did not preserve required coat")
local film=ctx.work
assert(Painting.nextSurface(film,"coat-one",101)and Painting.step(film,"choose","mint",102,true))
assert(Painting.batch(film,1,{{u=.5,v=.5}},true,104,true));ensure()
assert(ctx.work==film and Painting.coatPass(film)=="Coat1","Ordinary sync rewound first coat")
for i=1,96 do assert(Painting.batch(film,film.seq+1,{{u=((i-1)%12+.5)/12,v=(math.floor((i-1)/12)+.5)/8}},true,104+i*2,true))end
assert(Painting.verifyFirstCoat(film,"coat-two",300,true));ensure()
assert(ctx.work==film and Painting.coatPass(film)=="Coat2","Ordinary sync rewound second coat")
assert(Painting.batch(film,1,{{u=.5,v=.5}},true,302,true))
player.Character={};ensure()
assert(ctx.work~=film and ctx.work.secondCoatState=="Pending"and ctx.work.phase=="Ready"and ctx.work.count==84 and ctx.wall==walls[1],"Respawn recreated volatile layer or lost saved wall")
job.checkpoint.masks[2]=checked;player.Character={};ensure()
assert(ctx.work.secondCoatState=="Checked"and Painting.allReady(ctx.work) and ctx.work.firstCoatMask==nil,"Old two-mask checkpoint repeated coat")
'''
with tempfile.NamedTemporaryFile('w',suffix='.luau',dir=ROOT/'.tools')as f:
    f.write(header+recovery+'\nend\n'+checks);f.flush()
    subprocess.run([str(ROOT/'.tools/bin/luau'),f.name],cwd=ROOT,check=True)
print('PASS PaintScopeAdapter: actual ensure resets unchecked work, restores saved walls and reconciles a delayed confirmation')

# Primer uses the actual command handler, including real physical strokes, correlated review,
# cancellation and the same identity/distance gates. No profile write is permitted by a check.
cancel_start=source.index('\t\tif action == "cancel"')
cancel_handler=source[cancel_start:source.index('\t\tif action == "review"',cancel_start)]
header=r'''
local Painting=require("../src/server/Domain/Painting")
local Config=require("../src/shared/PaintConfig")
local Geometry=require("../src/shared/PaintGeometry")
local Zones=require("../src/shared/PrimerZones")
local Profile=require("../src/server/Domain/Profile")
local Jobs=require("../src/server/Domain/Jobs")
local p=Profile.new(1);p.progression.paintingXP=470;p.onboarding={step="DONE",completed=true}
assert(Jobs.accept(p,"job","paint-atelier-v1"))
local job=p.jobs.active
local target=assert(Zones.target(12,8))
local work=Painting.new("job","start",0,Config,{primary="rose",secondary="warm-white"},Geometry.layout("paint-atelier-v1"),true,false,target.mask)
local player={}
local ctx={work=work}
local now,near,ids,writes=0,true,0,0
local HttpService={GenerateGUID=function() ids+=1;return "pass-"..ids end}
local function eligible()return near end
local function ensure()end
local profiles={change=function(_,mutate) writes+=1;return mutate(p) end}
local replies={}
local function send(_,_,reason,_,_,ack)table.insert(replies,{reason=reason,ack=ack})end
local function request(action,data)
 local work=ctx.work
'''
checks=r'''
assert(Painting.step(work,"inspect",nil,0,true))
for i=1,3 do assert(Painting.beginPreparation(work,i,i*2,true));assert(Painting.finishPreparation(work,i,i*2+1,true)) end
now=8
request("prepare",{jobId="job",workId="old"});assert(work.phase=="Prepare")
near=false;request("prepare",{jobId="job",workId="start"});assert(work.phase=="Prepare")
near=true;request("prepare",{jobId="job",workId="start"});assert(work.phase=="Painting"and work.primerState=="Active")
local primerToken=work.workId
now=10
local function stroke(token,wall,seq,u,v)
 request("stroke",{jobId="job",workId=token,wallId=wall,sequence=seq,points={{u=u,v=v}},starts=true})
end
stroke("start","wall-a",1,.5,.5)
stroke(primerToken,"wall-b",1,.5,.5)
stroke(primerToken,"wall-a",1,5,.5)
near=false;stroke(primerToken,"wall-a",1,.5,.5)
assert(work.seq==0 and work.count==0,"Invalid/stale primer stroke advanced")
near=true;stroke(primerToken,"wall-a",1,.02,.02)
stroke(primerToken,"wall-a",1,.5,.5)
assert(work.seq==1 and Painting.primerProgress(work).covered==0,"Replayed/outside stroke credited")
local function review(id,token)
 request("review",{jobId="job",workId=token,requestId=id})
end
local before=#replies;review("",primerToken);assert(#replies==before,"Malformed check ID accepted")
review("partial",primerToken);assert(replies[#replies].ack=="partial" and replies[#replies].reason=="Coverage" and writes==0)
for i=1,96 do
 if i~=71 and target.mask:sub(i,i)=="1" then
  now+=2;stroke(primerToken,"wall-a",work.seq+1,((i-1)%12+.5)/12,(math.floor((i-1)/12)+.5)/8)
 end
end
review("one-missing",primerToken)
assert(Painting.primerProgress(work).covered==31 and replies[#replies].reason=="Coverage" and writes==0,"31/32 accepted")
now+=2;stroke(primerToken,"wall-a",work.seq+1,10.5/12,5.5/8)
near=false;review("distant",primerToken);assert(replies[#replies].reason=="TooFar"and replies[#replies].ack=="distant")
near=true;review("actual",primerToken)
assert(replies[#replies].ack=="actual"and not replies[#replies].reason and work.phase=="ChooseMaterial"and work.workId~=primerToken and work.count==0 and work.seq==0 and writes==0 and not job.checkpoint,"Primer check reached storage or reused final coverage")
review("retry-old",primerToken);assert(replies[#replies].reason=="Stale"and work.phase=="ChooseMaterial")
stroke(primerToken,"wall-a",1,.5,.5);assert(work.seq==0)
request("choose",{jobId="job",workId=work.workId,color="rose"})
assert(work.phase=="Painting")
local finalToken=work.workId
now+=2;stroke(finalToken,"wall-a",1,.5,.5);assert(work.count>0 and work.seq==1)
request("cancel",{jobId="job",workId=finalToken})
assert(ctx.work==nil and job.status=="Abandoned"and p.wallet.dollars==0 and writes==1,"Cancel retained transient primer or paid")
review("stale-cancel",finalToken);assert(replies[#replies].reason=="Stale"and writes==1)
'''
with tempfile.NamedTemporaryFile('w',suffix='.luau',dir=ROOT/'.tools')as f:
    f.write(header+identity+cancel_handler+review_handler+'\nend\n'+checks);f.flush()
    subprocess.run([str(ROOT/'.tools/bin/luau'),f.name],cwd=ROOT,check=True)
print('PASS PaintScopeAdapter: actual primer physical strokes, wall/token/sequence/distance validation, 31/32, no write, cancellation and fresh final pass')

# Two actual finish-coat passes use normal server stroke packets, identity and review.
header=r'''
local Painting=require("../src/server/Domain/Painting")
local Config=require("../src/shared/PaintConfig")
local Geometry=require("../src/shared/PaintGeometry")
local Profile=require("../src/server/Domain/Profile")
local Jobs=require("../src/server/Domain/Jobs")
local p=Profile.new(1);p.progression.paintingXP=330;p.onboarding={step="DONE",completed=true}
assert(Jobs.accept(p,"job","paint-sunroom-v1"))
local job=p.jobs.active
local work=Painting.new("job","start",0,Config,{primary="warm-white",secondary="mint"},Geometry.layout("paint-sunroom-v1"),true,false,nil,true)
local player={Character={}}
local ctx={work=work}
local contexts={[player]=ctx}
local now,near,ids,writes=0,true,0,0
local HttpService={GenerateGUID=function() ids+=1;return "pass-"..ids end}
local function eligible()return near end
local function ensure()
 if job.checkpoint and #job.checkpoint.masks==Painting.surface(work) and work.phase=="Painting" then Painting.restore(work,job.checkpoint) end
end
local profiles={change=function(_,mutate,validate) writes+=1;if validate then assert(validate()) end;return mutate(p) end}
local replies={}
local function send(_,_,reason,_,_,ack)table.insert(replies,{reason=reason,ack=ack})end
'''
checks=r'''
assert(Painting.step(work,"inspect",nil,0,true))
for i=1,3 do assert(Painting.beginPreparation(work,i,i*2,true));assert(Painting.finishPreparation(work,i,i*2+1,true)) end
assert(Painting.step(work,"prepare",nil,8,true)and Painting.step(work,"choose","warm-white",9,true))
for i=1,96 do now=9+i*2;assert(Painting.batch(work,work.seq+1,{{u=((i-1)%12+.5)/12,v=(math.floor((i-1)/12)+.5)/8}},true,now,true))end
assert(Jobs.checkpoint(p,work,now) and Painting.restore(work,job.checkpoint))
local firstSaved=job.checkpoint.masks[1];local revision=p.revision
now+=1;request("nextSurface",{jobId="job",workId=work.workId})
local firstToken=work.workId
now+=1;request("choose",{jobId="job",workId=firstToken,color="rose"})
assert(work.phase=="ChooseMaterial","Wrong material accepted")
request("choose",{jobId="job",workId=firstToken,color="mint"})
assert(Painting.coatPass(work)=="Coat1")
local function stroke(token,wall,seq,u,v)
 request("stroke",{jobId="job",workId=token,wallId=wall,sequence=seq,points={{u=u,v=v}},starts=true})
end
now+=2
stroke("start","wall-b",1,.5,.5);stroke(firstToken,"wall-a",1,.5,.5);stroke(firstToken,"wall-b",1,5,.5)
near=false;stroke(firstToken,"wall-b",1,.5,.5);near=true
assert(work.count==0 and work.seq==0,"Invalid/stale/foreign/distant coat painted")
local function review(id,token)
 request("review",{jobId="job",workId=token,requestId=id})
end
local before=#replies;review("",firstToken);assert(#replies==before,"Malformed review ID accepted")
review("empty",firstToken);assert(replies[#replies].reason=="Coverage"and writes==0)
request("submit",{jobId="job",workId=firstToken});assert(replies[#replies].reason=="Retry"and writes==0,"First coat reached storage on premature handover")
for i=1,95 do now+=2;stroke(firstToken,"wall-b",work.seq+1,((i-1)%12+.5)/12,(math.floor((i-1)/12)+.5)/8) end
review("partial",firstToken)
assert(work.count==95 and replies[#replies].reason=="Coverage" and replies[#replies].ack=="partial" and writes==0,"95/96 accepted")
now+=2;stroke(firstToken,"wall-b",work.seq+1,11.5/12,7.5/8)
near=false;review("distant",firstToken);assert(replies[#replies].reason=="TooFar")
near=true;review("actual-first",firstToken)
assert(replies[#replies].ack=="actual-first"and not replies[#replies].reason and Painting.coatPass(work)=="Coat2"and work.workId~=firstToken and work.count==0 and work.seq==0 and writes==0 and p.revision==revision and #job.checkpoint.masks==1,"First coat claimed final checkpoint")
local finalToken=work.workId
request("submit",{jobId="job",workId=finalToken});assert(replies[#replies].reason=="Retry"and writes==0,"Unchecked second coat reached storage")
review("replay-old",firstToken);assert(replies[#replies].reason=="Stale"and work.workId==finalToken)
stroke(firstToken,"wall-b",1,.5,.5);assert(work.seq==0)
for i=1,76 do now+=2;stroke(finalToken,"wall-b",work.seq+1,((i-1)%12+.5)/12,(math.floor((i-1)/12)+.5)/8) end
review("not-ready",finalToken);assert(replies[#replies].reason=="Coverage"and writes==0)
now+=2;stroke(finalToken,"wall-b",work.seq+1,4.5/12,6.5/8)
review("checked",finalToken)
assert(replies[#replies].ack=="checked"and not replies[#replies].reason and work.phase=="Ready"and writes==1 and #job.checkpoint.masks==2 and job.checkpoint.masks[1]==firstSaved and p.wallet.dollars==0,"Only real final mask must reach storage")
review("repeat-final",finalToken);assert(writes==1 and not replies[#replies].reason)
-- Start a distinct accepted job and abandon during its volatile second coat.
job.status="Abandoned";assert(Jobs.accept(p,"new-job","paint-sunroom-v1"))
job=p.jobs.active;work=Painting.new("new-job","new-work",0,Config,{primary="warm-white",secondary="mint"},Geometry.layout("paint-sunroom-v1"),true,false,nil,true)
ctx.work=work;job.checkpoint={columns=12,rows=8,masks={firstSaved}}
assert(Painting.restore(work,job.checkpoint)and Painting.nextSurface(work,"new-b",1)and Painting.step(work,"choose","mint",2,true))
now=2
for i=1,96 do now+=2;assert(Painting.batch(work,work.seq+1,{{u=((i-1)%12+.5)/12,v=(math.floor((i-1)/12)+.5)/8}},true,now,true))end
assert(Painting.verifyFirstCoat(work,"discard",now,true))
request("cancel",{jobId="new-job",workId="discard"})
assert(ctx.work==nil and job.status=="Abandoned"and p.wallet.dollars==0 and writes==2,"Cancellation retained coat or paid")
request("review",{jobId="new-job",workId="discard",requestId="late"})
assert(replies[#replies].reason=="Stale"and writes==2)
'''
with tempfile.NamedTemporaryFile('w',suffix='.luau',dir=ROOT/'.tools')as f:
    f.write(header+guard+'\nlocal function request(action,data)\n local work=ctx.work\n'+identity+cancel_handler+review_handler+'\nend\n'+checks);f.flush()
    subprocess.run([str(ROOT/'.tools/bin/luau'),f.name],cwd=ROOT,check=True)
print('PASS PaintScopeAdapter: actual first/second finish strokes, 95/96 refusal, fresh pass, final-only storage and cancel')

# Opening a new wall or a touch-up follows the matching server state.
a=client.index('\t\tif\n\t\t\ts.phase == "ChooseMaterial"', client.index('\t\tpainter.update(s)'))
b=client.index('\n\t\tlocal result = s.result',a)
transition=client[a:b]
header='''
local Coats=require("../src/shared/FinishCoats")
local jobs,homePanel={Visible=false},{Visible=true}
local mapVisible=false
local map={show=function()mapVisible=true end}
local function hidePanels()jobs.Visible=false;mapVisible=false end
local wall={}
local function currentWall()return wall end
local opened=0
local painter={enter=function(w,s)assert(w==wall);opened+=1 end}
local function advance(s,old,wasPainting)
'''
checks='''
advance({phase="ChooseMaterial",near=false},{phase="SurfaceReady"})
assert(mapVisible and not jobs.Visible and not homePanel.Visible,"Distant second wall opened unusable palette")
advance({phase="ChooseMaterial",near=true},{phase="SurfaceReady"})
assert(not mapVisible and jobs.Visible,"Nearby second wall did not open palette")
local prime={phase="Painting",paintPass="Primer",jobId="same",workId="primer"}
local material={phase="ChooseMaterial",jobId="same",workId="new",available=true,near=true}
jobs.Visible=false;advance(material,prime)
assert(jobs.Visible and opened==0,"Primer check did not route to final material")
jobs.Visible=false;material.workId="primer";advance(material,prime)
assert(not jobs.Visible,"Old primer token reopened material")
material.workId="new";material.jobId="foreign";advance(material,prime)
assert(not jobs.Visible,"Foreign job opened material")
material.jobId="same";material.available=false;advance(material,prime)
assert(not jobs.Visible,"Unavailable primer opened material")
material.available=true;material.near=false;advance(material,prime)
assert(mapVisible and not jobs.Visible,"Distant actor did not get route")
local coatOld={phase="Painting",paintPass="Coat1",jobId="same",workId="first"}
local coatNew={phase="Painting",paintPass="Coat2",jobId="same",workId="next",available=true,near=true,contractId="paint-sunroom-v1",wallId="wall-b",surfaceIndex=2,surfaceTotal=2,requiredColorId="mint",sequence=0,count=0,mask=string.rep("0",96)}
jobs.Visible=false;advance(coatNew,coatOld,false)
assert(not jobs.Visible,"Delayed check stole focus after leaving painter")
advance(coatNew,coatOld,true)
assert(jobs.Visible and opened==0,"Fresh second coat did not offer explicit action")
jobs.Visible=false;coatNew.workId="first";advance(coatNew,coatOld,true);assert(not jobs.Visible,"Old token reopened coat")
coatNew.workId="next";coatNew.jobId="foreign";advance(coatNew,coatOld,true);assert(not jobs.Visible,"Foreign job opened coat")
coatNew.jobId="same";coatNew.available=false;advance(coatNew,coatOld,true);assert(not jobs.Visible,"Busy coat opened action")
coatNew.available=true;coatNew.near=false;advance(coatNew,coatOld,true);assert(mapVisible and not jobs.Visible,"Distant actor lost second coat route")
jobs.Visible=true;mapVisible=false
local ready={phase="Ready",canTouchUp=true,jobId="same",workId="previous"}
local editing={phase="Painting",touchingUp=true,near=true,jobId="same",workId="latest"}
advance(editing,ready)
assert(opened==1 and not jobs.Visible,"Confirmed touch-up did not reopen roller")
advance(editing,ready)
assert(opened==1,"Closed Jobs panel opened a late touch-up")
jobs.Visible=true;editing.workId="previous"
advance(editing,ready)
assert(opened==1 and jobs.Visible,"Unchanged working session reopened roller")
editing.workId="latest";editing.near=false
advance(editing,ready)
assert(opened==1,"Distant player entered touch-up camera")
editing.near=true;editing.jobId="foreign"
advance(editing,ready)
assert(opened==1,"A different job reopened the touch-up camera")
local selectOld={phase="ChooseMaterial",jobId="same",workId="next"}
coatNew.paintPass="Coat1";coatNew.jobId="same";coatNew.near=true
coatNew.available=false;jobs.Visible=true;homePanel.Visible=true
advance(coatNew,selectOld,false)
assert(opened==1 and jobs.Visible and homePanel.Visible,"Busy coat auto-entry hid panels")
coatNew.available=true;coatNew.count=1
advance(coatNew,selectOld,false);assert(opened==1 and jobs.Visible,"Malformed coat auto-entry hid panels")
coatNew.count=0;coatNew.paintPass=nil;coatNew.offers={{id="paint-sunroom-v1",secondCoatWall=2}}
advance(coatNew,selectOld,false);assert(opened==1 and jobs.Visible,"Missing coat discriminant opened normal painter")
coatNew.paintPass="Coat1";advance(coatNew,selectOld,false)
assert(opened==2 and not jobs.Visible,"Valid coat auto-entry did not proceed")

'''
with tempfile.NamedTemporaryFile('w',suffix='.luau',dir=ROOT/'.tools')as f:
    f.write(header+transition+'\nend\n'+checks);f.flush()
    subprocess.run([str(ROOT/'.tools/bin/luau'),f.name],cwd=ROOT,check=True)
print('PASS PaintScopeAdapter: actual second-wall routing and confirmed touch-up camera transition')

a = client.index('\tlocal function stepHint(')
b = client.index('\n\tlocal function render()', a)
hint = client[a:b]
header = '''
local Strings=require("../src/shared/Strings")
local language="en"
local function t(key)return Strings.text(language,key)end
local nearWall,lastError,errorUntil=false,nil,0
local Coats=require("../src/shared/FinishCoats")
local tick=0;local os={clock=function()return tick end}
local state={checkpointSaved=true}
local function preparationPending()return false end
'''
checks = '''
for _,locale in {"en","ru"} do
    language=locale;nearWall=false;state.checkpointSaved=true
    assert(stepHint("SurfaceReady")==t("jobCheckpointRoute"))
    assert(stepHint("Ready")==t("jobCheckpointRoute"))
    nearWall=true
    assert(stepHint("SurfaceReady")==t("nextSurfaceHint"))
    assert(stepHint("Ready")==t("handoverClientHint"))
    state.canTouchUp,state.near=true,true
    assert(stepHint("Ready")==t("handoverTouchUpHint"))
    assert(stepHint("SurfaceReady")==t("nextSurfaceTouchUpHint"))
    state.canTouchUp,state.near=false,false
    nearWall=false;state.checkpointSaved=false
    assert(stepHint("Inspect")==t("jobRouteHint"))
    state.paintPass="Primer";tick=10;lastError=nil
    assert(stepHint("Painting")==t("jobRouteHint"),"Far primer lost route")
    lastError="TooFar";errorUntil=11
    assert(stepHint("Painting")==t("jobErrorTooFar"),"Primer masked distance rejection")
    tick=12;assert(stepHint("Painting")==t("jobRouteHint"),"Expired distance error retained")
    nearWall=true;lastError="Coverage";errorUntil=13
    assert(stepHint("Painting")==t("primerMissingHint"),"Primer lacked missing area guidance")
    tick=14;assert(stepHint("Painting")==t("primerHint"),"Expired Coverage error stayed")
    lastError="Retry";errorUntil=15
    assert(stepHint("Painting")==t("jobErrorRetry"),"Primer hid active Retry")
    state.paintPass=nil;lastError=nil
    assert(stepHint("Painting")==t("paintHint"),"Ordinary finish retained primer guidance")
    state={phase="Painting",paintPass="Coat1",jobId="job",workId="one",available=true,contractId="paint-sunroom-v1",wallId="wall-b",surfaceIndex=2,surfaceTotal=2,requiredColorId="mint",sequence=0,count=0,mask=string.rep("0",96)}
    nearWall=false;assert(stepHint("Painting")==t("jobRouteHint"),"Distant coat lost map route")
    nearWall=true;assert(stepHint("Painting")==t("coatOneHint"),"First coat stage lost")
    state.paintPass="Coat2";assert(stepHint("Painting")==t("coatTwoHint"),"Second coat stage lost")
    lastError="TooFar";errorUntil=20;assert(stepHint("Painting")==t("jobErrorTooFar"),"Coat covered real distance error")
    lastError=nil;state.count=1;assert(stepHint("Painting")==t("coatWaiting"),"Malformed coat appeared ready")
    state={checkpointSaved=false}
end
'''
with tempfile.NamedTemporaryFile('w', suffix='.luau', dir=ROOT / '.tools') as f:
    f.write(header + hint + '\n' + checks);f.flush()
    subprocess.run([str(ROOT / '.tools/bin/luau'), f.name], cwd=ROOT, check=True)
print('PASS PaintScopeAdapter: saved-wall routing and stage guidance in EN/RU')

a = client.index('\tlocal action = button(jobBody, "Action"')
b = client.index('\n\tlocal cancel =', a)
widgets = client[a:b]
a = client.index('\t\ttouchUp.Visible = s ~= nil')
b = client.index('\n\t\tfor index, b in swatches', a)
layout = client[a:b]
a = client.index('\ttouchUp.Activated:Connect(')
b = client.index('\n\tresultContinue.Activated', a)
click = client[a:b]
header = '''
local Strings=require("../src/shared/Strings")
local language="en"
local function t(key)return Strings.text(language,key)end
local function pair(a,b)return {Scale=a,Offset=b}end
local UDim2={new=function(xs,xo,ys,yo)return {X=pair(xs,xo),Y=pair(ys,yo)}end}
local Color3={fromRGB=function()return {}end}
local buttons={}
local function button(_,name,y)
    local b={Position=UDim2.new(0,16,0,y),Size=UDim2.new(1,-32,0,44)}
    b.Activated={Connect=function(_,fn)b.click=fn end}
    buttons[name]=b
    return b
end
local jobBody,cancel,jobs={Visible=true},{Active=true},{Visible=true}
local requests={}
local function send(command)table.insert(requests,command)end
'''
checks = '''
local function pixel(size,width)return size.Scale*width+size.Offset end
for _,locale in {"en","ru"} do
    language=locale
    render({canTouchUp=true,near=true})
    assert(touchUp.Visible and touchUp.Active and touchUp.Text==t("jobTouchUp"))
    for _,width in {256,350,556} do
        local mainWidth=pixel(action.Size.X,width)
        assert(pixel(touchUp.Size.X,width)>=44 and mainWidth>=44 and touchUp.Size.Y.Offset==44)
        assert(pixel(action.Position.X,width)+mainWidth<pixel(touchUp.Position.X,width))
    end
end
jobBody.Visible=false;touchUp.click();assert(#requests==0,"Hidden Jobs body submitted touch-up")
jobBody.Visible=true
render({canTouchUp=true,near=false});touchUp.click()
cancel.Active=false;render({canTouchUp=true,near=true});touchUp.click()
assert(#requests==0,"Distant or preoccupied player emitted touch-up")
cancel.Active=true;render({canTouchUp=true,near=true});touchUp.click()
assert(#requests==1 and requests[1]=="touchUp")
render({canTouchUp=false,near=true});touchUp.click()
assert(not touchUp.Visible and not touchUp.Active and #requests==1 and action.Size.X.Scale==1)
'''
with tempfile.NamedTemporaryFile('w', suffix='.luau', dir=ROOT / '.tools') as f:
    f.write(header + widgets + '\nlocal function render(s)\n' + layout + '\nend\n' + click + checks)
    f.flush()
    subprocess.run([str(ROOT / '.tools/bin/luau'), f.name], cwd=ROOT, check=True)
print('PASS PaintScopeAdapter: responsive optional Jobs action, labels and guarded input')

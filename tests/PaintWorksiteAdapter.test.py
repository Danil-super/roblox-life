#!/usr/bin/env python3
"""Run actual JobService snapshot projection; visuals only follow authoritative work."""
from pathlib import Path
import subprocess,tempfile
ROOT=Path(__file__).resolve().parents[1]
s=(ROOT/'src/server/JobService.luau').read_text()
a=s.index('\tlocal function phaseOf(');b=s.index('\n\tlocal function canTalk(',a);phase=s[a:b]
a=s.index('\tlocal function send(');b=s.index('\n\ttalk = function(',a);send=s[a:b]
header=r'''
local Profile=require("../src/server/Domain/Profile")
local Jobs=require("../src/server/Domain/Jobs")
local Economy=require("../src/server/Domain/Economy")
local EconomyConfig=require("../src/server/Domain/EconomyConfig")
local Painting=require("../src/server/Domain/Painting")
local Config=require("../src/shared/PaintConfig")
local FirstSteps=require("../src/shared/FirstSteps")
local Result=require("../src/server/Domain/JobResult")
local Players={};local player={Parent=Players}
local data=Profile.new(1);data.progression.paintingXP=210;assert(Jobs.accept(data,"job","paint-duo-v1"))
local p=data
local advancedCover=false
local advancedPrimer=false
local advancedSecondCoat=false
local profiles={read=function()return p end}
local calls={};local ctx={saving=false,site={update=function(...)table.insert(calls,{...})end},work=Painting.new("job","work",0,Config,{primary="mint",secondary="rose"})}
local finishes={};ctx.wallFinish={update=function(w,j,a)table.insert(finishes,{work=w,job=j,available=a})end}
local snapshots={};local stateEvent={FireClient=function(_,actor,snapshot)
 assert(#finishes==#snapshots+1 and finishes[#finishes].work==ctx.work and finishes[#finishes].job==(if p then p.jobs.active else nil) and finishes[#finishes].available==(p~=nil and not ctx.saving),"Wall finish did not receive authoritative snapshot context")
 assert(actor==player and #calls==#snapshots+1,"Scene projection did not precede confirmed snapshot")
 table.insert(snapshots,snapshot)
end}
local function eligible()return false end
local function canTalk()return false end
'''
checks=r'''
send(player,ctx,nil)
assert(#calls==1 and calls[1][1]=="Inspect"and calls[1][2]=="mint"and calls[1][3]and calls[1][4],"Authoritative work did not reach scene")
local work=ctx.work
assert(Painting.step(work,"inspect",nil,1,true));send(player,ctx,nil)
assert(calls[#calls][1]=="Prepare","Inspect invented preparation")
assert(not Painting.step(work,"prepare",nil,2,false));send(player,ctx,"TooFar")
assert(calls[#calls][1]=="Prepare"and snapshots[#snapshots].error=="TooFar","Denied preparation advanced visuals")
assert(Painting.step(work,"prepare",nil,3,true));send(player,ctx,nil)
assert(calls[#calls][1]=="ChooseMaterial"and calls[#calls][2]=="mint")
assert(not snapshots[#snapshots].proRoller,"Roller offered before onboarding")
data.onboarding={step="DONE",completed=true}
send(player,ctx,nil)
local quote=snapshots[#snapshots].proRoller
assert(quote and quote.buy==360 and quote.rent==45 and not quote.access and quote.dollars==0,"Incorrect authoritative roller quote")
assert(not Painting.step(work,"choose","rose",4,true));send(player,ctx,"Color")
assert(calls[#calls][1]=="ChooseMaterial"and calls[#calls][2]=="mint","Client color overwrote confirmed materials")
ctx.saving=true;send(player,ctx,nil);assert(not calls[#calls][3]and not snapshots[#snapshots].available,"Busy profile kept site active")
ctx.saving=false;assert(Painting.step(work,"choose","mint",5,true));send(player,ctx,nil)
assert(calls[#calls][1]=="Painting"and calls[#calls][3] and not snapshots[#snapshots].proRoller)
work.phase="Ready";work.count=96;for i=1,96 do work.cells[i]=true end
send(player,ctx,nil);assert(calls[#calls][1]=="SurfaceReady"and snapshots[#snapshots].phase=="SurfaceReady")
assert(Painting.nextSurface(work,"second",30));send(player,ctx,nil)
assert(calls[#calls][1]=="ChooseMaterial"and calls[#calls][2]=="rose"and calls[#calls][4],"Second wall retained first color or lost protection")
data.jobs.active.status="Completed";send(player,ctx,nil);assert(calls[#calls][1]=="Completed")
data.jobs.active.status="Abandoned";send(player,ctx,nil);assert(calls[#calls][1]=="Offer")
data.jobs.active.status="Accepted";ctx.work=nil;send(player,ctx,"Restart");assert(calls[#calls][1]=="Inspect","Death retained prepared work")
p=nil;send(player,ctx,"Unavailable");assert(not calls[#calls][3],"Missing profile retained site")
assert(data.wallet.dollars==0 and data.progression.paintingXP==210,"Visual projection changed economy")
p=data;data.jobs.active.status="Abandoned"
data.progression.paintingXP=470;assert(Jobs.accept(data,"advanced","paint-sunroom-v1"))
advancedCover=true
ctx.work=Painting.new("advanced","cover",0,Config,{primary="warm-white",secondary="mint"},nil,true,true)
local coverWork=ctx.work
local targetExists=true; local lastCover
ctx.furnitureCover={update=function(w,phase,available)
 assert(w==coverWork and available and phase=="Prepare","Cover scene received wrong snapshot")
 lastCover=Painting.coverStage(w);return targetExists
end}
assert(Painting.step(coverWork,"inspect",nil,0,true))
for i=1,3 do assert(Painting.beginPreparation(coverWork,i,i*2,true));assert(Painting.finishPreparation(coverWork,i,i*2+1,true)) end
send(player,ctx,nil);local snapshot=snapshots[#snapshots]
assert(lastCover=="Pickup" and snapshot.coverStage=="Pickup" and snapshot.coverTargetReady and snapshot.preparationRequired==3 and snapshot.preparedCount==3,"Snapshot mislabeled cover as fourth scrape")
targetExists=false;send(player,ctx,nil);assert(snapshots[#snapshots].coverTargetReady==false,"Missing object was advertised as ready")
targetExists=true;assert(Painting.takeCloth(coverWork,8,true));send(player,ctx,nil);assert(snapshots[#snapshots].coverStage=="Cover","Pickup concealed next action")
assert(Painting.coverFurniture(coverWork,9,true));send(player,ctx,nil)
assert(snapshots[#snapshots].coverStage=="Covered" and snapshots[#snapshots].coverTargetReady==nil,"Completed cover retained live target")
assert(data.wallet.dollars==0,"Cover projection paid")
data.jobs.active.status="Abandoned";assert(Jobs.accept(data,"atelier","paint-atelier-v1"))
advancedCover=false;advancedPrimer=true;ctx.furnitureCover=nil
local target=assert(require("../src/shared/PrimerZones").target(12,8))
ctx.work=Painting.new("atelier","before",0,Config,{primary="rose",secondary="warm-white"},nil,true,false,target.mask)
local primerWork=ctx.work
assert(Painting.step(primerWork,"inspect",nil,0,true))
for i=1,3 do assert(Painting.beginPreparation(primerWork,i,i*2,true));assert(Painting.finishPreparation(primerWork,i,i*2+1,true))end
assert(Painting.beginPrimer(primerWork,"prime",8,true))
assert(Painting.batch(primerWork,1,{{u=.02,v=.02}},true,10,true))
send(player,ctx,nil)
snapshot=snapshots[#snapshots]
assert(snapshot.paintPass=="Primer" and snapshot.primerTargetMask==target.mask and snapshot.primerTargetCount==32 and snapshot.primerCovered==0 and snapshot.count>0 and calls[#calls][5],"Actual snapshot used whole wall or final paint instead of primer")
ctx.saving=true;send(player,ctx,nil)
assert(snapshots[#snapshots].paintPass=="Primer" and not snapshots[#snapshots].available and not calls[#calls][3],"Busy primer snapshot became a normal coat")
ctx.saving=false
for i=1,96 do if target.mask:sub(i,i)=="1" then assert(Painting.batch(primerWork,primerWork.seq+1,{{u=((i-1)%12+.5)/12,v=(math.floor((i-1)/12)+.5)/8}},true,10+i*2,true)) end end
assert(Painting.verifyPrimer(primerWork,"final",205,true))
send(player,ctx,nil);snapshot=snapshots[#snapshots]
assert(snapshot.phase=="ChooseMaterial"and snapshot.paintPass==nil and snapshot.primerTargetMask==nil and not calls[#calls][5],"Verified primer claimed final paint or persisted tint")
assert(data.wallet.dollars==0 and not data.jobs.active.checkpoint,"Visual primer saved or paid")
data.jobs.active.status="Abandoned";assert(Jobs.accept(data,"sun","paint-sunroom-v1"))
advancedSecondCoat=true
ctx.work=Painting.new("sun","before",0,Config,{primary="warm-white",secondary="mint"},nil,true,false,nil,true)
local coat=ctx.work
assert(Painting.restore(coat,{columns=12,rows=8,masks={string.rep("1",96)}}))
assert(Painting.nextSurface(coat,"one",1) and Painting.step(coat,"choose","mint",2,true))
send(player,ctx,nil);snapshot=snapshots[#snapshots]
assert(snapshot.paintPass=="Coat1"and snapshot.wallId=="wall-b"and snapshot.requiredColorId=="mint"and snapshot.primerTargetMask==nil and snapshot.count==0,"First coat snapshot lost actual scope")
assert(calls[#calls][2]=="mint"and not calls[#calls][5],"Actual paint tray invented a new material")
ctx.saving=true;send(player,ctx,nil);assert(snapshots[#snapshots].paintPass=="Coat1"and not snapshots[#snapshots].available,"Busy first coat became final finish")
ctx.saving=false
for i=1,96 do assert(Painting.batch(coat,coat.seq+1,{{u=((i-1)%12+.5)/12,v=(math.floor((i-1)/12)+.5)/8}},true,2+i*2,true))end
assert(Painting.verifyFirstCoat(coat,"two",200,true));send(player,ctx,nil);snapshot=snapshots[#snapshots]
assert(snapshot.paintPass=="Coat2"and snapshot.count==0 and snapshot.sequence==0 and snapshot.workId=="two","Second coat inherited progress")
assert(not data.jobs.active.checkpoint and data.wallet.dollars==0,"First check paid or saved")
local count=#calls;player.Parent={};send(player,ctx,nil);assert(#calls==count,"Departed actor still updated its room")
print("PASS PaintWorksiteAdapter: actual snapshot source, denied prepare/color, pending/missing, duo/next color, death/cancel/complete and no economy mutation")
'''
with tempfile.NamedTemporaryFile('w',suffix='.luau',dir=ROOT/'.tools')as f:
 f.write(header+phase+send+checks);f.flush();subprocess.run([str(ROOT/'.tools/bin/luau'),f.name],cwd=ROOT,check=True)

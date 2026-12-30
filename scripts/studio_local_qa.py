#!/usr/bin/env python3
"""Exercise the P0 loop with real input in one already open, fresh MemoryPreview Play."""
import argparse
from collections import Counter
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import time
import uuid

from studio_test import StudioRpc, operate
from studio_ui import click

ROOT = Path(__file__).resolve().parents[1]
PREFIX = "_G.RobloxLifeLocalQA"
FIRST_SESSION = "_G.RobloxLifeFirstSession"
MILESTONES = ("ready", "accepted", "paid", "bought", "placed", "choice")
MILESTONE_LABELS = ("Начало", "Заказ принят", "Выплата получена", "Предмет куплен",
                    "Предмет установлен", "Первое меню или маршрут открыты")


# Optional local evidence: JobService sends confirmed work snapshots via JobState.
# Match a newly inspected job and its first surface, not a restored checkpoint.
PAINT_WORK_OBSERVER = r'''local paintJob: string? = nil
local paintWork: string? = nil
local zeroSeq: number? = nil
local painted = false
table.insert(connections,game.ReplicatedStorage.JobState.OnClientEvent:Connect(function(s)
 if progress<4 or (not observeNext and (progress~=5 or chosen~="Painting"))
  or painted or s.available~=true or s.error~=nil then return end
 if s.phase=="Offer" or s.phase=="Completed" then
  paintJob,paintWork,zeroSeq=nil,nil,nil
  return
 end
 if s.surfaceIndex~=1 or s.checkpointSaved~=false or s.touchingUp~=false
  or type(s.contractId)~="string" or s.contractId=="" or s.contractId=="paint-nook-v1"
  or type(s.jobId)~="string" or s.jobId=="" or type(s.workId)~="string" or s.workId=="" then return end
 if s.phase=="Inspect" and s.count==0 and s.sequence==0 then
  paintJob,paintWork,zeroSeq=s.jobId,s.workId,nil
 elseif s.phase=="Painting" and s.jobId==paintJob and s.workId==paintWork
  and type(s.count)=="number" and type(s.sequence)=="number"
  and s.count%1==0 and s.sequence%1==0 and s.sequence>=0 then
  if s.count==0 and (zeroSeq==nil or s.sequence>zeroSeq) then
   zeroSeq=s.sequence
  elseif s.count>0 and zeroSeq~=nil and s.sequence>zeroSeq then
   painted=true;emit("first_paint_work")
  end
 end
end))
'''


# StoolService publishes the stage on the server-owned bench only after handling
# an action. In solo Preview, require the same owned stool bench from offer
# through 4 (kitFit) -> 5 (kitHex). Missing/replaced stages are not evidence.
WORKSHOP_FIT_OBSERVER = r'''local watchedBench: Model? = nil
local previousStep: number? = nil
local fitted = false
table.insert(connections,game:GetService("RunService").Heartbeat:Connect(function()
 if progress<4 or (not observeNext and (progress~=5 or chosen~="Workshop")) or fitted then return end
 local homes=workspace:FindFirstChild("Homes")
 local home=if homes then homes:FindFirstChild("Home_"..p.UserId) else nil
 local bench=if home and home:IsA("Model") and home:GetAttribute("OwnerUserId")==p.UserId
  then home:FindFirstChild("StoolBench") else nil
 if p:GetAttribute("ProfileStatus")~="Ready" or p:GetAttribute("OnboardingStep")~="DONE"
  or not bench or not bench:IsA("Model") or bench:GetAttribute("Kit")~="stool" then
  watchedBench,previousStep=nil,nil
  return
 end
 if bench~=watchedBench then watchedBench,previousStep=bench,nil end
 local step=bench:GetAttribute("Step")
 local prior=previousStep
 if step==0 then
  previousStep=0
 elseif type(step)=="number" and prior~=nil and step==prior+1 and step<=5 then
  previousStep=step
  if step==5 then fitted=true;emit("first_workshop_fit") end
 elseif step~=prior then
  previousStep=nil
 end
end))
'''



# Local-only evidence from server-authored phase transitions in the player's room.
# Require the same site on both sides. A mere route, accepted order or sitting
# on the bike is not evidence. A missed intermediate phase remains unconfirmed.
DISTRICT_ACTION_OBSERVER = r'''local function watchDistrict(name: string, class: string, before: {[string]: boolean}, after: string, step: string)
 local previous: Instance? = nil
 local phase: string? = nil
 local observed = false
 table.insert(connections,game:GetService("RunService").Heartbeat:Connect(function()
  if progress<4 or observed then return end
  local homes=workspace:FindFirstChild("Homes")
  local home=if homes then homes:FindFirstChild("Home_"..p.UserId) else nil
  local site=if home and home:IsA("Model") and home:GetAttribute("OwnerUserId")==p.UserId
   then home:FindFirstChild(name) else nil
  if p:GetAttribute("ProfileStatus")~="Ready" or p:GetAttribute("OnboardingStep")~="DONE"
   or not site or not site:IsA(class) then
   previous,phase=nil,nil
   return
  end
  local current=site:GetAttribute("Phase")
  if site==previous and phase and before[phase] and current==after then
   observed=true;emit(step)
  end
  previous,phase=site,if type(current)=="string" then current else nil
 end))
end
watchDistrict("Courier","Folder",{Pickup=true,Sort=true},"Carry","first_courier_pickup")
watchDistrict("RepairDoor","Model",{Diagnose=true},"Parts","first_door_diagnosis")
'''


EXPLORATION_OBSERVER = r'''local chosen: string? = nil
local firstNavigation: string? = nil
local switched = false
local function chose(legacyChoice: string, navigation: string)
 if progress<4 then return end
 if observeNext then
  if firstNavigation==nil then
   firstNavigation=navigation;emit("explore",nil,navigation)
  elseif not switched and firstNavigation~=navigation then
   switched=true;emit("explore_switch",nil,navigation)
  end
 end
 if progress==4 then
  chosen=legacyChoice;progress=5;emit("choice",nil,legacyChoice)
 end
end
table.insert(connections,h:GetAttributeChangedSignal("TravelState"):Connect(function()
 local travel=h:GetAttribute("TravelState")
 if type(travel)~="string" then return end
 local target=travel:match("^(%a+):true:")
 if target=="Workshop" or target=="Courier" or target=="Repair" then chose(target,target) end
end))
local function observePanel(name: string,legacyChoice: string,navigation: string)
 local panel=h:FindFirstChild(name)
 assert(panel and panel:IsA("GuiObject"),"Missing first-session panel")
 local view=panel
 table.insert(connections,view:GetPropertyChangedSignal("Visible"):Connect(function()
  if view.Visible then chose(legacyChoice,navigation) end
 end))
end
observePanel("JobsPanel","Painting","Jobs")
observePanel("RoomPlanPanel","Room","RoomPlan")
'''

def validate_start(state: dict) -> None:
    expected = {"ready": True, "preview": True, "dollars": 0, "xp": 0, "step": "INTRO", "building": False}
    if any(type(state.get(key)) is not type(value) or state[key] != value for key, value in expected.items()):
        raise RuntimeError("QA requires a fresh Ready MemoryPreview profile ($0 / 0 XP / INTRO), outside Build")


def diagnostic_batches(raw: str, event: str = "profile_change") -> list[dict]:
    found = []

    def walk(value, depth=0):
        if depth > 12:
            return
        if isinstance(value, dict):
            if value.get("schema") == 1 and value.get("event") == event:
                found.append(value)
            else:
                for child in value.values():
                    walk(child, depth + 1)
        elif isinstance(value, list):
            for child in value:
                walk(child, depth + 1)
        elif isinstance(value, str):
            try:
                parsed = json.loads(value)
            except ValueError:
                for line in value.splitlines():
                    start = line.find("{")
                    if start < 0:
                        continue
                    try:
                        parsed, _ = json.JSONDecoder().raw_decode(line[start:])
                    except ValueError:
                        continue
                    walk(parsed, depth + 1)
            else:
                if not isinstance(parsed, str):
                    walk(parsed, depth + 1)

    walk(raw)
    return found


def validate_events(raw: str) -> dict:
    batches = diagnostic_batches(raw)
    if not batches:
        raise RuntimeError("No confirmed diagnostic batches in actual Studio Output")
    # Output may retain older Play sessions. Only the newest context belongs to this run.
    trace = batches[-1]["trace"]
    batches = [batch for batch in batches if batch.get("trace") == trace]
    counts = Counter(change["event"] for batch in batches for change in batch["changes"])
    expected = {
        "job_accepted": 2, "job_completed": 1, "job_abandoned": 1,
        "furniture_purchased": 1, "furniture_placed": 2, "furniture_moved": 1,
        "furniture_stored": 1, "onboarding_completed": 1,
    }
    if any(counts[name] != count for name, count in expected.items()):
        raise RuntimeError("Confirmed diagnostic event counts do not match the real QA actions")
    revisions = [batch["revision"] for batch in batches]
    if len(set(revisions)) != len(revisions) or any(batch.get("entry") != "confirmed" or batch.get("omitted") != 0 or len(batch["changes"]) > 8 for batch in batches):
        raise RuntimeError("Duplicated, truncated or unconfirmed diagnostic batch")
    if sum(batch["dollarsDelta"] for batch in batches) != 70 or sum(batch["xpDelta"] for batch in batches) != 50:
        raise RuntimeError("Diagnostic totals disagree with the expected $70 / 50 XP")
    return {"batches": len(batches), "events": dict(counts), "dollarsDelta": 70, "xpDelta": 50}


class LocalQA:
    def __init__(self, client, studio_id: str):
        self.client, self.studio_id = client, studio_id
        self.steps = []
        self.observing = False
        self.token = uuid.uuid4().hex

    def lua(self, code: str, mode: str = "Client") -> str:
        return self.client.tool("execute_luau", {"studio_id": self.studio_id, "datamodel_type": mode, "code": "--!strict\n" + code})

    def value(self, expression: str):
        return json.loads(self.lua("return game.HttpService:JSONEncode(" + expression + ")"))

    def note(self, label: str) -> None:
        self.steps.append(label)
        print(label, flush=True)

    def click(self, path: str, expect: str | None = None) -> None:
        click(self.client, self.studio_id, path, expect=expect)

    def mouse(self, actions: list) -> None:
        self.client.tool("user_mouse_input", {"studio_id": self.studio_id, "datamodel_type": "Client", "actions": actions})

    def state(self) -> dict:
        return self.value('''(function()
local q=''' + PREFIX + ''';local p=game.Players.LocalPlayer;local h=p.PlayerGui.NeighborhoodHUD
return {phase=if q.job then q.job.phase else nil,xp=p:GetAttribute("PaintingXP"),dollars=p.leaderstats.Dollars.Value,
 home=q.home,guide=h.GuidePanel.Visible,inventory=h.InventoryPanel.Visible,phone=h.HomePanel.Visible,building=h:GetAttribute("Building")}
end)()''')

    def verify_start(self) -> None:
        studios = json.loads(self.client.tool("list_roblox_studios", {})).get("studios", [])
        if len(studios) != 1 or studios[0]["id"] != self.studio_id or studios[0]["name"] not in ("NeighborhoodFixer", "roblox-life.rbxlx"):
            raise RuntimeError("QA requires exactly one selected Roblox Life Studio")
        self.lua('assert(game:GetService("RunService"):IsStudio() and game:GetService("RunService"):IsRunning(),"Open a fresh solo Play first");assert(not game.ServerStorage.DevelopmentSettings.StudioDataStoreTest.Value,"Cloud QA is outside this local runner")', "Server")
        self.lua('''local p=game.Players.LocalPlayer;local deadline=os.clock()+10
while (p:GetAttribute("ProfileStatus")==nil or p:GetAttribute("ProfileStatus")=="Loading")and os.clock()<deadline do task.wait(.1)end
assert(p.PlayerGui:WaitForChild("NeighborhoodHUD",5),"HUD not ready")''')
        validate_start(self.value('''(function()local p=game.Players.LocalPlayer;local h=p.PlayerGui:FindFirstChild("NeighborhoodHUD")
return {ready=p:GetAttribute("ProfileStatus")=="Ready",preview=p:GetAttribute("StorageMode")=="Preview",
 dollars=if p:FindFirstChild("leaderstats")then p.leaderstats.Dollars.Value else -1,xp=p:GetAttribute("PaintingXP"),
 step=p:GetAttribute("OnboardingStep"),building=if h then h:GetAttribute("Building")==true else true}end)()'''))

    def begin(self) -> None:
        self.verify_start()
        self.observing = True
        self.lua('''local p=game.Players.LocalPlayer;local h=p.PlayerGui:WaitForChild("NeighborhoodHUD",10);assert(h)
local deadline=os.clock()+10
repeat task.wait(.1)until h.HomePanel.Apps.RoomPlan.Text~="Button"or os.clock()>deadline
assert(h.HomePanel.Apps.RoomPlan.Text~="Button","GUI not ready")
assert(''' + PREFIX + '''==nil,"An earlier QA observer is still active")
local q={connections={},mouse=false,touch=false,token=''' + json.dumps(self.token) + '''};''' + PREFIX + '''=q
table.insert(q.connections,game.ReplicatedStorage.JobState.OnClientEvent:Connect(function(s)q.job=s end))
table.insert(q.connections,game.ReplicatedStorage.HomeState.OnClientEvent:Connect(function(s)q.home=s end))
table.insert(q.connections,game.UserInputService.InputBegan:Connect(function(input)
 if input.UserInputType==Enum.UserInputType.MouseButton1 then q.mouse=true end
 if input.UserInputType==Enum.UserInputType.Touch then q.touch=true end
end))
return "Readonly observers attached"''')
        self.device("default")
        self.note("Fresh MemoryPreview profile verified; one Studio")

    def device(self, name: str) -> None:
        self.lua('local d=game:GetService("StudioDeviceSimulatorService");d:SetDeviceAsync(' + json.dumps(name) + ');' + ('d:SetOrientationAsync(Enum.ScreenOrientation.Portrait);' if name != "default" else '') + 'task.wait(.8);return "Device ready"')

    def walk(self, shop: bool = False) -> None:
        goal = PREFIX + (".home and " + PREFIX + ".home.nearShop" if shop else ".job and " + PREFIX + ".job.canTalk")
        self.lua('''local p=game.Players.LocalPlayer;local hum=p.Character.Humanoid;local root=p.Character.HumanoidRootPart;local deadline=os.clock()+28
repeat local marker=workspace:FindFirstChild("WalkingRouteMarker");if marker and marker.Transparency<1 then hum:MoveTo(marker.Position)end;task.wait(.1)
until ''' + goal + ''' or os.clock()>deadline
hum:MoveTo(root.Position);assert(''' + goal + ''',"Walking route did not arrive");return "Arrived by walking"''')

    def paint(self) -> None:
        rows = self.value('''(function()local p=game.Players.LocalPlayer;local s=''' + PREFIX + '''.job;local h=p.PlayerGui.NeighborhoodHUD
assert(s and s.phase=="Painting"and h.PaintToolbar.Visible,"Not painting")
local w=workspace.Homes[s.location][s.wallName];local inset=game.GuiService:GetGuiInset();local rows={}
for r=0,7 do local row={};for col=0,11 do
 local point=workspace.CurrentCamera:WorldToViewportPoint(w.CFrame:PointToWorldSpace(Vector3.new(((col+.5)/12-.5)*w.Size.X,(.5-(r+.5)/8)*w.Size.Y,w.Size.Z/2)))
 table.insert(row,{x=point.X-inset.X,y=point.Y-inset.Y})end;table.insert(rows,row)end;return rows end)()''')
        for index, row in enumerate(rows):
            self.lua('assert(' + PREFIX + '.job.phase=="Painting" and game.Players.LocalPlayer.PlayerGui.NeighborhoodHUD.PaintToolbar.Visible,"Painting interrupted")')
            if index % 2:
                row = list(reversed(row))
            actions = [{"action": "mouseButtonDown", "mouse_button": "left", **row[0]}, {"action": "wait", "wait_time_ms": 180}]
            for point in row[1:]:
                actions.extend([{"action": "moveTo", **point}, {"action": "wait", "wait_time_ms": 180}])
            actions.extend([{"action": "mouseButtonUp", "mouse_button": "left"}, {"action": "wait", "wait_time_ms": 160}])
            self.mouse(actions)
            self.note(f"Real painting input: row {index + 1}/8")
        self.lua('assert(' + PREFIX + '.job.count>=77 and ' + PREFIX + '.mouse,"Server coverage or actual mouse input missing")')

    def select_grid(self) -> None:
        expression = "game.Players.LocalPlayer.PlayerGui.NeighborhoodHUD.BuildToolbar.Mode.Text"
        label = self.value(expression)
        if label.startswith(("Free", "Своб")):
            self.click("BuildToolbar.Mode")
            label = self.value(expression)
        if not label.startswith(("Grid", "Сетка")):
            raise RuntimeError("Exact QA placement requires the confirmed Grid control")

    def place(self, item: str, x: int, z: int) -> None:
        state = self.state()
        if not state["inventory"]:
            if not state["phone"]:
                self.click("Home", "HomePanel")
            self.click("HomePanel.Apps.Furniture", "InventoryPanel")
        self.lua('local b=game.Players.LocalPlayer.PlayerGui.NeighborhoodHUD.InventoryPanel.Body;b.CanvasPosition=Vector2.zero')
        self.click("InventoryPanel.Body." + item + ".Place", "BuildToolbar")
        self.select_grid()
        point = self.value('''(function()task.wait(.4);local origin=Vector3.new(table.unpack(''' + PREFIX + '''.home.origin))
local p=workspace.CurrentCamera:WorldToViewportPoint(origin+Vector3.new(''' + str(x) + ',0,' + str(z) + '''));local inset=game.GuiService:GetGuiInset()
return{x=p.X-inset.X,y=p.Y-inset.Y}end)()''')
        self.mouse([{"action": "mouseButtonDown", "mouse_button": "left", **point}, {"action": "wait", "wait_time_ms": 300},
                    {"action": "mouseButtonUp", "mouse_button": "left"}, {"action": "wait", "wait_time_ms": 500}])
        self.click("BuildToolbar.Confirm")
        state = self.state()
        owned = next(owned for owned in state["home"]["items"] if owned["id"] == item)
        if owned.get("placed") != {"x": x, "z": z, "rotationY": 0} or state["building"] or state["dollars"] != 70:
            raise RuntimeError("Placement did not confirm its pose, close the editor and preserve $70")
        self.lua('local h=game.Players.LocalPlayer.PlayerGui.NeighborhoodHUD;assert(not workspace:FindFirstChild("FurnitureGhost"));assert(#workspace.Homes[' + PREFIX + '.home.homeName].Furniture:GetChildren()==1,"Expected one real plant")')
        if state["guide"]:
            self.click("GuidePanel.Close")

    def preview_offer(self, offer_id: str) -> None:
        self.lua('local list=game.Players.LocalPlayer.PlayerGui.NeighborhoodHUD.JobsPanel.Offers.List;'
                 'local card=list:FindFirstChild(' + json.dumps(offer_id) + ');assert(card and list.Visible);'
                 'list.CanvasPosition=Vector2.new(0, math.max(0, card.Position.Y.Offset-10));task.wait(.2)')
        self.click("JobsPanel.Offers.List." + offer_id, "JobsPanel.AcceptOffer")

    def exercise(self) -> dict:
        self.click("Home", "HomePanel")
        self.click("HomePanel.Apps.Jobs", "JobsPanel")
        self.preview_offer("paint-tutorial-v1")
        self.click("JobsPanel.AcceptOffer")
        if self.state()["phase"] != "Inspect":
            raise RuntimeError("Tutorial acceptance was not confirmed")
        self.walk()
        self.click("Objective.NextAction", "ClientPanel")
        self.click("ClientPanel.Action")
        self.click("Objective.NextAction")
        self.click("Objective.NextAction", "JobsPanel")
        self.click("JobsPanel.Body.Colors.WarmWhite", "PaintToolbar")
        self.paint()
        self.click("PaintToolbar.Review")
        self.walk()
        self.click("Objective.NextAction", "ClientPanel")
        self.click("ClientPanel.Action", "ResultsPanel")
        state = self.state()
        if (state["phase"], state["dollars"], state["xp"]) != ("Completed", 250, 50):
            raise RuntimeError("Actual tutorial reward was not $250 / 50 XP")
        self.note("Tutorial completed by real painting input: $250 / 50 XP")
        self.click("ResultsPanel.Continue", "ShopPanel")
        self.click("ShopPanel.Route")
        self.walk(shop=True)
        self.click("Objective.NextAction", "ShopPanel")
        self.device("iphone_7")
        self.click("ShopPanel.Body.floor-plant-v1.Buy")
        home = self.state()["home"]
        if home["dollars"] != 70 or len(home["items"]) != 1 or home["items"][0]["catalogId"] != "floor-plant-v1":
            raise RuntimeError("Touch purchase did not confirm exactly one owned plant and $70")
        item = home["items"][0]["id"]
        self.note("Touch purchase confirmed: one plant, $70")
        self.click("ShopPanel.Back", "InventoryPanel")
        self.click("InventoryPanel.ReturnHome")
        self.lua('task.wait(.8);assert(' + PREFIX + '.home.nearHome,"Return Home did not arrive")')
        self.place(item, 8, 6)
        self.lua('assert(game.Players.LocalPlayer:GetAttribute("OnboardingStep")=="DONE" and ' + PREFIX + '.touch,"DONE or actual simulated Touch input missing")')
        self.note("Touch installation confirmed; onboarding DONE; editor closed")
        self.device("default")
        self.place(item, 9, 6)
        self.click("InventoryPanel.Body." + item + ".Store")
        state = self.state()
        if state["home"]["items"][0].get("placed") is not None or state["dollars"] != 70:
            raise RuntimeError("Store was not confirmed without payment")
        self.place(item, 8, 6)
        self.note("Move / store / reinstall confirmed; one model, $70, no extra editor")
        self.click("InventoryPanel.Back", "HomePanel")
        self.click("HomePanel.Apps.Jobs", "JobsPanel")
        self.preview_offer("paint-mint-v1")
        self.click("JobsPanel.AcceptOffer")
        self.click("Home", "HomePanel")
        self.click("HomePanel.Apps.Jobs", "JobsPanel")
        self.click("JobsPanel.Body.Cancel", "AbandonPanel")
        self.click("AbandonPanel.Confirm")
        state = self.state()
        if (state["phase"], state["dollars"], state["xp"], state["building"]) != ("Offer", 70, 50, False):
            raise RuntimeError("Mint cancellation did not preserve confirmed progress")
        self.note("Mint accepted and explicitly abandoned without another reward")
        evidence = validate_events(self.client.tool("get_console_output", {"studio_id": self.studio_id}))
        self.note("Actual Output confirms every transaction once")
        return {"schema": 1, "status": "passed", "steps": self.steps, "dollars": 70, "xp": 50, "placed": 1,
                "diagnostics": evidence, "limits": ["MemoryPreview", "one solo Play", "emulated touch"]}

    def cleanup(self) -> None:
        if self.observing:
            owned = self.lua('local q=' + PREFIX + ';if not q or q.token~=' + json.dumps(self.token) + ' then return "absent"end;for _,c in q.connections do c:Disconnect()end;' + PREFIX + '=nil;return "owned"')
            if owned == "owned":
                self.device("default")
            self.observing = False


def first_session_milestones(raw: str, trace: str, previous: list[dict] | None = None) -> list[dict]:
    milestones = list(previous or [])
    for event in diagnostic_batches(raw, "first_session"):
        if event.get("trace") != trace or len(milestones) == len(MILESTONES):
            continue
        step, seconds = event.get("step"), event.get("seconds")
        if step != MILESTONES[len(milestones)] or type(seconds) is not int:
            continue
        if seconds < (milestones[-1]["seconds"] if milestones else 0):
            continue
        marker = {"step": step, "seconds": seconds}
        if step in ("paid", "bought", "placed"):
            dollars = event.get("dollars")
            if type(dollars) is not int or dollars < 0:
                continue
            marker["dollars"] = dollars
        if step == "placed":
            catalog_id = event.get("catalogId")
            if not isinstance(catalog_id, str) or not re.fullmatch(r"[a-z0-9-]{1,60}", catalog_id):
                continue
            marker["catalogId"] = catalog_id
        if step == "choice":
            choice = event.get("choice")
            if choice not in ("Painting", "Workshop", "Courier", "Repair", "Room"):
                continue
            marker["choice"] = choice
        milestones.append(marker)
    return milestones



def _first_session_work(raw: str, trace: str, milestones: list[dict], choice: str, step: str) -> dict | None:
    if len(milestones) != len(MILESTONES) or milestones[-1].get("choice") != choice:
        return None
    for event in diagnostic_batches(raw, "first_session"):
        seconds = event.get("seconds")
        if (event.get("trace") == trace and event.get("step") == step
                and type(seconds) is int and seconds >= milestones[-1]["seconds"]):
            return {"seconds": seconds}
    return None


def first_session_paint_work(raw: str, trace: str, milestones: list[dict]) -> dict | None:
    return _first_session_work(raw, trace, milestones, "Painting", "first_paint_work")


def first_session_workshop_fit(raw: str, trace: str, milestones: list[dict]) -> dict | None:
    return _first_session_work(raw, trace, milestones, "Workshop", "first_workshop_fit")


def observe_next_progress(raw: str, trace: str, report: dict) -> None:
    """Record only the first actual action; never infer it from navigation."""
    placed_at = next((entry["seconds"] for entry in report["milestones"] if entry["step"] == "placed"), None)
    if placed_at is None or report.get("firstAction") is not None:
        return
    navigation = ("Jobs", "RoomPlan", "Workshop", "Courier", "Repair")
    actions = {
        "first_paint_work": "Painting",
        "first_workshop_fit": "Workshop",
        "first_courier_pickup": "Courier",
        "first_door_diagnosis": "Repair",
    }
    for event in diagnostic_batches(raw, "first_session"):
        step, seconds = event.get("step"), event.get("seconds")
        if event.get("trace") != trace or type(seconds) is not int or seconds < placed_at or not isinstance(step, str):
            continue
        if step in actions:
            report["firstAction"] = {"kind": actions[step], "seconds": seconds, "step": step}
            return
        kind = event.get("choice")
        if kind not in navigation:
            continue
        first = report.get("firstNavigation")
        if step == "explore" and first is None:
            report["firstNavigation"] = {"kind": kind, "seconds": seconds}
        elif (step == "explore_switch" and first is not None and kind != first["kind"]
              and seconds >= first["seconds"] and report.get("navigationSwitch") is None):
            report["navigationSwitch"] = {"kind": kind, "seconds": seconds}


class FirstSessionQA(LocalQA):
    paint_work = False
    workshop_fit = False
    next_action = False

    def begin(self) -> None:
        self.verify_start()
        self.lua('assert(#game.Players:GetPlayers()==1,"Observation requires solo Play")', "Server")
        self.observing = True
        optional_observers = (
            (PAINT_WORK_OBSERVER if self.paint_work or self.next_action else "")
            + (WORKSHOP_FIT_OBSERVER if self.workshop_fit or self.next_action else "")
            + (DISTRICT_ACTION_OBSERVER if self.next_action else "")
        )
        self.lua('''local p=game.Players.LocalPlayer
local h=p.PlayerGui.NeighborhoodHUD
local char=p.Character
assert(char and char:FindFirstChild("HumanoidRootPart") and not h.ProfilePanel.Visible,
 "Wait until the player appears before attaching the observer")
assert(p:GetAttribute("OnboardingStep")=="INTRO","The participant has already started")
assert(''' + FIRST_SESSION + '''==nil,"A first-session observer is already running")
local trace=''' + json.dumps(self.token) + '''
local connections: { RBXScriptConnection }={}
''' + FIRST_SESSION + '''={trace=trace,connections=connections}
local start=os.clock()
local progress=0
local observeNext=''' + ("true" if self.next_action else "false") + '''
local function emit(step: string,dollars: number?,choice: string?,catalogId: string?)
 print(game.HttpService:JSONEncode({schema=1,event="first_session",trace=trace,
  step=step,seconds=math.floor(os.clock()-start+.5),dollars=dollars,choice=choice,catalogId=catalogId}))
end
table.insert(connections,game.ReplicatedStorage.HomeState.OnClientEvent:Connect(function(s)
 if not s.available then return end
 if progress==0 and s.onboarding=="NAVIGATE" then
  progress=1;emit("accepted")
 elseif progress==1 and s.onboarding=="BUY" then
  progress=2;emit("paid",s.dollars)
 elseif progress==2 and s.onboarding=="PLACE" then
  progress=3;emit("bought",s.dollars)
 elseif progress==3 and s.onboarding=="DONE" then
  for _,item in s.items do
   if item.placed then
    progress=4;emit("placed",s.dollars,nil,item.catalogId)
    break
   end
  end
 end
end))
''' + EXPLORATION_OBSERVER + optional_observers + '''emit("ready")
return "First-session observer attached"''')
        self.note("Наблюдение началось. Управление у участника.")

    def observe(self, report: dict, seconds: int) -> None:
        deadline = time.monotonic() + seconds
        while True:
            raw = self.client.tool("get_console_output", {"studio_id": self.studio_id})
            events = first_session_milestones(raw, self.token, report["milestones"])
            if len(events) > len(report["milestones"]):
                for index in range(len(report["milestones"]), len(events)):
                    self.note(f"{MILESTONE_LABELS[index]} · {events[index]['seconds']} сек")
                report["milestones"] = events
            complete = len(events) == len(MILESTONES)
            action = None
            if self.next_action:
                observe_next_progress(raw, self.token, report)
                action = report.get("firstAction")
            waiting_for_paint = self.paint_work and complete and events[-1]["choice"] == "Painting"
            if waiting_for_paint:
                evidence = first_session_paint_work(raw, self.token, events)
                if evidence:
                    report["paintingWork"] = evidence
                    self.note(f"Первый мазок подтверждён сервером · {evidence['seconds']} сек")
                    waiting_for_paint = False
            waiting_for_workshop = self.workshop_fit and complete and events[-1]["choice"] == "Workshop"
            if waiting_for_workshop:
                evidence = first_session_workshop_fit(raw, self.token, events)
                if evidence:
                    report["workshopFit"] = evidence
                    self.note(f"Первая ножка установлена · {evidence['seconds']} сек")
                    waiting_for_workshop = False
            if action is not None:
                self.note(f"Первое действие подтверждено: {action['kind']} · {action['seconds']} сек")
                report["status"] = "recorded" if complete else "partial"
                return
            if complete and not (self.next_action or waiting_for_paint or waiting_for_workshop):
                report["status"] = "recorded"
                return
            if time.monotonic() >= deadline or operate(self.client, "status", self.studio_id) == "Edit":
                report["status"] = "recorded" if complete else "partial"
                return
            time.sleep(2)

    def cleanup(self) -> None:
        if self.observing and operate(self.client, "status", self.studio_id) == "Play":
            self.lua('local q=' + FIRST_SESSION + ';if not q or q.trace~=' + json.dumps(self.token)
                     + ' then return end;for _,c in q.connections do c:Disconnect()end;' + FIRST_SESSION + '=nil')
        self.observing = False


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--studio-id", required=True)
    parser.add_argument("--observe", action="store_true", help="Record a human-controlled first session")
    parser.add_argument("--observe-paint-work", action="store_true",
                        help="After a voluntary Painting choice, wait for the first confirmed stroke")
    parser.add_argument("--observe-workshop-fit", action="store_true",
                        help="After a voluntary Workshop choice, wait for the first correct stool leg fit")
    parser.add_argument("--observe-next-action", action="store_true",
                        help="After placement, record navigation separately from the first confirmed work action")
    parser.add_argument("--seconds", type=int, default=1200, help="Observation time limit")
    args = parser.parse_args()
    if args.observe_paint_work and not args.observe:
        parser.error("--observe-paint-work requires --observe")
    if args.observe_workshop_fit and not args.observe:
        parser.error("--observe-workshop-fit requires --observe")
    if args.observe_next_action and not args.observe:
        parser.error("--observe-next-action requires --observe")
    if args.seconds <= 0:
        parser.error("--seconds must be positive")
    client, qa = None, None
    folder = ROOT / (".tools/first-session" if args.observe else ".tools/local-qa")
    folder.mkdir(parents=True, exist_ok=True)
    report = {"schema": 1, "status": "failed", "steps": [], "startedAt": datetime.now(timezone.utc).isoformat()}
    if args.observe:
        report.update(mode="observation", milestones=[])
        if args.observe_next_action:
            report.update(firstNavigation=None, navigationSwitch=None, firstAction=None)
        if args.observe_paint_work:
            report["paintingWork"] = None
        if args.observe_workshop_fit:
            report["workshopFit"] = None
    try:
        client = StudioRpc()
        qa = FirstSessionQA(client, args.studio_id) if args.observe else LocalQA(client, args.studio_id)
        if args.observe_paint_work:
            qa.paint_work = True
        if args.observe_workshop_fit:
            qa.workshop_fit = True
        if args.observe_next_action:
            qa.next_action = True
        report["steps"] = qa.steps
        qa.begin()
        if args.observe:
            qa.observe(report, args.seconds)
        else:
            report.update(qa.exercise())
    except KeyboardInterrupt:
        if not args.observe:
            raise
        report["status"] = "partial"
    except Exception as error:
        report["failure"] = type(error).__name__
        raise
    finally:
        try:
            if qa:
                qa.cleanup()
        except Exception:
            report["status"] = "failed"
            report["cleanup"] = "unconfirmed"
            raise
        finally:
            (folder / "latest.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
            if client:
                client.close()
    print(("Наблюдение записано" if args.observe else "PASS local P0") + " —", folder / "latest.json")


if __name__ == "__main__":
    main()

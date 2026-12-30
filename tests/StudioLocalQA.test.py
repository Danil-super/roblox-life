#!/usr/bin/env python3
"""Check that local acceptance refuses existing progress and false console evidence."""
import copy
from contextlib import redirect_stderr
from io import StringIO
import json
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import patch
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from studio_local_qa import validate_start, validate_events, diagnostic_batches, first_session_milestones
import studio_local_qa


class LocalQA(unittest.TestCase):
    def test_exact_placement_explicitly_selects_grid_through_ui(self):
        class FakeQA(studio_local_qa.LocalQA):
            def __init__(self, labels):self.labels,self.clicked=iter(labels),[]
            def value(self, expression):return next(self.labels)
            def click(self, path, expect=None):self.clicked.append(path)
        for labels in (["Free: 0.1 stud [G]", "Grid: 1 stud [G]"], ["Своб.", "Сетка"]):
            qa=FakeQA(labels);qa.select_grid()
            self.assertEqual(qa.clicked,["BuildToolbar.Mode"])
        for label in ("Grid: 1 stud [G]", "Сетка: 1 [G]"):
            qa=FakeQA([label]);qa.select_grid();self.assertEqual(qa.clicked,[])
        for labels in (["Loading"], ["Free", "Free"]):
            qa=FakeQA(labels)
            with self.assertRaisesRegex(RuntimeError,"Grid"):qa.select_grid()

    def test_only_fresh_preview_is_allowed(self):
        valid = dict(ready=True, preview=True, dollars=0, xp=0, step="INTRO", building=False)
        validate_start(valid)
        for key, value in dict(ready=False, preview=False, dollars=70, xp=50, step="DONE", building=True).items():
            with self.subTest(key=key):
                changed = valid | {key: value}
                with self.assertRaises(RuntimeError):validate_start(changed)
        with self.assertRaises(RuntimeError):validate_start({})
        for key in ("dollars", "xp"):
            with self.assertRaises(RuntimeError):validate_start(valid | {key: False})

    def batches(self):
        names = ["job_accepted", "job_completed", "furniture_purchased", "furniture_placed", "furniture_moved", "furniture_stored", "furniture_placed", "job_accepted", "job_abandoned"]
        result = []
        for revision, name in enumerate(names, 1):
            changes = [{"event": name}]
            if revision == 4:changes.append({"event": "onboarding_completed"})
            result.append(dict(schema=1, event="profile_change", trace="current", revision=revision, entry="confirmed", omitted=0, dollarsDelta=250 if revision==2 else -180 if revision==3 else 0, xpDelta=50 if revision==2 else 0, changes=changes))
        return result

    def test_wrapped_and_plain_output(self):
        batches = self.batches()
        raw = json.dumps({"messages": [{"message": "[Server] " + json.dumps(batch)} for batch in batches]})
        self.assertEqual(diagnostic_batches(raw), batches)
        self.assertEqual(validate_events(raw)["batches"], 9)
        self.assertEqual(validate_events("\n".join(json.dumps(batch) for batch in batches))["xpDelta"], 50)

    def test_older_context_does_not_count_as_current_actions(self):
        old = copy.deepcopy(self.batches())
        for batch in old:batch["trace"] = "old"
        current = self.batches()
        self.assertEqual(validate_events(json.dumps(old+current))["batches"], 9)
        with self.assertRaises(RuntimeError):validate_events(json.dumps(old+current[:2]))

    def test_wrong_or_duplicated_evidence_is_rejected(self):
        cases = [[], self.batches()[:-1], self.batches()+[self.batches()[-1]]]
        for key, value in dict(entry="pending", omitted=1, dollarsDelta=999, xpDelta=999).items():
            batches=self.batches();batches[-1][key]=value;cases.append(batches)
        for batches in cases:
            with self.subTest(batches=len(batches)):
                with self.assertRaises(RuntimeError):validate_events(json.dumps(batches))

    def test_failed_connection_writes_failed_report_instead_of_leaving_old_pass(self):
        with tempfile.TemporaryDirectory() as directory:
            root=Path(directory)
            output=root/".tools/local-qa/latest.json";output.parent.mkdir(parents=True)
            output.write_text('{"status":"passed"}')
            with patch.object(studio_local_qa,"ROOT",root), patch.object(sys,"argv",["qa","--studio-id","one"]), patch.object(studio_local_qa,"StudioRpc",side_effect=RuntimeError("private transport detail")):
                with self.assertRaises(RuntimeError):studio_local_qa.main()
            report=json.loads(output.read_text())
            self.assertEqual(report["status"],"failed")
            self.assertEqual(report["failure"],"RuntimeError")
            self.assertNotIn("private",output.read_text())
            self.assertIn("startedAt",report)

    def test_wrong_studio_and_existing_progress_send_no_input(self):
        class Fake:
            def __init__(self,studios):self.studios,self.calls=studios,[]
            def tool(self,name,args):
                self.calls.append(name)
                if name=="list_roblox_studios":return json.dumps({"studios":self.studios})
                if name=="execute_luau"and args["datamodel_type"]=="Server":return ""
                return json.dumps(dict(ready=True,preview=True,dollars=70,xp=50,step="DONE",building=False))
        for studios in ([],[{"id":"one","name":"OtherGame"}],[{"id":"one","name":"roblox-life.rbxlx"},{"id":"two","name":"roblox-life.rbxlx"}]):
            client=Fake(studios);qa=studio_local_qa.LocalQA(client,"one")
            with self.assertRaises(RuntimeError):qa.begin()
            self.assertEqual(client.calls,["list_roblox_studios"])
        client=Fake([{"id":"one","name":"roblox-life.rbxlx"}]);qa=studio_local_qa.LocalQA(client,"one")
        with self.assertRaises(RuntimeError):qa.begin()
        self.assertNotIn("user_mouse_input",client.calls)
        self.assertFalse(qa.observing)

    def test_passive_timing_accepts_only_ordered_evidence_from_the_current_session(self):
        events = [
            {"step": "ready", "seconds": 0, "trace": "older"},
            {"step": "paid", "seconds": 8, "dollars": 250},
            {"step": "ready", "seconds": 0, "userId": 10},
            {"step": "accepted", "seconds": 4},
            {"step": "accepted", "seconds": 4},
            {"step": "paid", "seconds": 1, "dollars": 250},
            {"step": "paid", "seconds": 50, "dollars": 250},
            {"step": "bought", "seconds": 70, "dollars": True},
            {"step": "bought", "seconds": 71, "dollars": 70},
            {"step": "placed", "seconds": 80, "dollars": 70, "catalogId": "floor-plant-v1"},
            {"step": "choice", "seconds": 85, "choice": "Room_678"},
            {"step": "choice", "seconds": 86, "choice": "Workshop"},
        ]
        raw = json.dumps({"messages": [
            {"message": "[Client] " + json.dumps({"event": "first_session", "schema": 1, "trace": "mine"} | event)}
            for event in events
        ]})
        report = first_session_milestones(raw, "mine")
        self.assertEqual([entry["step"] for entry in report], list(studio_local_qa.MILESTONES))
        self.assertEqual(report[-1], {"step": "choice", "seconds": 86, "choice": "Workshop"})
        self.assertEqual(report[2], {"step": "paid", "seconds": 50, "dollars": 250})
        self.assertEqual(report[3]["seconds"], 71)
        self.assertEqual(report[4]["catalogId"], "floor-plant-v1")
        self.assertNotIn("userId", report[0])

    def test_passive_timing_retains_confirmed_steps_when_the_console_rotates(self):
        first = [{"step": "ready", "seconds": 0}, {"step": "accepted", "seconds": 3}]
        later = json.dumps({"event": "first_session", "schema": 1, "trace": "mine",
                            "step": "paid", "seconds": 20, "dollars": 250})
        self.assertEqual(first_session_milestones(later, "mine", first),
                         first + [{"step": "paid", "seconds": 20, "dollars": 250}])

    def test_passive_run_keeps_partial_report_when_play_stops(self):
        class Fake:
            def tool(self, name, args):
                if name != "get_console_output":
                    raise AssertionError(name)
                return json.dumps({"event": "first_session", "schema": 1, "trace": "mine",
                                   "step": "ready", "seconds": 0})

        qa = studio_local_qa.FirstSessionQA(Fake(), "one")
        qa.token = "mine"
        report = {"milestones": []}
        with patch.object(studio_local_qa, "operate", return_value="Edit"):
            qa.observe(report, 20)
        self.assertEqual(report["status"], "partial")
        self.assertEqual(report["milestones"], [{"step": "ready", "seconds": 0}])

    def test_paint_observer_requires_one_confirmed_new_stroke(self):
        harness = r"""
local connections = {}
local chosen = "Painting"
local observeNext = false
local progress = 4
local callback
local fired = {}
local function emit(kind)
    table.insert(fired, kind)
end
local game = {ReplicatedStorage={JobState={OnClientEvent={Connect=function(_, f)
    callback = f
    return {}
end}}}}
""" + studio_local_qa.PAINT_WORK_OBSERVER + r"""
local defaults = {available=true,jobId="one",workId="first",contractId="paint-mint-v1",
    surfaceIndex=1,checkpointSaved=false,touchingUp=false,count=0,sequence=0}
local function send(phase, changes)
    local s=table.clone(defaults)
    s.phase=phase
    for k,v in changes or {} do s[k]=v end
    callback(s)
end
send("Inspect")
send("Painting")
send("Painting",{count=1,sequence=1})
progress=5
chosen="Workshop"
send("Inspect")
send("Painting")
send("Painting",{count=1,sequence=1})
chosen="Painting"
send("Painting",{count=1,sequence=1})
send("Inspect",{contractId="paint-nook-v1"})
send("Painting")
send("Painting",{count=1,sequence=1})
send("Inspect")
send("Painting",{count=1,sequence=1})
send("Painting")
send("Offer")
send("Painting",{count=1,sequence=1})
send("Inspect")
send("Painting",{sequence=1})
send("Painting",{count=1,sequence=1})
send("Painting",{count=1,sequence=2,error="TooFar"})
send("Painting",{count=1,sequence=2,checkpointSaved=true})
send("Painting",{count=1,sequence=2,touchingUp=true})
send("Painting",{count=1,sequence=2,available=false})
send("Painting",{count=1,sequence=2,jobId="two"})
send("Painting",{count=1,sequence=2,workId="old"})
send("Painting",{count=1,sequence=2,surfaceIndex=2})
send("Painting",{count=1.5,sequence=2})
send("Painting",{count="1",sequence=2})
assert(#fired==0,"A choice, stale snapshot, cancellation or rejected stroke was counted")
send("Painting",{count=1,sequence=2})
send("Painting",{count=2,sequence=3})
assert(#fired==1 and fired[1]=="first_paint_work","Expected one confirmed event")
assert(#connections==1,"Observer must clean up through the existing connection list")
"""
        binary = ROOT / ".tools/bin/luau"
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "paint-observer.luau"
            path.write_text(harness)
            subprocess.run([str(binary) if binary.is_file() else "luau", str(path)], check=True)

    def test_optional_paint_evidence_is_scoped_and_sanitized(self):
        entries = [{"step": name, "seconds": i} for i, name in enumerate(studio_local_qa.MILESTONES)]
        entries[-1]["choice"] = "Painting"
        valid = dict(event="first_session", schema=1, trace="mine", step="first_paint_work",
                     seconds=10, jobId="private", userId=23)
        output = json.dumps([valid | {"trace": "old"}, valid | {"seconds": 2},
                             valid | {"seconds": True}, valid, valid | {"seconds": 12}])
        evidence = studio_local_qa.first_session_paint_work(output, "mine", entries)
        self.assertEqual(evidence, {"seconds": 10})
        self.assertIsNone(studio_local_qa.first_session_paint_work(output, "mine", entries[:-1]))
        entries[-1]["choice"] = "Repair"
        self.assertIsNone(studio_local_qa.first_session_paint_work(output, "mine", entries))

    def test_paint_mode_waits_past_choice_and_preserves_a_complete_onboarding(self):
        entries = [{"step": name, "seconds": i} for i, name in enumerate(studio_local_qa.MILESTONES)]
        entries[-1]["choice"] = "Painting"

        class Fake:
            def __init__(self, outputs):
                self.outputs = iter(outputs)
            def tool(self, name, args):
                if name != "get_console_output":
                    raise AssertionError(name)
                return next(self.outputs)

        event = json.dumps(dict(event="first_session", schema=1, trace="mine",
                                step="first_paint_work", seconds=110))
        for outputs, states, expected in ((["", event], ["Play"], {"seconds": 110}),
                                          ([""], ["Edit"], None)):
            qa = studio_local_qa.FirstSessionQA(Fake(outputs), "one")
            qa.token, qa.paint_work = "mine", True
            report = {"milestones": entries, "paintingWork": None}
            with patch.object(studio_local_qa, "operate", side_effect=states), patch.object(studio_local_qa.time, "sleep"):
                qa.observe(report, 20)
            self.assertEqual(report["status"], "recorded")
            self.assertEqual(report["paintingWork"], expected)
            self.assertEqual(len(report["milestones"]), 6)

    def test_workshop_requires_first_fit_on_the_same_owned_fresh_stool_bench(self):
        harness = r"""
local connections = {}
local chosen = "Workshop"
local observeNext = false
local progress = 4
local callback
local emitted = {}
local function emit(kind)
    table.insert(emitted, kind)
end
local status, onboarding = "Ready", "DONE"
local p = {UserId=-1,GetAttribute=function(_, key)
    if key=="ProfileStatus" then return status end
    assert(key=="OnboardingStep")
    return onboarding
end}
local function model(attrs)
    return {
        IsA=function(_, kind)return kind=="Model" end,
        GetAttribute=function(_, key)return attrs[key] end,
        FindFirstChild=function(self, name)return self[name] end,
    }
end
local original = {Kit="stool", Step=0}
local homeAttrs = {OwnerUserId=-1}
local home = model(homeAttrs)
local homes = {["Home_-1"]=home,FindFirstChild=function(self, name)return self[name] end}
home.StoolBench = model(original)
local workspace = {FindFirstChild=function(_, name)
    assert(name=="Homes")
    return homes
end}
local game = {GetService=function(_, name)
    assert(name=="RunService")
    return {Heartbeat={Connect=function(_, f)callback=f;return {} end}}
end}
""" + studio_local_qa.WORKSHOP_FIT_OBSERVER + r"""
local function stages(attrs, start, finish)
    for step=start,finish do attrs.Step=step;callback() end
end
stages(original,0,5) -- no voluntary choice yet
progress=5
chosen="Courier"
stages(original,0,5)
chosen="Workshop"
stages(original,4,5) -- resumed mid-order, no offer baseline
homeAttrs.OwnerUserId=10
stages(original,0,5)
homeAttrs.OwnerUserId=-1
original.Kit="shelf"
stages(original,0,5)
original.Kit="stool"
stages(original,0,4)
local replacement={Kit="stool",Step=5}
home.StoolBench=model(replacement)
callback() -- not the bench where the leg was selected
status="Error"
stages(replacement,0,5)
status="Ready"
onboarding="PLACE"
stages(replacement,0,5)
onboarding="DONE"
stages(replacement,0,2)
stages(replacement,4,5) -- missed stage, not reliable evidence
stages(replacement,0,4)
stages(replacement,6,6) -- powered press advances by two, not the measured leg fit
assert(#emitted==0,"A choice, stale bench, foreign owner, wrong kit or skipped action was counted")
stages(replacement,0,4)
callback() -- repeated 4 (pick up), not a fit
assert(#emitted==0,"Picking a leg was counted as a fit")
stages(replacement,5,5)
stages(replacement,0,8)
assert(#emitted==1 and emitted[1]=="first_workshop_fit","Expected exactly one confirmed first leg fit")
assert(#connections==1,"Observer must clean up through the existing connection list")
"""
        binary = ROOT / ".tools/bin/luau"
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "workshop-observer.luau"
            path.write_text(harness)
            subprocess.run([str(binary) if binary.is_file() else "luau", str(path)], check=True)

    def test_optional_workshop_evidence_is_scoped_and_sanitized(self):
        entries = [{"step": name, "seconds": i} for i, name in enumerate(studio_local_qa.MILESTONES)]
        entries[-1]["choice"] = "Workshop"
        valid = dict(event="first_session", schema=1, trace="mine", step="first_workshop_fit",
                     seconds=13, benchName="private", userId=-1)
        output = json.dumps([valid | {"trace": "old"}, valid | {"seconds": 2},
                             valid | {"seconds": True}, valid | {"step": "first_paint_work"},
                             valid, valid | {"seconds": 17}])
        evidence = studio_local_qa.first_session_workshop_fit(output, "mine", entries)
        self.assertEqual(evidence, {"seconds": 13})
        self.assertIsNone(studio_local_qa.first_session_workshop_fit(output, "mine", entries[:-1]))
        entries[-1]["choice"] = "Painting"
        self.assertIsNone(studio_local_qa.first_session_workshop_fit(output, "mine", entries))

    def test_workshop_mode_waits_only_for_workshop_after_choice(self):
        class Fake:
            def __init__(self, outputs):
                self.outputs = iter(outputs)
            def tool(self, name, args):
                if name != "get_console_output":
                    raise AssertionError(name)
                return next(self.outputs)

        event = json.dumps(dict(event="first_session", schema=1, trace="mine",
                                step="first_workshop_fit", seconds=113))
        cases = (("Workshop", ["", event], ["Play"], {"seconds": 113}),
                 ("Workshop", [""], ["Edit"], None),
                 ("Courier", [event], [], None))
        for choice, outputs, states, expected in cases:
            entries = [{"step": name, "seconds": i} for i, name in enumerate(studio_local_qa.MILESTONES)]
            entries[-1]["choice"] = choice
            qa = studio_local_qa.FirstSessionQA(Fake(outputs), "one")
            qa.token, qa.paint_work, qa.workshop_fit = "mine", True, True
            report = {"milestones": entries, "paintingWork": None, "workshopFit": None}
            with patch.object(studio_local_qa, "operate", side_effect=states), patch.object(studio_local_qa.time, "sleep"):
                qa.observe(report, 20)
            self.assertEqual(report["status"], "recorded")
            self.assertEqual(report["workshopFit"], expected)
            self.assertIsNone(report["paintingWork"])
            self.assertEqual(report["milestones"], entries)

    def test_workshop_flag_requires_passive_observation(self):
        args = ["qa", "--studio-id", "one", "--observe-workshop-fit"]
        error = StringIO()
        with (patch.object(sys, "argv", args),
              patch.object(studio_local_qa, "StudioRpc") as connection,
              redirect_stderr(error)):
            with self.assertRaises(SystemExit) as result:
                studio_local_qa.main()
        self.assertEqual(result.exception.code, 2)
        self.assertIn("--observe-workshop-fit requires --observe", error.getvalue())
        connection.assert_not_called()


    def test_next_action_cli_follows_courier_after_jobs_without_confusing_route_and_work(self):
        harness = r"""
local connections, updates, heartbeat = {}, {}, {}
local observeNext, progress, seconds = true, 3, 10
local function emit(step, _, kind)
    local choice = if kind then ',"choice":"' .. kind .. '"' else ""
    print('{"schema":1,"event":"first_session","trace":"mine","step":"' .. step
        .. '","seconds":' .. seconds .. choice .. "}")
end
local function signal(key)
    return {Connect=function(_, f) updates[key]=f; return {} end}
end
local function instance(kind, values)
    return {
        IsA=function(_, expected) return kind==expected end,
        FindFirstChild=function(self, name) return self[name] end,
        GetAttribute=function(_, key) return values[key] end,
    }
end
local owner = {OwnerUserId=-1}
local room = instance("Model", owner)
local parcel = {Phase="Offer"}
room.Courier = instance("Folder", parcel)
local lock = {Phase="Offer"}
room.RepairDoor = instance("Model", lock)
local player = {ProfileStatus="Ready",OnboardingStep="DONE"}
local p = instance("Player", player)
p.UserId = -1
local workspace = {FindFirstChild=function(_, name)
    assert(name=="Homes")
    return {FindFirstChild=function(_, key)
        assert(key=="Home_-1")
        return room
    end}
end}
local game = {GetService=function(_, name)
    assert(name=="RunService")
    return {Heartbeat={Connect=function(_, f)
        table.insert(heartbeat, f)
        return {}
    end}}
end}
local liveTravel = ""
local h = {GetAttribute=function() return liveTravel end,
    FindFirstChild=function(self,name) return self[name] end,
    GetAttributeChangedSignal=function(_,key) return signal(key) end}
for _, name in {"JobsPanel","RoomPlanPanel"} do
    local panel = instance("GuiObject", {})
    panel.GetPropertyChangedSignal=function() return signal(name) end
    h[name]=panel
end
local function tick()
    for _, callback in heartbeat do callback() end
end
""" + studio_local_qa.EXPLORATION_OBSERVER + studio_local_qa.DISTRICT_ACTION_OBSERVER + r"""
h.JobsPanel.Visible=true
updates.JobsPanel() -- Too early, unrelated to the first furniture installation.
progress=4
seconds=20;updates.JobsPanel()
seconds=22;updates.JobsPanel() -- Same menu is not a switch.
seconds=30;liveTravel="Courier:true:POST";updates.TravelState()
parcel.Phase="Pickup";tick() -- Acceptance is not pickup.
lock.Phase="Inspect";tick()
lock.Phase="Diagnose";tick() -- Inspection is not the correct diagnosis.
local old=room.Courier
room.Courier=instance("Folder",{Phase="Carry"})
tick() -- A late model at a progressed phase is not the observed job transition.
room.Courier=old
parcel.Phase="Pickup";tick()
owner.OwnerUserId=7;parcel.Phase="Carry";tick()
owner.OwnerUserId=-1;parcel.Phase="Pickup";tick()
seconds=42;parcel.Phase="Carry";tick();tick()
"""
        binary = ROOT / ".tools/bin/luau"
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            path = root / "next-action.luau"
            path.write_text(harness)
            emitted = subprocess.run([str(binary) if binary.is_file() else "luau", str(path)],
                                     check=True, capture_output=True, text=True)
            events = [json.loads(line) for line in emitted.stdout.splitlines()]
            self.assertEqual([event["step"] for event in events],
                             ["explore", "choice", "explore_switch", "first_courier_pickup"])
            baseline = [{"schema": 1, "event": "first_session", "trace": "mine",
                         "step": step, "seconds": seconds} | fields for step, seconds, fields in (
                ("ready", 0, {}), ("accepted", 2, {}), ("paid", 6, {"dollars": 250}),
                ("bought", 12, {"dollars": 70}),
                ("placed", 18, {"dollars": 70, "catalogId": "floor-plant-v1"}),
            )]

            class Fake:
                output = iter((baseline + events[:2], events[2:3], events[3:]))

                def tool(self, name, args):
                    if name != "get_console_output":
                        raise AssertionError(name)
                    return json.dumps(next(self.output))

                def close(self):
                    pass

            args = ["qa", "--studio-id", "one", "--observe", "--observe-next-action", "--seconds", "60"]
            with (patch.object(sys, "argv", args), patch.object(studio_local_qa, "ROOT", root),
                  patch.object(studio_local_qa, "StudioRpc", return_value=Fake()),
                  patch.object(studio_local_qa, "operate", return_value="Play"),
                  patch.object(studio_local_qa.FirstSessionQA, "begin"),
                  patch.object(studio_local_qa.time, "sleep"),
                  patch.object(studio_local_qa.uuid, "uuid4") as uuid):
                uuid.return_value.hex = "mine"
                studio_local_qa.main()
            report = json.loads((root / ".tools/first-session/latest.json").read_text())
            self.assertEqual(report["schema"], 1)
            self.assertEqual(report["status"], "recorded")
            self.assertEqual(report["milestones"][-1]["choice"], "Painting")  # Legacy navigation label only.
            self.assertEqual(report["firstNavigation"], {"kind": "Jobs", "seconds": 20})
            self.assertEqual(report["navigationSwitch"], {"kind": "Courier", "seconds": 30})
            self.assertEqual(report["firstAction"], {"kind": "Courier", "seconds": 42, "step": "first_courier_pickup"})

    def test_next_action_discards_routes_old_runs_and_invalid_evidence(self):
        entries = [{"step": name, "seconds": i} for i, name in enumerate(studio_local_qa.MILESTONES)]
        entries[-1]["choice"] = "Workshop"
        report = {"milestones": entries}
        event = {"schema": 1, "event": "first_session", "trace": "mine", "seconds": 9,
                 "step": "first_door_diagnosis", "jobId": "private"}
        raw = json.dumps([event | {"step": "choice", "choice": "Repair"},
                          event | {"trace": "older"}, event | {"seconds": 1},
                          event | {"seconds": True}, event | {"step": {}}])
        studio_local_qa.observe_next_progress(raw, "mine", report)
        self.assertIsNone(report.get("firstAction"))
        studio_local_qa.observe_next_progress(json.dumps(event), "mine", report)
        self.assertEqual(report["firstAction"], {"kind": "Repair", "seconds": 9, "step": "first_door_diagnosis"})
        studio_local_qa.observe_next_progress(json.dumps(event | {"seconds": 10, "step": "first_paint_work"}),
                                              "mine", report)
        self.assertEqual(report["firstAction"]["kind"], "Repair")

    def test_next_action_flag_requires_passive_observation(self):
        args = ["qa", "--studio-id", "one", "--observe-next-action"]
        with (patch.object(sys, "argv", args), patch.object(studio_local_qa, "StudioRpc") as connection,
              redirect_stderr(StringIO()) as error):
            with self.assertRaises(SystemExit) as result:
                studio_local_qa.main()
        self.assertEqual(result.exception.code, 2)
        self.assertIn("--observe-next-action requires --observe", error.getvalue())
        connection.assert_not_called()

    def test_ctrl_c_keeps_the_observation_separate_from_automation(self):
        class FakeObserver:
            steps = []

            def __init__(self, _client, _studio):
                pass

            def begin(self):
                pass

            def observe(self, report, seconds):
                if seconds != 30:
                    raise AssertionError(seconds)
                report["milestones"] = [{"step": "ready", "seconds": 0}]
                raise KeyboardInterrupt

            def cleanup(self):
                pass

        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            automation = root / ".tools/local-qa/latest.json"
            automation.parent.mkdir(parents=True)
            automation.write_text('{"status":"passed"}')
            args = ["qa", "--studio-id", "one", "--observe", "--seconds", "30"]
            with (patch.object(studio_local_qa, "ROOT", root),
                  patch.object(sys, "argv", args),
                  patch.object(studio_local_qa, "StudioRpc"),
                  patch.object(studio_local_qa, "FirstSessionQA", FakeObserver)):
                studio_local_qa.main()
            report = json.loads((root / ".tools/first-session/latest.json").read_text())
            self.assertEqual(report["status"], "partial")
            self.assertEqual(report["mode"], "observation")
            self.assertEqual(report["milestones"], [{"step": "ready", "seconds": 0}])
            self.assertEqual(json.loads(automation.read_text()), {"status": "passed"})


if __name__ == "__main__":unittest.main()

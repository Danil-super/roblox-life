#!/usr/bin/env python3
"""Check that local acceptance refuses existing progress and false console evidence."""
import copy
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

#!/usr/bin/env python3
"""Exercise the actual phone map status branch with confirmed goal snapshots."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "src/client/MapController.luau").read_text()
start = source.rindex("\n\t\tlocal current = root")
end = source.index("\n\tend\n\tlocal function resize()", start)
draw_status = source[start:end]
header = r'''
local Strings=require("../src/shared/Strings")
local language="en"
local profile="Ready"
local Players={LocalPlayer={GetAttribute=function(_, key)assert(key=="ProfileStatus");return profile end}}
local function t(key)return Strings.text(language,key)end
local function readGoal(s, remaining)
 local hint={}
 local root={Position={}}
 local d=if s then s.destination else nil
'''
checks = r'''
 return hint.Text
end
for _,locale in {"en","ru"} do
 language=locale
 for _,case in {{"Workshop","kitSelectPart"},{"Courier","courierPickup"},{"Repair","doorInspect"}} do
  local goal={kind=case[1],actionKey=case[2],near=true,available=true,destination={4,0,9}}
  assert(readGoal(goal)==t(case[2]),"Arrival must name the actual confirmed action")
  goal.near=false
  assert(readGoal(goal,22)==string.format(t("routeDistance"),22),"Approach must still show distance")
  goal.near=true
  goal.available=false
  assert(readGoal(goal)==t("mapUnavailable"),"Stale work hint was shown during a profile update")
  goal.available=true
  profile="Error"
  assert(readGoal(goal)==t("mapUnavailable"),"Work hint was shown for an unconfirmed profile")
  profile="Ready"
  goal.actionKey="missingMapStepForTest"
  assert(readGoal(goal)==t("arrived"),"An unknown action key leaked to players")
 end
 assert(readGoal({kind="Home",available=true,near=true,destination={4,0,9}})==t("arrived"))
 assert(readGoal(nil)==t("mapNoJob"))
end
'''
with tempfile.NamedTemporaryFile("w", suffix=".luau", dir=ROOT / ".tools") as script:
    script.write(header + draw_status + checks)
    script.flush()
    subprocess.run([str(ROOT / ".tools/bin/luau"), script.name], cwd=ROOT, check=True)
print("PASS MapArrivalUI: EN/RU actionable arrival, distance, fallback, and profile guard")

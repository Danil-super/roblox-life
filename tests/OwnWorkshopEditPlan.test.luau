--!strict
local Edit = require("../src/server/Domain/OwnWorkshopEditPlan")
local Plan = require("../src/server/Domain/OwnWorkshopDecorPlan")
local Profile = require("../src/server/Domain/Profile")
local Codec = require("../src/server/Domain/OwnWorkshopCodec")
local Furniture = require("../src/server/Domain/Furniture")
local F = require("./fixtures/OwnWorkshopDecorFixture")
type Packet = { [string]: any }
local function open(
	p: Profile.Profile,
	nonce: string?,
	layout: "Assembly" | "Supplies"?
): Edit.State
	return assert(
		Edit.open(
			p.userId,
			nonce or "editor-a",
			F.history,
			F.templateId,
			1,
			layout or "Assembly",
			p
		),
		"Synthetic editor did not open"
	)
end
local function packet(
	s: Edit.State,
	action: string,
	id: string,
	request: string?,
	pose: Packet?
): Packet
	return {
		action = action,
		editorId = s.context.editorId,
		itemId = id,
		profileRevision = s.observed.profile.revision,
		workshopRevision = s.observed.workshop.revision,
		requestId = request,
		pose = pose,
		sequence = if action == "probe" then 1 else nil,
	}
end
local function pose(x: number, z: number, rotationY: number, mode: string?): Packet
	return { x = x, z = z, rotationY = rotationY, mode = mode or "Free" }
end
local function run(
	s: Edit.State,
	q: Packet,
	p: unknown,
	kind: string,
	why: string?
): (Edit.State, Edit.Result)
	local next, result = Edit.evaluate(s, s.context, s.context.owner, q, p)
	assert(
		result.kind == kind,
		"Expected " .. kind .. ", got " .. result.kind .. " (" .. tostring(result.reason) .. ")"
	)
	if why then
		assert(result.reason == why, "Wrong reason: " .. tostring(result.reason))
	end
	assert(table.isfrozen(next) and table.isfrozen(result), "Reducer returned mutable state/result")
	return next, result
end
local function prediction(r: Edit.Result): Plan.Snapshot
	return assert(r.proposal, "Changed command must expose immutable synthetic proposal only")
end
local function copy(p: Profile.Profile): Profile.Profile
	return Profile.copy(p, F.history)
end
local function exactDiff(
	before: Profile.Profile,
	r: Edit.Result,
	id: string,
	target: Codec.Placement?
): Profile.Profile
	local expected = copy(before)
	expected.revision += 1
	F.workshop(expected).revision += 1
	F.workshop(expected).placements[id] = target
	local after = prediction(r).profile
	assert(
		Plan.equal(expected, after),
		"Predicted profile altered unrelated fields or wrong revision/ID"
	)
	assert(
		table.isfrozen(after) and table.isfrozen(prediction(r).workshop.placements),
		"Prediction unsealed"
	)
	return copy(after) -- Explicit fixture-only simulated terminal confirmed snapshot.
end
local p = F.make()
F.place(p, "old", "floor-plant-coral-v1", 8.125, 7.5, -26.125)
F.item(p, "new", "side-table-v1")
F.housing(p, "home")
-- Aged acquisition receipt and ordinary fields survive editing exactly.
p.wallet.dollars = 27
p.progression.xp = 11
p.progression.reputation = 1
p.recentOperations[1] = {
	operationId = "purchase:new",
	kind = "Purchase",
	subjectId = "side-table-v1",
	dollarsDelta = -13,
	xpDelta = 0,
	itemInstanceId = "new",
	at = 19,
}
local baseline = copy(p)
local initial = open(p)
assert(
	not table.isfrozen(p) and not table.isfrozen(p.inventory) and initial.observed.profile ~= p,
	"Editor altered/froze source profile"
)
local s = initial
-- Untouched numeric pose wins in either mode, even off-step/negative historical angle.
for _, mode in { "Grid", "Free" } do
	local q = packet(s, "place", "old", "noop-" .. mode, pose(8.125, 7.5, -26.125, mode))
	local r: Edit.Result
	s, r = run(s, q, p, "CurrentState")
	assert(
		r.pose
			and r.pose.x == 8.125
			and r.pose.rotationY == -26.125
			and r.location == "Workshop"
			and r.proposal == nil,
		"Untouched historical pose snapped or claimed save"
	)
	assert(
		s.observed.profile.revision == 10 and s.observed.workshop.revision == 3 and not s.pending,
		"No-op changed confirmed state/pending"
	)
	local repeated = s
	s, r = run(s, q, p, "CurrentState")
	assert(s == repeated, "Exact repeated no-op allocated new state")
end
local conflict = packet(s, "place", "old", "noop-Grid", pose(8.125, 7.5, -26.125, "Free"))
s = run(s, conflict, p, "OperationConflict")
local probe = packet(s, "probe", "new", nil, pose(8.44, 3.46, -23))
local oldState = s
local probeResult: Edit.Result
s, probeResult = run(s, probe, p, "ProbeAllowed")
local snapped = assert(Furniture.pose(probe.pose), "Existing pure snap refused fixture")
assert(
	s == oldState
		and probeResult.proposal == nil
		and probeResult.sequence == 1
		and probeResult.pose
		and probeResult.pose.x == snapped.x
		and probeResult.pose.z == snapped.z
		and probeResult.pose.rotationY == snapped.rotationY,
	"Probe changed memo/confirmed revision or disagreed with existing snap"
)
local q = packet(s, "place", "new", "place-new", pose(8.44, 3.46, -23))
local preceding = s
local result: Edit.Result
s, result = run(s, q, p, "Proposed")
local target = assert(result.pose, "Place target missing")
assert(
	target.x == snapped.x
		and target.z == snapped.z
		and target.rotationY == snapped.rotationY
		and target.y == 0
		and target.workshopTemplateVersion == 1,
	"Wrong canonical pose"
)
local applied = exactDiff(p, result, "new", target)
assert(
	Plan.equal(p, baseline)
		and s.observed.profile.revision == 10
		and s.observed.workshop.revision == 3
		and s.pending
		and s.pending.id == "place-new",
	"Prediction became confirmed or mutated source"
)
assert(
	table.isfrozen(s.records)
		and table.isfrozen(s.records["place-new"].request)
		and table.isfrozen(s.pending),
	"Mutable replay identity"
)
local same = s
s, result = run(s, q, p, "ReplayPending")
assert(s == same and result.proposal == nil, "Exact pending retry returned a second proposal")
local changed = table.clone(q)
changed.pose = pose(8.45, 3.46, -23) -- same snap, different raw identity
s = run(s, changed, p, "OperationConflict")
for _, change in
	{
		{ action = "store", pose = false },
		{ itemId = "old" },
		{ profileRevision = 11 },
		{
			workshopRevision = 4,
		},
	}
do
	local bad = table.clone(q)
	for key, value in change do
		bad[key] = value
	end
	if bad.action == "store" then
		bad.pose = nil
	end
	s = run(s, bad, p, "OperationConflict")
end
local newRequest = table.clone(q)
newRequest.requestId = "different"
s = run(s, newRequest, p, "Busy")
s = run(s, probe, p, "Busy")
-- Pure old-state recomputation is possible and deliberately not write authority.
local branch, branchResult = run(preceding, q, p, "Proposed")
assert(
	branch ~= s and Plan.equal(prediction(branchResult).profile, applied) and s.pending,
	"Old immutable lineage calculation changed trusted latest state"
)
-- Only an explicitly trusted fixture confirmation advances the actual observed state.
s, result = run(s, q, applied, "CurrentState")
assert(
	s.pending
		and s.observed.profile.revision == 11
		and s.observed.workshop.revision == 4
		and result.proposal == nil,
	"Current-state observation unlocked pending"
)
s = run(s, packet(s, "store", "new", "different-after-ack", nil), applied, "Busy")
local old = table.clone(q)
old.editorId = "foreign-editor"
s = run(s, old, applied, "Stale")
-- Host has externally modeled terminal settlement and opens a different epoch.
local moveEpoch = open(applied, "editor-b")
moveEpoch = run(moveEpoch, q, applied, "Stale")
local move = packet(moveEpoch, "place", "new", "move-one", pose(11.25, 3.4, 43, "Grid"))
moveEpoch, result = run(moveEpoch, move, applied, "Proposed")
local movedTarget = assert(result.pose, "Move pose missing")
assert(
	movedTarget.x == 11 and movedTarget.z == 3 and movedTarget.rotationY == 0,
	"Grid move did not reuse 1-stud/90deg snapping"
)
local moved = exactDiff(applied, result, "new", movedTarget)
assert(
	moved.inventory.new.catalogItemId == "side-table-v1"
		and F.workshop(moved).placements.old.x == 8.125,
	"Move duplicated identity or changed historical peer"
)
moveEpoch = run(moveEpoch, move, moved, "CurrentState")
assert(moveEpoch.pending, "Move state proof released epoch")
-- Same stable ID withdrawn to global storage, not destroyed or pushed to housing.
local storeEpoch = open(moved, "editor-c")
local withdraw = packet(storeEpoch, "store", "new", "store-one", nil)
storeEpoch, result = run(storeEpoch, withdraw, moved, "Proposed")
local stored = exactDiff(moved, result, "new", nil)
assert(
	stored.inventory.new ~= nil
		and not F.workshop(stored).placements.new
		and not stored.housing.placements.new,
	"Withdrawal deleted or transferred item"
)
storeEpoch, result = run(storeEpoch, withdraw, stored, "CurrentState")
assert(
	result.location == "Storage" and result.pose == nil and storeEpoch.pending,
	"Stored proof not exact or unlocked pending"
)
local later = copy(stored)
later.revision += 1
later.housing.placements.new = { x = 6, y = 0, z = 6, rotationY = 0, roomTemplateVersion = 1 }
storeEpoch, result = run(storeEpoch, withdraw, later, "Superseded")
assert(
	result.location == nil and storeEpoch.pending,
	"Home-held item falsely confirmed as stored or unlocked"
)
local archiveLater = copy(later)
archiveLater.revision += 1
archiveLater.housing.placements.new = nil
archiveLater.housing.wallFinish, archiveLater.housing.floorFinish = "wallLinen", "floorOak"
archiveLater.housing.lease = {
	remaining = 0,
	archive = {
		wallFinish = "wallLinen",
		floorFinish = "floorOak",
		placements = { new = { x = 6, y = 0, z = 6, rotationY = 0, roomTemplateVersion = 1 } },
	},
}
storeEpoch, result = run(storeEpoch, withdraw, archiveLater, "Superseded")
assert(storeEpoch.pending and result.location == nil, "Archived item falsely stored")
print(
	"PASS OwnWorkshopEditPlan: exact snap, historical no-op, same item install/move/withdraw, immutable prediction and conservative replay lineage"
)
-- Exact no-op store only when global storage and exact current model history known.
local st = open(stored, "editor-d")
st, result = run(st, packet(st, "store", "new", "already-stored", nil), stored, "CurrentState")
assert(
	not st.pending and result.location == "Storage" and result.proposal == nil,
	"Already stored produced a write"
)
local active = open(later, "editor-e")
active =
	run(active, packet(active, "store", "new", "wrong-home", nil), later, "Rejected", "InHousing")
local badPlace = packet(active, "place", "new", "wrong-home-place", pose(8, 3.5, 0))
active = run(active, badPlace, later, "Rejected", "InHousing")
local archived = open(archiveLater, "editor-f")
archived = run(
	archived,
	packet(archived, "store", "new", "wrong-archive", nil),
	archiveLater,
	"Rejected",
	"InHousing"
)
archived = run(
	archived,
	packet(archived, "place", "new", "wrong-archive-place", pose(8, 3.5, 0)),
	archiveLater,
	"Rejected",
	"InHousing"
)
local both = copy(archiveLater)
both.housing.placements.new = { x = 6, y = 0, z = 6, rotationY = 0, roomTemplateVersion = 1 }
local bothState = open(both, "editor-g")
bothState = run(
	bothState,
	packet(bothState, "store", "new", "wrong-both", nil),
	both,
	"Rejected",
	"InHousing"
)
local empty = F.make()
F.item(empty, "unknown", "retired-fixture")
F.item(empty, "seat", "reading-chair-v1")
F.item(empty, "ok", "floor-plant-v1")
local e = open(empty)
for _, id in { "unknown", "seat", "absent" } do
	e = run(
		e,
		packet(e, "store", id, "store-" .. id, nil),
		empty,
		"Rejected",
		if id == "absent" then "NotOwned" else "UnsupportedDecoration"
	)
end
local retired = F.make()
F.place(retired, "retired", "retired-fixture", 8, 5)
assert(
	not Edit.open(retired.userId, "editor-retired", F.history, F.templateId, 1, "Assembly", retired),
	"Unavailable retired baseline editor opened"
)
local q1 = F.history.quotes["fixture-q1"]
local noDecor = assert(Codec.history({ q1 }, {}), "Synthetic empty decor registry unavailable")
local untrusted = assert(
	Edit.open(empty.userId, "editor-no-decor", noDecor, F.templateId, 1, "Assembly", empty),
	"Empty workshop reader unavailable"
)
untrusted = run(
	untrusted,
	packet(untrusted, "store", "ok", "no-hist", nil),
	empty,
	"Rejected",
	"WorkshopHistoryUnavailable"
)
local max = F.make()
max.revision = 9007199254740991
F.workshop(max).revision = 9007199254740991
F.item(max, "a", "floor-plant-v1")
local limit = open(max)
limit, result = run(limit, packet(limit, "store", "a", "max-noop", nil), max, "CurrentState")
assert(result.proposal == nil and not limit.pending, "No-op at limit generated write")
limit = run(
	limit,
	packet(limit, "place", "a", "max-change", pose(8, 5, 0)),
	max,
	"Rejected",
	"LimitReached"
)
limit =
	run(limit, packet(limit, "probe", "a", nil, pose(8, 5, 0)), max, "ProbeDenied", "LimitReached")
local wmax = F.make()
F.workshop(wmax).revision = 9007199254740991
F.item(wmax, "a", "floor-plant-v1")
local ws = open(wmax)
ws = run(ws, packet(ws, "place", "a", "w-limit", pose(8, 5, 0)), wmax, "Rejected", "LimitReached")
print(
	"PASS OwnWorkshopEditPlan: exclusive current/archive storage, unsupported historical baseline/asset, actual historical tuple and both revision limits"
)
-- Exact R4a geometry and no model allocation or hidden alternate room transfer.
local g = F.make()
F.item(g, "a", "floor-plant-v1")
local gs = open(g)
for i, xy in
	{
		{ 0, 6 },
		{ -1.9, 10 },
		{ 8.5, -6.5 },
		{ 8.5, -10.7 },
		{ 5, -2.5 },
		{ -10, -8 },
		{ -10, -5.5 },
		{ -5, -5.65 },
		{ -11, 4.5 },
		{ -11, 7.15 },
		{ -5, 7.15 },
		{ 15, 5 },
		{ 8, 10.8 },
	}
do
	gs = run(
		gs,
		packet(gs, "place", "a", "blocked-" .. i, pose(xy[1], xy[2], 33)),
		g,
		"Rejected",
		"Blocked"
	)
end
local sameBlocked = packet(gs, "place", "a", "blocked-1", pose(8, 7.5, 0))
gs = run(gs, sameBlocked, g, "OperationConflict")
local good = F.make()
F.place(good, "book1", "bookcase-v1", 6, 1)
F.place(good, "book2", "bookcase-v1", 11, 1)
F.place(good, "book3", "bookcase-v1", 6, 5)
F.item(good, "book4", "bookcase-v1")
local budget = open(good)
budget = run(
	budget,
	packet(budget, "place", "book4", "over-budget", pose(11, 5, 0)),
	good,
	"Rejected",
	"Blocked"
)
local colliding = F.make()
F.place(colliding, "a", "side-table-v1", 8, 5, 45)
F.item(colliding, "b", "floor-plant-v1")
local cs = open(colliding)
cs = run(
	cs,
	packet(cs, "place", "b", "overlap", pose(8.1, 5.1, -15)),
	colliding,
	"Rejected",
	"Blocked"
)
-- Move of same item is not collision with its own former footprint.
cs, result = run(cs, packet(cs, "place", "a", "self-move", pose(8.1, 5, 45)), colliding, "Proposed")
assert(
	prediction(result).workshop.placements.a.x == 8.1,
	"Same item did not replace its own footprint"
)
for _, layout in { "Assembly", "Supplies" } do
	for slot = 1, 16 do
		local pp = F.make()
		F.item(pp, "a", "floor-plant-lagoon-v1")
		local state = assert(
			Edit.open(pp.userId, "fixture-slot-" .. slot, F.history, F.templateId, slot, layout, pp),
			"Valid layout slot unavailable"
		)
		local next, pr = run(
			state,
			packet(
				state,
				"place",
				"a",
				"slot-proposal",
				pose(if layout == "Assembly" then 8 else -8, 7.5, -26)
			),
			pp,
			"Proposed"
		)
		assert(
			next.pending and Plan.render(prediction(pr), slot, layout),
			"Actual R4a plan disagreed with editor candidate"
		)
	end
end
print(
	"PASS OwnWorkshopEditPlan: shared exact R4a protected volumes, SAT/self-replacement, technical budget and 16x2 layouts"
)
-- Malformed command packets must not create memo or proposal, even no-op target.
local m = F.make()
F.item(m, "a", "floor-plant-v1")
local ms = open(m)
local normal = packet(ms, "place", "a", "valid", pose(8, 5, 0))
local malformed: { Packet } = {}
for _, key in
	{
		"owner",
		"catalogId",
		"modelVersion",
		"price",
		"dollars",
		"CFrame",
		"y",
		"slot",
		"templateId",
		"capacity",
		"deed",
		"sequence",
	}
do
	local raw = table.clone(normal)
	raw[key] = 1
	table.insert(malformed, raw)
end
for _, changes in
	{
		{ requestId = string.rep("x", 81) },
		{ itemId = 99 },
		{ profileRevision = 0.5 },
		{ workshopRevision = math.huge },
		{ editorId = false },
		{ action = "delete" },
	}
do
	local raw = table.clone(normal)
	for key, value in changes do
		raw[key] = value
	end
	table.insert(malformed, raw)
end
for _, badPose in
	{
		pose(math.huge, 5, 0),
		pose(0 / 0, 5, 0),
		pose(10001, 5, 0),
		pose(8, 5, 0, "Bad"),
		{ x = 8, z = 5, rotationY = 0, mode = "Free", y = 0 },
		setmetatable(pose(8, 5, 0), {}),
	}
do
	local raw = table.clone(normal)
	raw.pose = badPose
	table.insert(malformed, raw)
end
table.insert(malformed, setmetatable(table.clone(normal), {}))
local missing = table.clone(normal)
missing.requestId = nil
table.insert(malformed, missing)
local badStore = packet(ms, "store", "a", "bad-store", pose(8, 5, 0))
table.insert(malformed, badStore)
local badProbe = packet(ms, "probe", "a", nil, pose(8, 5, 0))
badProbe.sequence = 1000000001
table.insert(malformed, badProbe)
for _, raw in malformed do
	local next, r = Edit.evaluate(ms, ms.context, m.userId, raw, m)
	assert(
		next == ms and r.kind == "Rejected" and r.reason == "InvalidRequest" and r.proposal == nil,
		"Malformed packet obtained memo/proposal"
	)
end
local a, b = Edit.evaluate(ms, table.clone(ms.context), m.userId, normal, m)
assert(a == ms and b.kind == "Unavailable", "Copied scope accepted")
a, b = Edit.evaluate(table.clone(ms), ms.context, m.userId, normal, m)
assert(a ~= ms and b.kind == "Unavailable", "Copied state accepted")
a, b = Edit.evaluate(ms, ms.context, 312, normal, m)
assert(a == ms and b.kind == "Unavailable", "Foreign caller accepted")
assert(
	not Edit.open(-1, "bad", F.history, F.templateId, 1, "Assembly", m),
	"Nonpositive actor opened"
)
assert(
	not Edit.open(m.userId, "bad", F.history, "different", 1, "Assembly", m),
	"Wrong template opened"
)
assert(
	not Edit.open(m.userId, "bad", F.history, F.templateId, 17, "Assembly", m),
	"Invalid slot opened"
)
assert(
	not Edit.open(m.userId, "bad", F.history, F.templateId, 1, "Assembly", Profile.new(m.userId)),
	"Legacy profile opened"
)
local future = copy(m)
future.schemaVersion = 30
assert(
	not Edit.open(m.userId, "bad", F.history, F.templateId, 1, "Assembly", future),
	"Future format implicitly accepted"
)
print(
	"PASS OwnWorkshopEditPlan: strict raw action/pose shape, nominal state/context and server actor/version identity"
)
-- Coherent newest observation must advance even if unavailable; conflict latched until separate read.
local fresh = copy(m)
fresh.revision += 1
local oldState2 = ms
local stale = packet(ms, "place", "a", "stale-request", pose(8, 5, 0))
ms = run(ms, stale, fresh, "Stale")
assert(
	ms.observed.profile.revision == fresh.revision
		and oldState2.observed.profile.revision == m.revision,
	"Full revision highwater ignored"
)
local revised = table.clone(stale)
revised.profileRevision = fresh.revision
ms = run(ms, revised, fresh, "OperationConflict")
local conflicted = copy(fresh)
conflicted.wallet.dollars = 99
local current = packet(ms, "place", "a", "new-cmd", pose(8, 5, 0))
ms = run(ms, current, conflicted, "Conflict")
assert(
	ms.conflict and ms.observed.profile.wallet.dollars == fresh.wallet.dollars,
	"Equal conflict replaced canonical watermark"
)
ms = run(ms, current, fresh, "Conflict")
local status: string
ms, status = Edit.observe(ms, ms.context, m.userId, fresh)
assert(
	status == "Observed" and not ms.conflict,
	"Explicit coherent fresh observation did not clear conflict"
)
local malformedHigh = copy(fresh)
malformedHigh.revision = 999
malformedHigh.ownWorkshop = nil
local rejectedState = ms
ms = run(ms, current, malformedHigh, "Unavailable")
assert(ms == rejectedState, "Malformed high revision poisoned watermark")
local foreign = F.make(312)
foreign.revision = 999
F.workshop(foreign).revision = 999
ms = run(ms, current, foreign, "Unavailable")
assert(ms == rejectedState, "Foreign high revision poisoned watermark")
local invalid = F.advance(fresh)
F.place(invalid, "a", "floor-plant-v1", 0, 5)
ms = run(ms, current, invalid, "Unavailable")
assert(
	ms.observed.profile.revision == invalid.revision
		and ms.observed.workshop.revision == F.workshop(invalid).revision,
	"Failed coherent render did not advance observation"
)
ms = run(ms, current, fresh, "Stale")
local mixed = copy(fresh)
mixed.revision = 999
ms = run(ms, current, mixed, "Stale")
local repaired = F.advance(invalid)
F.workshop(repaired).placements.a.x = 8
ms, status = Edit.observe(ms, ms.context, m.userId, repaired)
assert(status == "Observed", "New coherent corrected snapshot failed")
local nochange = packet(ms, "place", "a", "repaired-noop", pose(8, 5, 0, "Grid"))
ms, result = run(ms, nochange, repaired, "CurrentState")
assert(result.proposal == nil, "Corrected exact state generated write")
local badWs = copy(repaired)
badWs.revision += 1
F.workshop(badWs).placements.a.x = 9
ms = run(ms, nochange, badWs, "Conflict")
assert(
	ms.observed.workshop.placements.a.x == 8,
	"Same workshop revision changed descriptor accepted"
)
-- Bounded record capacity, never eviction or replay after retirement.
local bound = open(m, "editor-bound")
for i = 1, Edit.MAX_RECORDS do
	bound = run(bound, packet(bound, "store", "a", "noop" .. i, nil), m, "CurrentState")
end
assert(
	bound.recordCount == Edit.MAX_RECORDS and bound.records.noop1 ~= nil,
	"Memo lost first exact identity"
)
bound = run(bound, packet(bound, "store", "a", "noop1", nil), m, "CurrentState")
local wrong = packet(bound, "place", "a", "noop1", pose(8, 5, 0))
bound = run(bound, wrong, m, "OperationConflict")
bound = run(bound, packet(bound, "store", "a", "overflow", nil), m, "EpochClosed")
assert(
	bound.retired and bound.recordCount == Edit.MAX_RECORDS and bound.records.noop1 ~= nil,
	"Memo eviction/reset bypass"
)
bound = run(bound, packet(bound, "store", "a", "noop1", nil), m, "Unavailable")
assert(
	Profile.MAX_WRITABLE_SCHEMA_VERSION == 28 and Profile.new(311).schemaVersion == 3,
	"Writer/starter version changed"
)
-- Direct request revisions are independent; confirmed snapshots may be current
-- while either of the requested revisions alone is stale.
local dual = open(m, "editor-dual")
local onlyProfile = packet(dual, "place", "a", "stale-p", pose(8, 5, 0))
onlyProfile.profileRevision -= 1
dual = run(dual, onlyProfile, m, "Stale")
local onlyWorkshop = packet(dual, "place", "a", "stale-w", pose(8, 5, 0))
onlyWorkshop.workshopRevision -= 1
dual = run(dual, onlyWorkshop, m, "Stale")
assert(not dual.pending, "One stale requested revision created a command")
local pmax = F.make()
pmax.revision = 9007199254740991
F.item(pmax, "a", "floor-plant-v1")
local ps = open(pmax)
ps = run(ps, packet(ps, "place", "a", "p-limit", pose(8, 5, 0)), pmax, "Rejected", "LimitReached")
print(
	"PASS OwnWorkshopEditPlan: dual high-water, explicit coherent conflict recovery, rejected identity memo and bounded no-eviction retirement"
)

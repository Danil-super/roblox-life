--!strict
-- Synthetic read-only command reducer. Never starts a transaction or changes a
-- model. The trusted caller owns the latest immutable state lineage and epoch.
local Profile = require("./Profile")
local Codec = require("./OwnWorkshopCodec")
local Plan = require("./OwnWorkshopDecorPlan")
local Geometry = require("./OwnWorkshopGeometry")
local Policy = require("./OwnWorkshopPolicy")
local Furniture = require("./Furniture")
local Edit = {}
local MAX = 9007199254740991
-- Detached synthetic memo protection, NOT a game limit or production rate rule.
Edit.MAX_RECORDS = 32
export type Context = {
	owner: number,
	editorId: string,
	history: Codec.History,
	deed: Codec.Deed,
	slot: number,
	layout: Geometry.Layout,
}
type RawPose = { x: number, z: number, rotationY: number, mode: string }
type Request = {
	action: string,
	editorId: string,
	itemId: string,
	profileRevision: number,
	workshopRevision: number,
	requestId: string?,
	sequence: number?,
	pose: RawPose?,
}
type Record = {
	request: Request,
	item: Profile.Item?,
	denialKind: string?,
	denialReason: string?,
	target: Codec.Placement?,
	minProfileRevision: number,
	minWorkshopRevision: number,
	changed: boolean,
}
type Pending = { id: string, base: Plan.Snapshot, predicted: Plan.Snapshot }
export type State = {
	context: Context,
	observed: Plan.Snapshot,
	records: { [string]: Record },
	recordCount: number,
	pending: Pending?,
	conflict: boolean,
	retired: boolean,
}
export type Result = {
	kind: string,
	reason: string?,
	requestId: string?,
	itemId: string?,
	sequence: number?,
	profileRevision: number?,
	workshopRevision: number?,
	pose: Codec.Placement?,
	location: string?,
	proposal: Plan.Snapshot?,
}
-- Membership only: immutable old states can still be evaluated deterministically;
-- caller MUST retain the actual latest state. This is not a global operation ledger.
local known = setmetatable({} :: { [State]: boolean }, { __mode = "k" })
local function immutableState(s: State): State
	known[s] = true
	return Codec.immutable(s)
end
local function evolve(
	s: State,
	observed: Plan.Snapshot,
	records: { [string]: Record },
	count: number,
	pending: Pending?,
	conflict: boolean,
	retired: boolean
): State
	return immutableState({
		context = s.context,
		observed = observed,
		records = records,
		recordCount = count,
		pending = pending,
		conflict = conflict,
		retired = retired,
	})
end
local function reply(
	kind: string,
	reason: string?,
	request: Request?,
	snap: Plan.Snapshot?,
	target: Codec.Placement?,
	location: string?,
	proposal: Plan.Snapshot?
): Result
	local result: Result = {
		kind = kind,
		reason = reason,
		requestId = if request then request.requestId else nil,
		itemId = if request then request.itemId else nil,
		sequence = if request then request.sequence else nil,
		profileRevision = if snap then snap.profile.revision else nil,
		workshopRevision = if snap then snap.workshop.revision else nil,
		pose = target,
		location = location,
		proposal = proposal,
	}
	return Codec.immutable(result)
end
local function denied(kind: string, reason: string?): Result
	return reply(kind, reason, nil, nil, nil, nil, nil)
end
local function decoded(raw: unknown, owner: number, history: Codec.History): Plan.Snapshot?
	local ok, snap = pcall(Plan.snapshot, raw, owner, history)
	return if ok then snap else nil
end
-- All inputs are supplied by a trusted synthetic host, never from a command.
-- Hosts choose a new unique editorId only after their actual terminal settlement.
function Edit.open(
	owner: number,
	editorId: string,
	history: Codec.History,
	templateId: string,
	slot: number,
	layout: Geometry.Layout,
	confirmed: unknown
): State?
	if
		not Codec.operationId(owner)
		or not Codec.requestIdValid(editorId)
		or not Profile.identifier(templateId)
		or not Geometry.plan(slot, layout)
	then
		return nil
	end
	local snap = decoded(confirmed, owner, history)
	if
		not snap
		or snap.workshop.deed.templateId ~= templateId
		or snap.workshop.deed.templateVersion ~= 1
		or not Plan.render(snap, slot, layout)
	then
		return nil
	end
	local context: Context = Codec.immutable({
		owner = owner,
		editorId = editorId,
		history = history,
		deed = snap.workshop.deed,
		slot = slot,
		layout = layout,
	})
	local empty: { [string]: Record } = {}
	return immutableState({
		context = context,
		observed = snap,
		records = Codec.immutable(empty),
		recordCount = 0,
		pending = nil,
		conflict = false,
		retired = false,
	})
end
local function authorized(s: State, context: Context, actor: unknown): boolean
	return known[s] == true and s.context == context and actor == context.owner and not s.retired
end
-- Every authenticated coherent newer snapshot advances observation even when
-- renderability fails. A revision conflict needs an explicitly separate fresh
-- observation before commands can resume; malformed/foreign data cannot poison.
local function observe(
	s: State,
	context: Context,
	actor: unknown,
	confirmed: unknown,
	fresh: boolean
): (State, string)
	if not authorized(s, context, actor) then
		return s, "Unavailable"
	end
	local snap = decoded(confirmed, context.owner, context.history)
	if not snap then
		return s, "Unavailable"
	end
	local order = Plan.order(s.observed, snap)
	if order == "Stale" or order == "NotOwner" then
		return s, order
	end
	if order == "Conflict" then
		return evolve(s, s.observed, s.records, s.recordCount, s.pending, true, s.retired),
			"Conflict"
	end
	local conflict = s.conflict and not fresh
	if order == "New" or s.conflict ~= conflict then
		s = evolve(s, snap, s.records, s.recordCount, s.pending, conflict, s.retired)
	end
	if conflict then
		return s, "Conflict"
	end
	if not Plan.render(s.observed, context.slot, context.layout) then
		return s, "Unavailable"
	end
	return s, "Observed"
end
function Edit.observe(
	s: State,
	context: Context,
	actor: unknown,
	confirmed: unknown
): (State, string)
	-- Explicit fresh trusted observation only; never releases pending.
	return observe(s, context, actor, confirmed, true)
end
local function finite(n: unknown): boolean
	return type(n) == "number" and n == n and math.abs(n) <= 10000
end
local function parsePose(raw: unknown): RawPose?
	local p = Codec.fields(raw, { x = true, z = true, rotationY = true, mode = true })
	if
		not p
		or not finite(p.x)
		or not finite(p.z)
		or not finite(p.rotationY)
		or (p.mode ~= "Grid" and p.mode ~= "Free")
	then
		return nil
	end
	local pose: RawPose = {
		x = p.x :: number,
		z = p.z :: number,
		rotationY = p.rotationY :: number,
		mode = p.mode :: string,
	}
	return Codec.immutable(pose)
end
local function parse(raw: unknown): Request?
	local p = Codec.fields(raw, {
		action = true,
		editorId = true,
		itemId = true,
		profileRevision = true,
		workshopRevision = true,
		requestId = true,
		sequence = true,
		pose = true,
	})
	if
		not p
		or not Codec.requestIdValid(p.editorId)
		or not Profile.identifier(p.itemId)
		or not Profile.integer(p.profileRevision, 0, MAX)
		or not Profile.integer(p.workshopRevision, 0, MAX)
	then
		return nil
	end
	local action = p.action
	local pose: RawPose? = nil
	if action == "probe" then
		if p.requestId ~= nil or not Profile.integer(p.sequence, 1, 1000000000) then
			return nil
		end
		pose = parsePose(p.pose)
		if not pose then
			return nil
		end
	elseif action == "place" then
		if p.sequence ~= nil or not Codec.requestIdValid(p.requestId) then
			return nil
		end
		pose = parsePose(p.pose)
		if not pose then
			return nil
		end
	elseif action == "store" then
		if p.sequence ~= nil or p.pose ~= nil or not Codec.requestIdValid(p.requestId) then
			return nil
		end
	else
		return nil
	end
	local request: Request = {
		action = action :: string,
		editorId = p.editorId :: string,
		itemId = p.itemId :: string,
		profileRevision = p.profileRevision :: number,
		workshopRevision = p.workshopRevision :: number,
		requestId = p.requestId :: string?,
		sequence = p.sequence :: number?,
		pose = pose,
	}
	return Codec.immutable(request)
end
local function itemEligible(s: State, id: string): (Profile.Item?, string?)
	local snap = s.observed
	local p = snap.profile
	local item = p.inventory[id]
	if not item then
		return nil, "NotOwned"
	end
	local lease = p.housing.lease
	if p.housing.placements[id] ~= nil or (lease and lease.archive.placements[id] ~= nil) then
		return nil, "InHousing"
	end
	if item.doorFitted == true or item.modelVersion ~= 1 or not Policy.allowedDecoration(item) then
		return nil, "UnsupportedDecoration"
	end
	-- Same exact constructed historical tuple validated by Codec for placements.
	-- Also necessary for an already-stored no-op where no placement is decoded.
	for _, record in s.context.history.decorations do
		if
			record.templateId == snap.workshop.deed.templateId
			and record.templateVersion == snap.workshop.deed.templateVersion
			and record.catalogItemId == item.catalogItemId
			and record.modelVersion == item.modelVersion
		then
			return item, nil
		end
	end
	return nil, "WorkshopHistoryUnavailable"
end
local function targetPose(s: State, request: Request): Codec.Placement?
	local raw = request.pose
	if not raw then
		return nil
	end
	local old = s.observed.workshop.placements[request.itemId]
	-- Untouched historical off-grid numeric pose wins regardless of valid mode.
	if old and old.x == raw.x and old.z == raw.z and old.rotationY == raw.rotationY then
		return old
	end
	local pose = Furniture.pose(raw)
	if not pose then
		return nil
	end
	local result: Codec.Placement =
		{ x = pose.x, y = 0, z = pose.z, rotationY = pose.rotationY, workshopTemplateVersion = 1 }
	return Codec.immutable(result)
end
local function locationFor(target: Codec.Placement?): string
	return if target then "Workshop" else "Storage"
end
local function predicted(s: State, id: string, target: Codec.Placement?): Plan.Snapshot?
	local current = s.observed
	local p = Profile.copy(current.profile, s.context.history)
	local w = p.ownWorkshop
	if not w or p.revision >= MAX or w.revision >= MAX then
		return nil
	end
	if target then
		w.placements[id] = target
	else
		w.placements[id] = nil
	end
	p.revision += 1
	w.revision += 1 -- synthetic prediction ONLY; actual Store derives full rev.
	local snap = decoded(p, s.context.owner, s.context.history)
	if not snap or not Plan.render(snap, s.context.slot, s.context.layout) then
		return nil
	end
	return snap
end
local function currentState(s: State, request: Request, record: Record): Result
	local snap = s.observed
	if record.denialKind then
		return reply(record.denialKind, record.denialReason, request, snap, nil, nil, nil)
	end
	local item = itemEligible(s, request.itemId)
	if not item or not Plan.equal(item, record.item) then
		return reply("Superseded", nil, request, snap, nil, nil, nil)
	end
	local pending = s.pending
	if
		record.changed
		and pending
		and pending.id == request.requestId
		and Plan.equal(snap.profile, pending.base.profile)
	then
		return reply("ReplayPending", nil, request, snap, nil, nil, nil)
	end
	if
		snap.profile.revision >= record.minProfileRevision
		and snap.workshop.revision >= record.minWorkshopRevision
		and Plan.equal(snap.workshop.placements[request.itemId], record.target)
	then
		return reply(
			"CurrentState",
			nil,
			request,
			snap,
			record.target,
			locationFor(record.target),
			nil
		)
	end
	return reply("Superseded", nil, request, snap, nil, nil, nil)
end
-- A parsed explicit rejected request also reserves its compact exact identity;
-- changing its payload requires a new requestId. Probes and unauthorized or
-- malformed packets create no memo. Busy epochs never unlock for new requests.
local function rejectCommand(
	s: State,
	request: Request,
	kind: string,
	reason: string?
): (State, Result)
	local snap = s.observed
	local id = request.requestId
	if id then
		local records = table.clone(s.records)
		local record: Record = {
			request = request,
			item = nil,
			denialKind = kind,
			denialReason = reason,
			target = nil,
			changed = false,
			minProfileRevision = snap.profile.revision,
			minWorkshopRevision = snap.workshop.revision,
		}
		records[id] = Codec.immutable(record)
		s = evolve(
			s,
			snap,
			Codec.immutable(records),
			s.recordCount + 1,
			s.pending,
			s.conflict,
			s.retired
		)
	end
	return s, reply(kind, reason, request, snap, nil, nil, nil)
end
local function evaluate(s: State, request: Request): (State, Result)
	local snap = s.observed
	local id = request.requestId
	local record = if id then s.records[id] else nil
	if record then
		if not Plan.equal(record.request, request) then
			return s, reply("OperationConflict", nil, request, snap, nil, nil, nil)
		end
		return s, currentState(s, request, record) -- No outcome unlocks pending.
	end
	if s.pending then
		return s, reply("Busy", nil, request, snap, nil, nil, nil)
	end
	if id and s.recordCount >= Edit.MAX_RECORDS then
		return evolve(s, snap, s.records, s.recordCount, s.pending, s.conflict, true),
			reply("EpochClosed", nil, request, snap, nil, nil, nil)
	end
	if
		request.profileRevision ~= snap.profile.revision
		or request.workshopRevision ~= snap.workshop.revision
	then
		return rejectCommand(s, request, "Stale", nil)
	end
	local item, why = itemEligible(s, request.itemId)
	if not item then
		return rejectCommand(
			s,
			request,
			if request.action == "probe" then "ProbeDenied" else "Rejected",
			why
		)
	end
	local target = targetPose(s, request)
	if request.action ~= "store" and not target then
		return rejectCommand(s, request, "Rejected", "InvalidPose")
	end
	local changed = not Plan.equal(target, snap.workshop.placements[request.itemId])
	local proposal: Plan.Snapshot? = nil
	if changed then
		if snap.profile.revision >= MAX or snap.workshop.revision >= MAX then
			return rejectCommand(
				s,
				request,
				if request.action == "probe" then "ProbeDenied" else "Rejected",
				"LimitReached"
			)
		end
		proposal = predicted(s, request.itemId, target)
		if not proposal then
			return rejectCommand(
				s,
				request,
				if request.action == "probe" then "ProbeDenied" else "Rejected",
				"Blocked"
			)
		end
	end
	if request.action == "probe" then
		-- Hypothetical prediction never returned or observed by a probe.
		return s, reply("ProbeAllowed", nil, request, snap, target, "Workshop", nil)
	end
	if not id then
		return s, denied("Rejected", "InvalidRequest")
	end
	local rec: Record = {
		request = request,
		item = item,
		denialKind = nil,
		denialReason = nil,
		target = target,
		changed = changed,
		minProfileRevision = if proposal then proposal.profile.revision else snap.profile.revision,
		minWorkshopRevision = if proposal
			then proposal.workshop.revision
			else snap.workshop.revision,
	}
	local records = table.clone(s.records)
	records[id] = Codec.immutable(rec)
	local pending: Pending? = if proposal
		then Codec.immutable({ id = id, base = snap, predicted = proposal })
		else nil
	local nextState =
		evolve(s, snap, Codec.immutable(records), s.recordCount + 1, pending, s.conflict, s.retired)
	if proposal then
		return nextState,
			reply("Proposed", nil, request, snap, target, locationFor(target), proposal)
	end
	return nextState, reply("CurrentState", nil, request, snap, target, locationFor(target), nil)
end
function Edit.evaluate(
	s: State,
	context: Context,
	actor: unknown,
	raw: unknown,
	confirmed: unknown
): (State, Result)
	local observed, status = observe(s, context, actor, confirmed, false)
	if status ~= "Observed" then
		return observed, denied(status, nil)
	end
	local request = parse(raw)
	if not request then
		return observed, denied("Rejected", "InvalidRequest")
	end
	if request.editorId ~= context.editorId then
		return observed, denied("Stale", nil)
	end
	return evaluate(observed, request)
end
return table.freeze(Edit)

--!strict
local Assembly = require("./StoolAssembly")
local Lamp = require("./LampRepair")
local Rental = require("./RentalRules")
local Finishes = require("./RoomFinishes")
local Config = require("./EconomyConfig")
local Access = require("./RoomAccess")
local Team = require("./TeamProject")
local Move = require("./MovingJob")
local WorkwearCatalog = require("./WorkwearCatalog")
local Values = require("./ProfileValues")
local Workshop = require("./OwnWorkshopCodec")

export type Receipt = {
	operationId: string,
	kind: "Reward" | "Purchase",
	subjectId: string,
	dollarsDelta: number,
	xpDelta: number,
	itemInstanceId: string?,
	at: number,
}
export type Item = {
	doorFitted: boolean?,
	catalogItemId: string,
	modelVersion: number,
	acquiredAt: number,
	purchaseOperationId: string,
	paidDollars: number,
}
export type Placement = {
	x: number,
	y: number,
	z: number,
	rotationY: number,
	roomTemplateVersion: number,
}
type Interior = { wallFinish: string, floorFinish: string, placements: { [string]: Placement } }
export type Lease = {
	remaining: number,
	archive: Interior,
}
export type PaintFinish = { columns: number, rows: number, masks: { string } }
export type Gift = {
	id: string,
	sender: number,
	recipient: number,
	item: string,
	dollars: number,
	modelVersion: number,
	expires: number,
}
export type TeamLink = { id: string, origin: string, ticket: string, starter: boolean, at: number }
export type Job = {
	id: string,
	sequence: number,
	templateId: string,
	status: string,
	receipt: Receipt?,
	finish: PaintFinish?,
	checkpoint: PaintFinish?,
	proRental: boolean?,
}
export type ReadingLight = "Warm" | "Cool"
export type AtelierLayout = "Easel" | "Supplies"
export type AtelierStage = "Assemble" | "Collect" | "Ready" | "Completed"
export type Atelier = {
	stage: AtelierStage,
	layout: AtelierLayout?,
	receipt: Receipt?,
}
export type Workwear = {
	catalogId: string,
	paidDollars: number,
	acquiredAt: number,
	equipped: boolean,
}
export type Profile = {
	schemaVersion: number,
	workwear: Workwear?,
	ownWorkshop: Workshop.Workshop?,
	stoolsBuilt: number?,
	shelvesBuilt: number?,
	cabinetsBuilt: number?,
	parcelsDelivered: number?,
	doorsRepaired: number?,
	lampsRepaired: number?,
	movesCompleted: number?,
	starterVehicle: ("Bike" | "Scooter")?,
	ownsCompact: boolean?,
	ownsProRoller: boolean?,
	renovationStage: ("Materials" | "Delivered" | "Painted" | "Furnished" | "Completed")?,
	renovationReceipt: Receipt?,
	renovationMask: string?,
	readingLight: ReadingLight?,
	nookLightTested: boolean?,
	atelier: Atelier?,
	giftSequence: number?,
	giftOutgoing: Gift?,
	giftIncoming: Gift?,
	teamSequence: number?,
	team: TeamLink?,
	teamReceipt: Receipt?,
	userId: number,
	revision: number,
	wallet: { dollars: number },
	progression: { xp: number, paintingXP: number, reputation: number },
	inventory: { [string]: Item },
	housing: {
		access: Access.Mode?,
		lease: Lease?,
		wallFinish: string?,
		floorFinish: string?,
		roomTemplateId: string,
		roomTemplateVersion: number,
		revision: number,
		placements: { [string]: Placement },
	},
	jobs: { issuedSequence: number, settledSequence: number, completedCount: number, active: Job? },
	onboarding: { step: string, completed: boolean },
	recentOperations: { Receipt },
}
type Data = { [string]: unknown }
local Profile = {
	CHECKPOINT_SCHEMA_VERSION = 27,
	WORKWEAR_SCHEMA_VERSION = 28,
	OWN_WORKSHOP_SCHEMA_VERSION = 29,
	MAX_WRITABLE_SCHEMA_VERSION = 28,
}
local steps = {
	INTRO = 1,
	JOB_LIST = 2,
	ACCEPT = 3,
	NAVIGATE = 4,
	INSPECT = 5,
	PREPARE = 6,
	PAINT = 7,
	SUBMIT = 8,
	BUY = 9,
	PLACE = 10,
	DONE = 11,
}

Profile.integer = Values.integer
Profile.identifier = Values.identifier

function Profile.giftId(value: unknown): boolean
	return type(value) == "string" and #value == 32 and string.match(value, "^[a-f0-9]+$") ~= nil
end

local function purchaseOperation(value: unknown): boolean
	if type(value) ~= "string" or string.sub(value, 1, 9) ~= "purchase:" then
		return false
	end
	local requestId = string.sub(value, 10)
	return #requestId <= 80 and Profile.identifier(requestId)
end

local function asMap(raw: unknown, allowed: { string }?): Data?
	if type(raw) ~= "table" then
		return nil
	end
	local source = raw :: Data
	local data: Data = {}
	local count = 0
	local permitted: { [string]: boolean } = {}
	local keys: { string } = allowed or {}
	for _, key in keys do
		permitted[key] = true
	end
	-- Raw iteration/copy ignores __iter and __index on non-JSON test inputs.
	for key, value in next, source do
		count += 1
		if
			type(key) ~= "string"
			or count > Config.maxItems
			or (allowed ~= nil and not permitted[key])
		then
			return nil
		end
		data[key] = value
	end
	return data
end

local function decodeGift(raw: unknown): Gift?
	local gift =
		asMap(raw, { "id", "sender", "recipient", "item", "dollars", "modelVersion", "expires" })
	if
		not gift
		or not Profile.giftId(gift.id)
		or not Profile.integer(gift.sender, 1, 9007199254740991)
		or not Profile.integer(gift.recipient, 1, 9007199254740991)
		or gift.sender == gift.recipient
		or not Profile.identifier(gift.item)
		or not Profile.integer(gift.dollars, 1, Config.maxDollars)
		or not Profile.integer(gift.modelVersion, 1, 1000000)
		or not Profile.integer(gift.expires, 1, 9007199254740991)
	then
		return nil
	end
	return {
		id = gift.id :: string,
		sender = gift.sender :: number,
		recipient = gift.recipient :: number,
		item = gift.item :: string,
		dollars = gift.dollars :: number,
		modelVersion = gift.modelVersion :: number,
		expires = gift.expires :: number,
	}
end

local function receipt(raw: unknown): Receipt?
	local r = asMap(
		raw,
		{ "operationId", "kind", "subjectId", "dollarsDelta", "xpDelta", "itemInstanceId", "at" }
	)
	if
		r == nil
		or not Profile.identifier(r.operationId)
		or not Profile.identifier(r.subjectId)
		or (r.kind ~= "Reward" and r.kind ~= "Purchase")
		or not Profile.integer(r.dollarsDelta, -Config.maxDollars, Config.maxDollars)
		or not Profile.integer(r.xpDelta, 0, 1000000000)
		or not Profile.integer(r.at, 0, 9007199254740991)
		or (r.itemInstanceId ~= nil and not Profile.identifier(r.itemInstanceId))
	then
		return nil
	end
	if r.kind == "Reward" then
		if (r.dollarsDelta :: number) < 0 or r.itemInstanceId ~= nil then
			return nil
		end
	elseif (r.dollarsDelta :: number) > 0 or r.xpDelta ~= 0 or r.itemInstanceId == nil then
		return nil
	end
	return {
		operationId = r.operationId :: string,
		kind = r.kind :: "Reward" | "Purchase",
		subjectId = r.subjectId :: string,
		dollarsDelta = r.dollarsDelta :: number,
		xpDelta = r.xpDelta :: number,
		itemInstanceId = r.itemInstanceId :: string?,
		at = r.at :: number,
	}
end

local function teamReceipt(r: Receipt): boolean
	return r.kind == "Reward"
		and string.sub(r.operationId, 1, 5) == "team:"
		and Team.key(string.sub(r.operationId, 6))
		and r.subjectId == Team.template
		and Profile.integer(r.xpDelta / Team.xpPerUnit, 1, Team.units)
		and r.dollarsDelta == r.xpDelta / Team.xpPerUnit * Team.dollarsPerUnit
end

local function paintFinish(raw: unknown): PaintFinish?
	local data = asMap(raw, { "columns", "rows", "masks" })
	if
		data == nil
		or not Profile.integer(data.columns, 1, 64)
		or not Profile.integer(data.rows, 1, 64)
		or type(data.masks) ~= "table"
	then
		return nil
	end
	local masks: { string } = {}
	local count = 0
	local rawMasks = data.masks :: { [unknown]: unknown }
	for index, mask in next, rawMasks do
		if
			not Profile.integer(index, 1, 2)
			or type(mask) ~= "string"
			or #mask ~= (data.columns :: number) * (data.rows :: number)
			or not string.match(mask, "^[01]+$")
		then
			return nil
		end
		count += 1
		masks[index :: number] = mask
	end
	if count == 0 or count > 2 then
		return nil
	end
	for i = 1, count do
		if masks[i] == nil then
			return nil
		end
	end
	return { columns = data.columns :: number, rows = data.rows :: number, masks = masks }
end

function Profile.new(userId: number): Profile
	assert(Profile.integer(userId, 1, 9007199254740991), "A positive Roblox UserId is required")
	return {
		schemaVersion = 3,
		userId = userId,
		revision = 0,
		wallet = { dollars = 0 },
		progression = { xp = 0, paintingXP = 0, reputation = 0 },
		inventory = {},
		housing = {
			roomTemplateId = "StarterDormTemplate_v1",
			roomTemplateVersion = 1,
			revision = 0,
			placements = {},
		},
		jobs = { issuedSequence = 0, settledSequence = 0, completedCount = 0, active = nil },
		onboarding = { step = "INTRO", completed = false },
		recentOperations = {},
	}
end

local counterVersions: { [string]: number } = {
	stoolsBuilt = 4,
	shelvesBuilt = 5,
	cabinetsBuilt = 6,
	parcelsDelivered = 7,
	doorsRepaired = 8,
	lampsRepaired = 19,
	movesCompleted = 9,
}
function Profile.decode(
	raw: unknown,
	userId: number,
	history: Workshop.History?
): (Profile?, string?)
	if raw == nil then
		return nil, "Missing"
	end
	local root = asMap(raw, {
		"schemaVersion",
		"workwear",
		"ownWorkshop",
		"stoolsBuilt",
		"shelvesBuilt",
		"cabinetsBuilt",
		"parcelsDelivered",
		"doorsRepaired",
		"lampsRepaired",
		"movesCompleted",
		"starterVehicle",
		"ownsCompact",
		"ownsProRoller",
		"renovationStage",
		"renovationMask",
		"readingLight",
		"nookLightTested",
		"atelier",
		"giftSequence",
		"giftOutgoing",
		"giftIncoming",
		"teamSequence",
		"team",
		"teamReceipt",
		"renovationReceipt",
		"userId",
		"revision",
		"wallet",
		"progression",
		"inventory",
		"housing",
		"jobs",
		"onboarding",
		"recentOperations",
	})
	if root == nil then
		return nil, "Corrupt"
	end
	local version = root.schemaVersion
	if
		type(version) ~= "number"
		or not Profile.integer(version, 1, Profile.OWN_WORKSHOP_SCHEMA_VERSION)
	then
		return nil, "UnsupportedVersion"
	end
	if version < Profile.OWN_WORKSHOP_SCHEMA_VERSION and root.ownWorkshop ~= nil then
		return nil, "Corrupt"
	end
	if version == Profile.OWN_WORKSHOP_SCHEMA_VERSION and getmetatable(raw :: any) ~= nil then
		return nil, "Corrupt"
	end
	if
		root.userId ~= userId
		or not Profile.integer(userId, 1, 9007199254740991)
		or not Profile.integer(root.revision, 0, 9007199254740991)
	then
		return nil, "Corrupt"
	end
	local wallet = asMap(root.wallet, { "dollars" })
	local progression = asMap(root.progression, { "xp", "paintingXP", "reputation" })
	local inventory = asMap(root.inventory, nil)
	local housing = asMap(root.housing, {
		"roomTemplateId",
		"roomTemplateVersion",
		"access",
		"lease",
		"revision",
		"placements",
		"wallFinish",
		"floorFinish",
	})
	local jobs =
		asMap(root.jobs, { "issuedSequence", "settledSequence", "completedCount", "active" })
	if
		wallet == nil
		or not Profile.integer(wallet.dollars, 0, Config.maxDollars)
		or progression == nil
		or inventory == nil
		or housing == nil
		or jobs == nil
	then
		return nil, "Corrupt"
	end
	-- v4 has two disjoint historical layouts. GitHub's paint-checkpoint
	-- layout does not contain any of the desktop's extended profile fields.
	local legacyGithubV4 = version == 4 and root.stoolsBuilt == nil
	if
		legacyGithubV4
		and not asMap(root, {
			"schemaVersion",
			"userId",
			"revision",
			"wallet",
			"progression",
			"inventory",
			"housing",
			"jobs",
			"onboarding",
			"recentOperations",
		})
	then
		return nil, "Corrupt"
	end
	local profile = Profile.new(userId)
	-- Each counter first appears on payment. Older kinds stay optional in later versions.
	for field, firstVersion in counterVersions do
		local value = root[field]
		if value ~= nil then
			if version < firstVersion or not Profile.integer(value, 1, 1000000000) then
				return nil, "Corrupt"
			end
		elseif version == firstVersion and not legacyGithubV4 then
			return nil, "Corrupt"
		end
	end
	-- From v15 the finish upgrade and the renovation advance independently.
	local nookVersion = version
	if version >= 15 then
		local stage = root.renovationStage
		nookVersion = if stage == nil
			then 0
			elseif stage == "Materials" or stage == "Delivered" then 11
			elseif stage == "Painted" then 12
			elseif stage == "Furnished" then 13
			elseif stage == "Completed" then 14
			else -1
	end
	if version == 17 or (version > 17 and root.readingLight ~= nil) then
		local light = root.readingLight
		if (nookVersion ~= 13 and nookVersion ~= 14) or (light ~= "Warm" and light ~= "Cool") then
			return nil, "Corrupt"
		end
		profile.readingLight = light
	elseif root.readingLight ~= nil then
		return nil, "Corrupt"
	end
	local tested = root.nookLightTested
	if version == 20 or (version > 20 and tested ~= nil) then
		if
			not profile.readingLight
			or type(tested) ~= "boolean"
			or (nookVersion == 14 and not tested)
		then
			return nil, "Corrupt"
		end
		profile.nookLightTested = tested
	elseif tested ~= nil then
		return nil, "Corrupt"
	end
	if version == 21 or (version > 21 and root.atelier ~= nil) then
		local project = asMap(root.atelier, { "stage", "layout", "receipt" })
		if not project then
			return nil, "Corrupt"
		end
		local stage, layout, proof = project.stage, project.layout, receipt(project.receipt)
		local pay = Config.atelierProject
		if stage == "Assemble" then
			if layout ~= nil or project.receipt ~= nil then
				return nil, "Corrupt"
			end
		elseif stage == "Collect" or stage == "Ready" or stage == "Completed" then
			if layout ~= "Easel" and layout ~= "Supplies" then
				return nil, "Corrupt"
			end
			if stage == "Completed" then
				if
					not proof
					or proof.kind ~= "Reward"
					or proof.subjectId ~= pay.id
					or proof.operationId ~= "project:" .. pay.id
					or proof.itemInstanceId ~= nil
					or proof.dollarsDelta ~= pay.dollars
					or proof.xpDelta ~= pay.xp
				then
					return nil, "Corrupt"
				end
			elseif project.receipt ~= nil then
				return nil, "Corrupt"
			end
		else
			return nil, "Corrupt"
		end
		profile.atelier =
			{ stage = stage :: AtelierStage, layout = layout :: AtelierLayout?, receipt = proof }
	elseif root.atelier ~= nil then
		return nil, "Corrupt"
	end
	if nookVersion == 14 then
		local proof = receipt(root.renovationReceipt)
		if
			not proof
			or proof.kind ~= "Reward"
			or proof.subjectId ~= "reading-nook-v1"
			or proof.operationId ~= "project:reading-nook-v1"
			or proof.dollarsDelta <= 0
			or proof.xpDelta <= 0
		then
			return nil, "Corrupt"
		end
		profile.renovationReceipt = proof
	elseif root.renovationReceipt ~= nil then
		return nil, "Corrupt"
	end
	if nookVersion >= 12 then
		local stage: "Painted" | "Furnished" | "Completed" = if nookVersion == 12
			then "Painted"
			elseif nookVersion == 13 then "Furnished"
			else "Completed"
		local mask = root.renovationMask
		if
			root.renovationStage ~= stage
			or type(mask) ~= "string"
			or #mask ~= 96
			or not string.match(mask, "^[01]+$")
			or select(2, string.gsub(mask, "1", "")) < 77
		then
			return nil, "Corrupt"
		end
		profile.renovationStage, profile.renovationMask = stage, mask
	elseif root.renovationMask ~= nil then
		return nil, "Corrupt"
	elseif nookVersion == 11 then
		if root.renovationStage ~= "Materials" and root.renovationStage ~= "Delivered" then
			return nil, "Corrupt"
		end
		profile.renovationStage = root.renovationStage
	elseif root.renovationStage ~= nil then
		return nil, "Corrupt"
	end
	if version == 10 or (version > 10 and root.starterVehicle ~= nil) then
		if root.starterVehicle ~= "Bike" and root.starterVehicle ~= "Scooter" then
			return nil, "Corrupt"
		end
		profile.starterVehicle = root.starterVehicle
	elseif root.starterVehicle ~= nil then
		return nil, "Corrupt"
	end
	profile.movesCompleted = root.movesCompleted :: number?
	profile.doorsRepaired = root.doorsRepaired :: number?
	profile.lampsRepaired = root.lampsRepaired :: number?
	if profile.lampsRepaired and not profile.doorsRepaired then
		return nil, "Corrupt"
	end
	profile.schemaVersion = if legacyGithubV4
		then Profile.CHECKPOINT_SCHEMA_VERSION
		else math.max(3, version)
	profile.stoolsBuilt, profile.shelvesBuilt =
		root.stoolsBuilt :: number?, root.shelvesBuilt :: number?
	profile.cabinetsBuilt, profile.parcelsDelivered =
		root.cabinetsBuilt :: number?, root.parcelsDelivered :: number?
	profile.revision, profile.wallet.dollars = root.revision :: number, wallet.dollars :: number
	for _, name in { "xp", "paintingXP", "reputation" } do
		if not Profile.integer(progression[name], 0, 1000000000) then
			return nil, "Corrupt"
		end
	end
	profile.progression = {
		xp = progression.xp :: number,
		paintingXP = progression.paintingXP :: number,
		reputation = progression.reputation :: number,
	}
	local purchaseIds: { [string]: boolean } = {}
	local inventoryCount = 0
	local hasFittedDoor = false
	for id, rawItem in inventory do
		local item = asMap(rawItem, {
			"catalogItemId",
			"modelVersion",
			"acquiredAt",
			"purchaseOperationId",
			"paidDollars",
			"doorFitted",
		})
		if
			not Profile.identifier(id)
			or item == nil
			or not Profile.identifier(item.catalogItemId)
			or not (purchaseOperation(item.purchaseOperationId) or (version >= 23 and string.sub(
				id,
				1,
				5
			) == "gift:" and Profile.giftId(string.sub(id, 6)) and item.purchaseOperationId == id and item.paidDollars == 0))
			or not Profile.integer(item.modelVersion, 1, 1000000)
			or not Profile.integer(item.acquiredAt, 0, 9007199254740991)
			or not Profile.integer(item.paidDollars, 0, Config.maxDollars)
		then
			return nil, "Corrupt"
		end
		if
			item.doorFitted ~= nil
			and (
				version < 16
				or item.doorFitted ~= true
				or item.catalogItemId ~= "oak-divider-v1"
				or item.modelVersion ~= 1
			)
		then
			return nil, "Corrupt"
		end
		local operationId = item.purchaseOperationId :: string
		if purchaseIds[operationId] then
			return nil, "Corrupt"
		end
		purchaseIds[operationId] = true
		inventoryCount += 1
		hasFittedDoor = hasFittedDoor or item.doorFitted == true
		profile.inventory[id] = {
			doorFitted = if item.doorFitted == true then true else nil,
			catalogItemId = item.catalogItemId :: string,
			modelVersion = item.modelVersion :: number,
			acquiredAt = item.acquiredAt :: number,
			purchaseOperationId = operationId,
			paidDollars = item.paidDollars :: number,
		}
	end
	local function decodePlacements(rawPlacements: unknown): { [string]: Placement }?
		local placements = asMap(rawPlacements, nil)
		if not placements then
			return nil
		end
		local decoded: { [string]: Placement } = {}
		for id, rawPlacement in placements do
			local p = asMap(rawPlacement, { "x", "y", "z", "rotationY", "roomTemplateVersion" })
			if profile.inventory[id] == nil or p == nil then
				return nil
			end
			for _, field in { "x", "y", "z", "rotationY" } do
				local value = p[field]
				if type(value) ~= "number" or value ~= value or math.abs(value) > 10000 then
					return nil
				end
			end
			if not Profile.integer(p.roomTemplateVersion, 1, 1000000) then
				return nil
			end
			decoded[id] = {
				x = p.x :: number,
				y = p.y :: number,
				z = p.z :: number,
				rotationY = p.rotationY :: number,
				roomTemplateVersion = p.roomTemplateVersion :: number,
			}
		end
		return decoded
	end
	if
		not Profile.identifier(housing.roomTemplateId)
		or not Profile.integer(housing.roomTemplateVersion, 1, 1000000)
		or not Profile.integer(housing.revision, 0, 9007199254740991)
	then
		return nil, "Corrupt"
	end
	profile.housing.roomTemplateId, profile.housing.roomTemplateVersion =
		housing.roomTemplateId :: string, housing.roomTemplateVersion :: number
	profile.housing.revision = housing.revision :: number
	local placements = decodePlacements(housing.placements)
	if not placements then
		return nil, "Corrupt"
	end
	profile.housing.placements = placements
	for _, field in { "issuedSequence", "settledSequence", "completedCount" } do
		if not Profile.integer(jobs[field], 0, 9007199254740991) then
			return nil, "Corrupt"
		end
	end
	profile.jobs.issuedSequence, profile.jobs.settledSequence =
		jobs.issuedSequence :: number, jobs.settledSequence :: number
	profile.jobs.completedCount = jobs.completedCount :: number
	if
		profile.jobs.settledSequence > profile.jobs.issuedSequence
		or profile.jobs.completedCount > profile.jobs.settledSequence
	then
		return nil, "Corrupt"
	end
	if jobs.active ~= nil then
		local job = asMap(jobs.active, {
			"id",
			"sequence",
			"templateId",
			"status",
			"receipt",
			"finish",
			"checkpoint",
			"proRental",
		})
		local statuses = {
			Accepted = true,
			Travelling = true,
			InProgress = true,
			ReadyForInspection = true,
			Completed = true,
			Abandoned = true,
		}
		if
			job == nil
			or not Profile.identifier(job.id)
			or not Profile.identifier(job.templateId)
			or not Profile.integer(job.sequence, 1, profile.jobs.issuedSequence)
			or job.sequence ~= profile.jobs.issuedSequence
			or type(job.status) ~= "string"
			or not statuses[job.status]
		then
			return nil, "Corrupt"
		end
		if
			job.templateId == "paint-nook-v1"
			and (profile.renovationStage ~= "Delivered" or job.status == "Completed")
		then
			return nil, "Corrupt"
		end
		if
			job.proRental ~= nil
			and (
				job.proRental ~= true
				or version < 26
				or job.status == "Completed"
				or job.status == "Abandoned"
				or (job.sequence :: number) <= profile.jobs.settledSequence
				or Config.rewards[job.templateId :: string] == nil
			)
		then
			return nil, "Corrupt"
		end
		local jobReceipt = if job.receipt ~= nil then receipt(job.receipt) else nil
		if job.status == "Completed" then
			if
				jobReceipt == nil
				or jobReceipt.kind ~= "Reward"
				or jobReceipt.subjectId ~= job.id
				or jobReceipt.operationId ~= "job:" .. (job.id :: string)
				or profile.jobs.settledSequence ~= job.sequence
			then
				return nil, "Corrupt"
			end
		elseif job.receipt ~= nil then
			return nil, "Corrupt"
		end
		local contract = Config.contracts[job.templateId :: string]
		local total = if contract and contract.secondaryColorId then 2 else 1
		local finish = if job.finish ~= nil then paintFinish(job.finish) else nil
		if job.finish ~= nil then
			if
				(root.schemaVersion == 1 or root.schemaVersion == 2)
				or job.status ~= "Completed"
				or finish == nil
				or (contract and #finish.masks ~= total)
			then
				return nil, "Corrupt"
			end
		end
		local checkpoint = if job.checkpoint ~= nil then paintFinish(job.checkpoint) else nil
		if
			job.checkpoint ~= nil
			and (
				(version < Profile.CHECKPOINT_SCHEMA_VERSION and not legacyGithubV4)
				or job.status == "Completed"
				or job.status == "Abandoned"
				or profile.jobs.settledSequence >= (job.sequence :: number)
				or checkpoint == nil
				or contract == nil
				or #checkpoint.masks > total
			)
		then
			return nil, "Corrupt"
		end
		profile.jobs.active = {
			id = job.id :: string,
			sequence = job.sequence :: number,
			templateId = job.templateId :: string,
			status = job.status :: string,
			receipt = jobReceipt,
			finish = finish,
			checkpoint = checkpoint,
			proRental = job.proRental :: boolean?,
		}
	end
	local onboarding = asMap(
		root.onboarding,
		if root.schemaVersion == 1
			then { "firstPaintJobDone", "firstFurniturePlaced" }
			else { "step", "completed" }
	)
	if onboarding == nil then
		return nil, "Corrupt"
	end
	if root.schemaVersion == 1 then
		if
			type(onboarding.firstPaintJobDone) ~= "boolean"
			or type(onboarding.firstFurniturePlaced) ~= "boolean"
		then
			return nil, "Corrupt"
		end
		profile.onboarding.step = if onboarding.firstFurniturePlaced
			then "DONE"
			elseif onboarding.firstPaintJobDone then "BUY"
			else "INTRO"
		profile.onboarding.completed = onboarding.firstFurniturePlaced :: boolean
	else
		if
			type(onboarding.step) ~= "string"
			or steps[onboarding.step] == nil
			or type(onboarding.completed) ~= "boolean"
			or onboarding.completed ~= (onboarding.step == "DONE")
		then
			return nil, "Corrupt"
		end
		profile.onboarding =
			{ step = onboarding.step :: string, completed = onboarding.completed :: boolean }
	end
	-- Only a completed purchase introduces v28. Do not silently drop an
	-- outfit from an older profile or create one on login.
	if
		version == Profile.WORKWEAR_SCHEMA_VERSION
		or (version > Profile.WORKWEAR_SCHEMA_VERSION and root.workwear ~= nil)
	then
		local item = asMap(root.workwear, { "catalogId", "paidDollars", "acquiredAt", "equipped" })
		if
			not profile.onboarding.completed
			or not item
			or item.catalogId ~= WorkwearCatalog.id
			or item.paidDollars ~= WorkwearCatalog.price
			or not Profile.integer(item.acquiredAt, 1, 9007199254740991)
			or type(item.equipped) ~= "boolean"
		then
			return nil, "Corrupt"
		end
		profile.workwear = {
			catalogId = WorkwearCatalog.id,
			paidDollars = WorkwearCatalog.price,
			acquiredAt = item.acquiredAt :: number,
			equipped = item.equipped,
		}
	elseif root.workwear ~= nil then
		return nil, "Corrupt"
	end
	if version == 22 or (version > 22 and housing.access ~= nil) then
		local mode = Access.decode(housing.access)
		if not mode or not profile.onboarding.completed then
			return nil, "Corrupt"
		end
		profile.housing.access = mode :: Access.Mode
	elseif housing.access ~= nil then
		return nil, "Corrupt"
	end
	if version == 23 or (version > 23 and root.giftSequence ~= nil) then
		local outgoing = decodeGift(root.giftOutgoing)
		local incoming = decodeGift(root.giftIncoming)
		if
			not profile.onboarding.completed
			or not Profile.integer(root.giftSequence, 0, 1000000000)
			or (root.giftOutgoing ~= nil and (not outgoing or outgoing.sender ~= userId or root.giftSequence == 0 or profile.wallet.dollars + outgoing.dollars > Config.maxDollars))
			or (
				root.giftIncoming ~= nil
				and (
					not incoming
					or incoming.recipient ~= userId
					or inventoryCount >= Config.maxItems
					or profile.inventory["gift:" .. incoming.id] ~= nil
				)
			)
		then
			return nil, "Corrupt"
		end
		profile.giftSequence, profile.giftOutgoing, profile.giftIncoming =
			root.giftSequence :: number, outgoing, incoming
	elseif root.giftSequence ~= nil or root.giftOutgoing ~= nil or root.giftIncoming ~= nil then
		return nil, "Corrupt"
	end
	if version == 24 or (version > 24 and root.teamSequence ~= nil) then
		if
			not profile.onboarding.completed
			or not Profile.integer(root.teamSequence, 1, 1000000000)
		then
			return nil, "Corrupt"
		end
		profile.teamSequence = root.teamSequence :: number
		if root.team ~= nil then
			local link = asMap(root.team, { "id", "origin", "ticket", "starter", "at" })
			if
				not link
				or not Team.key(link.id)
				or not Team.key(link.origin)
				or not Team.key(link.ticket)
				or type(link.starter) ~= "boolean"
				or not Profile.integer(link.at, 1, 9007199254740991)
			then
				return nil, "Corrupt"
			end
			profile.team = {
				id = link.id :: string,
				origin = link.origin :: string,
				ticket = link.ticket :: string,
				starter = link.starter :: boolean,
				at = link.at :: number,
			}
		end
		if root.teamReceipt ~= nil then
			local saved = receipt(root.teamReceipt)
			if
				not saved
				or not teamReceipt(saved)
				or (profile.team and saved.operationId == "team:" .. profile.team.id)
			then
				return nil, "Corrupt"
			end
			profile.teamReceipt = saved
		end
	elseif root.teamSequence ~= nil or root.team ~= nil or root.teamReceipt ~= nil then
		return nil, "Corrupt"
	end
	if version == 25 or (version > 25 and root.ownsCompact ~= nil) then
		if
			root.ownsCompact ~= true
			or not profile.onboarding.completed
			or (profile.movesCompleted or 0) < Move.compactUnlock
		then
			return nil, "Corrupt"
		end
		profile.ownsCompact = true
	elseif root.ownsCompact ~= nil then
		return nil, "Corrupt"
	end
	local active = profile.jobs.active
	if root.ownsProRoller ~= nil or (active and active.proRental) then
		if
			version < 26
			or not profile.onboarding.completed
			or profile.progression.paintingXP < Config.proRoller.xp
		then
			return nil, "Corrupt"
		end
		if root.ownsProRoller ~= nil then
			if root.ownsProRoller ~= true or (active and active.proRental) then
				return nil, "Corrupt"
			end
			profile.ownsProRoller = true
		end
	end
	if
		(
			(profile.renovationStage ~= nil or profile.atelier ~= nil)
			and not profile.onboarding.completed
		) or type(root.recentOperations) ~= "table"
	then
		return nil, "Corrupt"
	end
	local function readInterior(
		wallId: unknown,
		floorId: unknown,
		items: { [string]: Placement }
	): Interior?
		local wall = if type(wallId) == "string" then Finishes.byId[wallId] else nil
		local floor = if type(floorId) == "string" then Finishes.byId[floorId] else nil
		if
			not profile.onboarding.completed
			or not wall
			or wall.surface ~= "wall"
			or not floor
			or floor.surface ~= "floor"
			or not Finishes.unlocked(
				wall,
				profile.renovationStage,
				profile.shelvesBuilt,
				profile.progression.xp
			)
			or not Finishes.unlocked(
				floor,
				profile.renovationStage,
				profile.shelvesBuilt,
				profile.progression.xp
			)
		then
			return nil
		end
		return { wallFinish = wall.id, floorFinish = floor.id, placements = items }
	end
	-- v27 can first be reached while checking the tutorial wall, before
	-- the player has unlocked room finishes. Historic v15–26 always carried
	-- the pair, as do the features that create an explicit interior.
	local needsInterior = (version >= 15 and version < Profile.CHECKPOINT_SCHEMA_VERSION)
		or housing.wallFinish ~= nil
		or housing.floorFinish ~= nil
		or housing.lease ~= nil
		or housing.access ~= nil
		or hasFittedDoor
		or profile.readingLight ~= nil
		or profile.atelier ~= nil
		or profile.lampsRepaired ~= nil
		or profile.giftSequence ~= nil
		or profile.teamSequence ~= nil
		or profile.ownsCompact == true
		or profile.ownsProRoller == true
		or (active and active.proRental == true)
	if version >= 15 and needsInterior then
		local interior = readInterior(housing.wallFinish, housing.floorFinish, placements)
		if not interior then
			return nil, "Corrupt"
		end
		profile.housing.wallFinish, profile.housing.floorFinish =
			interior.wallFinish, interior.floorFinish
	elseif housing.wallFinish ~= nil or housing.floorFinish ~= nil then
		return nil, "Corrupt"
	end
	if version == 18 or (version > 18 and housing.lease ~= nil) then
		local lease = asMap(housing.lease, { "remaining", "archive" })
		local archive = if lease
			then asMap(lease.archive, { "wallFinish", "floorFinish", "placements" })
			else nil
		local saved = if archive then decodePlacements(archive.placements) else nil
		local interior = if archive and saved
			then readInterior(archive.wallFinish, archive.floorFinish, saved)
			else nil
		if
			not lease
			or not Profile.integer(lease.remaining, 0, Rental.term + Rental.grace)
			or not interior
		then
			return nil, "Corrupt"
		end
		profile.housing.lease = { remaining = lease.remaining :: number, archive = interior }
	elseif housing.lease ~= nil then
		return nil, "Corrupt"
	end
	-- v29 is a pure compatible reader, not permission to acquire a live lease.
	-- Use the decoded current AND archived housing references, never UI placement state.
	if version == Profile.OWN_WORKSHOP_SCHEMA_VERSION then
		local saved, why = Workshop.decode(
			root.ownWorkshop,
			userId,
			profile.onboarding.completed,
			history,
			function(id: string): (string?, number?, boolean)
				local item = profile.inventory[id]
				if not item then
					return nil, nil, false
				end
				return item.catalogItemId, item.modelVersion, item.doorFitted == true
			end,
			function(id: string): boolean
				local lease = profile.housing.lease
				return profile.housing.placements[id] ~= nil
					or (lease ~= nil and lease.archive.placements[id] ~= nil)
			end
		)
		if not saved then
			return nil, why or "Corrupt"
		end
		profile.ownWorkshop = saved
	end
	local recent = root.recentOperations :: { [number]: unknown }
	local count = 0
	local operations: { [string]: boolean } = {}
	for index, rawReceipt in next, recent do
		count += 1
		local r = receipt(rawReceipt)
		if
			count > Config.maxRecentOperations
			or not Profile.integer(index, 1, Config.maxRecentOperations)
			or r == nil
			or operations[r.operationId]
		then
			return nil, "Corrupt"
		end
		if r.kind == "Purchase" then
			local item = if r.itemInstanceId ~= nil
				then profile.inventory[r.itemInstanceId]
				else nil
			if
				item == nil
				or item.purchaseOperationId ~= r.operationId
				or item.catalogItemId ~= r.subjectId
				or item.paidDollars ~= -r.dollarsDelta
				or item.acquiredAt ~= r.at
			then
				return nil, "Corrupt"
			end
		elseif version >= 24 and teamReceipt(r) then
			if
				profile.teamReceipt == nil
				or (profile.team and r.operationId == "team:" .. profile.team.id)
			then
				return nil, "Corrupt"
			end
		elseif
			r.operationId == "project:reading-nook-v1"
			or r.operationId == "project:" .. Config.atelierProject.id
		then
			local proof = if r.operationId == "project:reading-nook-v1"
				then profile.renovationReceipt
				elseif profile.atelier then profile.atelier.receipt
				else nil
			if
				not proof
				or r.subjectId ~= proof.subjectId
				or r.dollarsDelta ~= proof.dollarsDelta
				or r.xpDelta ~= proof.xpDelta
				or r.at ~= proof.at
			then
				return nil, "Corrupt"
			end
		elseif r.operationId ~= "job:" .. r.subjectId then
			local kit, serial = string.match(r.operationId, "^(%a+):([1-9]%d*)$")
			local built = if kit == "move"
				then profile.movesCompleted
				elseif kit == "door" then profile.doorsRepaired
				elseif kit == "lamp" then profile.lampsRepaired
				elseif kit == "parcel" then profile.parcelsDelivered
				elseif kit == "cabinet" then profile.cabinetsBuilt
				elseif kit == "shelf" then profile.shelvesBuilt
				else profile.stoolsBuilt
			if
				(
					kit ~= "stool"
					and kit ~= "shelf"
					and kit ~= "cabinet"
					and kit ~= "parcel"
					and kit ~= "door"
					and kit ~= "lamp"
					and kit ~= "move"
				)
				or r.subjectId ~= (if kit == "move"
					then "furniture-move-v1"
					elseif kit == "door" then "door-repair-v1"
					elseif kit == "lamp" then "lamp-repair-v1"
					elseif kit == "parcel" then "bike-parcel-v1"
					else "assembly-" .. kit .. "-v1")
				or not Profile.integer(tonumber(serial), 1, built or 0)
			then
				return nil, "Corrupt"
			end
		end
		local currentJob = profile.jobs.active
		if
			r.kind == "Reward"
			and currentJob ~= nil
			and r.operationId == "job:" .. currentJob.id
		then
			local proof = currentJob.receipt
			if
				currentJob.status ~= "Completed"
				or proof == nil
				or proof.operationId ~= r.operationId
				or proof.dollarsDelta ~= r.dollarsDelta
				or proof.xpDelta ~= r.xpDelta
				or proof.at ~= r.at
			then
				return nil, "Corrupt"
			end
		end
		operations[r.operationId] = true
		profile.recentOperations[index] = r
	end
	for index = 1, count do
		if profile.recentOperations[index] == nil then
			return nil, "Corrupt"
		end
	end
	return profile, nil
end

function Profile.advanceRenovation(profile: Profile, nextStage: "Materials" | "Delivered"): boolean
	if not profile.onboarding.completed then
		return false
	end
	if
		(nextStage == "Materials" and profile.renovationStage == nil)
		or (nextStage == "Delivered" and profile.renovationStage == "Materials")
	then
		profile.renovationStage = nextStage
		profile.schemaVersion = math.max(11, profile.schemaVersion)
		return true
	end
	return false
end

function Profile.startAtelier(profile: Profile): boolean
	if profile.atelier or not profile.onboarding.completed then
		return false
	end
	local room = profile.housing
	room.wallFinish, room.floorFinish =
		room.wallFinish or "wallLinen", room.floorFinish or "floorOak"
	profile.schemaVersion, profile.atelier =
		math.max(21, profile.schemaVersion), { stage = "Assemble" }
	return true
end

function Profile.fitAtelier(profile: Profile, work: Assembly.State, layout: AtelierLayout): boolean
	local project = profile.atelier
	if
		not project
		or project.stage ~= "Assemble"
		or work.kit ~= "cabinet"
		or work.step ~= Assembly.checkStep("cabinet") + 1
		or (layout ~= "Easel" and layout ~= "Supplies")
	then
		return false
	end
	project.stage, project.layout = "Collect", layout
	return true
end

function Profile.stockAtelier(profile: Profile): boolean
	local project = profile.atelier
	if not project or project.stage ~= "Collect" then
		return false
	end
	project.stage = "Ready"
	return true
end

function Profile.installNookShelf(
	profile: Profile,
	work: Assembly.State,
	light: ReadingLight
): boolean
	if
		profile.renovationStage ~= "Painted"
		or (light ~= "Warm" and light ~= "Cool")
		or work.kit ~= "shelf"
		or work.step ~= Assembly.checkStep("shelf") + 1
	then
		return false
	end
	local room = profile.housing
	room.wallFinish, room.floorFinish =
		room.wallFinish or "wallLinen", room.floorFinish or "floorOak"
	profile.schemaVersion, profile.renovationStage, profile.readingLight =
		math.max(20, profile.schemaVersion), "Furnished", light
	profile.nookLightTested = false
	return true
end

function Profile.finishNookLight(profile: Profile, work: Lamp.Work): boolean
	if
		profile.renovationStage ~= "Furnished"
		or profile.nookLightTested ~= false
		or work.stage ~= "Submit"
	then
		return false
	end
	profile.nookLightTested = true
	return true
end

function Profile.fitDividerDoor(
	profile: Profile,
	id: string,
	fitted: boolean,
	revision: number
): boolean
	local item, room = profile.inventory[id], profile.housing
	if
		not item
		or item.catalogItemId ~= "oak-divider-v1"
		or item.modelVersion ~= 1
		or not profile.onboarding.completed
		or not room.placements[id]
		or room.revision ~= revision
		or (item.doorFitted == true) == fitted
		or profile.revision >= 9007199254740991
		or room.revision >= 9007199254740991
	then
		return false
	end
	item.doorFitted = if fitted then true else nil
	room.wallFinish, room.floorFinish =
		room.wallFinish or "wallLinen", room.floorFinish or "floorOak"
	profile.schemaVersion = math.max(16, profile.schemaVersion)
	room.revision += 1
	profile.revision += 1
	return true
end

function Profile.setRoomFinish(profile: Profile, id: string, revision: number): (boolean, string?)
	local sample = Finishes.byId[id]
	if
		not profile.onboarding.completed
		or not sample
		or not Finishes.unlocked(
			sample,
			profile.renovationStage,
			profile.shelvesBuilt,
			profile.progression.xp
		)
	then
		return false, "FinishLocked"
	end
	local room = profile.housing
	if not Profile.integer(revision, 0, 9007199254740991) then
		return false, "StaleRevision"
	end
	local wall, floor = room.wallFinish or "wallLinen", room.floorFinish or "floorOak"
	if id == wall or id == floor then
		return true, nil
	end
	if room.revision ~= revision then
		return false, "StaleRevision"
	end
	if room.revision >= 9007199254740991 or profile.revision >= 9007199254740991 then
		return false, "LimitReached"
	end
	room.wallFinish = if sample.surface == "wall" then id else wall
	room.floorFinish = if sample.surface == "floor" then id else floor
	profile.schemaVersion = math.max(15, profile.schemaVersion)
	room.revision += 1
	profile.revision += 1
	return true, nil
end

function Profile.chooseVehicle(profile: Profile, kind: string): boolean
	if profile.starterVehicle or (kind ~= "Bike" and kind ~= "Scooter") then
		return false
	end
	profile.starterVehicle, profile.schemaVersion = kind, math.max(10, profile.schemaVersion)
	return true
end

function Profile.copy(profile: Profile, history: Workshop.History?): Profile
	local copy, reason = Profile.decode(profile, profile.userId, history)
	assert(copy ~= nil, reason or "Invalid profile")
	return copy
end

function Profile.setRoomAccess(profile: Profile, mode: Access.Mode): boolean
	local room = profile.housing
	if
		not profile.onboarding.completed
		or not Access.decode(mode)
		or (room.access or "Private") == mode
	then
		return false
	end
	room.wallFinish, room.floorFinish =
		room.wallFinish or "wallLinen", room.floorFinish or "floorOak"
	room.access, profile.schemaVersion = mode, math.max(22, profile.schemaVersion)
	return true
end

function Profile.joinTeam(profile: Profile, sequence: number, link: TeamLink): boolean
	if
		not profile.onboarding.completed
		or profile.team ~= nil
		or not Profile.integer(sequence, 1, 1000000000)
		or (profile.teamSequence or 0) + 1 ~= sequence
		or not Team.key(link.id)
		or not Team.key(link.origin)
		or not Team.key(link.ticket)
		or not Profile.integer(link.at, 1, 9007199254740991)
	then
		return false
	end
	local room = profile.housing
	room.wallFinish, room.floorFinish =
		room.wallFinish or "wallLinen", room.floorFinish or "floorOak"
	profile.schemaVersion, profile.teamSequence, profile.team =
		math.max(24, profile.schemaVersion), sequence, table.clone(link)
	return true
end

return table.freeze(Profile)

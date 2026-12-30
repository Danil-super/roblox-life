--!strict
-- Pure server rules. Call only on an exclusively owned, validated profile.
-- Persistence must commit the entire resulting profile atomically before acknowledging success.
local Profile = require("./Profile")
local Move = require("./MovingJob")
local Repair = require("./DoorRepair")
local Config = require("./EconomyConfig")
local Assembly = require("./StoolAssembly")
local Team = require("./TeamProject")
type ProfileData = Profile.Profile
type Receipt = Profile.Receipt
local Economy = {}
local LIMIT = 1000000000

local function totalFunds(profile: ProfileData): number
	local outgoing = profile.giftOutgoing
	return profile.wallet.dollars + (if outgoing then outgoing.dollars else 0)
end

local function record(profile: ProfileData, receipt: Receipt): Receipt
	table.insert(profile.recentOperations, table.clone(receipt))
	if #profile.recentOperations > Config.maxRecentOperations then
		table.remove(profile.recentOperations, 1)
	end
	profile.revision += 1
	return table.clone(receipt)
end

function Economy.perfectTip(templateId: string): number
	local contract, reward = Config.contracts[templateId], Config.rewards[templateId]
	return if contract
			and reward
			and contract.minXP >= 120
		then math.floor(reward.dollars * Config.perfectTipPercent / 100)
		else 0
end

function Economy.rollerOptions(profile: ProfileData, job: Profile.Job): boolean
	return profile.onboarding.completed
		and profile.progression.paintingXP >= Config.proRoller.xp
		and job.sequence > profile.jobs.settledSequence
		and job.status ~= "Completed"
		and job.status ~= "Abandoned"
		and Config.rewards[job.templateId] ~= nil
end

function Economy.acquireRoller(profile: ProfileData, jobId: string, buy: boolean): boolean
	local job = profile.jobs.active
	local price = if buy then Config.proRoller.buy else Config.proRoller.rent
	if
		not job
		or job.id ~= jobId
		or not Economy.rollerOptions(profile, job)
		or profile.ownsProRoller
		or job.proRental
		or profile.wallet.dollars < price
	then
		return false
	end
	local room = profile.housing
	room.wallFinish, room.floorFinish =
		room.wallFinish or "wallLinen", room.floorFinish or "floorOak"
	profile.wallet.dollars -= price
	profile.schemaVersion = math.max(26, profile.schemaVersion)
	if buy then
		profile.ownsProRoller = true
	else
		job.proRental = true
	end
	return true
end

function Economy.completeJob(
	profile: ProfileData,
	jobId: string,
	now: number,
	perfect: boolean?
): (Receipt?, string?)
	if
		not Profile.identifier(jobId)
		or #jobId > 80
		or not Profile.integer(now, 0, 9007199254740991)
	then
		return nil, "InvalidRequest"
	end
	local job = profile.jobs.active
	if job == nil or job.id ~= jobId then
		return nil, "WrongJob"
	end
	if job.status == "Completed" and job.receipt ~= nil then
		return table.clone(job.receipt), nil
	end
	if job.status ~= "ReadyForInspection" or job.sequence <= profile.jobs.settledSequence then
		return nil, "NotReady"
	end
	local reward = Config.rewards[job.templateId]
	if reward == nil then
		return nil, "UnknownTemplate"
	end
	local dollars = reward.dollars
		+ (if perfect == true then Economy.perfectTip(job.templateId) else 0)
	if
		profile.revision >= 9007199254740991
		or totalFunds(profile) + dollars > Config.maxDollars
		or profile.progression.xp + reward.xp > LIMIT
		or profile.progression.paintingXP + reward.xp > LIMIT
		or profile.progression.reputation + reward.reputation > LIMIT
	then
		return nil, "LimitReached"
	end
	local receipt: Receipt = {
		operationId = "job:" .. jobId,
		kind = "Reward",
		subjectId = jobId,
		dollarsDelta = dollars,
		xpDelta = reward.xp,
		at = now,
	}
	-- No yielding between checks, money and permanent completion proof.
	profile.wallet.dollars += dollars
	profile.progression.xp += reward.xp
	profile.progression.paintingXP += reward.xp
	profile.progression.reputation += reward.reputation
	profile.jobs.completedCount += 1
	profile.jobs.settledSequence = job.sequence
	job.status, job.receipt = "Completed", table.clone(receipt)
	job.checkpoint, job.proRental = nil, nil
	if not profile.onboarding.completed and profile.onboarding.step ~= "PLACE" then
		profile.onboarding.step = "BUY"
	end
	return record(profile, receipt), nil
end

-- The per-profile sequence survives receipt eviction and a lost acknowledgement.
function Economy.assemblyKinds(profile: ProfileData): number
	return (if (profile.stoolsBuilt or 0) > 0 then 1 else 0)
		+ (if (profile.shelvesBuilt or 0) > 0 then 1 else 0)
		+ (if (profile.cabinetsBuilt or 0) > 0 then 1 else 0)
end
function Economy.assemblyCount(profile: ProfileData, kit: string): number
	return if kit == "cabinet"
		then profile.cabinetsBuilt or 0
		elseif kit == "shelf" then profile.shelvesBuilt or 0
		else profile.stoolsBuilt or 0
end

function Economy.professionXP(
	profile: ProfileData
): { assembly: number, repair: number, transport: number }
	local points = Config.professionXP
	return {
		assembly = (profile.stoolsBuilt or 0) * points.stool
			+ (profile.shelvesBuilt or 0) * points.shelf
			+ (profile.cabinetsBuilt or 0) * points.cabinet,
		repair = (profile.doorsRepaired or 0) * points.door
			+ (profile.lampsRepaired or 0) * points.lamp,
		transport = (profile.parcelsDelivered or 0) * points.parcel
			+ (profile.movesCompleted or 0) * points.move,
	}
end

type DistrictReward = { id: string, kind: string, dollars: number, xp: number, next: string }
local districtReceipts: { [string]: string } = {
	["assembly-stool-v1"] = "Workshop",
	["assembly-shelf-v1"] = "Workshop",
	["assembly-cabinet-v1"] = "Workshop",
	["door-repair-v1"] = "Repair",
	["lamp-repair-v1"] = "Lamp",
	["bike-parcel-v1"] = "Courier",
	["furniture-move-v1"] = "Moving",
}
table.freeze(districtReceipts)

function Economy.lastDistrictReward(profile: ProfileData): DistrictReward?
	for index = #profile.recentOperations, 1, -1 do
		local receipt = profile.recentOperations[index]
		local kind = districtReceipts[receipt.subjectId]
		if receipt.kind == "Reward" and kind then
			local nextKind = kind
			if kind == "Repair" and profile.lampsRepaired == nil then
				nextKind = "Lamp"
			elseif kind == "Courier" and profile.movesCompleted == nil then
				nextKind = "Moving"
			end
			return {
				id = receipt.operationId,
				kind = kind,
				dollars = receipt.dollarsDelta,
				xp = receipt.xpDelta,
				next = nextKind,
			}
		end
	end
	return nil
end

function Economy.assemblyCommission(profile: ProfileData): (Assembly.Kit?, number)
	local sequence = (profile.stoolsBuilt or 0)
		+ (profile.shelvesBuilt or 0)
		+ (profile.cabinetsBuilt or 0)
		+ 1
	return if Economy.assemblyKinds(profile) == 3
		then Assembly.commission(profile.userId, sequence)
		else nil,
		sequence
end
function Economy.assemblyDollars(kit: string, mistakes: number, commission: boolean?): number
	local pay = Config.assemblyPay[kit]
	return pay.dollars
		+ (
			if mistakes == 0
				then pay.cleanBonus + (if commission then Config.assemblyCommission.dollars else 0)
				else 0
		)
end
function Economy.deliverAssembly(
	profile: ProfileData,
	kit: string,
	sequence: number,
	mistakes: number,
	now: number,
	commission: boolean?
): boolean
	if
		not Profile.integer(sequence, 1, LIMIT)
		or not Profile.integer(mistakes, 0, 999)
		or not Profile.integer(now, 0, 9007199254740991)
	then
		return false
	end
	local pay = Config.assemblyPay[kit]
	if not pay or (commission and Economy.assemblyCommission(profile) ~= kit) then
		return false
	end
	local count = Economy.assemblyCount(profile, kit)
	if sequence ~= count + 1 then
		return false
	end
	local dollars = Economy.assemblyDollars(kit, mistakes, commission)
	local xp = pay.xp + (if commission and mistakes == 0 then Config.assemblyCommission.xp else 0)
	if
		totalFunds(profile) + dollars > Config.maxDollars
		or profile.progression.xp + xp > LIMIT
		or profile.progression.reputation + Config.reputationPerOrder > LIMIT
		or profile.revision >= 9007199254740991
	then
		return false
	end
	if kit == "cabinet" then
		profile.schemaVersion, profile.cabinetsBuilt = math.max(6, profile.schemaVersion), sequence
	elseif kit == "shelf" then
		profile.schemaVersion, profile.shelvesBuilt = math.max(5, profile.schemaVersion), sequence
	else
		profile.schemaVersion, profile.stoolsBuilt = math.max(4, profile.schemaVersion), sequence
	end
	profile.wallet.dollars += dollars
	profile.progression.xp += xp
	profile.progression.reputation += Config.reputationPerOrder
	record(profile, {
		operationId = kit .. ":" .. tostring(sequence),
		kind = "Reward",
		subjectId = "assembly-" .. kit .. "-v1",
		dollarsDelta = dollars,
		xpDelta = xp,
		at = now,
	})
	return true
end

function Economy.completeNook(profile: ProfileData, now: number): boolean
	local pay = Config.nookPay
	if
		profile.renovationStage ~= "Furnished"
		or profile.nookLightTested == false
		or profile.renovationReceipt
		or not Profile.integer(now, 0, 9007199254740991)
		or profile.revision >= 9007199254740991
		or totalFunds(profile) + pay.dollars > Config.maxDollars
		or profile.progression.xp + pay.xp > LIMIT
		or profile.progression.reputation + Config.reputationPerOrder > LIMIT
	then
		return false
	end
	profile.wallet.dollars += pay.dollars
	profile.progression.xp += pay.xp
	profile.progression.reputation += Config.reputationPerOrder
	profile.renovationStage, profile.schemaVersion =
		"Completed", math.max(14, profile.schemaVersion)
	profile.renovationReceipt = record(profile, {
		operationId = "project:reading-nook-v1",
		kind = "Reward",
		subjectId = "reading-nook-v1",
		dollarsDelta = pay.dollars,
		xpDelta = pay.xp,
		at = now,
	})
	return true
end

function Economy.completeAtelier(profile: ProfileData, now: number): boolean
	local project, pay = profile.atelier, Config.atelierProject
	if
		not project
		or project.stage ~= "Ready"
		or project.receipt
		or not Profile.integer(now, 0, 9007199254740991)
		or profile.revision >= 9007199254740991
		or totalFunds(profile) + pay.dollars > Config.maxDollars
		or profile.progression.xp + pay.xp > LIMIT
		or profile.progression.reputation + Config.reputationPerOrder > LIMIT
	then
		return false
	end
	profile.wallet.dollars += pay.dollars
	profile.progression.xp += pay.xp
	profile.progression.reputation += Config.reputationPerOrder
	project.stage = "Completed"
	project.receipt = record(profile, {
		operationId = "project:" .. pay.id,
		kind = "Reward",
		subjectId = pay.id,
		dollarsDelta = pay.dollars,
		xpDelta = pay.xp,
		at = now,
	})
	return true
end

local function settleService(
	profile: ProfileData,
	sequence: number,
	now: number,
	kind: "parcel" | "door" | "move" | "lamp",
	advanced: boolean?,
	personalVan: boolean?
): boolean
	local door = kind == "door"
	if not Profile.integer(sequence, 1, LIMIT) then
		return false
	end
	local pay = if kind == "move"
		then (if advanced then Move.generated(profile.userId, sequence) else Move.order(sequence))
		elseif door then Repair.pay(sequence, advanced)
		elseif kind == "lamp" then Config.lampPay
		else Config.parcelTerms(sequence)
	local dollars = pay.dollars + (if kind == "move" and personalVan then Move.rent else 0)
	local previous = if kind == "move"
		then profile.movesCompleted
		elseif door then profile.doorsRepaired
		elseif kind == "lamp" then profile.lampsRepaired
		else profile.parcelsDelivered
	if
		sequence ~= (previous or 0) + 1
		or not Profile.integer(now, 0, 9007199254740991)
		or profile.revision >= 9007199254740991
		or totalFunds(profile) + dollars > Config.maxDollars
		or profile.progression.xp + pay.xp > LIMIT
		or profile.progression.reputation + Config.reputationPerOrder > LIMIT
	then
		return false
	end
	if kind == "move" then
		profile.schemaVersion, profile.movesCompleted = math.max(9, profile.schemaVersion), sequence
	elseif kind == "lamp" then
		profile.schemaVersion, profile.lampsRepaired = math.max(19, profile.schemaVersion), sequence
		profile.housing.wallFinish = profile.housing.wallFinish or "wallLinen"
		profile.housing.floorFinish = profile.housing.floorFinish or "floorOak"
	elseif door then
		profile.schemaVersion, profile.doorsRepaired = math.max(8, profile.schemaVersion), sequence
	else
		profile.schemaVersion, profile.parcelsDelivered =
			math.max(7, profile.schemaVersion), sequence
	end
	profile.wallet.dollars += dollars
	profile.progression.xp += pay.xp
	profile.progression.reputation += Config.reputationPerOrder
	record(profile, {
		operationId = kind .. ":" .. tostring(sequence),
		kind = "Reward",
		subjectId = if kind == "move"
			then "furniture-move-v1"
			elseif door then "door-repair-v1"
			elseif kind == "lamp" then "lamp-repair-v1"
			else "bike-parcel-v1",
		dollarsDelta = dollars,
		xpDelta = pay.xp,
		at = now,
	})
	return true
end

function Economy.deliverParcel(profile: ProfileData, sequence: number, now: number): boolean
	return settleService(profile, sequence, now, "parcel")
end

function Economy.completeMove(
	profile: ProfileData,
	sequence: number,
	now: number,
	straps: boolean?,
	personalVan: boolean?
): boolean
	if
		personalVan
		and (
			not profile.ownsCompact
			or straps
			or not Profile.integer(sequence, 1, LIMIT)
			or not Move.canUseCompact(Move.order(sequence))
		)
	then
		return false
	end
	if
		straps
		and (
			not Profile.integer(sequence, 1, LIMIT)
			or not Move.generated(profile.userId, sequence).straps
		)
	then
		return false
	end
	return settleService(profile, sequence, now, "move", straps, personalVan)
end

function Economy.buyCompact(profile: ProfileData): boolean
	if
		profile.ownsCompact
		or not profile.onboarding.completed
		or (profile.movesCompleted or 0) < Move.compactUnlock
		or profile.wallet.dollars < Move.compactPrice
	then
		return false
	end
	local room = profile.housing
	room.wallFinish, room.floorFinish =
		room.wallFinish or "wallLinen", room.floorFinish or "floorOak"
	profile.wallet.dollars -= Move.compactPrice
	profile.ownsCompact, profile.schemaVersion = true, math.max(25, profile.schemaVersion)
	return true
end

function Economy.repairLamp(profile: ProfileData, sequence: number, now: number): boolean
	return profile.onboarding.completed
		and (profile.doorsRepaired or 0) > 0
		and settleService(profile, sequence, now, "lamp")
end

function Economy.repairDoor(
	profile: ProfileData,
	sequence: number,
	now: number,
	precision: boolean?
): boolean
	if
		precision
		and (
			not Profile.integer(sequence, 1, LIMIT)
			or Repair.generated(profile.userId, sequence).notches ~= 4
		)
	then
		return false
	end
	return settleService(profile, sequence, now, "door", precision)
end

function Economy.settleTeam(
	profile: ProfileData,
	id: string,
	ticket: string,
	units: number,
	now: number
): boolean
	local link = profile.team
	if
		not link
		or link.id ~= id
		or link.ticket ~= ticket
		or not Profile.integer(units, 0, Team.units)
		or not Profile.integer(now, 0, 9007199254740991)
	then
		return false
	end
	local dollars, xp = units * Team.dollarsPerUnit, units * Team.xpPerUnit
	if totalFunds(profile) + dollars > Config.maxDollars or profile.progression.xp + xp > LIMIT then
		return false
	end
	profile.team = nil
	if units == 0 then
		return true
	end
	profile.wallet.dollars += dollars
	profile.progression.xp += xp
	profile.teamReceipt = record(profile, {
		operationId = "team:" .. id,
		kind = "Reward",
		subjectId = Team.template,
		dollarsDelta = dollars,
		xpDelta = xp,
		at = now,
	})
	return true
end

-- The durable local acquisition record is sufficient to reconstruct an
-- already confirmed purchase, even after recent receipt history rolls over.
-- This constructor performs no read/write or payment authorization.
function Economy.ownedPurchaseReceipt(itemId: string, item: Profile.Item): Receipt
	return {
		operationId = item.purchaseOperationId,
		kind = "Purchase",
		subjectId = item.catalogItemId,
		dollarsDelta = -item.paidDollars,
		xpDelta = 0,
		itemInstanceId = itemId,
		at = item.acquiredAt,
	}
end

function Economy.purchase(
	profile: ProfileData,
	requestId: string,
	catalogId: string,
	itemInstanceId: string,
	now: number
): (Receipt?, string?)
	if
		not Profile.identifier(requestId)
		or #requestId > 80
		or not Profile.identifier(catalogId)
		or not Profile.identifier(itemInstanceId)
		or not Profile.integer(now, 0, 9007199254740991)
	then
		return nil, "InvalidRequest"
	end
	local operationId = "purchase:" .. requestId
	local count = if profile.giftIncoming then 1 else 0
	for ownedId, item in profile.inventory do
		count += 1
		if item.purchaseOperationId == operationId then
			if item.catalogItemId ~= catalogId then
				return nil, "OperationConflict"
			end
			return Economy.ownedPurchaseReceipt(ownedId, item), nil
		end
	end
	local product = Config.catalog[catalogId]
	if product == nil then
		return nil, "UnknownProduct"
	end
	if count >= Config.maxItems or profile.inventory[itemInstanceId] ~= nil then
		return nil, "InventoryConflict"
	end
	if profile.revision >= 9007199254740991 then
		return nil, "LimitReached"
	end
	if profile.wallet.dollars < product.dollars then
		return nil, "InsufficientFunds"
	end
	local receipt: Receipt = {
		operationId = operationId,
		kind = "Purchase",
		subjectId = catalogId,
		dollarsDelta = -product.dollars,
		xpDelta = 0,
		itemInstanceId = itemInstanceId,
		at = now,
	}
	profile.wallet.dollars -= product.dollars
	profile.inventory[itemInstanceId] = {
		catalogItemId = catalogId,
		modelVersion = product.modelVersion,
		acquiredAt = now,
		purchaseOperationId = operationId,
		paidDollars = product.dollars,
	}
	if not profile.onboarding.completed then
		profile.onboarding.step = "PLACE"
	end
	return record(profile, receipt), nil
end

return Economy

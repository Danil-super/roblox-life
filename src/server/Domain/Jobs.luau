--!strict
local Profile = require("./Profile")
local Economy = require("./Economy")
local Painting = require("./Painting")
local Config = require("./EconomyConfig")
export type Offer = {
	id: string,
	rotating: boolean?,
	titleKey: string,
	briefKey: string,
	colorId: string,
	requiredXP: number,
	unlocked: boolean,
	reward: number,
	xp: number,
	perfectBonus: number,
	clientKey: string,
	secondaryColorId: string?,
	needsCleaning: boolean,
	coverFurniture: boolean?,
	primerRequired: boolean?,
	secondCoatWall: number?,
}
local Jobs = {}
function Jobs.needsCleaning(templateId: string): boolean
	local contract = Config.contracts[templateId]
	return contract ~= nil and contract.minXP >= 120
end
local function neighborhoodOffer(p: Profile.Profile?): string?
	if not p or not p.onboarding.completed or p.progression.paintingXP < Config.neighborhoodXP then
		return nil
	end
	local count = #Config.neighborhood
	return Config.neighborhood[(p.userId % count + p.jobs.completedCount % count) % count + 1]
end
function Jobs.offerError(p: Profile.Profile, id: string): string?
	local contract = Config.contracts[id]
	if not contract or (not contract.offered and neighborhoodOffer(p) ~= id) then
		return "UnknownOffer"
	end
	return if p.progression.paintingXP < contract.minXP then "OfferLocked" else nil
end
function Jobs.needsFurnitureCover(p: Profile.Profile?, id: string, enabled: boolean?): boolean
	return enabled == true
		and p ~= nil
		and p.onboarding.completed
		and (id == "paint-sunroom-v1" or id == "paint-atelier-v1")
end
function Jobs.needsPrimer(p: Profile.Profile?, id: string, enabled: boolean?): boolean
	return enabled == true and p ~= nil and p.onboarding.completed and id == "paint-atelier-v1"
end
function Jobs.needsSecondCoat(p: Profile.Profile?, id: string, enabled: boolean?): boolean
	return enabled == true and p ~= nil and p.onboarding.completed and id == "paint-sunroom-v1"
end
function Jobs.offers(
	p: Profile.Profile?,
	advancedCover: boolean?,
	advancedPrimer: boolean?,
	advancedSecondCoat: boolean?
): { Offer }
	local result: { Offer } = {}
	local neighborhood = neighborhoodOffer(p)
	for id, contract in Config.contracts do
		if contract.offered or id == neighborhood then
			local reward = Config.rewards[id]
			table.insert(result, {
				id = id,
				rotating = if id == neighborhood then true else nil,
				titleKey = contract.titleKey,
				briefKey = contract.briefKey,
				colorId = contract.colorId,
				requiredXP = contract.minXP,
				unlocked = p ~= nil and p.progression.paintingXP >= contract.minXP,
				reward = reward.dollars,
				xp = reward.xp,
				perfectBonus = Economy.perfectTip(id),
				clientKey = contract.clientKey,
				secondaryColorId = contract.secondaryColorId,
				needsCleaning = Jobs.needsCleaning(id),
				coverFurniture = if Jobs.needsFurnitureCover(p, id, advancedCover)
					then true
					else nil,
				primerRequired = if Jobs.needsPrimer(p, id, advancedPrimer) then true else nil,
				secondCoatWall = if Jobs.needsSecondCoat(p, id, advancedSecondCoat) then 2 else nil,
			})
		end
	end
	table.sort(result, function(a: Offer, b: Offer): boolean
		return if a.requiredXP == b.requiredXP then a.id < b.id else a.requiredXP < b.requiredXP
	end)
	return result
end
local function accept(p: Profile.Profile, id: string, templateId: string): boolean
	local old = p.jobs.active
	local contract = Config.contracts[templateId]
	if
		not Profile.identifier(id)
		or contract == nil
		or p.progression.paintingXP < contract.minXP
		or #id > 80
		or p.jobs.issuedSequence >= 1000000000
		or (
			old ~= nil
			and (old.id == id or (old.status ~= "Completed" and old.status ~= "Abandoned"))
		)
	then
		return false
	end
	p.jobs.issuedSequence += 1
	p.jobs.active = {
		id = id,
		sequence = p.jobs.issuedSequence,
		templateId = templateId,
		status = "Accepted",
	}
	if p.onboarding.step == "INTRO" or p.onboarding.step == "JOB_LIST" then
		p.onboarding.step = "NAVIGATE"
	end
	p.revision += 1
	return true
end
function Jobs.accept(p: Profile.Profile, id: string, offerId: string?): boolean
	local templateId = offerId or "paint-tutorial-v1"
	return Jobs.offerError(p, templateId) == nil and accept(p, id, templateId)
end
function Jobs.startNook(p: Profile.Profile, id: string): boolean
	return p.onboarding.completed
		and p.renovationStage == "Delivered"
		and accept(p, id, "paint-nook-v1")
end
function Jobs.cancel(p: Profile.Profile, id: string): boolean
	local job = p.jobs.active
	if job == nil or job.id ~= id or job.status == "Completed" then
		return false
	end
	job.status, job.checkpoint, job.proRental = "Abandoned", nil, nil
	p.jobs.settledSequence = job.sequence
	p.revision += 1
	return true
end
local function improvesMask(original: string, updated: string): boolean
	if original == updated then
		return false
	end
	for i = 1, #original do
		if original:sub(i, i) == "1" and updated:sub(i, i) ~= "1" then
			return false
		end
	end
	return true
end
function Jobs.checkpoint(p: Profile.Profile, work: Painting.State, now: number): boolean
	local job = p.jobs.active
	if
		job == nil
		or job.id ~= work.jobId
		or job.status == "Completed"
		or job.status == "Abandoned"
	then
		return false
	end
	local contract = Config.contracts[job.templateId]
	if contract == nil or Painting.total(work) ~= (if contract.secondaryColorId then 2 else 1) then
		return false
	end
	local color = if Painting.surface(work) == 2
		then contract.secondaryColorId
		else contract.colorId
	if work.config.colorId ~= color then
		return false
	end
	local saved = Painting.checkpoint(work, now)
	if saved == nil then
		return false
	end
	local previous = job.checkpoint
	local touchUpBase = work.touchUpBase
	if previous and Painting.validCheckpoint(work, previous) then
		local expected = #previous.masks + (if touchUpBase then 0 else 1)
		if #saved.masks ~= expected then
			return false
		end
		for i, mask in previous.masks do
			if touchUpBase and i == expected then
				if touchUpBase ~= mask or not improvesMask(mask, saved.masks[i]) then
					return false
				end
			elseif saved.masks[i] ~= mask then
				return false
			end
		end
	elseif touchUpBase or #saved.masks ~= 1 then
		return false
	end
	job.checkpoint = saved
	p.schemaVersion = math.max(p.schemaVersion, Profile.CHECKPOINT_SCHEMA_VERSION)
	p.revision += 1
	return true
end
function Jobs.submit(
	p: Profile.Profile,
	work: Painting.State,
	now: number,
	eligible: boolean
): boolean
	local job = p.jobs.active
	if not eligible or job == nil or job.id ~= work.jobId or job.status == "Abandoned" then
		return false
	end
	if job.status == "Completed" then
		return Economy.completeJob(p, job.id, now) ~= nil
	end
	local contract = Config.contracts[job.templateId]
	local total = if contract and contract.secondaryColorId then 2 else 1
	if not Painting.allReady(work) or Painting.total(work) ~= total then
		return false
	end
	local finish = Painting.finish(work)
	if finish == nil then
		return false
	end
	if job.templateId == "paint-nook-v1" then
		if
			p.renovationStage ~= "Delivered"
			or work.config.colorId ~= "mint"
			or finish.columns ~= 12
			or finish.rows ~= 8
		then
			return false
		end
		p.renovationStage, p.renovationMask, p.schemaVersion =
			"Painted", finish.masks[1], math.max(12, p.schemaVersion)
		p.jobs.settledSequence, p.jobs.active = job.sequence, nil
		p.revision += 1
		return true
	end
	local old = job.status
	job.status = "ReadyForInspection"
	local perfect = true
	for _, mask in finish.masks do
		perfect = perfect and string.find(mask, "0", 1, true) == nil
	end
	if Economy.completeJob(p, job.id, now, perfect) == nil then
		job.status = old
		return false
	end
	job.finish = finish
	return true
end
return Jobs

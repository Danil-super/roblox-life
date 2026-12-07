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
}
local Jobs = {}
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
function Jobs.offers(p: Profile.Profile?): { Offer }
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
	job.status, job.proRental = "Abandoned", nil
	p.jobs.settledSequence = job.sequence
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

--!strict
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local RoadDrive = require("./RoadDrive")
local Profiles = require("./ProfileService")
local Economy = require("./Domain/Economy")
local Config = require("./Domain/EconomyConfig")
local Scene = require("./CourierScene")
local Profile = require("./Domain/Profile")
local Move = require("./Domain/MovingJob")
local Plans = require("./Domain/DistrictPlan")
local RoutePlan = require(RS.Shared.RouteWorkPlan)
local OfferPreview = require(RS.Shared.DistrictOfferPreview)
local Service = {}
type AbandonHandler = (string) -> ()
type AbandonMap = { [Player]: AbandonHandler? }
function Service.start(profiles: Profiles.API)
	local remote = RS:WaitForChild("DistrictJobCommand")
	assert(remote:IsA("RemoteEvent"), "District job command missing")
	local abandon: AbandonMap = {}
	local movingAbandon: AbandonMap = {}
	local function attachRoute(owner: Player, moving: boolean)
		local kind = if moving then "Moving" else "Courier"
		local home = profiles.home(owner)
		if not home or home.model:FindFirstChild(kind) then
			return
		end
		local profile = profiles.read(owner)
		if not profile or not profile.onboarding.completed then
			return
		end
		local base = home.origin
		local baseAddress = (if moving then 201 else 101)
			+ math.round(base.X / 64)
			+ 4 * math.round(base.Z / 128)
		local address = baseAddress
		local folder = Instance.new("Folder")
		folder:SetAttribute("Address", address)
		if moving then
			folder:SetAttribute("Rent", Move.rent)
		end
		folder.Name, folder.Parent = kind, home.model
		local depot = Scene.post(
			folder,
			"Pickup",
			base + (if moving then Vector3.new(16, 0, 27) else Vector3.new(5, 0, 18)),
			if moving then "MOVE" else "POST"
		)
		local nearPost = Scene.post(
			folder,
			"Recipient",
			base + Vector3.new(51, 0, if moving then 46 else 30),
			"№" .. address
		)
		local farPost = if moving
			then nil
			else Scene.post(
				folder,
				"AcrossRecipient",
				base + Vector3.new(40, 0, 49),
				"№" .. (baseAddress + 200)
			)
		nearPost:SetAttribute("RecipientAddress", baseAddress)
		if farPost then
			farPost:SetAttribute("RecipientAddress", baseAddress + 200)
		end
		local destination = nearPost
		local start = CFrame.new(
			base + (if moving then Vector3.new(12, 2.02, 40) else Vector3.new(5, 2.02, 35))
		) * CFrame.Angles(0, -math.pi / 2, 0)
		local vehicle: (Instance, CFrame) -> (VehicleSeat, BasePart) = if moving
			then Scene.van
			else Scene.bike
		local fleetSeat, fleetRack = vehicle(folder, start)
		local seat, rack = fleetSeat, fleetRack
		local returningFleet = false
		local function returnFleetWhenEmpty()
			if returningFleet and not fleetSeat.Occupant then
				returningFleet = false
				fleetSeat.CFrame = start
			end
		end
		local trip: BindableEvent? = nil
		local occupancy: RBXScriptConnection? = nil
		local function releaseRide()
			if occupancy then
				occupancy:Disconnect()
				occupancy = nil
			end
			if trip then
				local current = seat:FindFirstChild("ParcelTravel")
				if not current or current == trip then
					seat:SetAttribute("ParcelInHands", nil)
				end
				trip:Destroy()
				trip = nil
			end
			seat, rack = fleetSeat, fleetRack
		end
		local terms = Config.parcelTerms((profile.parcelsDelivered or 0) + 1)
		local load = Move.order((profile.movesCompleted or 0) + 1)
		local sideways, blocked = false, false
		local dispatchBoxes: { Model } = {}
		local sortHint = "courierMatchLabel"
		local packingHint = "courierCeramicHint"
		local handOffset = if moving then CFrame.new(0, -0.7, -2.1) else CFrame.new(0, -0.45, -1.35)
		local rackOffset = if moving then CFrame.new(0, 1.6, 0) else CFrame.new(0, 0.47, 0)
		local groundOffset = if moving then CFrame.new(0, -1.5, 1.8) else CFrame.new(0, -2.55, 1.1)
		local settle: (Profile.Profile, number, number) -> boolean = if moving
			then function(p, order, now)
				return Economy.completeMove(p, order, now, load.straps, trip ~= nil)
			end
			else Economy.deliverParcel
		local function count(p: Profile.Profile): number
			return (if moving then p.movesCompleted else p.parcelsDelivered) or 0
		end
		local phase = "Offer"
		local attempt: string? = nil
		local sequence, epoch = count(profile), 0
		local parcel: Model? = nil
		local driven, busy = false, false
		local prompts: { ProximityPrompt } = {}
		local function rider(): Humanoid?
			local hum = seat.Occupant
			return if hum and hum.Health > 0 and hum.Parent == owner.Character then hum else nil
		end
		local function cargo(parent: Instance?, frame: CFrame?, weld: BasePart?)
			if parcel then
				parcel:Destroy()
				parcel = nil
			end
			if parent and frame then
				if moving then
					local pose = frame
					if sideways and (phase == "Carry" or weld == rack) then
						pose *= CFrame.Angles(0, 0, math.pi / 2)
					elseif load.tall and not weld then
						pose *= CFrame.new(0, 0.5, 0)
					end
					parcel = Scene.cabinet(
						parent,
						pose,
						weld,
						load,
						load.straps and weld == rack and phase == "Loaded"
					)
				else
					parcel =
						Scene.parcel(parent, frame, weld, terms.fragile, phase == "Pack", address)
				end
			end
		end
		local function canReach(actor: Player, target: BasePart): BasePart?
			local char = actor.Character
			if
				actor ~= owner
				or owner.Parent ~= Players
				or profiles.home(actor) ~= home
				or folder.Parent ~= home.model
				or not char
				or not char:IsDescendantOf(workspace)
			then
				return nil
			end
			local root, hum =
				char:FindFirstChild("HumanoidRootPart"), char:FindFirstChildOfClass("Humanoid")
			if not root or not root:IsA("BasePart") or not hum or hum.Health <= 0 then
				return nil
			end
			local delta = target.Position - root.Position
			if not (delta.Magnitude <= 8) then
				return nil
			end
			local ray = RaycastParams.new()
			ray.FilterType, ray.FilterDescendantsInstances =
				Enum.RaycastFilterType.Exclude, { char, folder }
			if workspace:Raycast(root.Position, delta, ray) then
				return nil
			end
			return root
		end
		local function handsFree(): boolean
			return Scene.handsFree(home.model, folder.Name)
		end
		local function docked(): boolean
			return driven and (seat.Position - destination.Position).Magnitude <= 7
		end
		local function moveAssets(): Plans.Assets
			local van = fleetSeat.Parent
			return {
				Depot = depot:IsDescendantOf(folder),
				Bay = van ~= nil and fleetRack.Parent == van and fleetRack.Name == "Bay",
				Driver = van ~= nil and fleetSeat:IsDescendantOf(folder),
				Recipient = nearPost:IsDescendantOf(folder),
				Straps = van ~= nil and van:FindFirstChild("StrapAnchor") ~= nil,
			}
		end
		local draw: () -> ()
		local lastStage: string? = nil
		local lastPlan: string? = nil
		local function publishStage(refreshPlan: boolean?)
			local stage = if phase == "Carry"
					and moving
					and load.tall
					and not sideways
				then (if trip then "OwnTilt" else "Tilt")
				elseif phase == "Carry" and trip then "OwnCarry"
				elseif phase ~= "Loaded" then phase
				elseif docked() then "Unload"
				elseif rider() then "Ride"
				elseif trip then "OwnMount"
				else "Mount"
			local changed = stage ~= lastStage
			if changed then
				lastStage = stage
				folder:SetAttribute("RouteStage", stage)
			end
			if not changed and not refreshPlan then
				return
			end
			local snapshot = RoutePlan.encode({
				raw = nil,
				token = attempt,
				kind = kind,
				phase = phase,
				stage = stage,
				address = folder:GetAttribute("Address"),
				quote = folder:GetAttribute("OfferPay"),
				rent = folder:GetAttribute("Rent"),
				across = folder:GetAttribute("AcrossStreet"),
				sortRequired = folder:GetAttribute("SortRequired"),
				fragile = folder:GetAttribute("Fragile"),
				tall = folder:GetAttribute("Tall"),
				strapsRequired = folder:GetAttribute("StrapsRequired"),
				template = folder:GetAttribute("Template"),
			})
			if snapshot ~= lastPlan then
				lastPlan = snapshot
				folder:SetAttribute("RoutePlan", snapshot)
			end
		end
		local function prompt(
			target: BasePart,
			key: string,
			hint: string,
			callback: (BasePart) -> (),
			alternate: boolean?,
			labelAddress: number?
		)
			local stamp = epoch
			local heldAt, heldBy = -math.huge, nil :: Model?
			local p = Instance.new("ProximityPrompt")
			p.Name, p.ActionText, p.ObjectText = "CourierAction", key, hint
			p:SetAttribute("Owner", owner.UserId)
			if alternate then
				p.KeyboardKeyCode, p.GamepadKeyCode, p.UIOffset =
					Enum.KeyCode.F, Enum.KeyCode.ButtonY, Vector2.new(0, 76)
			end
			p:SetAttribute("ActionKey", key)
			p:SetAttribute("CaptionKey", hint)
			p:SetAttribute("Number", address)
			p:SetAttribute(
				"Extra",
				labelAddress
					or (
						if moving
							then load.dollars + (if trip or key == "moveOwnVan"
								then Move.rent
								else 0)
							else terms.dollars
					)
			)
			if moving then
				p:SetAttribute("Gross", load.dollars + Move.rent)
				p:SetAttribute("Rent", if trip then 0 else Move.rent)
			end
			p.HoldDuration, p.MaxActivationDistance, p.RequiresLineOfSight, p.AutoLocalize =
				0.25, 7.5, false, false
			p.PromptButtonHoldBegan:Connect(function(actor)
				if
					not busy
					and stamp == epoch
					and actor:GetAttribute("ProfileStatus") == "Ready"
					and canReach(actor, target)
				then
					heldAt, heldBy = os.clock(), actor.Character
				end
			end)
			p.Triggered:Connect(function(actor)
				if
					actor ~= owner
					or busy
					or stamp ~= epoch
					or actor:GetAttribute("ProfileStatus") ~= "Ready"
					or heldBy ~= actor.Character
					or os.clock() - heldAt < 0.17
					or os.clock() - heldAt > 3
				then
					return
				end
				heldBy = nil
				local root = canReach(actor, target)
				if root and profiles.read(actor) then
					callback(root)
				end
			end)
			table.insert(prompts, p)
			p.Parent = target
		end
		-- Optional quote provenance only. Occupancy/ParcelTravel can change
		-- while the phone is open; the client rechecks those live and the
		-- unchanged usePersonal guard below remains authoritative on acceptance.
		local function offerPersonalKind(): string?
			local current = profiles.read(owner)
			if not current then
				return nil
			end
			local expected: string?
			if moving then
				if current.ownsCompact and folder:GetAttribute("OwnVanEligible") == true then
					expected = "Compact"
				end
			elseif home.model:GetAttribute("PersonalRideReady") == true then
				expected = current.starterVehicle
			end
			if not expected or (not moving and expected ~= "Bike" and expected ~= "Scooter") then
				return nil
			end
			local parking =
				home.model:FindFirstChild(if moving then "PersonalGarage" else "PersonalTransport")
			local unit = if parking
				then parking:FindFirstChild(if moving then "CompactVan" else "PersonalRide")
				else nil
			local driver = if unit
				then unit:FindFirstChild(if moving then "Driver" else "Saddle")
				else nil
			local bed = if unit then unit:FindFirstChild(if moving then "Bay" else "Rack") else nil
			if
				not unit
				or not unit:IsA("Model")
				or unit:GetAttribute("Kind") ~= expected
				or not driver
				or not driver:IsA("VehicleSeat")
				or driver:GetAttribute("CourierOwner") ~= owner.UserId
				or not bed
				or not bed:IsA("BasePart")
			then
				return nil
			end
			return expected
		end
		local function usePersonal(vehicleKind: string?): boolean
			local parking =
				home.model:FindFirstChild(if moving then "PersonalGarage" else "PersonalTransport")
			local model = if parking
				then parking:FindFirstChild(if moving then "CompactVan" else "PersonalRide")
				else nil
			local ownSeat = if model
				then model:FindFirstChild(if moving then "Driver" else "Saddle")
				else nil
			local ownRack = if model
				then model:FindFirstChild(if moving then "Bay" else "Rack")
				else nil
			if
				not vehicleKind
				or not model
				or model:GetAttribute("Kind") ~= vehicleKind
				or not ownSeat
				or not ownSeat:IsA("VehicleSeat")
				or ownSeat:GetAttribute("CourierOwner") ~= owner.UserId
				or ownSeat.Occupant
				or ownSeat:FindFirstChild("ParcelTravel") ~= nil
				or not ownRack
				or not ownRack:IsA("BasePart")
			then
				return false
			end
			seat, rack = ownSeat, ownRack
			local progress = Instance.new("BindableEvent")
			local distance = 0
			progress.Name, progress.Parent = "ParcelTravel", seat
			trip = progress
			progress.Event:Connect(function(delta: number)
				if trip == progress and phase == "Loaded" and rider() then
					distance += delta
					driven = distance >= 32
					publishStage()
				end
			end)
			occupancy = seat:GetPropertyChangedSignal("Occupant"):Connect(function()
				if trip == progress then
					publishStage()
				end
			end)
			return true
		end
		draw = function()
			epoch += 1
			for _, p in prompts do
				p:Destroy()
			end
			table.clear(prompts)
			folder:SetAttribute("Phase", phase)
			if phase ~= "Offer" and phase ~= "Paid" then
				folder:SetAttribute("OfferPreviewKey", nil)
				folder:SetAttribute("OfferPreview", nil)
				folder:SetAttribute("OfferPersonalKind", nil)
				folder:SetAttribute("OwnRideEligible", nil)
				folder:SetAttribute("OfferOwnEligible", nil)
			end
			folder:SetAttribute(
				"CancelToken",
				if phase == "Offer" or phase == "Paid" then nil else attempt
			)
			if trip then
				local current = seat:FindFirstChild("ParcelTravel")
				if not current or current == trip then
					seat:SetAttribute(
						"ParcelInHands",
						if phase == "Handover" or (moving and phase == "Carry") then true else nil
					)
				end
			end
			publishStage(true)
			if phase == "Offer" or phase == "Paid" then
				releaseRide()
				local labels: { number }? = nil
				if moving then
					local quoteSequence = sequence + 1
					local assets = moveAssets()
					load = Move.generated(owner.UserId, quoteSequence)
					if not Move.valid(load, assets) then
						warn("District move template unavailable", load.id)
						load = Move.order(quoteSequence)
						if not Move.valid(load, assets) then
							folder:SetAttribute("OfferPay", nil)
							folder:SetAttribute("OfferPreviewKey", nil)
							folder:SetAttribute("OfferPreview", nil)
							folder:SetAttribute("OfferPersonalKind", nil)
							folder:SetAttribute("OfferOwnEligible", nil)
							return
						end
					end
					folder:SetAttribute("Template", load.id)
					folder:SetAttribute("Seed", Plans.seed(owner.UserId, quoteSequence))
					folder:SetAttribute("OrderId", "move:" .. owner.UserId .. ":" .. quoteSequence)
					folder:SetAttribute("StrapsRequired", load.straps)
					folder:SetAttribute("OfferPay", load.dollars)
					folder:SetAttribute("Tall", load.tall)
					folder:SetAttribute(
						"OwnVanEligible",
						home.model:GetAttribute("CompactVanReady") == true
							and Move.canUseCompact(load)
					)
					folder:SetAttribute("Rent", Move.rent)
				else
					local nextOrder = sequence + 1
					terms = Config.parcelTerms(nextOrder)
					local across = nextOrder % 4 == 0
					destination = if across and farPost then farPost else nearPost
					address = if across then baseAddress + 200 else baseAddress
					labels = Config.parcelLabels(nextOrder, address)
					folder:SetAttribute("AcrossStreet", across)
					folder:SetAttribute("Address", address)
					folder:SetAttribute("SortRequired", labels ~= nil)
					folder:SetAttribute("OfferPay", terms.dollars)
					folder:SetAttribute("Fragile", terms.fragile)
				end
				local previewKey = kind .. "-" .. (sequence + 1)
				local personalKind = offerPersonalKind()
				folder:SetAttribute("OfferPersonalKind", personalKind)
				folder:SetAttribute("OwnRideEligible", if moving then nil else personalKind ~= nil)
				folder:SetAttribute("OfferOwnEligible", if moving then personalKind ~= nil else nil)
				local preview = OfferPreview.encodeRoute({
					kind = kind,
					phase = phase,
					stage = folder:GetAttribute("RouteStage"),
					key = previewKey,
					address = folder:GetAttribute("Address"),
					quote = folder:GetAttribute("OfferPay"),
					rent = folder:GetAttribute("Rent"),
					across = folder:GetAttribute("AcrossStreet"),
					sorted = folder:GetAttribute("SortRequired"),
					fragile = folder:GetAttribute("Fragile"),
					tall = folder:GetAttribute("Tall"),
					straps = folder:GetAttribute("StrapsRequired"),
					template = folder:GetAttribute("Template"),
					own = personalKind ~= nil,
					personalKind = personalKind,
				})
				folder:SetAttribute("OfferPreviewKey", if preview then previewKey else nil)
				folder:SetAttribute("OfferPreview", preview)
				local function accept(personal: boolean)
					local current = profiles.read(owner)
					if not current or count(current) ~= sequence then
						return
					end
					if moving and not Move.valid(load, moveAssets()) then
						draw()
						return
					end
					if personal then
						if not usePersonal(current.starterVehicle) then
							return
						end
					else
						if fleetSeat.Occupant then
							return
						end
						returningFleet = false
						fleetSeat.CFrame = start
					end
					sequence = count(current) + 1
					attempt = Http:GenerateGUID(false)
					sideways, blocked = false, false
					packingHint = "courierCeramicHint"
					folder:SetAttribute("TooSmall", nil)
					phase, driven =
						if moving then "Rent" elseif terms.fragile then "Pack" else "Pickup", false
					if labels then
						cargo(nil, nil, nil)
						phase, sortHint = "Sort", "courierMatchLabel"
						for i, label in labels do
							local frame = depot.CFrame
								* groundOffset
								* CFrame.new(if i == 1 then -1.4 else 1.4, 0, 0)
							local box = Scene.parcel(folder, frame, nil, false, false, label)
							box.Name = "DispatchParcel"
							table.insert(dispatchBoxes, box)
						end
					else
						cargo(folder, depot.CFrame * groundOffset, nil)
					end
					draw()
				end
				local hint = if labels
					then (if terms.fragile
						then "courierSortedCeramicOffer"
						else "courierSortedOffer")
					elseif not moving and terms.fragile then "courierCeramicOffer"
					elseif moving then "moveOffer"
					else "courierOffer"
				prompt(
					depot,
					if moving
						then (if load.tall
							then "moveTallAccept"
							elseif load.straps then "moveStrapsAccept"
							else "moveAccept")
						else "courierAccept",
					hint,
					function()
						accept(false)
					end
				)
				if not moving and home.model:GetAttribute("PersonalRideReady") then
					prompt(depot, "courierOwnAccept", hint, function()
						accept(true)
					end, true)
				end
			elseif phase == "Rent" then
				local owns = home.model:GetAttribute("CompactVanReady") == true
				local suitable = owns and Move.canUseCompact(load)
				local function choose(vehicleKind: string)
					if
						not (
							Move.fits(vehicleKind, load, false)
							or Move.fits(vehicleKind, load, true)
						)
					then
						folder:SetAttribute("TooSmall", true)
					elseif vehicleKind ~= "Compact" or usePersonal("Compact") then
						phase = "Pickup"
						folder:SetAttribute(
							"OfferPay",
							load.dollars + (if trip then Move.rent else 0)
						)
						folder:SetAttribute("Rent", if trip then 0 else Move.rent)
					end
					draw()
				end
				local rentalOnly = owns and not suitable
				if not rentalOnly then
					prompt(
						depot,
						if suitable then "moveOwnVan" else "moveBike",
						if suitable
							then "moveOwnOffer"
							elseif folder:GetAttribute("TooSmall") then "moveTooBig"
							elseif load.tall then "moveTallSize"
							else "moveDimensions",
						function()
							choose(if suitable then "Compact" else "Bike")
						end
					)
				end
				prompt(
					depot,
					"moveRent",
					if rentalOnly then "moveRentalStraps" else "moveTerms",
					function()
						choose("Van")
					end,
					not rentalOnly
				)
			elseif phase == "Sort" then
				for i, box in dispatchBoxes do
					local carton = box.PrimaryPart
					local label = box:GetAttribute("Address")
					if carton and type(label) == "number" then
						prompt(carton, "courierChooseBox", sortHint, function(root)
							if label ~= address then
								sortHint = "courierWrongLabel"
							elseif terms.fragile or handsFree() then
								for _, choice in dispatchBoxes do
									choice:Destroy()
								end
								table.clear(dispatchBoxes)
								if terms.fragile then
									phase = "Pack"
									cargo(folder, depot.CFrame * groundOffset, nil)
								else
									phase = "Carry"
									cargo(folder, root.CFrame * handOffset, root)
								end
							end
							draw()
						end, i == 2, label)
					end
				end
			elseif phase == "Pack" then
				prompt(depot, "courierPaper", packingHint, function()
					packingHint = "courierRattle"
					draw()
				end)
				prompt(depot, "courierPad", packingHint, function()
					phase = "Pickup"
					cargo(folder, depot.CFrame * groundOffset, nil)
					draw()
				end, true)
			elseif phase == "Pickup" then
				prompt(
					depot,
					if moving then "movePickup" else "courierPickup",
					if moving
						then (if load.tall
							then (if trip then "moveOwnTallSize" else "moveTallSize")
							else "moveDimensions")
						elseif trip then "courierToOwnRack"
						else "courierToRack",
					function(root)
						if not handsFree() then
							return
						end
						phase = "Carry"
						cargo(folder, root.CFrame * handOffset, root)
						draw()
					end
				)
			elseif phase == "Carry" then
				if moving and load.tall and not sideways then
					prompt(
						rack,
						"moveTilt",
						if blocked
							then "moveRoofBlocked"
							elseif trip then "moveOwnTallSize"
							else "moveTallSize",
						function(root)
							sideways, blocked = true, false
							cargo(folder, root.CFrame * handOffset, root)
							draw()
						end,
						true
					)
				end
				prompt(
					rack,
					if moving then "moveLoad" else "courierStrap",
					if moving
						then (if blocked then "moveRoofBlocked" else "moveBayHint")
						elseif trip then "courierToOwnRack"
						else "courierToRack",
					function()
						if
							moving
							and not Move.fits(if trip then "Compact" else "Van", load, sideways)
						then
							blocked = true
							draw()
							return
						end
						phase = if moving and load.straps then "Secure" else "Loaded"
						cargo(folder, rack.CFrame * rackOffset, rack)
						draw()
					end,
					trip ~= nil and not moving
				)
			elseif phase == "Secure" then
				prompt(rack, "moveSecure", "moveStrapsHint", function()
					if not Move.valid(load, moveAssets()) then
						return
					end
					phase = "Loaded"
					cargo(folder, rack.CFrame * rackOffset, rack)
					draw()
				end)
			elseif phase == "Loaded" then
				if not trip and not seat.Occupant then
					prompt(
						seat,
						if moving then "moveDrive" else "courierMount",
						if moving then "moveRoad" else "courierRideHint",
						function(root)
							local hum = if root.Parent
								then root.Parent:FindFirstChildOfClass("Humanoid")
								else nil
							if hum and not hum.SeatPart and not seat.Occupant then
								seat:Sit(hum)
							end
						end
					)
				end
				prompt(
					destination,
					if moving then "moveUnload" else "courierUnload",
					"courierDock",
					function(root)
						if not docked() or not handsFree() then
							return
						end
						phase = "Handover"
						local hum = rider()
						if hum then
							hum.Sit = false
						end
						cargo(folder, root.CFrame * handOffset, root)
						draw()
					end
				)
			elseif phase == "Handover" then
				prompt(
					destination,
					if moving then "moveSubmit" else "courierSubmit",
					if moving
						then (if trip then "moveOwnOffer" else "moveTerms")
						else "courierOffer",
					function(root)
						if not docked() then
							return
						end
						local character = owner.Character
						local submitting = attempt
						local submittedOrder = sequence
						if not submitting then
							return
						end
						local function valid(): boolean
							return phase == "Handover"
								and attempt == submitting
								and owner.Character == character
								and canReach(owner, destination) == root
								and docked()
						end
						busy = true
						local before = profiles.read(owner)
						if before and count(before) < submittedOrder then
							profiles.change(owner, function(candidate)
								return settle(candidate, submittedOrder, os.time())
							end, valid)
						end
						busy = false
						if not folder.Parent then
							return
						end
						local saved = profiles.read(owner)
						if saved and count(saved) == submittedOrder then
							phase, attempt = "Paid", nil
							if moving and seat == fleetSeat then
								returningFleet = true
							end
							cargo(folder, destination.CFrame * groundOffset, nil)
						end
						draw()
						returnFleetWhenEmpty()
					end
				)
			end
		end
		local handlers: AbandonMap = if moving then movingAbandon else abandon
		local function abandonRoute(token: string)
			if
				busy
				or attempt == nil
				or token ~= attempt
				or phase == "Offer"
				or phase == "Paid"
				or owner.Parent ~= Players
				or profiles.home(owner) ~= home
				or folder.Parent ~= home.model
				or owner:GetAttribute("ProfileStatus") ~= "Ready"
			then
				return
			end
			local character = owner.Character
			local hum = if character and character:IsDescendantOf(workspace)
				then character:FindFirstChildOfClass("Humanoid")
				else nil
			local saved = profiles.read(owner)
			if not hum or hum.Health <= 0 or not saved or not saved.onboarding.completed then
				return
			end
			local paid = count(saved)
			if paid < sequence - 1 then
				return
			end
			-- Disable the old holds and driving before removing welded cargo or
			-- releasing a seat. A personal vehicle remains where its owner left it.
			local fleetRider = if seat == fleetSeat then rider() else nil
			if moving and seat == fleetSeat then
				returningFleet = true
			end
			attempt = nil
			epoch += 1
			if paid >= sequence then
				-- The confirmed profile decides whether the handover already paid.
				sequence, phase = paid, "Paid"
				cargo(folder, destination.CFrame * groundOffset, nil)
			else
				sequence, phase, driven = paid, "Offer", false
				cargo(nil, nil, nil)
				for _, box in dispatchBoxes do
					box:Destroy()
				end
				table.clear(dispatchBoxes)
				sortHint, packingHint = "courierMatchLabel", "courierCeramicHint"
				sideways, blocked = false, false
				if moving then
					folder:SetAttribute("TooSmall", nil)
				end
			end
			draw()
			if fleetRider then
				fleetRider.Sit = false
			end
			returnFleetWhenEmpty()
		end
		handlers[owner] = abandonRoute
		RoadDrive.bind(owner, fleetSeat, base, 1, 54, 14, function()
			return not trip and phase == "Loaded"
		end, function()
			if trip or phase ~= "Loaded" or not rider() then
				return
			end
			if (seat.Position - start.Position).Magnitude >= 32 then
				driven = true
			end
			publishStage()
		end, function()
			if folder.Parent and not trip then
				returnFleetWhenEmpty()
				draw()
			end
		end)
		local ready = home.model
			:GetAttributeChangedSignal(if moving then "CompactVanReady" else "PersonalRideReady")
			:Connect(function()
				if phase == "Offer" or phase == "Paid" or (moving and phase == "Rent") then
					draw()
				end
			end)
		local leaving = owner.CharacterRemoving:Connect(function()
			if phase == "Carry" then
				sideways, blocked = false, false
				phase = "Pickup"
				cargo(folder, depot.CFrame * groundOffset, nil)
			elseif phase == "Handover" then
				phase = "Loaded"
				cargo(folder, rack.CFrame * rackOffset, rack)
			end
			if folder.Parent then
				draw()
			end
		end)
		folder.Destroying:Once(function()
			if handlers[owner] == abandonRoute then
				handlers[owner] = nil
			end
			epoch += 1
			leaving:Disconnect()
			ready:Disconnect()
			releaseRide()
			for _, p in prompts do
				p:Destroy()
			end
		end)
		draw()
	end
	local function attach(owner: Player)
		attachRoute(owner, false)
		attachRoute(owner, true)
	end
	remote.OnServerEvent:Connect(function(owner: Player, action: unknown, token: unknown)
		local handler: AbandonHandler? = if action == "abandonCourier"
			then abandon[owner]
			elseif action == "abandonMoving" then movingAbandon[owner]
			else nil
		if handler and type(token) == "string" and #token <= 36 then
			handler(token)
		end
	end)
	Players.PlayerRemoving:Connect(function(owner: Player)
		abandon[owner] = nil
		movingAbandon[owner] = nil
	end)
	profiles.changed:Connect(attach)
	for _, player in Players:GetPlayers() do
		attach(player)
	end
end
return Service

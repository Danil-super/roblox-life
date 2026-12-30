--!strict
local ProfileService = require(script.Parent.ProfileService)
local JobService = require(script.Parent.JobService)
local HomeService = require(script.Parent.HomeService)
local CourierService = require(script.Parent.CourierService)
local StoolService = require(script.Parent.StoolService)
local LampService = require(script.Parent.LampService)
local DoorService = require(script.Parent.DoorService)
local StarterVehicleService = require(script.Parent.StarterVehicleService)
local Scenery = require(script.Parent.NeighborhoodScenery)
local VisitService = require(script.Parent.VisitService)
local HomePortalService = require(script.Parent.HomePortalService)
local GiftService = require(script.Parent.GiftService)
local WorkwearService = require(script.Parent.WorkwearService)
local TeamService = require(script.Parent.TeamService)
Scenery.start()
local profiles = ProfileService.start()
local settings = game:GetService("ServerStorage"):FindFirstChild("DevelopmentSettings")
local cover = if settings then settings:FindFirstChild("AdvancedPaintCoverEnabled") else nil
local primer = if settings then settings:FindFirstChild("AdvancedPaintPrimerEnabled") else nil
local secondCoat = if settings
	then settings:FindFirstChild("AdvancedPaintSecondCoatEnabled")
	else nil
JobService.start(
	profiles,
	cover ~= nil and cover:IsA("BoolValue") and cover.Value,
	primer ~= nil and primer:IsA("BoolValue") and primer.Value,
	secondCoat ~= nil and secondCoat:IsA("BoolValue") and secondCoat.Value
)
HomeService.start(profiles)
StoolService.start(profiles)
CourierService.start(profiles)
DoorService.start(profiles)
LampService.start(profiles)
local wash = if settings then settings:FindFirstChild("CompactWashEnabled") else nil
StarterVehicleService.start(profiles, wash ~= nil and wash:IsA("BoolValue") and wash.Value)
VisitService.start(profiles)
HomePortalService.start(profiles)
GiftService.start(profiles)
TeamService.start(profiles)
local sales = if settings then settings:FindFirstChild("WorkwearSalesEnabled") else nil
WorkwearService.start(profiles, sales ~= nil and sales:IsA("BoolValue") and sales.Value)

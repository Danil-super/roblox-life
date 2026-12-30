--!strict
local Profiles = require("./ProfileService")
local Team = require("./Domain/TeamProject")
local Lamp = require("./Domain/LampRepair")
local Bench = require("./StoolBench")
local OwnerPrompt = require("./OwnerPrompt")
type Action = (Player, Team.Station?, number, string, () -> boolean) -> ()
export type Piece = {
	name: string,
	position: Vector3,
	rotation: CFrame,
	size: Vector3,
	color: Color3,
}
export type Workshop = {
	model: Model,
	entry: CFrame,
	before: { Piece },
	render: (Team.Project, (number?) -> Player?) -> (),
	pieces: () -> { Piece },
}
local Site = {}

function Site.create(profiles: Profiles.API, index: number, perform: Action): Workshop
	local origin = CFrame.new(320 + (index - 1) * 32, 0, 94)
	local wood = Color3.fromRGB(180, 130, 88)
	local green = Color3.fromRGB(55, 110, 97)
	local cream = Color3.fromRGB(240, 233, 202)
	local gold = Color3.fromRGB(235, 184, 104)
	local dark = Color3.fromRGB(55, 65, 69)
	local model = Instance.new("Model")
	model.Name = "TeamWorkshop"
	local function part(
		name: string,
		size: Vector3,
		at: Vector3,
		color: Color3,
		solid: boolean?
	): Part
		local p = Instance.new("Part")
		p.Name, p.Size, p.CFrame, p.Color = name, size, origin * CFrame.new(at), color
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, solid == true, solid == true, false
		p.TopSurface, p.BottomSurface, p.Parent =
			Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth, model
		return p
	end
	part("Floor", Vector3.new(25, 0.6, 18), Vector3.new(0, -0.3, 0), wood, true).Material =
		Enum.Material.WoodPlanks
	part("BackWall", Vector3.new(25, 7.5, 0.55), Vector3.new(0, 3.75, -8.7), green, true)
	for _, x in { -12.15, 12.15 } do
		part("SideWall", Vector3.new(0.55, 7.5, 18), Vector3.new(x, 3.75, 0), cream, true)
		part("WallTrim", Vector3.new(0.64, 0.17, 18), Vector3.new(x, 4.8, 0), green)
	end
	part("FrontRail", Vector3.new(24, 1.8, 0.45), Vector3.new(0, 0.9, 8.7), green, true)
	part("BackTrim", Vector3.new(24, 0.22, 0.35), Vector3.new(0, 5.2, -8.3), gold)
	part("Runner", Vector3.new(9.4, 0.024, 10), Vector3.new(0, 0.013, 1.3), cream).Material =
		Enum.Material.Fabric
	local desk =
		part("AssemblyDesk", Vector3.new(6.6, 0.22, 2.8), Vector3.new(-7.5, 2.05, -2.6), wood, true)
	part("LampDesk", Vector3.new(5.5, 0.22, 2.6), Vector3.new(7.5, 2.05, -2.6), wood, true)
	part("ReviewDesk", Vector3.new(4.4, 0.22, 2.25), Vector3.new(0, 2.05, -5.8), wood, true)
	for _, x in { -9.6, -5.4, 5.4, 9.6, -1.6, 1.6 } do
		part(
			"Leg",
			Vector3.new(0.3, 2, 1.4),
			Vector3.new(x, 1, if math.abs(x) < 2 then -5.8 else -2.6),
			green
		)
	end
	local workView = Bench.create(desk, "stool")
	part("LampBase", Vector3.new(1.05, 0.14, 0.8), Vector3.new(7.5, 2.24, -2.68), dark)
	part("LampStem", Vector3.new(0.14, 1.94, 0.14), Vector3.new(7.5, 3.24, -2.68), green)
	part("LampShade", Vector3.new(1.45, 0.44, 1.2), Vector3.new(7.5, 4.2, -2.68), green)
	local lens =
		part("LampLens", Vector3.new(1.28, 0.12, 1.05), Vector3.new(7.5, 3.94, -2.68), dark)
	local diagnostic =
		part("LampIndicator", Vector3.new(0.44, 0.13, 0.38), Vector3.new(7.9, 2.23, -1.95), dark)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Enabled, light.Parent = gold, 9, false, lens

	local points: { [string]: BasePart } = {}
	local targets: { [string]: Vector3 } = {
		Assembly = Vector3.new(-7.5, 3, -1.2),
		Lamp = Vector3.new(7.5, 3, -1.25),
		Handover = Vector3.new(0, 2.6, -4.55),
	}
	for name, at in targets do
		local point = part(name, Vector3.one * 0.12, at, dark)
		point.Transparency = 1
		points[point.Name] = point
	end
	local function pieces(): { Piece }
		local list: { Piece } = {}
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") and p.Transparency == 0 then
				local frame = origin:ToObjectSpace(p.CFrame)
				table.insert(list, {
					name = p.Name,
					position = frame.Position,
					rotation = frame.Rotation,
					size = p.Size,
					color = p.Color,
				})
			end
		end
		return list
	end
	local before = pieces()
	local shown: { [string]: string } = {}
	local function controls(
		name: string,
		owner: Player?,
		step: number,
		first: string?,
		second: string?,
		caption: string
	)
		local sig = (if owner then tostring(owner.UserId) else "-")
			.. ":"
			.. step
			.. ":"
			.. (first or "")
		if sig == shown[name] then
			return
		end
		shown[name] = sig
		local point = points[name]
		point:ClearAllChildren()
		if not owner or not first then
			return
		end
		local home = profiles.home(owner)
		if not home then
			shown[name] = nil
			return
		end
		local near, prompt = OwnerPrompt.bind(profiles, owner, home, model, "TeamAction")
		local station: Team.Station? = if name == "Assembly"
			then "Assembly"
			elseif name == "Lamp" then "Lamp"
			else nil
		local function add(key: string, alternate: boolean)
			prompt(point, key, caption, alternate, function(hum)
				perform(owner, station, step, key, function()
					return near(point) == hum and shown[name] == sig
				end)
			end)
		end
		add(first, false)
		if second then
			add(second, true)
		end
	end
	local function render(project: Team.Project, lookup: (number?) -> Player?)
		local a, b = Team.actions(project, "Assembly")
		local aim = workView.draw(project.assembly.step)
		points.Assembly.Position = aim.WorldPosition
		controls(
			"Assembly",
			lookup(project.assembly.worker),
			project.assembly.step,
			a,
			b,
			"teamAssembly"
		)
		local step = project.lamp.step
		local signal = Lamp.new(project.seed or 0).emitter
		diagnostic.Color = if step == 2 or step == 3
			then (if signal then gold else Color3.fromRGB(115, 177, 235))
			elseif step > 3 then green
			else dark
		light.Enabled = step >= 5
		light.Brightness = if step == 5 then 0.7 else 2
		lens.Color = if light.Enabled then light.Color else dark
		lens.Material = if light.Enabled then Enum.Material.Neon else Enum.Material.Metal
		a, b = Team.actions(project, "Lamp")
		controls(
			"Lamp",
			lookup(project.lamp.worker),
			step,
			a,
			b,
			if step == 2 or step == 3
				then (if signal then "lampAmber" else "lampBlue")
				else "teamLamp"
		)
		local ready = project.phase == "Work" and Team.ready(project)
		controls(
			"Handover",
			if ready then lookup(project.leader) else nil,
			1,
			if ready then "teamFinish" else nil,
			nil,
			"teamContract"
		)
	end
	model.Parent = workspace:WaitForChild("Homes")
	return {
		model = model,
		entry = origin * CFrame.new(0, 3, 5.6),
		render = render,
		before = before,
		pieces = pieces,
	}
end
return Site

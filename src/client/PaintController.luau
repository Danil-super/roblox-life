--!strict
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local CAS = game:GetService("ContextActionService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.PaintConfig)
local PrimerZones = require(ReplicatedStorage.Shared.PrimerZones)
local Coats = require(ReplicatedStorage.Shared.FinishCoats)
local Types = require(ReplicatedStorage.Shared.JobTypes)
local Strings = require(ReplicatedStorage.Shared.Strings)
type Point = { u: number, v: number }
type Segment = { points: { Point }, starts: boolean }
local View = require(ReplicatedStorage.Shared.PaintView)
local Aim = require(ReplicatedStorage.Shared.PaintAim)
local PaintSurface = require("./PaintSurfaceController")
local PaintRoller = require("./PaintRoller")
local Controller = {}
local syncAfter = 2
local retryAfter = 5
function Controller.start(
	screen: ScreenGui,
	send: (string, { [string]: unknown }?) -> (),
	language: () -> string
)
	local player = Players.LocalPlayer
	local active = false
	local disposed = false
	local wall: BasePart? = nil
	local snapshot: Types.Snapshot? = nil
	-- Keep the last marked pass identity through a busy/malformed snapshot so a
	-- missing discriminant on the same work cannot reopen normal painting.
	local coatContext: Types.Snapshot? = nil
	local function coatAllowed(s: Types.Snapshot): boolean
		local prior = coatContext
		local same = prior ~= nil and prior.jobId == s.jobId and prior.workId == s.workId
		if Coats.needsValidPass(s) then
			if not same then
				coatContext = s
			end
			if
				not Coats.validSnapshot(s)
				or (
					same
					and prior
					and Coats.validSnapshot(prior)
					and prior.paintPass ~= s.paintPass
				)
			then
				return false
			end
			coatContext = s
			return true
		end
		if same and s.phase == "Painting" then
			return false
		end
		coatContext = nil
		return true
	end
	local function paintColor(): Color3
		if snapshot and snapshot.paintPass == "Primer" then
			return Color3.new(table.unpack(PrimerZones.color))
		end
		local id = if snapshot then snapshot.requiredColorId or Config.colorId else Config.colorId
		return Color3.new(table.unpack(Config.palette[id] or Config.color))
	end
	local function surfaceColor(): Color3
		if snapshot and snapshot.paintPass == "Coat1" then
			return Color3.new(table.unpack(Coats.tint(Config.palette.mint)))
		end
		return paintColor()
	end
	local function brushScale(): number
		local id = if snapshot then snapshot.toolId else nil
		return if id == "wide"
			then Config.wideRollerRadius / Config.rollerRadius
			elseif id == "pro" then Config.proRollerRadius / Config.rollerRadius
			else 1
	end
	local previousCameraType: Enum.CameraType? = nil
	local previousSubject: Instance? = nil
	local previousFrame = CFrame.identity
	local previousFov = 70
	local focusStarted = 0
	local cameraReady = false
	local altered: { [BasePart]: number } = {}
	local surface: SurfaceGui? = nil
	local ink: PaintSurface.API? = nil
	local strokes: { UIStroke } = {}
	local roller: PaintRoller.API? = nil
	local sound: Sound? = nil
	local held = false
	local touch: InputObject? = nil
	local deathConnection: RBXScriptConnection? = nil
	local pointer = Vector2.zero
	local queue: { Segment } = {}
	local current: Segment? = nil
	local sequence = 0
	local inflight: number? = nil
	local sentAt = 0
	local syncSent = false
	local lastSample = 0
	local lastHit = 0
	local inspectPending = false
	local reviewRequestId: string? = nil
	local reviewTimedOut = false
	local missing = false
	local manualGaps = false
	local toolbar = Instance.new("Frame")
	toolbar.Name = "PaintToolbar"
	toolbar.AnchorPoint = Vector2.new(0.5, 1)
	toolbar.Position = UDim2.new(0.5, 0, 1, -12)
	toolbar.Size = UDim2.new(1, -24, 0, 116)
	toolbar.BackgroundColor3 = Color3.fromRGB(26, 43, 43)
	toolbar.Visible = false
	toolbar.ZIndex = 20
	toolbar.Parent = screen
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(580, 116)
	limit.Parent = toolbar
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.TextColor3 = Color3.fromRGB(244, 239, 224)
	title.Font = Enum.Font.GothamMedium
	title.TextSize = 15
	title.TextWrapped = true
	title.Position = UDim2.fromOffset(12, 4)
	title.Size = UDim2.new(1, -24, 0, 42)
	title.ZIndex = 21
	title.Parent = toolbar
	local progress = Instance.new("Frame")
	progress.Name, progress.BorderSizePixel = "Progress", 0
	progress.Position, progress.Size = UDim2.fromOffset(12, 49), UDim2.new(1, -24, 0, 5)
	progress.BackgroundColor3, progress.ZIndex, progress.Parent =
		Color3.fromRGB(79, 97, 91), 21, toolbar
	local fill = Instance.new("Frame")
	fill.Name, fill.BorderSizePixel = "Confirmed", 0
	fill.Size, fill.BackgroundColor3 = UDim2.fromScale(0, 1), Color3.fromRGB(110, 200, 151)
	fill.ZIndex, fill.Parent = 22, progress
	local threshold = Instance.new("Frame")
	threshold.Name, threshold.BorderSizePixel = "Target", 0
	threshold.AnchorPoint, threshold.Position =
		Vector2.new(0.5, 0.5), UDim2.fromScale(Config.threshold, 0.5)
	threshold.Size, threshold.BackgroundColor3 =
		UDim2.fromOffset(2, 9), Color3.fromRGB(244, 239, 224)
	threshold.ZIndex, threshold.Parent = 23, progress
	local function button(name: string, x: number): TextButton
		local b = Instance.new("TextButton")
		b.Name = name
		b.Position = UDim2.new(x, 8, 1, -60)
		b.Size = UDim2.new(1 / 3, -16, 0, 48)
		b.BackgroundColor3 = Color3.fromRGB(55, 120, 102)
		b.TextColor3 = Color3.fromRGB(244, 239, 224)
		b.Font = Enum.Font.GothamMedium
		b.TextSize = 14
		b.TextWrapped = true
		b.ZIndex = 21
		b.Parent = toolbar
		return b
	end
	local review = button("Review", 0)
	local gaps = button("Gaps", 1 / 3)
	local leave = button("Leave", 2 / 3)
	local function stop(): ()
		if not active then
			return
		end
		active = false
		cameraReady = false
		if deathConnection then
			deathConnection:Disconnect()
			deathConnection = nil
		end
		held = false
		touch = nil
		queue = {}
		current = nil
		inflight = nil
		inspectPending = false
		reviewRequestId, syncSent, reviewTimedOut = nil, false, false
		missing, manualGaps = false, false
		toolbar.Visible = false
		CAS:UnbindAction("PaintMovement")
		local camera = workspace.CurrentCamera
		if camera then
			camera.CameraType = previousCameraType or Enum.CameraType.Custom
			if previousSubject and previousSubject.Parent then
				camera.CameraSubject = previousSubject
			end
			camera.CFrame = previousFrame
			camera.FieldOfView = previousFov
		end
		for part, value in altered do
			if part.Parent then
				part.LocalTransparencyModifier = value
			end
		end
		altered = {}
		if ink then
			ink.destroy()
			ink = nil
		end
		if surface then
			surface:Destroy()
			surface = nil
		end
		if roller then
			roller.destroy()
			roller = nil
		end
		sound = nil
		strokes = {}
		for _, name in { "Objective", "Home", "Wallet", "Language" } do
			local gui = screen:FindFirstChild(name)
			if gui and gui:IsA("GuiObject") then
				gui.Visible = true
			end
		end
	end
	local function flush(): ()
		if not active or inflight then
			return
		end
		local segment = queue[1]
		if segment then
			local points: { Point } = {}
			for _ = 1, math.min(#segment.points, Config.maxPoints) do
				local point = table.remove(segment.points, 1)
				if point then
					table.insert(points, point)
				end
			end
			if #points == 0 then
				if segment ~= current then
					table.remove(queue, 1)
				end
				return
			end
			sequence += 1
			inflight = sequence
			sentAt = os.clock()
			syncSent = false
			local packet: { [string]: unknown } = {
				sequence = sequence,
				points = points,
				starts = segment.starts,
				wallId = if snapshot then snapshot.wallId or Config.wallId else Config.wallId,
			}
			send("stroke", packet)
			segment.starts = false
			if #segment.points == 0 and segment ~= current then
				table.remove(queue, 1)
			end
		elseif inspectPending and reviewRequestId == nil then
			local requestId = HttpService:GenerateGUID(false)
			reviewRequestId = requestId
			sentAt = os.clock()
			syncSent = false
			send("review", { requestId = requestId })
		end
	end
	local function finishStroke(s: Types.Snapshot): ()
		local pending = inflight
		if pending == nil then
			return
		end
		local segment = queue[1]
		if s.sequence < pending and segment then
			segment.starts = true
		end
		inflight = nil
		sequence = s.sequence
	end
	local function waitForConfirmation(s: Types.Snapshot, now: number): ()
		if inflight == nil and reviewRequestId == nil then
			return
		end
		if reviewRequestId ~= nil and player:GetAttribute("ProfileStatus") == "Saving" then
			sentAt, syncSent = now, false
			return
		end
		local elapsed = now - sentAt
		if elapsed >= retryAfter then
			if reviewRequestId ~= nil then
				inspectPending, reviewRequestId, reviewTimedOut = false, nil, true
			else
				finishStroke(s)
			end
		elseif elapsed >= syncAfter and not syncSent then
			syncSent = true
			send("sync", nil)
		end
	end
	local function render(): ()
		local s = snapshot
		if s == nil or disposed then
			return
		end
		local t = function(k: string): string
			return Strings.text(language(), k)
		end
		local priming = s.paintPass == "Primer"
		local firstCoat = s.paintPass == "Coat1"
		local coating = firstCoat or s.paintPass == "Coat2"
		local coatValid = not coating or Coats.validSnapshot(s)
		local primer = if priming
				and s.available ~= false
				and s.surfaceIndex == 1
				and s.surfaceTotal == 2
			then PrimerZones.project(
				Config.columns,
				Config.rows,
				s.mask,
				s.primerTargetMask,
				s.primerTargetCount,
				s.primerCovered
			)
			else nil
		local coverage = if primer
			then View.progress(primer.covered, primer.count, 1)
			elseif priming or not coatValid then View.progress(0, 1, 1)
			elseif firstCoat then View.progress(s.count, Config.columns * Config.rows, 1)
			else View.progress(s.count, Config.columns * Config.rows, Config.threshold)
		if priming then
			title.Text = if primer
				then string.format(
					t(if coverage.covered then "primerCheckReady" else "primerProgress"),
					primer.covered,
					primer.count
				)
				else t("primerWaiting")
		elseif not coatValid then
			title.Text = t("coatWaiting")
		elseif firstCoat then
			title.Text = string.format(
				t(if coverage.covered then "coatOneCheckReady" else "coatOneProgress"),
				s.count,
				Config.columns * Config.rows
			)
		else
			title.Text = string.format(
				t("paintProgress"),
				t(
					if s.error == "ReviewSave"
						then "jobErrorReviewSave"
						elseif s.error == "Drying" then "paintWait"
						elseif coverage.covered then "paintCovered"
						elseif missing then "paintMissing"
						else "paintDrag"
				),
				coverage.percent,
				coverage.target
			)
			if coverage.covered and s.error ~= "Drying" and s.error ~= "ReviewSave" then
				local finishKey = if coverage.percent == 100
					then "paintPerfect"
					elseif coverage.percent >= Config.finishExcellentPercent then "paintExcellent"
					else "paintOptional"
				title.Text = string.format(
					t(finishKey),
					coverage.percent,
					if coverage.percent >= Config.finishExcellentPercent
						then 100
						else Config.finishExcellentPercent
				)
			end
		end
		if coating and coatValid and not firstCoat then
			title.Text = t("coatTwoLabel") .. " · " .. title.Text
		end
		if (s.surfaceTotal or 1) > 1 then
			title.Text = string.format(
				t("surfaceProgress"),
				s.surfaceIndex or 1,
				s.surfaceTotal or 1
			) .. " · " .. title.Text
		end
		fill.Size = UDim2.fromScale(coverage.fill, 1)
		threshold.Visible = (not priming or primer ~= nil) and coatValid
		threshold.Position =
			UDim2.fromScale(if priming or firstCoat then 1 else Config.threshold, 0.5)
		review.Active = active
			and cameraReady
			and not inspectPending
			and (not priming or primer ~= nil)
			and coatValid
		review.AutoButtonColor = review.Active
		review.BackgroundTransparency = if review.Active then 0 else 0.6
		review.Text = t(
			if inspectPending
				then (if priming
					then "primerChecking"
					elseif firstCoat then "coatOneChecking"
					elseif player:GetAttribute("ProfileStatus") == "Saving" then "paintSavingWall"
					else "paintChecking")
				elseif reviewTimedOut then (if priming
					then "primerCheckAgain"
					elseif firstCoat then "coatOneCheckAgain"
					else "paintCheckAgain")
				else (if priming
					then "primerCheck"
					elseif firstCoat then "coatOneCheck"
					else "inspectResult")
		)
		leave.Text = t("leaveWork")
		local remaining = if primer
			then primer.count - primer.covered
			elseif priming or not coatValid then 0
			else math.max(0, Config.columns * Config.rows - s.count)
		local showGaps = manualGaps or (missing and not coverage.covered)
		gaps.Text = if priming and primer == nil
			then t("primerWaiting")
			elseif not coatValid then t("coatWaiting")
			elseif remaining == 0 then t("paintNoGaps")
			else string.format(
				t(if showGaps then "paintGapsHide" else "paintGapsShow"),
				remaining
			)
		gaps.Active = active and cameraReady and not inspectPending and remaining > 0
		gaps.AutoButtonColor = gaps.Active
		gaps.BackgroundTransparency = if gaps.Active then 0 else 0.6
		if ink and coatValid then
			ink.update(s.mask)
			ink.step(os.clock())
		end
		for i, stroke in strokes do
			stroke.Enabled = showGaps
				and string.sub(s.mask, i, i) ~= "1"
				and (not priming or (primer ~= nil and primer.mask:sub(i, i) == "1"))
				and coatValid
		end
	end
	local function refreshInk(): ()
		local currentState = snapshot
		if
			currentState
			and (currentState.paintPass == "Coat1" or currentState.paintPass == "Coat2")
			and not Coats.validSnapshot(currentState)
		then
			return
		end
		if ink then
			ink.destroy()
			ink = nil
		end
		local gui, state = surface, snapshot
		if gui and state and not disposed then
			local visual = PaintSurface.new(
				gui,
				surfaceColor(),
				screen:GetAttribute("LightPaintEffects") == true,
				GuiService.ReducedMotionEnabled,
				if wall then wall.Size.X else nil,
				if wall then wall.Size.Y else nil
			)
			visual.update(state.mask, true)
			ink = visual
		end
	end
	local function enter(target: BasePart, s: Types.Snapshot): ()
		if active or disposed or not coatAllowed(s) then
			return
		end
		local camera = workspace.CurrentCamera
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if camera == nil or humanoid == nil or humanoid.Health <= 0 then
			return
		end
		active = true
		deathConnection = humanoid.Died:Once(stop)
		wall = target
		snapshot = s
		sequence = s.sequence
		previousCameraType = camera.CameraType
		previousSubject = camera.CameraSubject
		previousFrame = camera.CFrame
		previousFov = camera.FieldOfView
		focusStarted = os.clock()
		cameraReady = false
		missing = false
		manualGaps = s.touchingUp == true or s.paintPass == "Primer" or s.paintPass == "Coat1"
		toolbar.Visible = true
		for _, container in { target.Parent, player.Character } do
			if container then
				for _, part in container:GetDescendants() do
					if part:IsA("BasePart") and part ~= target then
						altered[part] = part.LocalTransparencyModifier
						part.LocalTransparencyModifier = 1
					end
				end
			end
		end
		CAS:BindAction(
			"PaintMovement",
			function(): Enum.ContextActionResult
				return Enum.ContextActionResult.Sink
			end,
			false,
			Enum.PlayerActions.CharacterForward,
			Enum.PlayerActions.CharacterBackward,
			Enum.PlayerActions.CharacterLeft,
			Enum.PlayerActions.CharacterRight,
			Enum.PlayerActions.CharacterJump
		)
		for _, name in
			{ "Objective", "Home", "Wallet", "Language", "HomePanel", "JobsPanel", "MapPanel" }
		do
			local gui = screen:FindFirstChild(name)
			if gui and gui:IsA("GuiObject") then
				gui.Visible = false
			end
		end
		local gui = Instance.new("SurfaceGui")
		gui.Name = "LocalPaint"
		gui.Adornee = target
		gui.Face = Enum.NormalId.Back
		gui.ZOffset = 1
		gui.CanvasSize = Vector2.new(720, 480)
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.ClipsDescendants = true
		gui.LightInfluence = 0
		gui.Parent = player.PlayerGui
		surface = gui
		refreshInk()
		for row = 0, Config.rows - 1 do
			for col = 0, Config.columns - 1 do
				local cell = Instance.new("Frame")
				cell.BorderSizePixel = 0
				cell.Position = UDim2.fromScale(col / Config.columns, row / Config.rows)
				cell.Size = UDim2.fromScale(1 / Config.columns, 1 / Config.rows)
				cell.ZIndex = 3
				cell.BackgroundColor3 = paintColor()
				cell.BackgroundTransparency = 1
				cell.Parent = gui
				local stroke = Instance.new("UIStroke")
				stroke.Color = Color3.fromRGB(245, 187, 82)
				stroke.Thickness = 2
				stroke.Enabled = false
				stroke.Parent = cell
				table.insert(strokes, stroke)
			end
		end
		local visual = PaintRoller.new(camera, paintColor(), brushScale())
		roller, sound = visual, visual.sound
		render()
	end
	gaps.Activated:Connect(function()
		local s = snapshot
		local primer = if s
				and s.paintPass == "Primer"
				and s.available ~= false
				and s.surfaceIndex == 1
				and s.surfaceTotal == 2
			then PrimerZones.project(
				Config.columns,
				Config.rows,
				s.mask,
				s.primerTargetMask,
				s.primerTargetCount,
				s.primerCovered
			)
			else nil
		if
			not active
			or disposed
			or not cameraReady
			or inspectPending
			or s == nil
			or s.phase ~= "Painting"
			or ((s.paintPass == "Coat1" or s.paintPass == "Coat2") and not Coats.validSnapshot(s))
			or (
				if s.paintPass == "Primer"
					then primer == nil or primer.covered >= primer.count
					else s.count >= Config.columns * Config.rows
			)
		then
			return
		end
		local coverage = if primer
			then View.progress(primer.covered, primer.count, 1)
			else View.progress(
				s.count,
				Config.columns * Config.rows,
				if s.paintPass == "Coat1" then 1 else Config.threshold
			)
		manualGaps = not (manualGaps or (missing and not coverage.covered))
		missing = false
		render()
	end)
	review.Activated:Connect(function()
		if not active or disposed or not cameraReady or inspectPending then
			return
		end
		local s = snapshot
		if
			s
			and (s.paintPass == "Coat1" or s.paintPass == "Coat2")
			and not Coats.validSnapshot(s)
		then
			return
		end
		if
			s
			and s.paintPass == "Primer"
			and (
				s.available == false
				or s.surfaceIndex ~= 1
				or s.surfaceTotal ~= 2
				or not PrimerZones.project(
					Config.columns,
					Config.rows,
					s.mask,
					s.primerTargetMask,
					s.primerTargetCount,
					s.primerCovered
				)
			)
		then
			return
		end
		held = false
		touch = nil
		current = nil
		inspectPending = true
		reviewTimedOut = false
		flush()
	end)
	leave.Activated:Connect(stop)
	local removingConnection = player.CharacterRemoving:Connect(stop)
	local beganConnection = UIS.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not active then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			stop()
			return
		end
		if processed or inspectPending or not cameraReady then
			return
		end
		if
			not held
			and touch == nil
			and (
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			if #queue >= 4 then
				return
			end
			held = true
			touch = if input.UserInputType == Enum.UserInputType.Touch then input else nil
			pointer = Vector2.new(input.Position.X, input.Position.Y)
			local segment: Segment = { points = {}, starts = true }
			current = segment
			table.insert(queue, segment)
		end
	end)
	local changedConnection = UIS.InputChanged:Connect(function(input: InputObject)
		if input == touch then
			pointer = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)
	local endedConnection = UIS.InputEnded:Connect(function(input: InputObject)
		if
			input == touch
			or (input.UserInputType == Enum.UserInputType.MouseButton1 and held and touch == nil)
		then
			held = false
			touch = nil
			current = nil
			flush()
		end
	end)
	local focusConnection = UIS.WindowFocusReleased:Connect(function()
		held = false
		touch = nil
		current = nil
		lastHit = 0
		if sound then
			sound.Playing = false
		end
	end)
	RunService:BindToRenderStep("PaintingView", Enum.RenderPriority.Camera.Value + 1, function()
		if not active then
			return
		end
		local target, camera, s = wall, workspace.CurrentCamera, snapshot
		if target == nil or not target.Parent or camera == nil or s == nil then
			stop()
			return
		end
		local root = if player.Character
			then player.Character:FindFirstChild("HumanoidRootPart")
			else nil
		if
			root == nil
			or not root:IsA("BasePart")
			or (root.Position - target.Position).Magnitude > Config.maxDistance
		then
			stop()
			return
		end
		local inset = GuiService:GetGuiInset()
		local viewport = camera.ViewportSize
		local distance, offset = View.fit(
			target.Size.X,
			target.Size.Y,
			viewport.X,
			viewport.Y,
			inset.Y + 12,
			toolbar.AbsolutePosition.Y + inset.Y - 12
		)
		local center = target.Position
		camera.CameraType = Enum.CameraType.Scriptable
		local goal = CFrame.lookAt(
			target.CFrame:PointToWorldSpace(Vector3.new(0, 0, distance)),
			center
		) * CFrame.new(0, offset, 0)
		local alpha = if cameraReady
				or GuiService.ReducedMotionEnabled
				or screen:GetAttribute("LightPaintEffects") == true
			then 1
			else math.clamp((os.clock() - focusStarted) / 0.3, 0, 1)
		local eased = alpha * alpha * (3 - 2 * alpha)
		camera.CFrame = if alpha < 1 then previousFrame:Lerp(goal, eased) else goal
		camera.FieldOfView = previousFov + (50 - previousFov) * eased
		camera.Focus = CFrame.new(center)
		cameraReady = alpha >= 1
		if not cameraReady then
			if roller then
				roller.hide()
			end
			render()
			return
		end
		waitForConfirmation(s, os.clock())
		if os.clock() - lastSample >= 0.03 then
			lastSample = os.clock()
			local pos = if touch then pointer else UIS:GetMouseLocation()
			if touch then
				pos += inset
			end
			local ray = camera:ViewportPointToRay(pos.X, pos.Y)
			local origin = target.CFrame:PointToObjectSpace(ray.Origin)
			local direction = target.CFrame:VectorToObjectSpace(ray.Direction)
			local p = Aim.project(
				{ x = origin.X, y = origin.Y, z = origin.Z },
				{ x = direction.X, y = direction.Y, z = direction.Z },
				target.Size.X,
				target.Size.Y,
				target.Size.Z,
				Config.edgeAssist
			)
			if roller then
				if p and not inspectPending and (not UIS.TouchEnabled or held) then
					roller.update(
						target,
						p.u,
						p.v,
						held,
						screen:GetAttribute("LightPaintEffects") ~= true
							and not GuiService.ReducedMotionEnabled
					)
				else
					roller.hide()
				end
			end
			if held and not inspectPending and p then
				local segment = current
				if segment and #segment.points < 24 then
					local last = segment.points[#segment.points]
					if last == nil or (p.u - last.u) ^ 2 + (p.v - last.v) ^ 2 > 0.0001 then
						table.insert(segment.points, p)
						if ink then
							ink.predict(p.u, p.v, brushScale(), os.clock())
						end
					end
				end
				lastHit = os.clock()
			else
				lastHit = 0
			end
		end
		if sound then
			sound.Playing = held and os.clock() - lastHit < 0.15
		end
		if os.clock() - sentAt >= Config.sendInterval then
			flush()
		end
		render()
	end)
	local effectsConnection =
		screen:GetAttributeChangedSignal("LightPaintEffects"):Connect(refreshInk)
	local motionConnection = GuiService:GetPropertyChangedSignal("ReducedMotionEnabled")
		:Connect(refreshInk)
	screen.Destroying:Once(function()
		disposed = true
		stop()
		RunService:UnbindFromRenderStep("PaintingView")
		removingConnection:Disconnect()
		beganConnection:Disconnect()
		changedConnection:Disconnect()
		endedConnection:Disconnect()
		focusConnection:Disconnect()
		effectsConnection:Disconnect()
		motionConnection:Disconnect()
	end)
	return {
		enter = enter,
		stop = stop,
		render = render,
		isActive = function(): boolean
			return active
		end,
		update = function(s: Types.Snapshot): ()
			local previous = snapshot
			snapshot = s
			if not coatAllowed(s) then
				stop()
				render()
				return
			end
			if reviewRequestId ~= nil and s.reviewAck == reviewRequestId then
				inspectPending, reviewRequestId = false, nil
			end
			if inflight and (s.sequence >= inflight or (s.error ~= nil and s.reviewAck == nil)) then
				finishStroke(s)
			elseif inflight == nil then
				sequence = s.sequence
			end
			if s.error == "Coverage" then
				missing = true
			end
			if
				active
				and (s.phase ~= "Painting" or (previous ~= nil and s.workId ~= previous.workId))
			then
				stop()
			end
			render()
		end,
	}
end
return Controller

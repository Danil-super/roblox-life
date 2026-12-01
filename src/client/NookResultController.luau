--!strict
local RS = game:GetService("ReplicatedStorage")
local Finish = require(RS.Shared.PaintFinish)
local Types = require(RS.Shared.JobTypes)
local Scene = require("./PaintResultScene")
local Controller = {}

function Controller.start(
	panel: Frame,
	t: (string) -> string,
	text: (Instance, string, UDim2, UDim2, number) -> TextLabel,
	button: (Instance, string, UDim2, UDim2) -> TextButton,
	closeOther: () -> ()
)
	panel.AnchorPoint, panel.Position = Vector2.one * 0.5, UDim2.fromScale(0.5, 0.5)
	panel.Size, panel.ZIndex, panel.Visible, panel.Active =
		UDim2.new(1, -24, 1, -20), 15, false, true
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize, limit.Parent = Vector2.new(580, 380), panel
	local body = Instance.new("ScrollingFrame")
	body.Name, body.Position, body.Size = "Body", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 1, -60)
	body.BackgroundTransparency, body.BorderSizePixel, body.ScrollBarThickness = 1, 0, 4
	body.CanvasSize, body.Parent = UDim2.new(1, 0, 0, 300), panel
	local function label(name: string, x: number, y: number, half: boolean, size: number): TextLabel
		return text(
			body,
			name,
			UDim2.new(x, 16, 0, y),
			UDim2.new(if half then 0.5 else 1, -32, 0, 36),
			size
		)
	end
	local title = label("Title", 0, 4, false, 22)
	local pay = label("Pay", 0, 42, false, 17)
	local before, after = label("Before", 0, 78, true, 15), label("After", 0.5, 78, true, 15)
	local quality = label("Finish", 0, 254, false, 16)
	local scene = Scene.start(body)
	local close = button(panel, "Close", UDim2.new(0, 16, 1, -52), UDim2.new(1, -32, 0, 44))
	local result: Types.Result? = nil
	local layout: string? = nil
	local function render()
		if not result then
			return
		end
		local grade = Finish.evaluate(result.finish)
		title.Text, pay.Text =
			t(
				if layout == "team"
					then "teamContract"
					elseif layout then "atelierRoom"
					else "nookResultTitle"
			),
			string.format(t("nookResultPay"), result.dollars, result.xp)
		before.Text, after.Text = t("resultBefore"), t("resultAfter")
		quality.Text = if layout == "team"
			then t("teamSubmitted")
			elseif layout then t("atelierDone" .. layout)
			elseif grade then string.format(t("finish" .. grade.grade), grade.percent)
			else ""
		close.Text = t("closeClient")
	end
	local function hide()
		panel.Visible, result, layout = false, nil, nil
		scene.render(nil, "")
	end
	close.Activated:Connect(hide)
	local event = RS:WaitForChild("NookReview")
	assert(event:IsA("RemoteEvent"), "Missing project review event")
	local connection = event.OnClientEvent:Connect(
		function(
			proof: Types.Result,
			pieces: { Scene.Piece },
			beforePieces: { Scene.Piece }?,
			selected: string?
		)
			closeOther()
			result, layout = proof, selected
			render()
			body.CanvasPosition = Vector2.zero
			scene.render(proof, "", pieces, beforePieces)
			panel.Visible = true
		end
	)
	panel.Destroying:Once(function()
		connection:Disconnect()
	end)
	return { render = render, hide = hide }
end
return Controller

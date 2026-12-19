--!strict
-- Small helpers for building UI in code, plus the shared ScreenGui.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

local Ui = {}

Ui.Colors = {
	Panel = Color3.fromRGB(25, 22, 40),
	PanelLight = Color3.fromRGB(45, 40, 70),
	Accent = Color3.fromRGB(255, 170, 40),
	Good = Color3.fromRGB(80, 210, 120),
	Bad = Color3.fromRGB(235, 80, 80),
	Info = Color3.fromRGB(120, 180, 255),
	Text = Color3.new(1, 1, 1),
	Muted = Color3.fromRGB(180, 175, 200),
}

Ui.Font = Enum.Font.FredokaOne

function Ui.corner(parent: Instance, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 12)
	c.Parent = parent
end

function Ui.stroke(parent: Instance, color: Color3?, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = color or Color3.new(0, 0, 0)
	s.Thickness = thickness or 2
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

function Ui.label(props: {
	Name: string,
	Text: string,
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	Color: Color3?,
	Parent: Instance,
}): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = props.Name
	l.Text = props.Text
	l.Size = props.Size
	l.Position = props.Position or UDim2.new()
	l.AnchorPoint = props.AnchorPoint or Vector2.zero
	l.BackgroundTransparency = 1
	l.TextColor3 = props.Color or Ui.Colors.Text
	l.Font = Ui.Font
	l.TextScaled = true
	l.Parent = props.Parent
	return l
end

function Ui.button(props: {
	Name: string,
	Text: string,
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	Color: Color3?,
	Parent: Instance,
}): TextButton
	local b = Instance.new("TextButton")
	b.Name = props.Name
	b.Text = props.Text
	b.Size = props.Size
	b.Position = props.Position or UDim2.new()
	b.AnchorPoint = props.AnchorPoint or Vector2.zero
	b.BackgroundColor3 = props.Color or Ui.Colors.Accent
	b.TextColor3 = Ui.Colors.Text
	b.Font = Ui.Font
	b.TextScaled = true
	b.AutoButtonColor = true
	b.Parent = props.Parent
	Ui.corner(b)
	Ui.stroke(b)
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.12, 0)
	padding.PaddingBottom = UDim.new(0.12, 0)
	padding.PaddingLeft = UDim.new(0.08, 0)
	padding.PaddingRight = UDim.new(0.08, 0)
	padding.Parent = b

	-- Squish a little when pressed, so taps feel responsive on touch screens.
	local scale = Instance.new("UIScale")
	scale.Parent = b
	local pressInfo = TweenInfo.new(0.07)
	local releaseInfo = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	b.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			TweenService:Create(scale, pressInfo, { Scale = 0.9 }):Play()
		end
	end)
	b.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			TweenService:Create(scale, releaseInfo, { Scale = 1 }):Play()
		end
	end)
	return b
end

local screenGui: ScreenGui? = nil

-- The single ScreenGui all HUD pieces go into. A UIScale keeps everything
-- readable on small phones and not huge on big monitors.
function Ui.getScreen(): ScreenGui
	if screenGui then
		return screenGui
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "MeteorRushHUD"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local scale = Instance.new("UIScale")
	scale.Parent = gui
	local function rescale()
		local camera = Workspace.CurrentCamera
		if camera then
			local size = camera.ViewportSize
			scale.Scale = math.clamp(math.min(size.X, size.Y) / 720, 0.6, 1.3)
		end
	end
	rescale()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end

	screenGui = gui
	return gui
end

function Ui.formatNumber(n: number): string
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if formatted:sub(1, 1) == "," then
		formatted = formatted:sub(2)
	end
	return formatted
end

return Ui

--!strict
--[[
	PromptButton: the round button over something you can use, on phones.

	Roblox draws its own "press here" box for every ProximityPrompt, and it is square. On a
	phone this takes its place: a round button to press, and a small plate that says what
	it is. Computers and gamepads keep the boxes with the key in them.

	PromptButton.init() does it for every prompt in the world. TalkController calls
	PromptButton.show() itself, to say more about a villager.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Look = require(script.Parent.Look)
local Ui = require(script.Parent.Ui)

local PromptButton = {}

PromptButton.OWN = "OwnButton" -- an attribute on prompts that call show() themselves

export type Words = {
	Action: string, -- on the button
	Name: string, -- under it
	Line: string?, -- and a second line
	LineColor: Color3?,
	Color: Color3?, -- of the button
}

local SIZE = 92 -- of the button
local WIDTH, WIDTH_LINE = 180, 230 -- of the plate, without and with a second line
local EDGE = 8 -- a board cuts off what sticks out
local POP = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local function adornee(prompt: ProximityPrompt): Instance?
	local parent = prompt.Parent
	if parent and parent:IsA("Model") then
		return parent.PrimaryPart
	end
	return parent
end

-- Shows the button until the prompt goes away. `icon` is a name for Look.icon, `beside` puts
-- it at the right of what it belongs to instead of over it. Returns a function
-- that changes the words, and one that runs `callback` when it is gone.
function PromptButton.show(
	prompt: ProximityPrompt,
	words: Words,
	icon: string?,
	beside: boolean?
): ((Words) -> (), (callback: () -> ()) -> ())
	local scale = Ui.getScale()
	local width = if words.Line then WIDTH_LINE else WIDTH
	local height = SIZE + 6 + (if words.Line then 58 else 34)

	local board = Instance.new("BillboardGui")
	board.Name = "PromptButton"
	board.Size = UDim2.fromOffset((width + 2 * EDGE) * scale, (height + 2 * EDGE) * scale)
	if beside then
		-- Next to a villager's head, so it doesn't cover their face.
		board.SizeOffset = Vector2.new(0.5, 0)
		board.StudsOffset = Vector3.new(1.3, 0, 0)
	end
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	board.Active = true
	board.ResetOnSpawn = false
	board.Adornee = adornee(prompt) :: any

	local all = Look.box("All", UDim2.fromOffset(width, height), UDim2.fromScale(0.5, 0.5), nil, board)
	all.AnchorPoint = Vector2.new(0.5, 0.5)
	local allScale = Instance.new("UIScale")
	allScale.Scale = scale * 0.7
	allScale.Parent = all

	local button = Ui.button({
		Quiet = true, -- it works when it goes down, and then the window is heard
		Round = true,
		Name = "Press",
		Text = if icon then "" else words.Action,
		Size = UDim2.fromOffset(SIZE, SIZE),
		Position = UDim2.fromScale(0.5, 0),
		AnchorPoint = Vector2.new(0.5, 0),
		Color = words.Color or Ui.Colors.Good,
		Parent = all,
	})
	local action: TextLabel? = nil
	if icon then
		Look.icon(icon)({
			Size = 42,
			Position = UDim2.fromScale(0.5, 0.35),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Parent = button,
		})
		action = Ui.label({
			Name = "Action",
			Text = words.Action,
			Size = UDim2.fromOffset(68, 27), -- long ones go on two lines
			Position = UDim2.fromScale(0.5, 0.74),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Parent = button,
		})
	end

	-- Fills up while a prompt that takes a moment is held.
	local fill = Look.box("Hold", UDim2.new(), UDim2.fromScale(0.5, 0.5), Color3.new(1, 1, 1), button)
	fill.AnchorPoint = Vector2.new(0.5, 0.5)
	fill.BackgroundTransparency = 0.6
	fill.ZIndex = 0
	Ui.corner(fill, SIZE)

	local plate = Look.box(
		"Plate",
		UDim2.fromOffset(width, height - SIZE - 6),
		UDim2.fromOffset(0, SIZE + 6),
		Ui.Colors.Panel,
		all
	)
	Ui.chunky(plate, 12, 2)
	local name = Ui.label({
		Name = "Name",
		Text = words.Name,
		Size = UDim2.new(1, -16, 0, 23),
		Position = UDim2.new(0.5, 0, 0, 5),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = plate,
	})
	local line = Ui.label({
		Name = "Line",
		Text = words.Line or "",
		Size = UDim2.new(1, -16, 0, 19),
		Position = UDim2.new(0.5, 0, 0, 32),
		AnchorPoint = Vector2.new(0.5, 0),
		Color = words.LineColor,
		Parent = plate,
	})

	local function isPress(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
	end
	button.InputBegan:Connect(function(input)
		if isPress(input) then
			if prompt.HoldDuration > 0 then
				TweenService:Create(
					fill,
					TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear),
					{ Size = UDim2.fromScale(1, 1) }
				):Play()
			end
			prompt:InputHoldBegin()
		end
	end)
	button.InputEnded:Connect(function(input)
		if isPress(input) then
			TweenService:Create(fill, TweenInfo.new(0.1), { Size = UDim2.new() }):Play()
			prompt:InputHoldEnd()
		end
	end)

	board.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	TweenService:Create(allScale, POP, { Scale = scale }):Play()

	local callbacks: { () -> () } = {}
	prompt.PromptHidden:Once(function()
		board:Destroy()
		for _, callback in callbacks do
			callback()
		end
	end)
	return function(now)
		if action then
			action.Text = now.Action
		else
			button.Text = now.Action
		end
		button.BackgroundColor3 = now.Color or Ui.Colors.Good
		name.Text = now.Name
		line.Text = now.Line or ""
		line.TextColor3 = now.LineColor or Ui.Colors.Text
	end, function(callback)
		table.insert(callbacks, callback)
	end
end

-- What is on the button, by the id of a shop or the name of the prompt.
local ICONS: { [string]: string } = {
	PickaxeShop = "PickSteel",
	BackpackShop = "Bag2",
	UpgradeShop = "Gear",
	PassShop = "DoubleCoins",
	SkinStall = "Paint",
	RebirthPrompt = "Rebirth",
	DroneBayPrompt = "Drone",
	MerchantPrompt = "Gift",
	FlyHome = "Rocket",
	Board = "Rocket",
	BloomPrompt = "Shard",
}

local function iconFor(prompt: ProximityPrompt): string?
	local station = prompt.Parent and prompt.Parent:GetAttribute("Station")
	return if typeof(station) == "string" then ICONS[station] else ICONS[prompt.Name]
end

function PromptButton.init()
	if not Ui.isPhone() then
		return
	end
	-- Custom means that Roblox draws nothing. This only changes it on this device.
	local function take(thing: Instance)
		if thing:IsA("ProximityPrompt") and thing.Style ~= Enum.ProximityPromptStyle.Custom then
			thing.Style = Enum.ProximityPromptStyle.Custom
		end
	end
	Workspace.DescendantAdded:Connect(take)
	for _, thing in Workspace:GetDescendants() do
		take(thing)
	end
	-- No list of the prompts it took: a weak table forgets them while they are still in the
	-- world, and then nothing shows at all.
	ProximityPromptService.PromptShown:Connect(function(prompt)
		if prompt:GetAttribute(PromptButton.OWN) == true or prompt.Style ~= Enum.ProximityPromptStyle.Custom then
			return
		end
		local fine, problem = pcall(function()
			PromptButton.show(prompt, { Action = prompt.ActionText, Name = prompt.ObjectText }, iconFor(prompt))
		end)
		if not fine then
			-- Never leave a player without a way to press it.
			warn(`[PromptButton] {problem}`)
			prompt.Style = Enum.ProximityPromptStyle.Default
		end
	end)
end

return PromptButton

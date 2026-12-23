--!strict
--[[
	TalkController: talking to villagers.

	- Walk up to anyone and a card shows their name, their job, the quest they have
	  for you and a button to talk. (VillageController makes them stop and look.)
	- The talk window shows what they say a page at a time. Quests are taken and
	  handed in there; the server checks both (QuestService).
	- Walking away ends the talk.

	The card is a custom look for Roblox's own ProximityPrompt, so it works with
	touch, the F key and a gamepad, and only one shows at a time. Phones get a round
	button instead (PromptButton).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Quests = require(ReplicatedStorage.Shared.Quests)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local HudController = require(script.Parent.HudController)
local QuestController = require(script.Parent.QuestController)
local Look = require(script.Parent.Parent.Look)
local PromptButton = require(script.Parent.Parent.PromptButton)
local PromptLock = require(script.Parent.Parent.PromptLock)
local Ui = require(script.Parent.Parent.Ui)
local VillagerPeople = require(script.Parent.Parent.VillagerPeople)

local player = Players.LocalPlayer

local TalkController = {}

local PROMPT_NAME = "VillagerPrompt"
local LETTERS_PER_SECOND = 55
local CARD_SIZE = Vector2.new(250, 138)
local PORTRAIT_REACH = 3 -- studs around the head that show in the talk window

type Choice = { text: string, color: Color3?, action: () -> () }

local function text(model: Instance, name: string): string
	local value = model:GetAttribute(name)
	return if typeof(value) == "string" then value else ""
end

local function giverOf(model: Instance): Quests.Giver?
	return Quests.giver(text(model, "Giver"))
end

-- The talk window ------------------------------------------------------------------------

local panel: Frame
local nameLabel: TextLabel
local jobLabel: TextLabel
local speech: TextLabel
local portrait: ViewportFrame
local rewardLabel: TextLabel
local buttons: { TextButton } = {}

local talkingTo: Model? = nil
local choices: { Choice } = {}
local typed = 0 -- letters shown so far
local busy = false -- waiting for the server

local function close()
	local model = talkingTo
	if model then
		model:SetAttribute("Talking", nil)
	end
	talkingTo = nil
	Ui.setOpen(panel, false)
	PromptLock.set("Talk", false)
end

-- Shows one page, with a button for each choice.
local function say(line: string, reward: string?, list: { Choice })
	speech.Text = line
	speech.MaxVisibleGraphemes = 0
	typed = 0
	rewardLabel.Text = reward or ""
	choices = list
	for i, button in buttons do
		local choice = list[i]
		button.Visible = choice ~= nil
		if choice then
			button.Text = choice.text
			button.BackgroundColor3 = choice.color or Ui.Colors.PanelLight
		end
	end
end

-- Shows the pages one after another, then the choices on the last one.
local function sayAll(pages: { string }, reward: string?, last: { Choice })
	local function page(i: number)
		if i >= #pages then
			say(pages[#pages], reward, last)
		else
			say(pages[i], nil, {
				{
					text = "Next",
					color = Ui.Colors.Info,
					action = function()
						page(i + 1)
					end,
				},
			})
		end
	end
	page(1)
end

-- Asks the server. Runs `after` if it said yes and you're still talking.
local function request(action: "Accept" | "HandIn", giver: Quests.Giver, after: () -> ())
	if busy then
		return
	end
	busy = true
	local model = talkingTo
	local reached, ok, message = pcall(function()
		return Remotes.get().Quest:InvokeServer(action, giver.Id)
	end)
	busy = false
	if not reached then
		HudController.notify("Something went wrong. Please try again.", "bad")
		return
	end
	-- A reward gets its own card (QuestController).
	if typeof(message) == "string" and not (ok == true and action == "HandIn") then
		HudController.notify(message, if ok == true then "good" else "bad")
	end
	if ok == true and talkingTo == model and model then
		after()
	end
end

local GOODBYE: Choice = { text = "Goodbye", action = close }

local function offer(giver: Quests.Giver, quest: Quests.Quest)
	sayAll(quest.Offer, `{quest.Title}: {QuestController.rewardText(quest)}`, {
		{
			text = "Accept quest",
			color = Ui.Colors.Good,
			action = function()
				request("Accept", giver, close)
			end,
		},
		{ text = "Not now", action = close },
	})
end

local function talkAboutQuests(giver: Quests.Giver)
	local status, quest = QuestController.status(giver)
	if status == "Locked" then
		say(giver.Locked or giver.Idle, nil, { GOODBYE })
	elseif quest == nil then
		sayAll({ giver.Idle, "Come back tomorrow. I'll have something new for you to do." }, nil, { GOODBYE })
	elseif status == "Offer" then
		offer(giver, quest)
	elseif status == "Working" then
		say(quest.Remind, `{quest.Task} {QuestController.progressText(quest)}`, { GOODBYE })
	else
		sayAll(quest.Finish, `Reward: {QuestController.rewardText(quest)}`, {
			{
				text = "Take reward",
				color = Ui.Colors.Good,
				action = function()
					request("HandIn", giver, function()
						-- Worked out here, because the new progress may not have arrived yet.
						local nextQuest = Quests.following(giver, quest)
						if nextQuest then
							offer(giver, nextQuest)
						else
							say(giver.Idle, nil, { GOODBYE })
						end
					end)
				end,
			},
		})
	end
end

-- A picture of who is talking. Only their parts are copied: the villager itself has
-- tags that other controllers listen to.
local function drawPortrait(model: Model)
	portrait:ClearAllChildren()
	local head = model.PrimaryPart
	if head == nil then
		return
	end
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") or part.Transparency >= 1 then
			continue
		elseif (part.Position - head.Position).Magnitude > PORTRAIT_REACH then
			continue -- out of the picture
		end
		local copy = part:Clone()
		for _, child in copy:GetChildren() do
			if not (child:IsA("DataModelMesh") or child:IsA("Decal") or child:IsA("SurfaceAppearance")) then
				child:Destroy()
			end
		end
		for _, tag in copy:GetTags() do
			copy:RemoveTag(tag)
		end
		copy.Parent = portrait
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = 28
	local middle = head.Position - Vector3.new(0, 0.25, 0)
	-- Uploaded pieces come turned around, so the part's own front is the back of the head.
	local turned = if head:IsA("MeshPart") then Config.Refinery.MeshTurn else 0
	local front = head.CFrame * CFrame.Angles(0, math.rad(turned - 16), 0)
	camera.CFrame = CFrame.lookAt(middle + front.LookVector * 6.2, middle)
	camera.Parent = portrait
	portrait.CurrentCamera = camera
end

local function open(model: Model)
	close()
	talkingTo = model
	model:SetAttribute("Talking", true)
	nameLabel.Text = text(model, "DisplayName")
	jobLabel.Text = text(model, "JobTitle")
	drawPortrait(model)
	Ui.setOpen(panel, true)
	PromptLock.set("Talk", true) -- no other buttons while talking
	local giver = giverOf(model)
	if giver then
		talkAboutQuests(giver)
	else
		say(VillagerPeople.say(text(model, "Lines"):split("\n")), nil, { GOODBYE })
	end
end

local function buildPanel()
	panel = Instance.new("Frame")
	panel.Name = "TalkPanel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -20)
	panel.Size = UDim2.fromOffset(700, 226)
	panel.BackgroundColor3 = Ui.Colors.Panel
	panel.Visible = false
	panel.Active = true -- taps on it don't mine or move the camera
	panel.ZIndex = 10
	panel.Parent = Ui.getScreen()
	Ui.chunky(panel, 24, 5)
	Ui.fit(panel)

	-- Who is talking: their picture, with their name on a plate under it.
	local scene = Look.scene(panel, Vector2.new(150, 150), Vector2.new(14, 14), {
		Color = Color3.fromRGB(86, 130, 176),
		Stars = 0,
	})
	portrait = Instance.new("ViewportFrame")
	portrait.Name = "Portrait"
	portrait.Size = UDim2.fromScale(1, 1)
	portrait.BackgroundTransparency = 1
	portrait.Ambient = Color3.fromRGB(170, 172, 186)
	portrait.LightColor = Color3.fromRGB(255, 244, 226)
	portrait.LightDirection = Vector3.new(-1, -1.2, -0.6)
	portrait.Parent = scene.Frame
	Ui.corner(portrait, 6)
	local plate = Look.box("Plate", UDim2.fromOffset(150, 48), UDim2.fromOffset(14, 164), Ui.Colors.Accent, panel)
	Ui.chunky(plate, 12, 3)
	nameLabel = Ui.label({
		Name = "Name",
		Text = "",
		Size = UDim2.new(1, -14, 0, 23),
		Position = UDim2.fromOffset(7, 3),
		Parent = plate,
	})
	jobLabel = Ui.label({
		Name = "Job",
		Text = "",
		Size = UDim2.new(1, -14, 0, 16),
		Position = UDim2.fromOffset(7, 27),
		Parent = plate,
	})

	local glass = Look.box("Glass", UDim2.new(1, -188, 0, 108), UDim2.fromOffset(174, 14), Look.Night, panel)
	Ui.well(glass)
	speech = Ui.label({
		Name = "Speech",
		Text = "",
		Size = UDim2.new(1, -28, 0, 90),
		Position = UDim2.fromOffset(14, 9),
		Parent = glass,
	})
	speech.TextScaled = false
	speech.TextSize = 28
	speech.TextWrapped = true
	speech.TextXAlignment = Enum.TextXAlignment.Left
	speech.TextYAlignment = Enum.TextYAlignment.Top

	rewardLabel = Ui.label({
		Name = "Reward",
		Text = "",
		Size = UDim2.new(1, -196, 0, 20),
		Position = UDim2.fromOffset(180, 127),
		Color = Ui.Colors.Gold,
		Parent = panel,
	})
	rewardLabel.TextXAlignment = Enum.TextXAlignment.Left

	for i = 1, 2 do
		local button = Ui.button({
			Name = "Choice" .. i,
			Text = "",
			Size = UDim2.fromOffset(200, 52),
			Position = UDim2.new(1, -14 - (i - 1) * 210, 1, -12),
			AnchorPoint = Vector2.new(1, 1),
			Parent = panel,
		})
		button.TextScaled = false
		button.TextSize = 24
		button.Activated:Connect(function()
			-- The first tap shows the whole page, so nobody skips a line by accident.
			if speech.MaxVisibleGraphemes >= 0 then
				speech.MaxVisibleGraphemes = -1
				return
			end
			local choice = choices[i]
			if choice and talkingTo then
				choice.action()
			end
		end)
		buttons[i] = button
	end
end

-- The card over a villager ------------------------------------------------------------------

local function cardQuestLine(model: Model): (string, Color3, string)
	local giver = giverOf(model)
	if giver then
		local status, quest = QuestController.status(giver)
		if quest and status == "Offer" then
			return `? {if Quests.isDaily(quest) then "Daily quest" else "Quest"}: {quest.Title}`,
				Ui.Colors.Accent,
				"Quest"
		elseif quest and status == "Ready" then
			return `! Quest done: {quest.Title}`, Ui.Colors.Good, "Get reward"
		elseif quest and status == "Working" then
			return `{quest.Title} {QuestController.progressText(quest)}`, Ui.Colors.Info, "Talk"
		end
	end
	return "No quest right now", Ui.Colors.Muted, "Talk"
end

local function showCard(prompt: ProximityPrompt, model: Model, inputType: Enum.ProximityPromptInputType)
	local head = model.PrimaryPart
	if head == nil then
		return
	end
	if Ui.isPhone() then
		local function words(): PromptButton.Words
			local line, color, action = cardQuestLine(model)
			return { Action = action, Name = text(model, "DisplayName"), Line = line, LineColor = color }
		end
		local change, onGone = PromptButton.show(prompt, words(), "Talk", true)
		local connection = player:GetAttributeChangedSignal("Quests"):Connect(function()
			change(words())
		end)
		QuestController.hideMarker(model)
		onGone(function()
			connection:Disconnect()
			QuestController.hideMarker(nil)
		end)
		return
	end
	local screenScale = Ui.getScreen():FindFirstChildOfClass("UIScale")
	local scale = if screenScale then screenScale.Scale else 1

	local board = Instance.new("BillboardGui")
	board.Name = "VillagerCard"
	board.Size = UDim2.fromOffset(CARD_SIZE.X * scale, CARD_SIZE.Y * scale)
	-- Beside their head, so it covers neither their face nor the top bar.
	board.SizeOffset = Vector2.new(0.5, 0)
	board.StudsOffset = Vector3.new(1.3, 0, 0)
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	board.Active = true
	board.ResetOnSpawn = false
	board.Adornee = head

	local card = Instance.new("Frame")
	card.Size = UDim2.fromOffset(CARD_SIZE.X - 8, CARD_SIZE.Y - 8)
	card.Position = UDim2.fromOffset(4, 4)
	card.BackgroundColor3 = Ui.Colors.Panel
	card.Parent = board
	Ui.chunky(card, 18)
	local cardScale = Instance.new("UIScale")
	cardScale.Scale = scale
	cardScale.Parent = card

	Ui.label({
		Name = "Name",
		Text = text(model, "DisplayName"),
		Size = UDim2.new(1, -20, 0, 25),
		Position = UDim2.fromOffset(10, 6),
		Parent = card,
	})
	Ui.label({
		Name = "Job",
		Text = text(model, "JobTitle"),
		Size = UDim2.new(1, -20, 0, 16),
		Position = UDim2.fromOffset(10, 31),
		Color = Ui.Colors.Muted,
		Parent = card,
	})
	local glass = Look.box("Glass", UDim2.new(1, -16, 0, 27), UDim2.fromOffset(8, 51), Look.Night, card)
	Ui.well(glass)
	local questLabel = Ui.label({
		Name = "Quest",
		Text = "",
		Size = UDim2.new(1, -14, 0, 18),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = glass,
	})
	local button = Ui.button({
		Quiet = true, -- it works when it goes down, and then the window is heard
		Name = "Talk",
		Text = "",
		Size = UDim2.new(1, -40, 0, 42),
		Position = UDim2.new(0.5, 0, 1, -7),
		AnchorPoint = Vector2.new(0.5, 1),
		Color = Ui.Colors.Good,
		Parent = card,
	})
	local key = if inputType == Enum.ProximityPromptInputType.Keyboard
		then ` [{prompt.KeyboardKeyCode.Name}]`
		elseif inputType == Enum.ProximityPromptInputType.Gamepad then " [X]"
		else ""

	local function refresh()
		local line, color, action = cardQuestLine(model)
		questLabel.Text, questLabel.TextColor3 = line, color
		button.Text = action .. key
	end
	refresh()
	local connection = player:GetAttributeChangedSignal("Quests"):Connect(refresh)

	-- Pressing the button is the same as pressing the key.
	button.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			prompt:InputHoldBegin()
		end
	end)
	button.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			prompt:InputHoldEnd()
		end
	end)

	board.Parent = player:WaitForChild("PlayerGui")
	QuestController.hideMarker(model)
	cardScale.Scale = scale * 0.7
	TweenService
		:Create(cardScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = scale })
		:Play()

	prompt.PromptHidden:Once(function()
		connection:Disconnect()
		board:Destroy()
		QuestController.hideMarker(nil)
	end)
end

local function addPrompt(model: Instance)
	local head = if model:IsA("Model") then model.PrimaryPart else nil
	if head == nil or head:FindFirstChild(PROMPT_NAME) then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt:SetAttribute(PromptButton.OWN, true)
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.MaxActivationDistance = Config.Quests.TalkDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = head
	prompt.PromptShown:Connect(function(inputType)
		showCard(prompt, model :: Model, inputType)
	end)
	prompt.Triggered:Connect(function()
		open(model :: Model)
	end)
end

-- -----------------------------------------------------------------------------------------

function TalkController.init()
	buildPanel()
	CollectionService:GetInstanceAddedSignal("Villager"):Connect(addPrompt)
	for _, model in CollectionService:GetTagged("Villager") do
		addPrompt(model)
	end

	RunService.Heartbeat:Connect(function(dt)
		local model = talkingTo
		if model == nil then
			return
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local head = model.PrimaryPart
		if
			root == nil
			or not root:IsA("BasePart")
			or head == nil
			or not head:IsDescendantOf(Workspace)
			or (root.Position - head.Position).Magnitude > Config.Quests.LeaveDistance
		then
			close()
			return
		end
		-- The words appear a few letters at a time.
		if speech.MaxVisibleGraphemes >= 0 then
			typed += dt * LETTERS_PER_SECOND
			speech.MaxVisibleGraphemes = if typed >= (utf8.len(speech.Text) or 0) then -1 else math.floor(typed)
		end
	end)
end

return TalkController

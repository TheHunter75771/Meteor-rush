--!strict
--[[
	FirstStepsController: shows a new player around, from spawning to their first
	pickaxe.

	- Elder Maren talks over the radio: a small card at the bottom of the screen.
	  It never has to be tapped, and nothing waits for it.
	- A tip about the controls follows, for the kind of device being used.
	- The camera starts out looking away from the village, where the first meteor
	  comes down.

	The quests are normal ones (Shared/Quests, those with Radio), and the server
	starts and pays them. The tracker, its arrow and the beam show where to go
	(QuestController, MiningController).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local PlotSpots = require(ReplicatedStorage.Shared.PlotSpots)
local Quests = require(ReplicatedStorage.Shared.Quests)
local MiningController = require(script.Parent.MiningController)
local QuestController = require(script.Parent.QuestController)
local Ui = require(script.Parent.Parent.Ui)

local player = Players.LocalPlayer

local FirstStepsController = {}

local LETTERS_PER_SECOND = 55
local PAUSE = 1.5 -- seconds a message stays on top of the time it takes to read

type Device = "Touch" | "Keys" | "Gamepad"

-- What to press, for the quests where that is new.
local TIPS: { [string]: { [Device]: string } } = {
	Elder1 = {
		Touch = "Hold the MINE button when you're next to a meteor.",
		Keys = "Walk up to a meteor, then hold the left mouse button to mine it.",
		Gamepad = "Hold the right trigger when you're next to a meteor.",
	},
	Elder4 = {
		Touch = "Tap SPRINT to run.",
		Keys = "Hold Shift to run.",
		Gamepad = "Click the left stick to run.",
	},
}

type Page = { from: string, text: string, isTip: boolean }

local card: Frame
local fromLabel: TextLabel
local speech: TextLabel

local pages: { Page } = {} -- still to be shown
local showing: Page? = nil
local shownFor = 0
local lastQuest: Quests.Quest? = nil

local function device(): Device
	local last = UserInputService:GetLastInputType()
	if string.find(last.Name, "Gamepad") then
		return "Gamepad"
	elseif last == Enum.UserInputType.Touch then
		return "Touch"
	end
	return if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then "Touch" else "Keys"
end

local function add(giver: Quests.Giver, lines: { string })
	for _, line in lines do
		table.insert(pages, { from = giver.Name, text = line, isTip = false })
	end
end

-- Works out what Maren has to say when the quest changes.
local function onQuests()
	local giver, quest, count = QuestController.radio()
	local before = lastQuest
	if quest == before then
		return
	end
	lastQuest = quest
	MiningController.setTeaching(quest ~= nil and quest.Goal == "Mine")
	pages = {} -- what's left to say about the last one is old news
	if giver == nil or quest == nil then
		return
	end
	if before and before.Radio == "Both" and QuestController.isDone(before.Id) then
		add(giver, before.Finish)
	end
	-- Someone who comes back halfway only needs a reminder.
	add(giver, if count > 0 then { quest.Remind } else quest.Offer)
	local tip = TIPS[quest.Id]
	if tip then
		table.insert(pages, { from = "Tip", text = tip[device()], isTip = true })
	end
end

local function readingTime(page: Page): number
	if page.isTip then
		return Config.FirstSteps.TipTime
	end
	return PAUSE + (utf8.len(page.text) or 0) / Config.FirstSteps.ReadSpeed
end

local function show(page: Page?)
	showing = page
	shownFor = 0
	Ui.setOpen(card, page ~= nil)
	if page then
		fromLabel.Text = page.from
		speech.Text = page.text
		speech.TextColor3 = if page.isTip then Ui.Colors.Gold else Ui.Colors.Text
		speech.MaxVisibleGraphemes = 0
	end
end

local function step(dt: number)
	-- Nothing is said behind a menu or a shop, or before the player has spawned.
	if player.Character == nil or Ui.isFocused() then
		return
	end
	local page = showing
	if page then
		shownFor += dt
		local letters = math.floor(shownFor * LETTERS_PER_SECOND)
		speech.MaxVisibleGraphemes = if letters >= (utf8.len(page.text) or 0) then -1 else letters
		if shownFor < readingTime(page) then
			return
		end
	end
	if page or #pages > 0 then
		show(table.remove(pages, 1))
	end
end

local function buildCard()
	card = Instance.new("Frame")
	card.Name = "RadioCard"
	card.AnchorPoint = Vector2.new(0.5, 1)
	card.Position = UDim2.new(0.5, 0, 1, -20) -- the talk window opens over it
	card.Size = UDim2.fromOffset(470, 104)
	card.BackgroundColor3 = Ui.Colors.Panel
	card.BackgroundTransparency = 0.1
	card.Visible = false
	card.Parent = Ui.getScreen()
	Ui.chunky(card, 18, 3)
	Ui.radioIcon({
		Size = 54,
		Position = UDim2.new(0, 16, 0.5, 4),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = card,
	})
	fromLabel = Ui.label({
		Name = "From",
		Text = "",
		Size = UDim2.new(1, -100, 0, 20),
		Position = UDim2.fromOffset(86, 9),
		Color = Ui.Colors.Accent,
		Parent = card,
	})
	fromLabel.TextXAlignment = Enum.TextXAlignment.Left
	speech = Ui.label({
		Name = "Speech",
		Text = "",
		Size = UDim2.new(1, -100, 0, 64),
		Position = UDim2.fromOffset(86, 32),
		Parent = card,
	})
	speech.TextScaled = false
	speech.TextSize = 19
	speech.TextWrapped = true
	speech.TextXAlignment = Enum.TextXAlignment.Left
	speech.TextYAlignment = Enum.TextYAlignment.Top
end

-- Turns the camera to where the first meteor will land. The character spawns
-- looking at the plot, with its back to the wilds.
local function lookOut()
	while player.Character == nil or Ui.isFocused() do
		task.wait(0.1)
	end
	task.wait(0.3) -- the server is still putting the character on its plot
	local index = player:GetAttribute("PlotIndex")
	local camera = Workspace.CurrentCamera
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if
		typeof(index) ~= "number"
		or camera == nil
		or camera.CameraType ~= Enum.CameraType.Custom
		or root == nil
		or not root:IsA("BasePart")
	then
		return
	end
	local out = PlotSpots.center(index).Unit
	camera.CFrame = CFrame.lookAt(root.Position - out * 12 + Vector3.new(0, 5, 0), root.Position + out * 40)
end

function FirstStepsController.init()
	buildCard()
	QuestController.onChanged(onQuests)
	onQuests()
	if player:GetAttribute("Quests") ~= nil and not QuestController.isDone(Quests.Givers[1].Line[1].Id) then
		task.spawn(lookOut)
	end
	RunService.Heartbeat:Connect(step)
end

return FirstStepsController

--!strict
--[[
	RocketService: building the rocket at the launch site.

	- Each piece has a step-on button (RocketBuilder makes them). A piece can be
	  bought once the quest line that unlocks it is finished.
	- The server checks where players stand, whether they may buy and what it
	  costs. Clients never ask for a purchase.
	- Everyone shares the site, so each player's device draws their own rocket
	  (RocketController). These attributes on the player tell it what to draw:
	    RocketOwned  pieces bought, like "Plans,Frame"
	    RocketOpen   pieces the player may buy now
	    RocketRebirths  rebirths still needed before building (0 = none)
	    RocketFree   true while testing in Studio (Config.Rocket.StudioTest)

	- A finished rocket gives a title and a skin (Config.Rocket.Reward). Players who
	  finished theirs before there was a reward get it when they join.

	LaunchService launches the finished rocket.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Film = require(ReplicatedStorage.Shared.Film)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Rocket = require(ReplicatedStorage.Shared.Rocket)
local CosmeticService = require(script.Parent.CosmeticService)
local DataService = require(script.Parent.DataService)
local QuestService = require(script.Parent.QuestService)
local StepOn = require(script.Parent.StepOn)

local RocketService = {}

local CHECK_EVERY = 0.12 -- seconds
local TESTING = Config.Rocket.StudioTest and RunService:IsStudio()

local buttons: { [string]: BasePart } = {}
-- The button a player is standing on. It stays set until they leave it, so one
-- step buys one thing.
local standingOn: { [Player]: string } = {}
-- What players have built while testing in Studio. Never saved.
local testOwned: { [Player]: Rocket.Owned } = {}

local function ownedBy(player: Player, data: DataService.PlayerData): Rocket.Owned
	if not TESTING then
		return data.Rocket
	end
	local owned = testOwned[player]
	if owned == nil then
		owned = {}
		testOwned[player] = owned
	end
	return owned
end

-- How many more rebirths the player needs before building anything.
local function rebirthsLeft(data: DataService.PlayerData): number
	if TESTING then
		return 0
	end
	return math.max(0, Config.Rocket.RebirthsNeeded - data.Rebirths)
end

local function isOpen(data: DataService.PlayerData, piece: Config.RocketPiece): boolean
	return TESTING or (rebirthsLeft(data) == 0 and data.Quests.Done[piece.Quest] == true)
end

local function publish(player: Player, data: DataService.PlayerData)
	local open: Rocket.Owned = {}
	for _, piece in Config.Rocket.Pieces do
		open[piece.Id] = isOpen(data, piece)
	end
	player:SetAttribute("RocketOwned", Rocket.pack(ownedBy(player, data)))
	player:SetAttribute("RocketOpen", Rocket.pack(open))
	player:SetAttribute("RocketRebirths", rebirthsLeft(data))
	player:SetAttribute("RocketFree", TESTING)
end

function RocketService.isComplete(player: Player): boolean
	local data = DataService.getData(player)
	return data ~= nil and Rocket.isComplete(ownedBy(player, data))
end

-- Call it before DataService.sync. A player's saves share their skins, so the skin comes
-- once, and the title with every save's own rocket.
local function reward(player: Player, data: DataService.PlayerData, justFinished: boolean): boolean
	local isNew = CosmeticService.earnSkin(data, Config.Rocket.Reward.Skin)
	if isNew or justFinished then
		QuestService.giveTitle(player, data, Config.Rocket.Reward.Title)
	end
	return isNew
end

local function rewardText(): string
	local skin = Cosmetics.get(Config.Rocket.Reward.Skin)
	return `You earned the {if skin then skin.DisplayName else "new"} skin and the title "{Config.Rocket.Reward.Title}"!`
end

local function buy(player: Player, id: string): (boolean, string)
	local piece = Rocket.get(id)
	local data = DataService.getData(player)
	if piece == nil or data == nil then
		return false, "That can't be built right now."
	end
	local owned = ownedBy(player, data)
	if owned[id] == true then
		return false, `{piece.DisplayName} is already built.`
	end
	local left = rebirthsLeft(data)
	if left > 0 then
		return false, `{piece.DisplayName}: rebirth {left} more {if left == 1 then "time" else "times"} first.`
	end
	if not isOpen(data, piece) then
		return false, `{piece.DisplayName}: finish {piece.Giver}'s quests first.`
	end
	local price = if TESTING then 0 else piece.Price
	if data.Coins < price then
		return false, `{piece.DisplayName}: you need {price - data.Coins} more Coins.`
	end
	data.Coins -= price
	owned[id] = true
	local finished = Rocket.isComplete(owned)
	local isNew = finished and reward(player, data, true)
	DataService.sync(player) -- also runs publish
	if finished then
		Remotes.get().Notify:FireAllClients(`{player.DisplayName} finished building their rocket!`, "good", "Info")
		return true,
			if isNew
				then `The rocket is finished! {rewardText()}`
				else "The rocket is finished! It stands ready for launch day."
	end
	return true, `{piece.DisplayName} built! {Rocket.count(owned)} of {#Config.Rocket.Pieces} rocket pieces done.`
end

local function checkPlayer(player: Player)
	if Film.isOn() then
		return -- the trailer mode moves players around; that must not buy anything
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root == nil or not root:IsA("BasePart") or humanoid == nil or humanoid.Health <= 0 then
		standingOn[player] = nil
		return
	end
	for id, button in buttons do
		if StepOn.isOn(button, root.Position) then
			if standingOn[player] ~= id then
				standingOn[player] = id
				local ok, message = buy(player, id)
				Remotes.get().Notify
					:FireClient(player, message, if ok then "good" else "bad", if ok then "Buy" else nil)
			end
			return
		end
	end
	standingOn[player] = nil
end

function RocketService.init()
	local map = Workspace:FindFirstChild("Map")
	local site = map and map:FindFirstChild("LaunchSite")
	if site == nil then
		return -- not on this world
	end
	for _, thing in site:GetDescendants() do
		local id = thing:GetAttribute("RocketPiece")
		if thing:IsA("BasePart") and typeof(id) == "string" then
			buttons[id] = thing
		end
	end

	DataService.onSync(publish)
	DataService.onLoaded(function(player)
		local data = DataService.getData(player)
		if data then
			publish(player, data)
			if Rocket.isComplete(data.Rocket) and reward(player, data, false) then
				DataService.sync(player)
				Remotes.get().Notify:FireClient(player, `Thank you for building the rocket! {rewardText()}`, "good")
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		standingOn[player] = nil
		testOwned[player] = nil
	end)

	local sinceCheck = 0
	RunService.Heartbeat:Connect(function(dt)
		sinceCheck += dt
		if sinceCheck < CHECK_EVERY then
			return
		end
		sinceCheck = 0
		for _, player in Players:GetPlayers() do
			checkPlayer(player)
		end
	end)
end

return RocketService

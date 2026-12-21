--!strict
--[[
	TycoonService: step-on buttons that build and upgrade the refinery.

	- The next few building pieces, and the next level of every machine, each
	  have a button on the floor (RefineryBuilder puts them there).
	- Only the plot's owner can buy. The server checks where each owner is
	  standing a few times a second; clients never ask for a purchase.
	- One step buys one thing. The player must step off the button (or jump)
	  before it sells again, so standing still can't drain anyone's Coins.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Building = require(ReplicatedStorage.Shared.Building)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Upgrades = require(ReplicatedStorage.Shared.Upgrades)
local DataService = require(script.Parent.DataService)
local MapService = require(script.Parent.MapService)
local PlotService = require(script.Parent.PlotService)
local RefineryService = require(script.Parent.RefineryService)
local UpgradeService = require(script.Parent.UpgradeService)
local RefineryBuilder = require(script.Parent.Parent.World.RefineryBuilder)

local TycoonService = {}

local CHECK_EVERY = 0.12 -- seconds
local EDGE = 0.2 -- studs around a button that still count
local JUMP_HEIGHT = 5 -- a body's middle is about 3 studs up when standing

-- The button a player is standing on, as "<id>". It stays set until they leave it.
local standingOn: { [Player]: string } = {}
local lastBuy: { [Player]: number } = {}

local function refreshPlot(player: Player, bought: string?)
	local plot = PlotService.getPlot(player)
	local data = DataService.getData(player)
	if plot and data then
		RefineryBuilder.refresh(plot, { Levels = data.Upgrades, Owned = data.Building }, bought)
		RefineryService.refresh(player)
	end
end

local function buyPiece(player: Player, id: string): (boolean, string)
	local piece = Building.get(id)
	local data = DataService.getData(player)
	if piece == nil or data == nil then
		return false, "That can't be built right now."
	end
	-- Only the pieces that have a button now. This also refuses ones already built.
	if table.find(Building.available(data.Building), piece) == nil then
		return false, `{piece.DisplayName} can't be built yet.`
	end
	if data.Coins < piece.Price then
		return false, `{piece.DisplayName}: you need {piece.Price - data.Coins} more Coins.`
	end
	data.Coins -= piece.Price
	data.Building[id] = true
	DataService.sync(player)
	return true, `{piece.DisplayName} built! +{Config.Building.BonusPerPiece}% Coins for good.`
end

local function buyMachine(player: Player, id: string): (boolean, string)
	local upgrade = Config.Upgrades[id]
	local data = DataService.getData(player)
	if upgrade == nil or data == nil or not upgrade.InRefinery or not Upgrades.isUnlocked(data.Upgrades, id) then
		return false, "That can't be built right now."
	end
	local ok, message = UpgradeService.buy(player, id)
	if ok and Upgrades.levelOf(data.Upgrades, id) == 2 then
		return true, `{upgrade.DisplayName} built!`
	end
	return ok, message
end

-- Whether someone at `position` stands on this button.
local function isOn(button: BasePart, position: Vector3): boolean
	local offset = button.CFrame:PointToObjectSpace(position)
	return math.abs(offset.X) <= button.Size.X / 2 + EDGE
		and math.abs(offset.Z) <= button.Size.Z / 2 + EDGE
		and offset.Y > 0
		and offset.Y < JUMP_HEIGHT
end

-- The group of the button at this spot, if there is one.
local function findButton(plot: Model, position: Vector3): Instance?
	local folder = plot:FindFirstChild("Buttons")
	for _, group in if folder then folder:GetChildren() else {} do
		for _, child in group:GetChildren() do
			if child.Name == "Button" and child:IsA("BasePart") and isOn(child, position) then
				return group
			end
		end
	end
	return nil
end

local function checkPlayer(player: Player)
	local plot = PlotService.getPlot(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if plot == nil or root == nil or not root:IsA("BasePart") or humanoid == nil or humanoid.Health <= 0 then
		standingOn[player] = nil
		return
	end
	local group = findButton(plot, root.Position)
	if group == nil then
		standingOn[player] = nil
		return
	end
	local pieceId = group:GetAttribute("PieceId")
	local upgradeId = group:GetAttribute("UpgradeId")
	local id = if typeof(pieceId) == "string" then pieceId else upgradeId
	if typeof(id) ~= "string" or standingOn[player] == id then
		return
	end
	local now = os.clock()
	if now - (lastBuy[player] or 0) < Config.Refinery.BuyCooldown then
		return
	end
	standingOn[player] = id
	lastBuy[player] = now
	local ok, message
	if id == pieceId then
		ok, message = buyPiece(player, id)
	else
		ok, message = buyMachine(player, id)
	end
	Remotes.get().Notify:FireClient(player, message, if ok then "good" else "bad")
	if ok then
		refreshPlot(player, id)
	end
end

function TycoonService.init()
	for _, plot in MapService.getPlots() do
		RefineryBuilder.refresh(plot, nil)
		-- Back to a bare plot when the owner leaves.
		plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			if plot:GetAttribute("OwnerUserId") == 0 then
				RefineryBuilder.refresh(plot, nil)
			end
		end)
	end
	-- After the loop above, so an early player's building isn't cleared.
	DataService.onLoaded(function(player)
		refreshPlot(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		standingOn[player] = nil
		lastBuy[player] = nil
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

return TycoonService

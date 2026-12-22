--!strict
--[[
	TempleService: the refinery each player has on the planet.

	- Every player gets the lot with the same number as their plot on Earth.
	- Standing on its drop pad empties the planet ore out of the backpack. Ore from
	  Earth stays in: this refinery can't use it.
	- Its belt runs and pays by itself, wherever the owner is, next to the one on
	  Earth. The queue and the ore on the belt are saved.
	- Step-on buttons sell its machines and pieces, with the same rules as on Earth:
	  only the owner, one thing per step, all checked here.
	- It never counts toward rewards in minutes of refinery income, Coin packs or
	  offline earnings. Those go by the refinery on Earth.

	PlanetService builds the lots once the planet stands. In a game without the
	planet nothing here runs, and what is saved waits.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Film = require(ReplicatedStorage.Shared.Film)
local Friends = require(ReplicatedStorage.Shared.Friends)
local Passes = require(ReplicatedStorage.Shared.Passes)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Temple = require(ReplicatedStorage.Shared.Temple)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)
local QuestService = require(script.Parent.QuestService)
local StepOn = require(script.Parent.StepOn)
local TempleBuilder = require(script.Parent.Parent.World.TempleBuilder)

local TempleService = {}

local settings = Config.Temple
local CHECK_EVERY = 0.12 -- seconds
local BELT_EVERY = 0.25
local DEPOSIT_DEBOUNCE = 0.5
local HINT_EVERY = 3
local BELT_LENGTH = Temple.BeltTo - Temple.BeltFrom

type Batch = { Amount: number, Arrives: number }
-- What is only known while the player is here.
type Line = {
	Batches: { Batch }, -- ore on the belt, oldest first
	Moved: number, -- studs the belt has moved
	Progress: number, -- part of the next ore
	Remainder: number, -- part of a Coin not paid out yet
	StandingOn: string?, -- the button they are on; stays set until they step off
	LastBuy: number,
	LastDeposit: number,
	LastHint: number,
}

local lots: { Model } = {}
local lines: { [Player]: Line } = {}

local function lineOf(player: Player): Line
	local line = lines[player]
	if line then
		return line
	end
	local new: Line = {
		Batches = {},
		Moved = 0,
		Progress = 0,
		Remainder = 0,
		StandingOn = nil,
		LastBuy = 0,
		LastDeposit = 0,
		LastHint = 0,
	}
	lines[player] = new
	return new
end

local function lotOf(player: Player): Model?
	local plot = PlotService.getPlot(player)
	local index = plot and plot:GetAttribute("Index")
	return if typeof(index) == "number" then lots[index] else nil
end

-- Takes the share of the extra worth that belongs to `amount` out of `total` ore.
local function shareOf(worth: number, amount: number, total: number): number
	return if amount >= total then worth else worth * amount / total
end

local function coinsPerOre(data: DataService.PlayerData): number
	local skinBonus = Cosmetics.coinBonus(data.Cosmetics.Worn.Skin)
	local temple = data.Temple
	return Temple.coinsPerOre(temple.Levels, temple.Built, data.Quests.Done, data.Rebirths, data.Book.Pages, skinBonus)
end

-- Ore per second.
local function speedOf(player: Player, data: DataService.PlayerData): number
	local speed = Temple.value(data.Temple.Levels, "Rollers") * Rebirths.speed(data.Rebirths)
	return if Passes.has(player, "DoubleOre") then speed * Config.PassPerks.RefineryMultiplier else speed
end

local function showStatus(player: Player)
	local lot = lotOf(player)
	local data = DataService.getData(player)
	if lot and data then
		local temple = data.Temple
		TempleBuilder.setStatus(lot, {
			Owner = `@{player.Name}`,
			Queue = temple.Queue,
			OnBelt = temple.Belt,
			Max = Temple.value(temple.Levels, "Basin"),
			Rate = math.round(speedOf(player, data) * 10) / 10,
			CoinsPerOre = coinsPerOre(data),
		})
	end
end

local function refreshLot(player: Player, bought: string?)
	local lot = lotOf(player)
	local data = DataService.getData(player)
	if lot and data then
		TempleBuilder.refresh(lot, {
			Levels = data.Temple.Levels,
			Built = data.Temple.Built,
			Rebirths = data.Rebirths,
		}, bought)
		showStatus(player)
	end
end

local function clearLot(lot: Model)
	TempleBuilder.refresh(lot, nil)
	TempleBuilder.setStatus(lot, nil)
end

-- Ore -----------------------------------------------------------------------------

local function hint(player: Player, line: Line, text: string)
	local now = os.clock()
	if now - line.LastHint > HINT_EVERY then
		line.LastHint = now
		Remotes.get().Notify:FireClient(player, text, "bad")
	end
end

local function deposit(player: Player, lot: Model, data: DataService.PlayerData, line: Line)
	local now = os.clock()
	if now - line.LastDeposit < DEPOSIT_DEBOUNCE or data.Ore <= 0 then
		return
	end
	line.LastDeposit = now
	local temple = data.Temple
	local carried = math.min(data.Planet.Carried, data.Ore)
	if carried <= 0 then
		hint(player, line, `This refinery only takes ore from {Config.Planet.Name}.`)
		return
	end
	local space = Temple.value(temple.Levels, "Basin") - temple.Queue
	if space <= 0 then
		hint(player, line, "The basin is full! Wait for it to catch up, or make it bigger.")
		return
	end

	local amount = math.min(carried, space)
	-- Only planet ore has extra worth, so all of it belongs to the ore carried from there.
	local extra = shareOf(data.Rich.Bag, amount, carried)
	data.Rich.Bag -= extra
	temple.Rich.Queue += extra
	data.Planet.Carried = carried - amount
	data.Ore -= amount
	temple.Queue += amount
	QuestService.count(data, "Drop", amount)
	DataService.sync(player)
	showStatus(player)
	local count = lot:GetAttribute("DepositCount")
	lot:SetAttribute("DepositCount", (if typeof(count) == "number" then count else 0) + 1)
	local worth = math.floor((amount + extra) / amount * 10 + 0.5) / 10
	Remotes.get().Notify:FireClient(player, `Deposited {amount} planet ore, worth {worth}x Coins`, "good", "None")
end

-- Pays for the ore that has reached the vault. Returns true if any did.
local function payArrivals(player: Player, data: DataService.PlayerData, line: Line): boolean
	local temple = data.Temple
	local arrived = 0
	while line.Batches[1] and line.Batches[1].Arrives <= line.Moved do
		local batch = table.remove(line.Batches, 1) :: Batch
		-- Never more than what is on the books.
		arrived += math.min(batch.Amount, temple.Belt - arrived)
	end
	if arrived <= 0 then
		return false
	end
	local extra = shareOf(temple.Rich.Belt, arrived, temple.Belt)
	local boost = Friends.multiplier(player) * if data.BoostLeft > 0 then Config.ProductRules.BoostMultiplier else 1
	local owed = (arrived + extra) * coinsPerOre(data) * boost + line.Remainder
	-- The tiny extra stops rounding errors like 2.9999999 from paying 2.
	local coins = math.floor(owed + 1e-6)
	line.Remainder = math.max(0, owed - coins)
	temple.Rich.Belt -= extra
	temple.Belt -= arrived
	data.Coins += coins
	data.Stats.CoinsEarned += coins
	QuestService.count(data, "Earn", coins)
	return true
end

local function runBelt(player: Player, dt: number)
	local data = DataService.getData(player)
	if data == nil then
		return
	end
	local temple = data.Temple
	if temple.Queue + temple.Belt <= 0 then
		return
	end
	local line = lineOf(player)
	line.Moved += settings.BeltSpeed * dt
	local changed = payArrivals(player, data, line)
	if temple.Queue > 0 then
		local progress = line.Progress + speedOf(player, data) * dt
		local whole = math.min(math.floor(progress), temple.Queue)
		line.Progress = progress - whole
		if whole > 0 then
			table.insert(line.Batches, { Amount = whole, Arrives = line.Moved + BELT_LENGTH })
			local extra = shareOf(temple.Rich.Queue, whole, temple.Queue)
			temple.Rich.Queue -= extra
			temple.Rich.Belt += extra
			temple.Queue -= whole
			temple.Belt += whole
			changed = true
		end
	else
		line.Progress = 0
	end
	if changed then
		DataService.sync(player)
		showStatus(player)
	end
end

-- Buying --------------------------------------------------------------------------

local function pay(data: DataService.PlayerData, name: string, fullPrice: number): (boolean, string)
	local price = Rebirths.price(fullPrice, data.Rebirths)
	if data.Coins < price then
		return false, `{name}: you need {price - data.Coins} more Coins.`
	end
	data.Coins -= price
	return true, ""
end

local function buyPiece(data: DataService.PlayerData, id: string): (boolean, string)
	local piece = Temple.piece(id)
	-- Only the pieces that have a button now. This also refuses ones already built.
	if piece == nil or table.find(Temple.available(data.Temple.Built), piece) == nil then
		return false, "That can't be built right now."
	end
	local ok, message = pay(data, piece.DisplayName, piece.Price)
	if not ok then
		return false, message
	end
	data.Temple.Built[id] = true
	return true, `{piece.DisplayName} built! +{settings.BonusPerPiece}% Coins here.`
end

local function buyMachine(data: DataService.PlayerData, id: string): (boolean, string)
	local levels = data.Temple.Levels
	if not Temple.isUnlocked(levels, id) then
		return false, "That can't be built right now."
	end
	local machine = settings.Machines[id]
	local level = Temple.levelOf(levels, id)
	local nextLevel = machine.Levels[level + 1]
	if nextLevel == nil then
		return false, `{machine.DisplayName} is fully upgraded.`
	end
	local ok, message = pay(data, machine.DisplayName, nextLevel.Price)
	if not ok then
		return false, message
	end
	levels[id] = level + 1
	return true, `{machine.DisplayName} is now level {level + 1}!`
end

local function findButton(lot: Model, position: Vector3): Instance?
	local folder = lot:FindFirstChild("Buttons")
	for _, group in if folder then folder:GetChildren() else {} do
		for _, child in group:GetChildren() do
			if child.Name == "Button" and child:IsA("BasePart") and StepOn.isOn(child, position) then
				return group
			end
		end
	end
	return nil
end

local function checkButtons(player: Player, lot: Model, data: DataService.PlayerData, line: Line, position: Vector3)
	local group = findButton(lot, position)
	if group == nil then
		line.StandingOn = nil
		return
	end
	local pieceId, machineId = group:GetAttribute("PieceId"), group:GetAttribute("MachineId")
	local id = pieceId or machineId
	if typeof(id) ~= "string" or line.StandingOn == id then
		return
	end
	local now = os.clock()
	if now - line.LastBuy < Config.Refinery.BuyCooldown then
		return
	end
	line.StandingOn = id
	line.LastBuy = now
	local ok, message
	if pieceId then
		ok, message = buyPiece(data, id)
	else
		ok, message = buyMachine(data, id)
	end
	Remotes.get().Notify:FireClient(player, message, if ok then "good" else "bad", if ok then "Buy" else nil)
	if ok then
		DataService.sync(player)
		refreshLot(player, id)
	end
end

-- Where everyone stands: on a button, or on the drop pad.
local function checkPlayer(player: Player)
	local line = lineOf(player)
	local lot = lotOf(player)
	local data = DataService.getData(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		lot == nil
		or data == nil
		or root == nil
		or not root:IsA("BasePart")
		or humanoid == nil
		or humanoid.Health <= 0
		or player:GetAttribute("World") ~= Config.Planet.Name
	then
		line.StandingOn = nil
		return
	end
	checkButtons(player, lot, data, line, root.Position)
	local pad = lot:FindFirstChild("DropPad")
	if pad and pad:IsA("BasePart") and StepOn.isOn(pad, root.Position) then
		deposit(player, lot, data, line)
	end
end

-- Builds every lot. Returns the folder they are in.
function TempleService.build(planet: Instance): Folder
	local folder = Instance.new("Folder")
	folder.Name = "Temples"
	folder.Parent = planet
	for i = 1, math.min(Config.Map.PlotCount, #settings.Spots) do
		lots[i] = TempleBuilder.build(folder, i)
		clearLot(lots[i])
		task.wait() -- players are already on Earth while this runs
	end

	DataService.onLoaded(function(player)
		refreshLot(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		-- PlotService may already have taken the plot back, so ask the player itself.
		local index = player:GetAttribute("PlotIndex")
		local lot = if typeof(index) == "number" then lots[index] else nil
		if lot then
			clearLot(lot)
		end
		lines[player] = nil
	end)
	-- A rebirth makes everything faster and cheaper, and the plot decides the lot.
	local function watch(player: Player)
		for _, name in { "Rebirths", "PlotIndex" } do
			player:GetAttributeChangedSignal(name):Connect(function()
				refreshLot(player)
			end)
		end
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)

	local sinceCheck, sinceBelt = 0, 0
	RunService.Heartbeat:Connect(function(dt)
		if Film.isOn() then
			return -- the trailer mode moves players around; that must not buy anything
		end
		sinceCheck += dt
		sinceBelt += dt
		if sinceBelt >= BELT_EVERY then
			for _, player in Players:GetPlayers() do
				runBelt(player, sinceBelt)
			end
			sinceBelt = 0
		end
		if sinceCheck >= CHECK_EVERY then
			sinceCheck = 0
			for _, player in Players:GetPlayers() do
				checkPlayer(player)
			end
		end
	end)
	return folder
end

return TempleService

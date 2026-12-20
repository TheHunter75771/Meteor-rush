--!strict
--[[
	RefineryService: the base half of the loop.

	1. A player steps on the DepositPad of *their own* plot, or on any of the
	   deposit beacons out in the wilds (they send the ore home).
	2. All ore in their backpack moves into their refinery queue.
	3. Every second the refinery turns Config.Refinery.OrePerSecond ore into
	   Coins (Config.Refinery.CoinsPerOre each), even while the player is away
	   mining. The queue is saved, so it keeps going next session.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)
local MapService = require(script.Parent.MapService)

local RefineryService = {}

local DEPOSIT_DEBOUNCE = 0.5 -- seconds

local lastDeposit: { [Player]: number } = {}
local refineProgress: { [Player]: number } = {}

local function setRefineryText(plot: Model, text: string)
	local refinery = plot:FindFirstChild("Refinery")
	local gui = refinery and refinery:FindFirstChild("Status")
	local label = gui and gui:FindFirstChild("Label")
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

-- Smoke from the chimney and a glowing window while the refinery works.
function RefineryService.setWorking(plot: Model, working: boolean)
	local chimney = plot:FindFirstChild("Chimney")
	local smoke = chimney and chimney:FindFirstChild("Smoke")
	if smoke and smoke:IsA("Smoke") then
		smoke.Enabled = working
	end
	local window = plot:FindFirstChild("Window")
	if window and window:IsA("BasePart") then
		window.Material = if working then Enum.Material.Neon else Enum.Material.Glass
		window.Color = if working then Color3.fromRGB(255, 160, 60) else Color3.fromRGB(90, 70, 60)
	end
end

local function updateRefineryLabel(player: Player)
	local plot = PlotService.getPlot(player)
	local data = DataService.getData(player)
	if plot == nil or data == nil then
		return
	end
	local working = data.RefineryQueue > 0
	if working then
		setRefineryText(plot, `Refining {data.RefineryQueue} ore`)
	else
		setRefineryText(plot, "Refinery (idle)")
	end
	RefineryService.setWorking(plot, working)
end

local function deposit(player: Player, viaBeacon: boolean)
	local now = os.clock()
	if now - (lastDeposit[player] or 0) < DEPOSIT_DEBOUNCE then
		return
	end
	lastDeposit[player] = now

	local data = DataService.getData(player)
	if data == nil or data.Ore <= 0 then
		return
	end

	local space = Config.Refinery.MaxQueue - data.RefineryQueue
	if space <= 0 then
		Remotes.get().Notify:FireClient(player, "Refinery is full! Wait for it to catch up.", "bad")
		return
	end

	local amount = math.min(data.Ore, space)
	data.Ore -= amount
	data.RefineryQueue += amount
	DataService.sync(player)
	updateRefineryLabel(player)
	local message = if viaBeacon then `Beamed {amount} ore home to your refinery` else `Deposited {amount} ore`
	Remotes.get().Notify:FireClient(player, message, "good")
end

local function connectPad(plot: Model)
	local pad = plot:FindFirstChild("DepositPad")
	if pad == nil or not pad:IsA("BasePart") then
		return
	end
	pad.Touched:Connect(function(hit)
		local character = hit:FindFirstAncestorOfClass("Model")
		local player = character and Players:GetPlayerFromCharacter(character)
		-- Only the plot's owner can deposit here.
		if player and PlotService.getOwner(plot) == player then
			deposit(player, false)
		end
	end)
end

-- Beacons work for everyone: the ore goes to the depositor's own refinery.
local function connectBeacon(pad: BasePart)
	pad.Touched:Connect(function(hit)
		local character = hit:FindFirstAncestorOfClass("Model")
		local player = character and Players:GetPlayerFromCharacter(character)
		if player and PlotService.getPlot(player) then
			deposit(player, true)
		end
	end)
end

local function refineStep(dt: number)
	for _, player in Players:GetPlayers() do
		local data = DataService.getData(player)
		if data and data.RefineryQueue > 0 then
			local progress = (refineProgress[player] or 0) + Config.Refinery.OrePerSecond * dt
			local whole = math.min(math.floor(progress), data.RefineryQueue)
			refineProgress[player] = progress - whole
			if whole > 0 then
				local coins = whole * Config.Refinery.CoinsPerOre
				data.RefineryQueue -= whole
				data.Coins += coins
				data.Stats.CoinsEarned += coins
				DataService.sync(player)
				updateRefineryLabel(player)
			end
		else
			refineProgress[player] = 0
		end
	end
end

function RefineryService.init()
	for _, plot in MapService.getPlots() do
		connectPad(plot)
		setRefineryText(plot, "Refinery")
	end

	for _, pad in MapService.getBeaconPads() do
		connectBeacon(pad)
	end

	DataService.onLoaded(updateRefineryLabel)

	Players.PlayerRemoving:Connect(function(player)
		lastDeposit[player] = nil
		refineProgress[player] = nil
	end)

	local accumulated = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulated += dt
		if accumulated >= 0.25 then
			refineStep(accumulated)
			accumulated = 0
		end
	end)
end

return RefineryService

--!strict
--[[
	RefineryService: the base half of the loop.

	1. A player stands on the DepositPad of *their own* plot, or on any of the
	   deposit beacons out in the wilds (they send the ore home). The server
	   checks positions a few times a second (more reliable than Touched).
	2. All ore in their backpack moves into their refinery queue.
	3. Every second the refinery turns ore into
	   Coins (Config.Refinery.CoinsPerOre each), even while the player is away
	   mining. The queue is saved, so it keeps going next session.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Upgrades = require(ReplicatedStorage.Shared.Upgrades)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)
local MapService = require(script.Parent.MapService)

local RefineryService = {}

local DEPOSIT_DEBOUNCE = 0.5 -- seconds

local lastDeposit: { [Player]: number } = {}
local refineProgress: { [Player]: number } = {}
local lastFullHint: { [Player]: number } = {}

-- The status screen on the front of the refinery building.
local function getDisplay(plot: Model): SurfaceGui?
	local screen = plot:FindFirstChild("Screen")
	local display = screen and screen:FindFirstChild("Display")
	return if display and display:IsA("SurfaceGui") then display else nil
end

local function setScreenText(display: SurfaceGui, name: string, text: string)
	local label = display:FindFirstChild(name)
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

local function updateScreen(plot: Model, ownerName: string?, queue: number, rate: number, maxQueue: number)
	local display = getDisplay(plot)
	if display == nil then
		return
	end
	setScreenText(display, "Owner", if ownerName then ownerName else "Free plot")
	local status = if ownerName == nil
		then "Waiting for an owner"
		elseif queue > 0 then `Refining {queue} ore  (~{math.ceil(queue / rate)}s left)`
		else "Idle: bring ore to the pad"
	setScreenText(display, "Status", status)
	local back = display:FindFirstChild("BarBack")
	local fill = back and back:FindFirstChild("Fill")
	if fill and fill:IsA("Frame") then
		fill.Size = UDim2.fromScale(math.clamp(queue / maxQueue, 0, 1), 1)
	end
	local coinsPerSecond = rate * Config.Refinery.CoinsPerOre
	setScreenText(display, "Rate", `{rate} ore/s  ->  {coinsPerSecond} coins/s   |   holds {maxQueue} ore`)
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
	updateScreen(
		plot,
		`{player.DisplayName}'s`,
		data.RefineryQueue,
		Upgrades.value(data.Upgrades, "RefinerySpeed"),
		Upgrades.value(data.Upgrades, "RefineryStorage")
	)
	RefineryService.setWorking(plot, data.RefineryQueue > 0)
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

	local space = Upgrades.value(data.Upgrades, "RefineryStorage") - data.RefineryQueue
	if space <= 0 then
		if now - (lastFullHint[player] or 0) > 3 then
			lastFullHint[player] = now
			Remotes.get().Notify:FireClient(player, "Refinery is full! Wait for it to catch up.", "bad")
		end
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

-- Is this position standing on the pad? Uses the pad's own box, with a
-- little extra room, so it works on slopes and at any rotation.
local function isOnPad(pad: BasePart, position: Vector3): boolean
	local localPos = pad.CFrame:PointToObjectSpace(position)
	if pad:IsA("Part") and pad.Shape == Enum.PartType.Cylinder then
		-- Beacon pads are cylinders lying flat: X is up, Y/Z is the disc.
		local radius = pad.Size.Y / 2 + 1
		return math.abs(Vector2.new(localPos.Y, localPos.Z).Magnitude) <= radius and localPos.X > -1 and localPos.X < 7
	end
	return math.abs(localPos.X) <= pad.Size.X / 2 + 1
		and math.abs(localPos.Z) <= pad.Size.Z / 2 + 1
		and localPos.Y > -1
		and localPos.Y < 7
end

local lastWrongPadHint: { [Player]: number } = {}

-- Checked a few times a second on the server instead of using Touched:
-- Touched can miss a player who walks on slowly or is already standing there.
local function checkDeposits(plots: { Model }, beaconPads: { BasePart }, beaconPositions: { Vector3 })
	for _, player in Players:GetPlayers() do
		local data = DataService.getData(player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if data == nil or data.Ore <= 0 or root == nil or not root:IsA("BasePart") then
			continue
		end
		local position = root.Position

		local beacon: BasePart? = nil
		for _, pad in beaconPads do
			if isOnPad(pad, position) then
				beacon = pad
				break
			end
		end
		if beacon then
			local plot = PlotService.getPlot(player)
			local floor = plot and plot:FindFirstChild("Floor")
			if floor and floor:IsA("BasePart") then
				if Upgrades.isBeaconUnlocked(data.Upgrades, floor.Position, beacon.Position, beaconPositions) then
					deposit(player, true)
				elseif os.clock() - (lastWrongPadHint[player] or 0) > 3 then
					lastWrongPadHint[player] = os.clock()
					Remotes.get().Notify
						:FireClient(player, "This beacon is locked. Unlock it in Upgrades (Ore Beacons)!", "bad")
				end
			end
			continue
		end

		for _, plot in plots do
			local pad = plot:FindFirstChild("DepositPad")
			if pad and pad:IsA("BasePart") and isOnPad(pad, position) then
				local owner = PlotService.getOwner(plot)
				if owner == player then
					deposit(player, false)
				elseif os.clock() - (lastWrongPadHint[player] or 0) > 3 then
					lastWrongPadHint[player] = os.clock()
					local whose = if owner then `{owner.DisplayName}'s` else "an empty"
					Remotes.get().Notify:FireClient(player, `This is {whose} pad. Yours is at your own base!`, "bad")
				end
				break
			end
		end
	end
end

local function refineStep(dt: number)
	for _, player in Players:GetPlayers() do
		local data = DataService.getData(player)
		if data and data.RefineryQueue > 0 then
			local progress = (refineProgress[player] or 0) + Upgrades.value(data.Upgrades, "RefinerySpeed") * dt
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

-- Called after an upgrade so the screen shows the new speed and storage.
function RefineryService.refresh(player: Player)
	updateRefineryLabel(player)
end

function RefineryService.init()
	local plots = MapService.getPlots()
	local beaconPads = MapService.getBeaconPads()
	local beaconPositions: { Vector3 } = {}
	for _, pad in beaconPads do
		table.insert(beaconPositions, pad.Position)
	end
	for _, plot in plots do
		updateScreen(plot, nil, 0, Upgrades.value({}, "RefinerySpeed"), Upgrades.value({}, "RefineryStorage"))
		-- Reset the screen and smoke when the owner leaves.
		plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			if plot:GetAttribute("OwnerUserId") == 0 then
				updateScreen(plot, nil, 0, Upgrades.value({}, "RefinerySpeed"), Upgrades.value({}, "RefineryStorage"))
				RefineryService.setWorking(plot, false)
			end
		end)
	end

	DataService.onLoaded(updateRefineryLabel)

	Players.PlayerRemoving:Connect(function(player)
		lastDeposit[player] = nil
		refineProgress[player] = nil
		lastWrongPadHint[player] = nil
		lastFullHint[player] = nil
	end)

	local accumulated = 0
	local depositTimer = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulated += dt
		if accumulated >= 0.25 then
			refineStep(accumulated)
			accumulated = 0
		end
		depositTimer += dt
		if depositTimer >= 0.15 then
			depositTimer = 0
			checkDeposits(plots, beaconPads, beaconPositions)
		end
	end)
end

return RefineryService

--!strict
--[[
	RefineryService: the base half of the loop.

	1. A player stands on the DepositPad of *their own* plot, or on any of the
	   deposit beacons out in the wilds (they send the ore home). The server
	   checks positions a few times a second (more reliable than Touched).
	2. All ore in their backpack moves into their refinery queue.
	3. The refinery keeps putting ore on the belt, even while the player is
	   away mining. When it reaches the vault at the other end, it turns into
	   Coins (Quests.coinsPerOre each).
	The queue and the ore on the belt are both saved. Ore still on the belt
	when a player leaves goes back into the queue the next time they join.

	Ore from the planet is worth more. That extra worth (data.Rich) moves along with
	the ore: every step takes the same share of both.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Film = require(ReplicatedStorage.Shared.Film)
local Friends = require(ReplicatedStorage.Shared.Friends)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local Overdrive = require(ReplicatedStorage.Shared.Overdrive)
local Passes = require(ReplicatedStorage.Shared.Passes)
local Quests = require(ReplicatedStorage.Shared.Quests)
local Upgrades = require(ReplicatedStorage.Shared.Upgrades)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)
local QuestService = require(script.Parent.QuestService)
local MapService = require(script.Parent.MapService)
local RefineryBuilder = require(script.Parent.Parent.World.RefineryBuilder)

local RefineryService = {}

local DEPOSIT_DEBOUNCE = 0.5 -- seconds
-- How far ore rides from the hopper to the vault, in studs.
local BELT_LENGTH = Layout.HopperZ - Layout.BeltEndZ

local lastDeposit: { [Player]: number } = {}
local refineProgress: { [Player]: number } = {}
local coinRemainder: { [Player]: number } = {} -- fractions of a Coin not paid out yet
-- Ore riding the belt (oldest first): how much, how far the belt will have
-- moved when it reaches the vault, and how many times more it pays.
type Batch = { amount: number, arrives: number, worth: number }
local batches: { [Player]: { Batch } } = {}
local beltMoved: { [Player]: number } = {} -- studs each player's belt has moved
local runningFor: { [Player]: number } = {} -- seconds the line has run without a break
local lastFullHint: { [Player]: number } = {}
-- Pads on the planet. They arrive later than Earth's, and need no unlocking.
local openPads: { BasePart } = {}

-- Takes the share of the extra worth that belongs to `amount` out of `total` ore.
local function shareOf(worth: number, amount: number, total: number): number
	return if amount >= total then worth else worth * amount / total
end

-- The status screen above the coin vault has a display on each side.
local function getDisplays(plot: Model): { SurfaceGui }
	local list: { SurfaceGui } = {}
	local factory = plot:FindFirstChild("Factory")
	local screen = factory and factory:FindFirstChild("Screen")
	if screen then
		for _, child in screen:GetChildren() do
			if child:IsA("SurfaceGui") then
				table.insert(list, child)
			end
		end
	end
	return list
end

local function setScreenText(display: SurfaceGui, name: string, text: string)
	local label = display:FindFirstChild(name)
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

local function updateScreen(
	plot: Model,
	ownerName: string?,
	queue: number,
	onBelt: number,
	levels: Upgrades.Levels,
	rate: number, -- ore per second
	coinsPerOre: number,
	overdrive: number? -- seconds left, if it is running now
)
	local maxQueue = Upgrades.value(levels, "RefineryStorage")
	-- Clients read these to move ore along the belt and fill the hopper.
	plot:SetAttribute("Queue", queue)
	plot:SetAttribute("MaxQueue", maxQueue)
	plot:SetAttribute("Rate", rate)
	plot:SetAttribute("BeltSpeed", Config.Refinery.BeltSpeed * Overdrive.belt(overdrive ~= nil))

	local status = if ownerName == nil
		then "Waiting for an owner"
		elseif
			overdrive
		then `OVERDRIVE {Overdrive.clock(overdrive)}  |  Coins x{Overdrive.coins(levels)}  |  {queue} ore left`
		elseif queue > 0 then `Refining {queue} ore  (~{math.ceil(
			queue / rate + BELT_LENGTH / Config.Refinery.BeltSpeed
		)}s left)`
		elseif onBelt > 0 then `{onBelt} ore on the way to the vault`
		else "Idle: bring ore to the pad"
	local coinsPerSecond = math.round(rate * coinsPerOre * 10) / 10
	for _, display in getDisplays(plot) do
		setScreenText(display, "Owner", if ownerName then ownerName else "Free plot")
		setScreenText(display, "Status", status)
		local statusLabel = display:FindFirstChild("Status")
		if statusLabel and statusLabel:IsA("TextLabel") then
			statusLabel.TextColor3 = if overdrive then Config.Overdrive.Color else Color3.new(1, 1, 1)
		end
		local back = display:FindFirstChild("BarBack")
		local fill = back and back:FindFirstChild("Fill")
		if fill and fill:IsA("Frame") then
			fill.Size = UDim2.fromScale(math.clamp(queue / maxQueue, 0, 1), 1)
		end
		setScreenText(display, "Rate", `{rate} ore/s  ->  {coinsPerSecond} coins/s   |   holds {maxQueue} ore`)
	end
end

-- With every bonus the player has, the worn skin's included.
local function coinsPerOre(data: DataService.PlayerData): number
	local skinBonus = Cosmetics.coinBonus(data.Cosmetics.Worn.Skin)
	return Quests.coinsPerOre(data.Upgrades, data.Building, data.Quests.Done, data.Rebirths, data.Book.Pages, skinBonus)
end

-- Overdrive only runs, and its time only counts down, while there is ore to refine.
local function isOverdriven(data: DataService.PlayerData): boolean
	return data.Overdrive > 0 and data.RefineryQueue > 0
end

-- Ore per second right now, with the temporary buffs. Never use this for other
-- income: that goes by RefineryService.coinsPerSecond.
local function speedNow(player: Player, data: DataService.PlayerData): number
	return Passes.refinerySpeed(player, data.Upgrades)
		* Overdrive.warmth(runningFor[player] or 0)
		* (if isOverdriven(data) then Overdrive.speed(data.Upgrades) else 1)
end

local function updateRefineryLabel(player: Player)
	local plot = PlotService.getPlot(player)
	local data = DataService.getData(player)
	if plot == nil or data == nil then
		return
	end
	local each = coinsPerOre(data)
	local boosted = isOverdriven(data)
	updateScreen(
		plot,
		`@{player.Name}`,
		data.RefineryQueue,
		data.OnBelt,
		data.Upgrades,
		math.round(speedNow(player, data) * 10) / 10,
		each * (if boosted then Overdrive.coins(data.Upgrades) else 1),
		if boosted then data.Overdrive else nil
	)
	RefineryBuilder.setWorking(plot, data.RefineryQueue + data.OnBelt > 0, boosted)
end

-- Returns true if any ore went in.
local function deposit(player: Player, viaBeacon: boolean): boolean
	local now = os.clock()
	if now - (lastDeposit[player] or 0) < DEPOSIT_DEBOUNCE then
		return false
	end
	lastDeposit[player] = now

	local data = DataService.getData(player)
	if data == nil or data.Ore <= 0 then
		return false
	end

	local space = Upgrades.value(data.Upgrades, "RefineryStorage") - data.RefineryQueue
	if space <= 0 then
		if now - (lastFullHint[player] or 0) > 3 then
			lastFullHint[player] = now
			Remotes.get().Notify:FireClient(player, "Refinery is full! Wait for it to catch up.", "bad")
		end
		return false
	end

	local amount = math.min(data.Ore, space)
	local extra = shareOf(data.Rich.Bag, amount, data.Ore)
	data.Rich.Bag -= extra
	data.Rich.Queue += extra
	-- Planet ore leaves the backpack in the same share as the rest.
	data.Planet.Carried = math.floor(data.Planet.Carried * (1 - amount / data.Ore) + 0.5)
	data.Ore -= amount
	data.RefineryQueue += amount
	local charge = data.Charge
	data.Charge = 0
	data.Overdrive = Overdrive.add(data.Overdrive, charge)
	QuestService.count(data, "Drop", amount)
	DataService.sync(player)
	updateRefineryLabel(player)
	-- Everyone nearby sees the ore fly in. DepositCount goes last: clients react to it.
	local home = PlotService.getPlot(player)
	if home then
		local count = home:GetAttribute("DepositCount")
		home:SetAttribute("DepositAmount", amount)
		home:SetAttribute("DepositByBeacon", viaBeacon)
		home:SetAttribute("DepositCount", (if typeof(count) == "number" then count else 0) + 1)
	end
	local message = if viaBeacon then `Beamed {amount} ore home to your refinery` else `Deposited {amount} ore`
	if extra >= 1 then
		message ..= `, worth {math.floor((amount + extra) / amount * 10 + 0.5) / 10}x Coins`
	end
	if charge >= 1 then
		message ..= `. OVERDRIVE for {Overdrive.clock(data.Overdrive)}!`
	end
	Remotes.get().Notify:FireClient(player, message, "good", "None") -- the ore is heard pouring in
	return true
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

		local onOpenPad = false
		for _, pad in openPads do
			onOpenPad = onOpenPad or isOnPad(pad, position)
		end
		if onOpenPad then
			deposit(player, true)
			continue
		end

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

-- Pays for the ore that has reached the vault. Returns true if any did.
local function payArrivals(player: Player, data: DataService.PlayerData): boolean
	local list = batches[player]
	local moved = beltMoved[player] or 0
	local arrived = 0
	local worth = 0 -- the same ore, with what Overdrive adds counted in
	while list and list[1] and list[1].arrives <= moved do
		local batch = table.remove(list, 1) :: Batch
		-- Never more than what is on the books.
		local amount = math.min(batch.amount, data.OnBelt - arrived)
		arrived += amount
		worth += amount * batch.worth
	end
	if arrived <= 0 then
		return false
	end
	local each = coinsPerOre(data)
	local boost = Friends.multiplier(player) * if data.BoostLeft > 0 then Config.ProductRules.BoostMultiplier else 1
	-- Overdrive pays more for the extra worth of planet ore as well.
	local extra = shareOf(data.Rich.Belt, arrived, data.OnBelt)
	data.Rich.Belt -= extra
	worth += extra * worth / arrived
	local owed = worth * each * boost + (coinRemainder[player] or 0)
	-- The tiny extra stops rounding errors like 2.9999999 from paying 2.
	local coins = math.floor(owed + 1e-6)
	coinRemainder[player] = math.max(0, owed - coins)
	data.OnBelt -= arrived
	data.Coins += coins
	data.Stats.CoinsEarned += coins
	QuestService.count(data, "Earn", coins)
	return true
end

local function refineStep(dt: number)
	if Film.isOn() then
		return -- the ore waits until the trailer is filmed
	end
	for _, player in Players:GetPlayers() do
		local data = DataService.getData(player)
		if data == nil then
			continue
		end
		local boosted = isOverdriven(data)
		beltMoved[player] = (beltMoved[player] or 0) + Config.Refinery.BeltSpeed * Overdrive.belt(boosted) * dt
		local changed = payArrivals(player, data)
		-- The line stays warm until its last ore has reached the vault.
		runningFor[player] = if data.RefineryQueue + data.OnBelt > 0 then (runningFor[player] or 0) + dt else 0
		if data.RefineryQueue > 0 then
			local progress = (refineProgress[player] or 0) + speedNow(player, data) * dt
			local whole = math.min(math.floor(progress), data.RefineryQueue)
			refineProgress[player] = progress - whole
			if whole > 0 then
				local list = batches[player] or {}
				batches[player] = list
				table.insert(list, {
					amount = whole,
					arrives = (beltMoved[player] or 0) + BELT_LENGTH,
					worth = if boosted then Overdrive.coins(data.Upgrades) else 1,
				})
				local extra = shareOf(data.Rich.Queue, whole, data.RefineryQueue)
				data.Rich.Queue -= extra
				data.Rich.Belt += extra
				data.RefineryQueue -= whole
				data.OnBelt += whole
				changed = true
			end
			if boosted then
				data.Overdrive = math.max(0, data.Overdrive - dt)
				changed = true -- keeps the countdown on the screen moving
			end
		else
			refineProgress[player] = 0
		end
		if changed then
			DataService.sync(player)
			updateRefineryLabel(player)
		end
	end
end

-- What a player's refinery earns per second at full speed, before the Coin boost
-- and the friend boost.
function RefineryService.coinsPerSecond(player: Player, data: DataService.PlayerData): number
	return Passes.refinerySpeed(player, data.Upgrades) * coinsPerOre(data)
end

-- Coins for this many minutes of a player's refinery income, to the nearest 10.
-- For rewards that should stay worth getting as the refinery grows.
function RefineryService.incomeCoins(player: Player, data: DataService.PlayerData, minutes: number): number
	return math.floor(RefineryService.coinsPerSecond(player, data) * minutes * 60 / 10 + 0.5) * 10
end

-- What free rewards (offline earnings, the daily streak, codes) count as a player's
-- income per second. A new refinery could run far faster than its owner can feed it,
-- so this is held to a share of what they really earned (Config.FreeCoins). Free
-- rewards are left out of Stats.CoinsEarned, or they would raise their own limit.
function RefineryService.freeCoinsPerSecond(player: Player, data: DataService.PlayerData): number
	local perMinute =
		math.max(Config.FreeCoins.MinPerMinute, data.Stats.CoinsEarned * Config.FreeCoins.EarnedPercent / 100)
	return math.min(RefineryService.coinsPerSecond(player, data), perMinute / 60)
end

-- Coins for this many minutes of a free reward, to the nearest 10.
function RefineryService.freeCoins(player: Player, data: DataService.PlayerData, minutes: number): number
	return math.floor(RefineryService.freeCoinsPerSecond(player, data) * minutes * 60 / 10 + 0.5) * 10
end

-- The Pocket Beacon pass: sends the ore home from anywhere. PassService checks who may.
function RefineryService.beamHome(player: Player): boolean
	return deposit(player, true)
end

-- Adds a pad that sends ore home for everyone (PlanetService).
function RefineryService.addOpenPad(pad: BasePart)
	table.insert(openPads, pad)
end

-- Called after an upgrade so the screen shows the new speed and storage.
function RefineryService.refresh(player: Player)
	updateRefineryLabel(player)
end

-- Forgets the ore on a player's belt and the change owed to them, for a rebirth.
function RefineryService.clear(player: Player)
	batches[player] = nil
	refineProgress[player] = nil
	coinRemainder[player] = nil
end

function RefineryService.init()
	local plots = MapService.getPlots()
	local beaconPads = MapService.getBeaconPads()
	local beaconPositions: { Vector3 } = {}
	for _, pad in beaconPads do
		table.insert(beaconPositions, pad.Position)
	end
	for _, plot in plots do
		updateScreen(plot, nil, 0, 0, {}, Upgrades.value({}, "RefinerySpeed"), Config.Refinery.CoinsPerOre)
		-- Reset the screen and smoke when the owner leaves.
		plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			if plot:GetAttribute("OwnerUserId") == 0 then
				updateScreen(plot, nil, 0, 0, {}, Upgrades.value({}, "RefinerySpeed"), Config.Refinery.CoinsPerOre)
				RefineryBuilder.setWorking(plot, false, false)
			end
		end)
	end

	DataService.onLoaded(updateRefineryLabel)

	Players.PlayerRemoving:Connect(function(player)
		lastDeposit[player] = nil
		refineProgress[player] = nil
		coinRemainder[player] = nil
		batches[player] = nil
		beltMoved[player] = nil
		runningFor[player] = nil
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

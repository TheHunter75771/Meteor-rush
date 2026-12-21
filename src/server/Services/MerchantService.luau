--!strict
--[[
	MerchantService: the traveling merchant's cart, goods and sales.

	WorldEventService tells the merchant when to come and go. For sale, for Coins
	only and at the price shown:
	  - charms, which work for some minutes of play, and
	  - a few keepsakes, which stand in front of your plot for good. Which ones
	    changes with every visit, and everybody sees the same ones.
	BuyMerchant (RemoteFunction) only gets an id. The server checks the merchant is
	here, sells that thing today, and that the player stands at the cart, can pay
	and doesn't have it yet. Charms and keepsakes are in Config.WorldEvents.Merchant.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local WorldEvents = require(ReplicatedStorage.Shared.WorldEvents)
local DataService = require(script.Parent.DataService)
local MapService = require(script.Parent.MapService)
local PlotService = require(script.Parent.PlotService)
local RefineryService = require(script.Parent.RefineryService)
local StationService = require(script.Parent.StationService)
local KeepsakeBuilder = require(script.Parent.Parent.World.KeepsakeBuilder)
local MerchantCart = require(script.Parent.Parent.World.MerchantCart)

local MerchantService = {}

local settings = Config.WorldEvents.Merchant
local STATION = "Merchant"
local random = Random.new()

local cart: Model? = nil -- built once; it leaves the world between visits
local shelf: { string } = {} -- keepsakes that still have to be on sale before any comes back

local function charmPrice(player: Player, data: DataService.PlayerData): number
	return math.max(settings.CharmMinPrice, RefineryService.incomeCoins(player, data, settings.CharmMinutes))
end

local function sellCharm(player: Player, data: DataService.PlayerData, charm: Config.CharmConfig): (boolean, string)
	local left = data.Charms[charm.Id] or 0
	if left + settings.CharmTime > settings.CharmMax then
		return false, "You have plenty of those. Use them up first!"
	end
	local price = charmPrice(player, data)
	if data.Coins < price then
		return false, `You need {price - data.Coins} more Coins.`
	end
	data.Coins -= price
	data.Charms[charm.Id] = left + settings.CharmTime
	DataService.sync(player)
	return true, `{charm.DisplayName}: {math.ceil((left + settings.CharmTime) / 60)} minutes.`
end

local function sellKeepsake(
	player: Player,
	data: DataService.PlayerData,
	keepsake: Config.KeepsakeConfig
): (boolean, string)
	if table.find(WorldEvents.stock(), keepsake.Id) == nil then
		return false, "The merchant doesn't have that today."
	end
	if data.Keepsakes[keepsake.Id] then
		return false, "You already own this."
	end
	local price = Rebirths.price(keepsake.Price, data.Rebirths)
	if data.Coins < price then
		return false, `You need {price - data.Coins} more Coins.`
	end
	data.Coins -= price
	data.Keepsakes[keepsake.Id] = true
	DataService.sync(player)
	local plot = PlotService.getPlot(player)
	if plot then
		KeepsakeBuilder.show(plot, data.Keepsakes)
	end
	return true, `The {keepsake.DisplayName} now stands in front of your plot!`
end

local function onBuy(player: Player, id: unknown): (boolean, string)
	if typeof(id) ~= "string" then
		return false, "That is not for sale."
	end
	if not WorldEvents.isOn("Merchant") then
		return false, "The merchant has moved on."
	end
	if not StationService.isNear(player, STATION) then
		return false, "Walk up to the merchant's cart to buy this."
	end
	local data = DataService.getData(player)
	if data == nil then
		return false, "Your data is still loading."
	end
	local charm = WorldEvents.charm(id)
	if charm then
		return sellCharm(player, data, charm)
	end
	local keepsake = WorldEvents.keepsake(id)
	if keepsake then
		return sellKeepsake(player, data, keepsake)
	end
	return false, "That is not for sale."
end

-- Takes turns through all the keepsakes, in a new order every round.
local function pickStock(): { string }
	local stock: { string } = {}
	while #stock < math.min(settings.KeepsakesPerVisit, #settings.Keepsakes) do
		if #shelf == 0 then
			for _, keepsake in settings.Keepsakes do
				if table.find(stock, keepsake.Id) == nil then
					table.insert(shelf, keepsake.Id)
				end
			end
			random:Shuffle(shelf)
		end
		table.insert(stock, table.remove(shelf) :: string)
	end
	return stock
end

-- The grass around the cart is worn away, or it would grow through the goods.
local function wearGround(ground: Vector3)
	local terrain = Workspace.Terrain
	local reach = Vector3.new(2, 8, 2)
	for x = -14, 14, 4 do
		for z = -14, 14, 4 do
			local spot = ground + Vector3.new(x, 0, z)
			if x * x + z * z < 14 * 14 then
				local region = Region3.new(spot - reach, spot + reach):ExpandToGrid(4)
				terrain:ReplaceMaterial(region, 4, Enum.Material.Grass, Enum.Material.Ground)
			end
		end
	end
end

-- The merchant sets up. Returns where the cart stands.
function MerchantService.arrive(): Vector3?
	local stock = pickStock()
	local stand = cart
	if stand == nil then
		local spot = settings.Spot
		local angle = math.rad(spot.Angle)
		local x, z = math.cos(angle) * spot.Distance, math.sin(angle) * spot.Distance
		local ground = MapService.groundAt(x, z)
		wearGround(ground)
		-- The counter faces the ring road, away from the square.
		local built, counter = MerchantCart.build(CFrame.lookAt(ground, ground + Vector3.new(x, 0, z)))
		StationService.register(STATION, counter)
		cart = built
		stand = built
	end
	assert(stand, "the cart was just built")
	MerchantCart.stock(stand, stock)
	Workspace:SetAttribute("MerchantStock", table.concat(stock, ","))
	stand.Parent = Workspace
	return stand:GetPivot().Position
end

function MerchantService.leave()
	Workspace:SetAttribute("MerchantStock", nil)
	if cart then
		cart.Parent = nil
	end
end

local function showKeepsakes(player: Player)
	local plot = PlotService.getPlot(player)
	local data = DataService.getData(player)
	if plot and data then
		KeepsakeBuilder.show(plot, data.Keepsakes)
	end
end

local function ownedList(data: DataService.PlayerData): string
	local ids: { string } = {}
	for _, keepsake in settings.Keepsakes do
		if data.Keepsakes[keepsake.Id] then
			table.insert(ids, keepsake.Id)
		end
	end
	return table.concat(ids, ",")
end

-- Charms run down only while their owner is playing.
local function runCharms(seconds: number)
	for _, player in Players:GetPlayers() do
		local data = DataService.getData(player)
		if data == nil then
			continue
		end
		for _, charm in settings.Charms do
			local left = data.Charms[charm.Id] or 0
			if left > 0 then
				left = math.max(0, left - seconds)
				data.Charms[charm.Id] = left
				player:SetAttribute(WorldEvents.charmAttribute(charm.Id), math.ceil(left))
				if left == 0 then
					Remotes.get().Notify:FireClient(player, `Your {charm.DisplayName} has worn out.`, "info")
				end
			end
		end
	end
end

function MerchantService.init()
	KeepsakeBuilder.shareModels()
	Remotes.get().BuyMerchant.OnServerInvoke = onBuy
	DataService.onSync(function(player, data)
		player:SetAttribute("CharmPrice", charmPrice(player, data))
		player:SetAttribute("Keepsakes", ownedList(data))
		for _, charm in settings.Charms do
			player:SetAttribute(WorldEvents.charmAttribute(charm.Id), math.ceil(data.Charms[charm.Id] or 0))
		end
	end)
	DataService.onLoaded(function(player)
		DataService.sync(player) -- in case they loaded before this service started
		showKeepsakes(player)
	end)
	for _, plot in MapService.getPlots() do
		plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			if plot:GetAttribute("OwnerUserId") == 0 then
				KeepsakeBuilder.show(plot, {})
			end
		end)
	end
	task.spawn(function()
		while true do
			runCharms(task.wait(1))
		end
	end)
end

return MerchantService

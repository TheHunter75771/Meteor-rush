--!strict
--[[
	ShopService: buying and equipping pickaxes.

	Prices come from Config.Pickaxes. The server checks the id is real, the
	player is standing at the Pickaxe Shop, does not already own it, and can
	afford it. The client's
	shop screen only asks; it never sets Coins.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local StationService = require(script.Parent.StationService)

local ShopService = {}

-- When each player last switched pickaxes.
local lastEquip: { [Player]: number } = {}

local function validId(value: unknown): string?
	if typeof(value) ~= "string" then
		return nil
	end
	local id = value :: string
	if Config.Pickaxes[id] == nil then
		return nil
	end
	return id
end

local function onBuy(player: Player, rawId: unknown): (boolean, string)
	local id = validId(rawId)
	if id == nil then
		return false, "That pickaxe does not exist."
	end
	if not StationService.isNear(player, "PickaxeShop") then
		return false, "Walk up to the Pickaxe Shop in the village to buy this."
	end

	local data = DataService.getData(player)
	if data == nil then
		return false, "Your data is still loading."
	end

	local pickaxe = Config.Pickaxes[id]
	if data.OwnedPickaxes[id] then
		return false, "You already own this."
	end
	local price = Rebirths.price(pickaxe.Price, data.Rebirths)
	if data.Coins < price then
		return false, `You need {price - data.Coins} more Coins.`
	end

	data.Coins -= price
	data.OwnedPickaxes[id] = true
	data.EquippedPickaxe = id -- equip the new one right away
	DataService.sync(player)
	return true, `Bought {pickaxe.DisplayName}!`
end

local function onEquip(player: Player, rawId: unknown)
	local id = validId(rawId)
	local data = DataService.getData(player)
	if id == nil or data == nil or not data.OwnedPickaxes[id] or data.EquippedPickaxe == id then
		return
	end
	-- Every switch builds a new pickaxe that everyone has to load, so not too fast.
	local now = os.clock()
	if now - (lastEquip[player] or 0) < Config.EquipCooldown then
		return
	end
	lastEquip[player] = now
	data.EquippedPickaxe = id
	DataService.sync(player)
end

function ShopService.init()
	local remotes = Remotes.get()
	remotes.BuyPickaxe.OnServerInvoke = onBuy
	remotes.EquipPickaxe.OnServerEvent:Connect(onEquip)
	Players.PlayerRemoving:Connect(function(player)
		lastEquip[player] = nil
	end)
end

return ShopService

--!strict
--[[
	StationController: opens the right screen when you use a shop counter.

	Shops only sell to players standing at them (the server checks), so the
	screen closes by itself when you walk away. It also tells you once when you
	have saved up enough for something new, and where to buy it.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Pickaxes = require(ReplicatedStorage.Shared.Pickaxes)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Shops = require(ReplicatedStorage.Shared.Shops)
local TopSpot = require(script.Parent.Parent.TopSpot)
local CosmeticsController = require(script.Parent.CosmeticsController)
local HudController = require(script.Parent.HudController)
local PassController = require(script.Parent.PassController)
local QuestController = require(script.Parent.QuestController)
local ShopController = require(script.Parent.ShopController)
local UpgradeController = require(script.Parent.UpgradeController)
local Ui = require(script.Parent.Parent.Ui)

local player = Players.LocalPlayer

local StationController = {}

local openCounter: BasePart? = nil
local openedAt: Vector3? = nil -- where you stood when a zoom-in shop opened

local function rootPosition(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

-- "You can afford..." messages -----------------------------------------------------

local told: { [string]: string } = {}

local function tellOnce(key: string, text: string)
	if not told[key] then
		told[key] = text
		if Ui.isPhone() and QuestController.saysBuy() then
			return -- the card at the left already says so, and a phone has no room for both
		end
		HudController.notify(text, "good", "Info")
	end
end

-- In a shop you see for yourself what you can buy.
local function takeBack()
	for key, text in told do
		if TopSpot.cancel(text) then
			told[key] = nil -- not seen yet, so it may come again later
		end
	end
end

local function checkAffordable()
	if openCounter or (Ui.isPhone() and Ui.isCovered()) then
		return
	end
	local coins = player:GetAttribute("Coins")
	local owned = player:GetAttribute("OwnedPickaxes")
	if typeof(coins) ~= "number" or typeof(owned) ~= "string" then
		return
	end
	local rebirths = Rebirths.of(player)
	for _, pickaxe in Pickaxes.sorted() do
		if not table.find(owned:split(","), pickaxe.Id) then
			-- Only the next pickaxe matters; the ones after it cost more.
			if coins >= Rebirths.price(pickaxe.Price, rebirths) then
				tellOnce(pickaxe.Id, `You can afford the {pickaxe.DisplayName}! Visit the Pickaxe Shop in the village.`)
			end
			break
		end
	end
	for _, shop in Shops do
		for _, upgrade in Config.Upgrades do
			local level = player:GetAttribute("Upgrade" .. upgrade.Id)
			if upgrade.Station == shop.Id and typeof(level) == "number" then
				local nextLevel = upgrade.Levels[level + 1]
				if nextLevel and coins >= Rebirths.price(nextLevel.Price, rebirths) then
					tellOnce(
						upgrade.Id .. level,
						`You can afford a {upgrade.DisplayName} upgrade! Visit the {shop.DisplayName}.`
					)
				end
			end
		end
	end
end

local function closeAll()
	openCounter = nil
	openedAt = nil
	ShopController.close()
	UpgradeController.close()
	PassController.close()
	CosmeticsController.close()
	task.defer(checkAffordable) -- what came up in the meantime
end

local function openShop(counter: BasePart)
	local id = counter:GetAttribute("Station")
	takeBack()
	if id == "SkinStall" then
		closeAll()
		openCounter = counter
		CosmeticsController.open()
		return
	end
	for _, shop in Shops do
		if shop.Id == id then
			closeAll()
			openCounter = counter
			if id == "PickaxeShop" or id == "BackpackShop" then
				openedAt = rootPosition()
				ShopController.open(shop, counter)
			elseif id == "PassShop" then
				PassController.open()
			else
				UpgradeController.openStation(shop.Id, shop.DisplayName, shop.Color)
			end
			return
		end
	end
end

-- Distance from the player to the nearest edge of the counter, measured the
-- same way the server does it.
local function distanceTo(counter: BasePart): number
	local position = rootPosition()
	if position == nil then
		return math.huge
	end
	local offset = counter.CFrame:PointToObjectSpace(position)
	local half = counter.Size / 2
	return Vector3.new(
		math.max(0, math.abs(offset.X) - half.X),
		math.max(0, math.abs(offset.Y) - half.Y),
		math.max(0, math.abs(offset.Z) - half.Z)
	).Magnitude
end

-- In a zoom-in shop a few steps are enough: the camera is not on you, so you
-- couldn't see where you are going.
local function walkedOff(): boolean
	local from, now = openedAt, rootPosition()
	return from ~= nil and (now == nil or (now - from).Magnitude > Config.ShopView.WalkAway)
end

function StationController.init()
	ShopController.onClosed(closeAll)
	ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
		local counter = prompt.Parent
		if who == player and prompt.Name == "ShopPrompt" and counter and counter:IsA("BasePart") then
			openShop(counter)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(0.25)
			local counter = openCounter
			if counter and (distanceTo(counter) > Config.Stations.Range or walkedOff()) then
				closeAll()
			end
		end
	end)

	-- After a rebirth everything can be bought again.
	player:GetAttributeChangedSignal("Rebirths"):Connect(function()
		table.clear(told)
	end)
	player:GetAttributeChangedSignal("Coins"):Connect(checkAffordable)
	checkAffordable()
end

return StationController

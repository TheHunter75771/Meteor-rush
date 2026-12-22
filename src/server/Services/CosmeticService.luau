--!strict
--[[
	CosmeticService: Star Shards, and buying and wearing looks.

	- Shards come from meteor shower meteors (with a limit per shower) and daily
	  quests. They are never sold, so showers called with Robux give none: otherwise
	  crates that cost shards would count as random items bought with Robux.
	- A Star Crate has one random skin, by the odds in Config.Cosmetics that its
	  screen shows. A skin the player already owns turns back into some shards.
	- Buying and changing looks happens at the Skin Stall in the village. The client
	  only asks; the server checks where the player is, the price and what they own.
	- PickaxeService puts the worn skin on the pickaxe and clients draw the worn
	  trail. This service paints the warehouse.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local MapService = require(script.Parent.MapService)
local PlotService = require(script.Parent.PlotService)
local StationService = require(script.Parent.StationService)

local CosmeticService = {}

-- Star Shards ---------------------------------------------------------------------

-- Shards from meteors since the last shower began, by user id: joining again must not
-- start a new count.
local fromShower: { [number]: number } = {}

-- The caller syncs the data afterwards. Returns how many were added.
function CosmeticService.addShards(data: DataService.PlayerData, amount: number): number
	local added = if RunService:IsStudio() then amount * Config.Cosmetics.StudioMultiplier else amount
	data.Cosmetics.Shards += added
	return added
end

-- Shards for a daily quest. The day is kept with the looks, not with the quests, so one
-- villager pays shards only once a day even for a player with more than one save.
function CosmeticService.dailyDone(data: DataService.PlayerData, giverId: string, today: number)
	if data.Cosmetics.Daily[giverId] ~= today then
		data.Cosmetics.Daily[giverId] = today
		CosmeticService.addShards(data, Config.Cosmetics.DailyQuestShards)
	end
end

-- Called for the player who breaks a meteor. The caller syncs the data afterwards.
-- `called`: it came from a shower bought with Robux.
function CosmeticService.meteorBroken(player: Player, data: DataService.PlayerData, kind: string, called: boolean)
	if called then
		return
	end
	local worth = if kind == "Golden"
		then Config.Cosmetics.GoldenMeteorShards
		elseif kind == "Shower" then Config.Cosmetics.ShowerMeteorShards
		else 0
	local soFar = fromShower[player.UserId] or 0
	local amount = math.min(worth, Config.Cosmetics.MaxShardsPerShower - soFar)
	if amount <= 0 then
		return
	end
	fromShower[player.UserId] = soFar + amount
	local added = CosmeticService.addShards(data, amount)
	Remotes.get().Notify:FireClient(player, `+{added} Star Shards! Spend them at the Skin Stall.`, "good")
end

-- Warehouse paint --------------------------------------------------------------------

-- Which color of a paint each part gets. The names come from World/WarehouseBuilder.
local PAINTED: { [string]: string } = {
	WallCore = "Wall",
	WallSheet = "Wall",
	GableSheet = "Wall",
	GableCore = "Wall",
	RoofPanel = "Roof",
	RoofSkylight = "Roof",
	RidgeVent = "Roof",
	WallKick = "Trim",
	WallSill = "Trim",
	RakeTrim = "Trim",
	CornerTrim = "Trim",
	Gutter = "Trim",
}
-- The brightest a part of each role is before painting. Duller parts stay duller.
local BRIGHTEST: { [string]: number } = { Wall = 164, Roof = 116, Trim = 112 }

local function paintPart(part: Instance, paint: Cosmetics.Paint?)
	local role = PAINTED[part.Name]
	-- Rust shows through any paint.
	if role == nil or not part:IsA("BasePart") or part.Material == Enum.Material.CorrodedMetal then
		return
	end
	local original = part:GetAttribute("Unpainted")
	if typeof(original) ~= "Color3" then
		if paint == nil then
			return
		end
		original = part.Color
		part:SetAttribute("Unpainted", original)
	end
	local before = original :: Color3
	if paint then
		local shade = math.clamp(math.max(before.R, before.G, before.B) * 255 / BRIGHTEST[role], 0.5, 1)
		local color = if role == "Wall" then paint.Wall elseif role == "Roof" then paint.Roof else paint.Trim
		part.Color = Color3.new():Lerp(color, shade)
	else
		part.Color = before
	end
end

local function wornPaint(plot: Model): Cosmetics.Paint?
	local owner = PlotService.getOwner(plot)
	local data = if owner then DataService.getData(owner) else nil
	return if data then Cosmetics.paint(data.Cosmetics.Worn.Paint) else nil
end

local function paintPlot(plot: Model)
	local paint = wornPaint(plot)
	for _, part in plot:GetDescendants() do
		paintPart(part, paint)
	end
end

-- Skins for Robux -------------------------------------------------------------------
-- PassService handles the purchase itself.

local BUY_WINDOW = 120 -- seconds a purchase can hold up crates and shard buys at most
local buying: { [Player]: number } = {} -- until when a Robux purchase of a skin is open

-- While a purchase is open, the player can't get skins in another way. Otherwise a
-- crate could give the very skin they are paying for.
function CosmeticService.setBuying(player: Player, on: boolean)
	buying[player] = if on then os.clock() + BUY_WINDOW else nil
end

function CosmeticService.isBuying(player: Player): boolean
	return os.clock() < (buying[player] or 0)
end

-- Gives a skin that was paid for and puts it on. The caller syncs the data
-- afterwards. If they came to own it meanwhile, they get another one at least as
-- rare: never shards, which must not be sold. Returns what they got.
function CosmeticService.giveSkin(player: Player, data: DataService.PlayerData, skinId: string): Cosmetics.Skin?
	buying[player] = nil
	local paid = Cosmetics.skin(skinId)
	if paid == nil then
		return nil
	end
	local mine = data.Cosmetics
	local given: Cosmetics.Skin? = if mine.Owned[paid.Id] then nil else paid
	if given == nil then
		local least = Config.Cosmetics.Rarities[paid.Rarity].Order
		for _, skin in Cosmetics.Skins do -- listed from common to rare
			if not mine.Owned[skin.Id] and Config.Cosmetics.Rarities[skin.Rarity].Order >= least then
				given = skin
				break
			end
		end
	end
	if given then
		mine.Owned[given.Id] = true
		mine.Worn.Skin = given.Id
	end
	return given
end

-- Gives a skin that was earned and puts it on. Returns false if they already had it.
-- The caller syncs the data afterwards.
function CosmeticService.earnSkin(data: DataService.PlayerData, skinId: string): boolean
	if Cosmetics.skin(skinId) == nil or data.Cosmetics.Owned[skinId] then
		return false
	end
	data.Cosmetics.Owned[skinId] = true
	data.Cosmetics.Worn.Skin = skinId
	return true
end

-- Buying and wearing ------------------------------------------------------------------

local function wear(player: Player, data: DataService.PlayerData, kind: Cosmetics.Kind, id: string)
	data.Cosmetics.Worn[kind] = id
	if kind == "Paint" then
		local plot = PlotService.getPlot(player)
		if plot then
			paintPlot(plot)
		end
	end
end

local random = Random.new()
local opening: { [Player]: number } = {} -- when a player may open the next crate

local function openCrate(player: Player, data: DataService.PlayerData): (boolean, string, ...any)
	local now = os.clock()
	if now < (opening[player] or 0) then
		return false, "Your crate is still opening."
	end
	if CosmeticService.isBuying(player) then
		return false, "Finish your purchase first."
	end
	local mine = data.Cosmetics
	local price = Config.Cosmetics.CrateShards
	if mine.Shards < price then
		return false, `You need {price - mine.Shards} more Star Shards.`
	end
	opening[player] = now + Config.Cosmetics.CrateGap
	local skin = Cosmetics.crateSkin(random:NextNumber(), random:NextNumber())
	local rarity = Config.Cosmetics.Rarities[skin.Rarity]
	local again = mine.Owned[skin.Id] == true
	mine.Shards -= price
	if again then
		mine.Shards += rarity.Duplicate
	else
		mine.Owned[skin.Id] = true
	end
	DataService.sync(player)
	if skin.Rarity == "Legendary" and not again then
		-- Once their own crate is open, so it isn't given away.
		task.delay(Config.Cosmetics.CrateOpenTime, function()
			Remotes.get().Notify
				:FireAllClients(`{player.DisplayName} found the {skin.DisplayName} skin in a crate!`, "good", "Info")
		end)
	end
	if again then
		return true,
			`You already own {skin.DisplayName}: {rarity.Duplicate} Star Shards back.`,
			skin.Id,
			rarity.Duplicate
	end
	return true, `You found {skin.DisplayName}!`, skin.Id, 0
end

local function onCosmetic(player: Player, action: unknown, rawId: unknown): (boolean, string, ...any)
	local data = DataService.getData(player)
	if data == nil then
		return false, "Your data is still loading."
	end
	if not StationService.isNear(player, "SkinStall") then
		return false, "Walk up to the Skin Stall in the village market first."
	end
	if action == "OpenCrate" then
		return openCrate(player, data)
	end
	local item = if typeof(rawId) == "string" then Cosmetics.get(rawId) else nil
	if item == nil then
		return false, "That look does not exist."
	end

	local mine = data.Cosmetics
	local message
	if action == "Buy" then
		if mine.Owned[item.Id] then
			return false, "You already own this."
		end
		if Cosmetics.isExclusive(item.Id) then
			return false, "This skin isn't sold for Star Shards."
		end
		if CosmeticService.isBuying(player) then
			return false, "Finish your purchase first."
		end
		local price = Cosmetics.price(item)
		if mine.Shards < price then
			return false, `You need {price - mine.Shards} more Star Shards.`
		end
		mine.Shards -= price
		mine.Owned[item.Id] = true
		wear(player, data, item.Kind, item.Id) -- put the new one on right away
		message = `{item.DisplayName} is yours!`
	elseif action == "Wear" then
		if not mine.Owned[item.Id] then
			return false, "You don't own this yet."
		end
		wear(player, data, item.Kind, item.Id)
		message = `{item.DisplayName} is on.`
	elseif action == "TakeOff" then
		if mine.Worn[item.Kind] ~= item.Id then
			return false, "You aren't using this."
		end
		wear(player, data, item.Kind, "")
		message = `{item.DisplayName} is off.`
	else
		return false, "That can't be done."
	end
	DataService.sync(player)
	return true, message
end

function CosmeticService.init()
	Remotes.get().Cosmetic.OnServerInvoke = onCosmetic

	for _, plot in MapService.getPlots() do
		-- Warehouse pieces arrive already colored, one whole piece at a time.
		plot.DescendantAdded:Connect(function(part)
			if PAINTED[part.Name] then
				paintPart(part, wornPaint(plot))
			end
		end)
	end
	DataService.onLoaded(function(player)
		local plot = PlotService.getPlot(player)
		if plot then
			paintPlot(plot)
		end
	end)

	Workspace:GetAttributeChangedSignal("ShowerPhase"):Connect(function()
		-- A called shower gives no shards, so it doesn't start a new count either.
		if Workspace:GetAttribute("ShowerPhase") == "Active" and not Workspace:GetAttribute("ShowerCalled") then
			table.clear(fromShower)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		opening[player] = nil
		buying[player] = nil
	end)
end

return CosmeticService

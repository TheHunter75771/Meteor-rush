--!strict
--[[
	PassService: game passes, Coin packs, the Coin boost, paid meteor showers,
	pickaxe skins sold for Robux and the Starter Bundle.

	- Asks Roblox which passes each player owns, and marks them on the player
	  (see Shared/Passes). Nothing about passes is saved: Roblox remembers them.
	- BuyPass (RemoteEvent): the client only names what it wants. The server
	  checks the name and opens Roblox's own purchase window.
	- A paid shower counts as delivered only once it has started. If the server
	  closes before that, Roblox asks again the next time the buyer joins.
	- Coins and boosts are given and saved together with the purchase's id, and only
	  then is Roblox told it was delivered. So nobody loses one or gets it twice.
	- The Starter Bundle can be bought once: owning its skin means having bought it. The
	  "StarterOffer" attribute tells the client when it can be bought.
	- BeamHome (RemoteEvent): the Pocket Beacon. The server checks the pass and
	  the wait between uses.
	- VIP: a gold tag, a gold trail and a gold plot sign.
	- In Studio, anything that has no id yet can be tried for free.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Passes = require(ReplicatedStorage.Shared.Passes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local CosmeticService = require(script.Parent.CosmeticService)
local DataService = require(script.Parent.DataService)
local PlotSigns = require(script.Parent.Parent.World.PlotSigns)
local RefineryService = require(script.Parent.RefineryService)
local ShowerService = require(script.Parent.ShowerService)

local PassService = {}

local CHECK_TRIES = 4
local MAX_RECEIPTS = 100 -- purchases remembered in each save
local VIP_TAG, VIP_TRAIL = "VipTag", "VipTrail"

local lastPrompt: { [Player]: number } = {}
local lastBeam: { [Player]: number } = {}

-- VIP -------------------------------------------------------------------------------

local function dressVip(player: Player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	for _, holder in { head, root } do
		for _, child in holder:GetChildren() do
			if string.sub(child.Name, 1, 3) == "Vip" then
				child:Destroy()
			end
		end
	end
	local vip = Passes.has(player, "VIP")
	local index = player:GetAttribute("PlotIndex")
	if typeof(index) == "number" then
		PlotSigns.setGold(index, if vip then Config.PassPerks.VipColor else nil)
	end
	if not vip or head == nil or root == nil or not root:IsA("BasePart") then
		return
	end

	local board = Instance.new("BillboardGui")
	board.Name = VIP_TAG
	board.Size = UDim2.fromScale(2.4, 0.8) -- in studs, so it shrinks with distance
	board.StudsOffsetWorldSpace = Vector3.new(0, 3.8, 0) -- above quest titles
	board.MaxDistance = Config.Quests.TitleDistance
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
	label.TextScaled = true
	label.TextColor3 = Config.PassPerks.VipColor
	label.TextStrokeTransparency = 0.3
	label.Text = "VIP"
	label.Parent = board
	board.Parent = head

	local top = Instance.new("Attachment")
	top.Name = "VipTop"
	top.Position = Vector3.new(0, 0.6, 0.5)
	top.Parent = root
	local bottom = Instance.new("Attachment")
	bottom.Name = "VipBottom"
	bottom.Position = Vector3.new(0, -1.6, 0.5)
	bottom.Parent = root
	local trail = Instance.new("Trail")
	trail.Name = VIP_TRAIL
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Color = ColorSequence.new(Config.PassPerks.VipColor)
	trail.Transparency = NumberSequence.new(0.55, 1)
	trail.LightEmission = 0.6
	trail.Lifetime = 0.45
	trail.Parent = root
end

-- Owning passes ----------------------------------------------------------------------

local function setPass(player: Player, key: string, owned: boolean)
	player:SetAttribute(Passes.attribute(key), owned)
	if key == "VIP" then
		dressVip(player)
	elseif key == "DoubleOre" then
		DataService.sync(player)
		RefineryService.refresh(player)
	end
end

-- Asks Roblox a few times: a hiccup must not cost anyone a pass they paid for.
local function checkPass(player: Player, pass: Config.GamePassConfig)
	for try = 1, CHECK_TRIES do
		local ok, owned = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.Id)
		end)
		if player.Parent == nil then
			return
		end
		if ok then
			if owned then
				setPass(player, pass.Key, true)
			end
			return
		end
		task.wait(try * 3)
	end
	warn(`[PassService] Could not check {pass.DisplayName} for {player.Name}`)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Head", 5)
		character:WaitForChild("HumanoidRootPart", 5)
		dressVip(player)
	end)
	for _, pass in Config.GamePasses do
		if pass.Id ~= 0 then
			task.spawn(checkPass, player, pass)
		end
	end
end

-- Products ------------------------------------------------------------------------------

-- Whether a player can buy the Starter Bundle now: once they have a pickaxe that isn't
-- the first one, or have been through a rebirth, and until they own its skin.
local function bundleOpen(data: DataService.PlayerData): boolean
	local bundle = Config.StarterBundle
	if data.Cosmetics.Owned[bundle.Skin :: string] or (bundle.Id == 0 and not RunService:IsStudio()) then
		return false
	end
	for id, owned in data.OwnedPickaxes do
		if owned and id ~= Config.StarterPickaxe then
			return true
		end
	end
	return data.Rebirths > 0
end

-- Gives a Coin pack, a skin, a boost or the Starter Bundle. Bought Coins don't count for quests or leaderboards.
local function give(player: Player, data: DataService.PlayerData, product: Config.ProductConfig)
	local message
	if product.Kind == "Coins" then
		local coins = Passes.packCoins(product, RefineryService.coinsPerSecond(player, data))
		data.Coins += coins
		message = `You got {coins} Coins. Thank you!`
	elseif product.Kind == "Skin" then
		local skin = CosmeticService.giveSkin(player, data, product.Key)
		message = if skin == nil
			then "You already own every skin like this. Thank you!"
			elseif skin.Id ~= product.Key then `You already own {product.DisplayName}, so you got {skin.DisplayName}!`
			else `{skin.DisplayName} is yours. Thank you!`
	elseif product.Kind == "Bundle" then
		-- Paid for twice after all: giveSkin then picks another skin, and the rest is given again.
		local skin = CosmeticService.giveSkin(player, data, product.Skin :: string)
		local coins = Passes.packCoins(product, RefineryService.coinsPerSecond(player, data))
		data.Coins += coins
		data.BoostLeft += (product.BoostMinutes or 0) * 60
		message = `{if skin then `The {skin.DisplayName} skin, ` else ""}{coins} Coins and `
			.. `{product.BoostMinutes} minutes of 2x Coins are yours. Thank you!`
	else
		data.BoostLeft += (product.Minutes or 0) * 60
		message = `{product.DisplayName} is on for {math.ceil(data.BoostLeft / 60)} minutes. Thank you!`
	end
	DataService.sync(player)
	Remotes.get().Notify:FireClient(player, message, "good", "Buy")
end

-- Forgets the oldest purchases, so saves don't grow forever. Roblox only asks
-- again about purchases it was never told are finished.
local function trimReceipts(receipts: { [string]: number })
	local ids = {}
	for id in receipts do
		table.insert(ids, id)
	end
	if #ids <= MAX_RECEIPTS then
		return
	end
	table.sort(ids, function(a: string, b: string)
		return receipts[a] < receipts[b]
	end)
	for i = 1, #ids - MAX_RECEIPTS do
		receipts[ids[i]] = nil
	end
end

-- Paid showers that haven't started yet, by purchase id, so that a repeated
-- receipt waits for the same shower instead of calling another one.
local calls: { [string]: ShowerService.Request } = {}

local function skinProduct(productId: number): Config.ProductConfig?
	for _, skin in Cosmetics.Skins do
		local product = Cosmetics.product(skin.Id)
		if product and product.Id ~= 0 and product.Id == productId then
			return product
		end
	end
	return nil
end

local function processReceipt(receipt: { [string]: any }): Enum.ProductPurchaseDecision
	local product: Config.ProductConfig? = nil
	for _, candidate in Config.Products do
		if candidate.Id ~= 0 and candidate.Id == receipt.ProductId then
			product = candidate
		end
	end
	if Config.StarterBundle.Id ~= 0 and Config.StarterBundle.Id == receipt.ProductId then
		product = Config.StarterBundle
	end
	product = product or skinProduct(receipt.ProductId)
	if product == nil then
		warn(`[PassService] Unknown product {receipt.ProductId}`)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local id = tostring(receipt.PurchaseId)
	local buyer = Players:GetPlayerByUserId(receipt.PlayerId)

	if product.Kind == "Shower" then
		local call = calls[id]
		if call == nil then
			if buyer == nil then
				return Enum.ProductPurchaseDecision.NotProcessedYet
			end
			call = ShowerService.request(buyer.DisplayName)
			calls[id] = call
		end
		while not call.Started do
			task.wait(0.5)
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	-- A player who just joined may still be loading.
	while buyer and buyer.Parent and DataService.getData(buyer) == nil do
		task.wait(0.5)
	end
	local data = buyer and DataService.getData(buyer)
	if buyer == nil or data == nil then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	-- The purchase and what it gave are saved together, so it is given exactly once.
	if data.Receipts[id] == nil then
		data.Receipts[id] = os.time()
		trimReceipts(data.Receipts)
		give(buyer, data, product)
	end
	local saved = DataService.saveNow(buyer, function(copy)
		return copy.Receipts ~= nil and copy.Receipts[id] ~= nil
	end)
	return if saved then Enum.ProductPurchaseDecision.PurchaseGranted else Enum.ProductPurchaseDecision.NotProcessedYet
end

-- Buying ------------------------------------------------------------------------------

local function buyProduct(player: Player, product: Config.ProductConfig)
	if product.Kind == "Shower" and ShowerService.waiting() >= Config.ProductRules.MaxShowersWaiting then
		Remotes.get().Notify:FireClient(player, "Showers are already on their way. Try again after them!", "info")
		return
	end
	if product.Kind == "Skin" then
		local data = DataService.getData(player)
		-- isBuying: a skin that was just paid for may not have arrived yet.
		if data == nil or data.Cosmetics.Owned[product.Key] or CosmeticService.isBuying(player) then
			return
		end
		CosmeticService.setBuying(player, product.Id ~= 0)
	elseif product.Kind == "Bundle" then
		local data = DataService.getData(player)
		if data == nil or not bundleOpen(data) or CosmeticService.isBuying(player) then
			return
		end
		CosmeticService.setBuying(player, product.Id ~= 0)
	end
	if product.Id ~= 0 then
		MarketplaceService:PromptProductPurchase(player, product.Id)
	elseif RunService:IsStudio() then
		local data = DataService.getData(player)
		if product.Kind == "Shower" then
			ShowerService.request(player.DisplayName)
		elseif data then
			give(player, data, product)
		end
	end
end

local function onBuy(player: Player, key: unknown)
	if typeof(key) ~= "string" then
		return
	end
	local now = os.clock()
	if now - (lastPrompt[player] or 0) < 1 then
		return
	end
	lastPrompt[player] = now

	local product = Passes.product(key) or Cosmetics.product(key)
	if product then
		buyProduct(player, product)
		return
	end
	local pass = Passes.get(key)
	if pass == nil then
		return
	end
	if pass.Id ~= 0 then
		if not Passes.has(player, pass.Key) then
			MarketplaceService:PromptGamePassPurchase(player, pass.Id)
		end
	elseif RunService:IsStudio() then
		local on = not Passes.has(player, pass.Key)
		setPass(player, pass.Key, on)
		Remotes.get().Notify
			:FireClient(player, `Studio test: {pass.DisplayName} is {if on then "on" else "off"}`, "info")
	end
end

-- The boost runs down only while its owner is playing.
local function runBoosts(seconds: number)
	for _, player in Players:GetPlayers() do
		local data = DataService.getData(player)
		if data and data.BoostLeft > 0 then
			data.BoostLeft = math.max(0, data.BoostLeft - seconds)
			player:SetAttribute("BoostLeft", math.ceil(data.BoostLeft))
			if data.BoostLeft == 0 then
				Remotes.get().Notify:FireClient(player, "Your 2x Coins boost has ended.", "info")
			end
		end
	end
end

-- Pocket Beacon ------------------------------------------------------------------------

local function onBeamHome(player: Player)
	if not Passes.has(player, "PocketBeacon") then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return
	end
	local now = os.clock()
	if now - (lastBeam[player] or -math.huge) < Config.PassPerks.BeamCooldown then
		return
	end
	-- The wait only starts when ore was really sent.
	if RefineryService.beamHome(player) then
		lastBeam[player] = now
		player:SetAttribute("BeamReadyAt", Workspace:GetServerTimeNow() + Config.PassPerks.BeamCooldown)
	end
end

function PassService.init()
	Remotes.get().BuyPass.OnServerEvent:Connect(onBuy)
	Remotes.get().BeamHome.OnServerEvent:Connect(onBeamHome)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, bought)
		if not bought then
			return
		end
		for _, pass in Config.GamePasses do
			if pass.Id ~= 0 and pass.Id == passId then
				setPass(player, pass.Key, true)
				Remotes.get().Notify:FireClient(player, `{pass.DisplayName} is yours. Thank you!`, "good", "Buy")
			end
		end
	end)
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, bought)
		local player = Players:GetPlayerByUserId(userId)
		local hasSkin = productId == Config.StarterBundle.Id or skinProduct(productId) ~= nil
		if player and not bought and hasSkin then
			CosmeticService.setBuying(player, false)
		end
	end)
	MarketplaceService.ProcessReceipt = processReceipt

	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	DataService.onSync(function(player, data)
		player:SetAttribute("RefineryIncome", RefineryService.coinsPerSecond(player, data))
		player:SetAttribute("BoostLeft", math.ceil(data.BoostLeft))
		player:SetAttribute("StarterOffer", bundleOpen(data))
	end)
	DataService.onLoaded(function(player)
		DataService.sync(player) -- in case they loaded before this service started
		dressVip(player) -- their plot is known by now
	end)
	task.spawn(function()
		while true do
			runBoosts(task.wait(1))
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastPrompt[player] = nil
		lastBeam[player] = nil
		local index = player:GetAttribute("PlotIndex")
		if typeof(index) == "number" then
			PlotSigns.setGold(index, nil)
		end
	end)
end

return PassService

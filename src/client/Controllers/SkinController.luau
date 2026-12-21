--!strict
--[[
	SkinController: puts the ornaments on skinned pickaxes, on this device only.

	The server recolors each skinned pickaxe and tags it SkinnedPickaxe. The ornaments
	are many small parts, so only this player's own pickaxe and the nearest others get
	them. How far and how many is in Config.Cosmetics.Ornaments, and goes down with
	NatureController.quality() on slow devices and with low graphics.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local SkinFinish = require(ReplicatedStorage.Shared.SkinFinish)
local NatureController = require(script.Parent.NatureController)

local SkinController = {}

local CHECK_EVERY = 0.5 -- seconds
local STAY = 1.2 -- ornaments go away this much farther out than they appear, so they don't flicker

local AT_ONCE = 2 -- pickaxes decorated per check, so walking up to the stall doesn't make a hitch

type Near = { model: Model, distance: number }

local TAG = "SkinnedPickaxe"
local decorated: { [Model]: boolean } = {}

-- True once every part the server made has arrived.
local function isWhole(model: Model): boolean
	local pieces = 0
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			pieces += 1
		end
	end
	return pieces == model:GetAttribute("Pieces")
end

local function strip(model: Model)
	decorated[model] = nil
	SkinFinish.strip(model)
end

local function decorate(model: Model): boolean
	local id = model:GetAttribute("SkinId")
	local skin = if typeof(id) == "string" then Cosmetics.skin(id) else nil
	if skin and isWhole(model) and SkinFinish.decorate(model, skin) then
		decorated[model] = true
		return true
	end
	return false
end

local function update()
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local eye = camera.CFrame.Position
	local quality = NatureController.quality()
	local rules = Config.Cosmetics.Ornaments
	local mine = Players.LocalPlayer.Character

	local near: { Near } = {}
	for _, model in CollectionService:GetTagged(TAG) do
		local handle = if model:IsA("Model") and model:IsDescendantOf(Workspace) then model.PrimaryPart else nil
		if handle and model:IsA("Model") then
			local own = mine ~= nil and model.Parent == mine
			local distance = if own then 0 else (handle.Position - eye).Magnitude
			local reach = rules.Distance * quality * (if decorated[model] then STAY else 1)
			if own or distance <= reach then
				table.insert(near, { model = model, distance = distance })
			end
		end
	end
	table.sort(near, function(a: Near, b: Near)
		return a.distance < b.distance
	end)

	local most = math.ceil(rules.Others * quality) + 1 -- and your own
	local wanted: { [Model]: boolean } = {}
	for i = 1, math.min(most, #near) do
		wanted[near[i].model] = true
	end
	for model in table.clone(decorated) do
		if not wanted[model] then
			strip(model)
		end
	end
	local done = 0
	for i = 1, math.min(most, #near) do
		if not decorated[near[i].model] and decorate(near[i].model) then
			done += 1
			if done == AT_ONCE then
				break
			end
		end
	end
end

function SkinController.init()
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(model)
		if model:IsA("Model") then
			decorated[model] = nil
		end
	end)
	task.spawn(function()
		while true do
			update()
			task.wait(CHECK_EVERY)
		end
	end)
end

return SkinController

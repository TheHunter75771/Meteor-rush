--!strict
--[[
	FriendService: counts how many of a player's Roblox friends are on this server.

	RefineryService pays a small bonus for them (see Shared/Friends). Only the
	server asks Roblox who is friends, so a client can't claim friends it doesn't have.
	Players who become friends while playing are noticed within a minute.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Friends = require(ReplicatedStorage.Shared.Friends)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local FriendService = {}

-- Friends found so far, stored both ways round. A pair is not asked about again.
local friendsOf: { [Player]: { [Player]: boolean } } = {}

local function update(player: Player)
	local count = if RunService:IsStudio() then Config.FriendBoost.StudioCount else 0
	for _ in friendsOf[player] or {} do
		count += 1
	end
	local before = Friends.percent(player)
	player:SetAttribute(Friends.Attribute, count)
	local now = Friends.percent(player)
	if now > before then
		Remotes.get().Notify:FireClient(player, `Playing with friends: +{now}% Coins!`, "good")
	end
end

-- Asks Roblox about one pair. This can take a moment, and either may leave meanwhile.
local function check(a: Player, b: Player)
	if friendsOf[a] == nil or friendsOf[a][b] then
		return
	end
	local ok, areFriends = pcall(function()
		return a:IsFriendsWithAsync(b.UserId)
	end)
	local ofA, ofB = friendsOf[a], friendsOf[b]
	if not ok or not areFriends or ofA == nil or ofB == nil or ofA[b] then
		return -- a failed question is asked again on the next round
	end
	ofA[b] = true
	ofB[a] = true
	update(a)
	update(b)
end

local function onPlayerAdded(player: Player)
	if friendsOf[player] then
		return
	end
	friendsOf[player] = {}
	update(player)
	for other in friendsOf do
		if other ~= player then
			task.spawn(check, player, other)
		end
	end
end

local function onPlayerRemoving(player: Player)
	friendsOf[player] = nil
	for other, list in friendsOf do
		if list[player] then
			list[player] = nil
			update(other)
		end
	end
end

function FriendService.init()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	task.spawn(function()
		while true do
			task.wait(Config.FriendBoost.CheckEvery)
			local list = Players:GetPlayers()
			for i, player in list do
				for j = i + 1, #list do
					check(player, list[j])
				end
			end
		end
	end)
end

return FriendService

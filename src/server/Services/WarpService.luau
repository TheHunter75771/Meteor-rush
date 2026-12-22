--!strict
--[[
	WarpService: the Teleport game pass.

	Teleport (RemoteEvent): the client only names a place from Config.TeleportPlaces.
	The server checks the pass, the wait between uses and that the player is alive, on
	Earth and not in a launch. Then it moves them. The ore stays in their backpack: sending
	that home from anywhere is what the Pocket Beacon is for.

	The player attribute TeleportReadyAt (server time) tells the client when it works again.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Film = require(ReplicatedStorage.Shared.Film)
local Passes = require(ReplicatedStorage.Shared.Passes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local VillageLayout = require(ReplicatedStorage.Shared.VillageLayout)
local PlotService = require(script.Parent.PlotService)
local WorldParts = require(script.Parent.Parent.World.WorldParts)

local WarpService = {}

local STREAM_TIME = 2 -- most seconds to wait for the ground there to load on the player's device
local STAND = 3.2 -- studs from the ground to the middle of a character

local random = Random.new()
local readyAt: { [Player]: number } = {}

-- Each gives a place to stand, or nil if this world doesn't have it.
local SPOTS: { [string]: (player: Player) -> CFrame? } = {
	Refinery = function(player)
		local plot = PlotService.getPlot(player)
		local spawn = plot and plot:FindFirstChild("Spawn")
		return if spawn and spawn:IsA("BasePart") then spawn.CFrame else nil
	end,
	-- Where one of three streets meets the square, looking at the monument.
	Village = function()
		local angle = math.rad(60 + 120 * random:NextInteger(0, 2))
		local spot = WorldParts.polar(angle, 42)
			+ Vector3.new(0, WorldParts.GROUND_TOP + VillageLayout.SquareTop + STAND, 0)
		local place = CFrame.lookAt(spot, Vector3.new(0, spot.Y, 0))
		return place * CFrame.new(random:NextNumber(-4, 4), 0, 0)
	end,
	-- In front of the launch pad, where the lander brings people back too.
	LaunchSite = function()
		local map = Workspace:FindFirstChild("Map")
		local site = map and map:FindFirstChild("LaunchSite")
		local pad = site and site:GetAttribute("PadAt")
		return if typeof(pad) == "CFrame" then pad * CFrame.new(random:NextNumber(-6, 6), STAND, -33) else nil
	end,
}

-- The character and its root, if the player can be moved now.
local function movable(player: Player): (Model?, BasePart?)
	local world = player:GetAttribute("World")
	if (world ~= nil and world ~= "Earth") or player:GetAttribute("InLaunch") == true or Film.isOn() then
		return nil, nil
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if character and humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return character, root
	end
	return nil, nil
end

local function onTeleport(player: Player, key: unknown)
	if typeof(key) ~= "string" or not Passes.has(player, "Teleport") then
		return
	end
	local findSpot = SPOTS[key]
	local now = os.clock()
	if findSpot == nil or now < (readyAt[player] or 0) or movable(player) == nil then
		return
	end
	local place = findSpot(player)
	if place == nil then
		return
	end
	-- The wait starts now, so nobody can ask twice while the ground loads.
	local cooldown = Config.PassPerks.TeleportCooldown
	readyAt[player] = now + cooldown
	player:SetAttribute("TeleportReadyAt", Workspace:GetServerTimeNow() + cooldown)
	pcall(function()
		player:RequestStreamAroundAsync(place.Position, STREAM_TIME)
	end)
	if player.Parent ~= Players then
		readyAt[player] = nil
		return
	end
	-- They may have died or boarded the rocket in the meantime.
	local character, root = movable(player)
	if character == nil or root == nil then
		readyAt[player] = nil
		player:SetAttribute("TeleportReadyAt", nil)
		return
	end
	root.AssemblyLinearVelocity = Vector3.zero
	character:PivotTo(place)
end

function WarpService.init()
	for _, place in Config.TeleportPlaces do
		assert(SPOTS[place.Key], `WarpService doesn't know where "{place.Key}" is`)
	end
	Remotes.get().Teleport.OnServerEvent:Connect(onTeleport)
	Players.PlayerRemoving:Connect(function(player)
		readyAt[player] = nil
	end)
end

return WarpService

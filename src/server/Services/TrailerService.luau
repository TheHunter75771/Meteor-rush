--!strict
--[[
	TrailerService: sets the stage for the trailer mode (Studio only).

	TrailerController on the device moves the camera and asks for each step through
	one RemoteFunction, which only exists in Studio:
	  "Start"       everything that changes by itself holds still (Shared.Film)
	  "Set", i      gets shot i of Config.Trailer.Shots ready and says where it is
	  "Roll", i     the action starts: meteors fall, lightning strikes
	  "Hit"         one swing at the meteor of this shot
	  "Break"       the giant loses a layer
	  "Pick", n     the player holds the n-th pickaxe
	  "Stop"        puts everything back

	Nothing here may touch the save. What the player seems to own is only drawn
	(RefineryBuilder) or an attribute, and DataService.sync writes the real values
	back at the end.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local DayCycle = require(ReplicatedStorage.Shared.DayCycle)
local Film = require(ReplicatedStorage.Shared.Film)
local Pickaxes = require(ReplicatedStorage.Shared.Pickaxes)
local PlotSpots = require(ReplicatedStorage.Shared.PlotSpots)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Rocket = require(ReplicatedStorage.Shared.Rocket)
local Stars = require(ReplicatedStorage.Shared.Stars)
local Upgrades = require(ReplicatedStorage.Shared.Upgrades)
local DataService = require(script.Parent.DataService)
local MapService = require(script.Parent.MapService)
local MeteorService = require(script.Parent.MeteorService)
local PickaxeService = require(script.Parent.PickaxeService)
local PlotService = require(script.Parent.PlotService)
local TycoonService = require(script.Parent.TycoonService)
local WorldEventService = require(script.Parent.WorldEventService)
local RefineryBuilder = require(script.Parent.Parent.World.RefineryBuilder)
local RefineryLayout = require(ReplicatedStorage.Shared.RefineryLayout)

local TrailerService = {}

local tuning = Config.Trailer
local FLAT = Vector3.new(1, 0, 1)
local RIM = Config.Giant.CraterWidth / 2
local LAND_TIME = Config.Meteor.FlareTime + Config.Meteor.FallTime
local HERO_HEALTH = Config.Meteor.MaxHealth
local MINE_HITS = 8 -- swings the meteor of the mining shot takes
local GIANT_HEALTH = 100000 -- it only breaks when the shot says so
-- Yellow, blue and green, red and black, orange and grey: the stand-ins' clothes.
local OUTFITS = {
	{ Skin = Color3.fromRGB(245, 205, 48), Top = Color3.fromRGB(13, 105, 172), Legs = Color3.fromRGB(75, 151, 75) },
	{ Skin = Color3.fromRGB(204, 142, 105), Top = Color3.fromRGB(196, 40, 28), Legs = Color3.fromRGB(40, 40, 48) },
	{ Skin = Color3.fromRGB(234, 184, 146), Top = Color3.fromRGB(218, 133, 65), Legs = Color3.fromRGB(99, 95, 98) },
}

type Meteor = MeteorService.Meteor

local filming: Player? = nil
local spot = Vector3.zero -- the middle of a big clearing in the wilds
local out = Vector3.zAxis -- from there, away from the village
local side = Vector3.xAxis
local hero: Meteor? = nil
local giant: Meteor? = nil
local lights = false
local miners: { Model } = {}
local miningFrom: { CFrame } = {}
local droneCount = 0
local take = 0 -- goes up with every shot, so what the last one started knows it is over
local random = Random.new()

local function ground(point: Vector3): Vector3
	return (MapService.groundAt(point.X, point.Z))
end

-- Puts a character on its feet at a point on the ground, and holds it there.
local function stand(character: Model?, feet: Vector3, toward: Vector3)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root == nil or not root:IsA("BasePart") or humanoid == nil then
		return
	end
	local at = feet + Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)
	root.Anchored = true
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = CFrame.lookAt(at, Vector3.new(toward.X, at.Y, toward.Z))
end

local function setWeather(name: string)
	local kind = Config.Weather.Kinds[name]
	local rain = kind.Rain
	Workspace:SetAttribute("CloudAmount", kind.Clouds)
	Workspace:SetAttribute("RainAmount", rain)
	Workspace:SetAttribute("SnowAmount", 0) -- it may have been snowing when the filming began
	Workspace:SetAttribute("SnowCover", 0)
	Workspace:SetAttribute("FogAmount", kind.Fog)
	Workspace:SetAttribute("GroundWet", rain)
	Workspace:SetAttribute("WindSpeed", kind.Wind)
	Workspace:SetAttribute("Weather", if rain > 0 then "Rain" else "Clear")
	Workspace:SetAttribute("Storm", kind.Lightning == true)
end

-- The bright star closest to this direction, so a meteor falls through the picture.
local function starToward(direction: Vector3): number
	local best, most = 1, -math.huge
	for i = 1, Stars.count() do
		local match = Stars.direction(i):Dot(direction.Unit)
		if match > most then
			best, most = i, match
		end
	end
	return best
end

local function drop(kind: MeteorService.MeteorKind, point: Vector3, star: number, health: number): Meteor?
	return MeteorService.spawn(kind, nil, nil, nil, nil, { Ground = ground(point), Star = star, Health = health })
end

-- Meteors that fall all over the view, on open ground.
local function rainMeteors(count: number)
	local mine = take
	for i = 1, count do
		if take ~= mine then
			return
		end
		for _ = 1, 30 do
			local turn = math.rad(random:NextNumber(-34, 34))
			local direction = out * math.cos(turn) + side * math.sin(turn)
			local point = spot + direction * random:NextNumber(70, 330)
			local flat = (point * FLAT).Magnitude
			if flat < Config.Map.ArenaRadius - 20 and not MapService.isBlocked(point, 14) then
				local star = starToward(direction + Vector3.new(0, random:NextNumber(0.5, 1.1), 0))
				local kind: MeteorService.MeteorKind = if i % 5 == 0 then "Golden" else "Shower"
				if drop(kind, point, star, random:NextInteger(60, Config.Meteor.MaxHealth)) then
					break
				end
			end
		end
		task.wait(0.35)
	end
end

local function waitForLanding(meteor: Meteor?)
	local started = os.clock()
	while meteor and not meteor.Landed and MeteorService.isAlive(meteor) and os.clock() - started < LAND_TIME + 2 do
		task.wait(0.1)
	end
end

-- A spot beside a landed meteor, close enough to hit it. `from` points from the
-- meteor to the player.
local function beside(meteor: Meteor, from: Vector3): Vector3
	local center = meteor.Part.Position
	local feet = ground(center + from * meteor.Radius)
	for _ = 1, 3 do
		-- How far out the rock reaches at the height of the player's chest.
		local up = math.min(math.abs(center.Y - (feet.Y + 3)), meteor.Radius)
		feet = ground(center + from * (math.sqrt(meteor.Radius ^ 2 - up ^ 2) + 2.6))
	end
	return feet
end

local function dropGiant()
	giant = MeteorService.spawn("Giant", nil, { Ground = ground(spot), Health = GIANT_HEALTH })
end

-- Three more miners in plain clothes, each with their own pickaxe.
local function addMiners()
	if #miners > 0 then
		return
	end
	local picks = { "Magma", "Frost", "Void" }
	for i = 1, math.min(tuning.Miners, #OUTFITS) do
		local outfit = OUTFITS[i]
		local ok, result = pcall(function(): Model
			local look = Instance.new("HumanoidDescription")
			look.HeadColor = outfit.Skin
			look.LeftArmColor, look.RightArmColor = outfit.Skin, outfit.Skin
			look.TorsoColor = outfit.Top
			look.LeftLegColor, look.RightLegColor = outfit.Legs, outfit.Legs
			local character = Players:CreateHumanoidModelFromDescriptionAsync(look, Enum.HumanoidRigType.R15)
			character.Name = "TrailerMiner" -- TrailerController finds them by this
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			end
			local pickaxe = Pickaxes.get(picks[i])
			if pickaxe then
				PickaxeService.giveTo(character, pickaxe)
			end
			return character
		end)
		if ok then
			local character = result :: Model
			stand(character, ground(spot + side * 60 * i), spot)
			character.Parent = Workspace
			table.insert(miners, character)
		else
			warn(`[Meteor Rush] Trailer: a stand-in miner could not be made: {result}`)
		end
	end
end

local function removeMiners()
	for _, miner in miners do
		miner:Destroy()
	end
	table.clear(miners)
end

-- Around the giant, on the camera's side of it.
local function placeMiners(player: Player, distance: number?)
	local rock = giant
	table.clear(miningFrom)
	for i, turn in { -12, 22, -48, 52 } do
		local angle = math.rad(turn)
		local from = -out * math.cos(angle) + side * math.sin(angle)
		local feet = if distance or rock == nil then ground(spot + from * (distance or RIM)) else beside(rock, from)
		stand(if i == 1 then player.Character else miners[i - 1], feet, spot)
	end
end

-- What the refinery looks like with everything built.
local function showFullRefinery(player: Player)
	local plot = PlotService.getPlot(player)
	if plot == nil then
		return
	end
	local levels: Upgrades.Levels = {}
	for id in Config.Upgrades do
		levels[id] = Upgrades.maxLevel(id)
	end
	local owned: { [string]: boolean } = {}
	for _, piece in Config.Building.Pieces do
		owned[piece.Id] = true
	end
	RefineryBuilder.refresh(plot, { Levels = levels, Owned = owned, Rebirths = 0 }, nil)
	local most = Upgrades.value(levels, "RefineryStorage")
	plot:SetAttribute("Queue", math.floor(most * 0.8))
	plot:SetAttribute("MaxQueue", most)
	plot:SetAttribute("Rate", Upgrades.value(levels, "RefinerySpeed"))
	plot:SetAttribute("BeltSpeed", Config.Refinery.BeltSpeed)
	RefineryBuilder.setWorking(plot, true, false)
end

local function plotBase(player: Player): CFrame
	local plot = PlotService.getPlot(player)
	local floor = plot and plot:FindFirstChild("Floor")
	assert(floor and floor:IsA("BasePart"), "the player has no plot")
	return RefineryLayout.base(floor)
end

local function topUpMeteors(player: Player)
	local index = player:GetAttribute("PlotIndex")
	if typeof(index) == "number" then
		for _ = #MeteorService.forDrones() + 1, 5 do
			MeteorService.spawn("Normal", PlotSpots.workEnd(index))
		end
	end
end

-- Gets one shot ready. Returns the point the camera works from.
local SETS: { [string]: (player: Player) -> CFrame } = {}

-- The clearing, looking away from the village.
local function clearing(): CFrame
	local at = ground(spot)
	return CFrame.lookAt(at, at + out)
end

function SETS.Shower(player)
	stand(player.Character, ground(spot - out * 14 - side * 5), spot + out * 14)
	Workspace:SetAttribute("ShowerPhase", "Active") -- the purple sky
	return clearing()
end

function SETS.Sky(player)
	stand(player.Character, ground(spot - out * 36), spot)
	Workspace:SetAttribute("ShowerPhase", "Active")
	return clearing()
end

function SETS.Mine(player)
	Workspace:SetAttribute("ShowerPhase", "Active")
	stand(player.Character, ground(spot - out * 14), spot)
	hero = nil
	local started = os.clock()
	while hero == nil and os.clock() - started < 10 do -- the crater of the shot before may still be filling in
		hero = drop("Shower", spot, starToward(out + Vector3.yAxis), 80)
		task.wait(0.25)
	end
	waitForLanding(hero)
	if hero then
		stand(player.Character, beside(hero, -out), hero.Part.Position)
	end
	return clearing()
end

function SETS.Pickaxes(player)
	stand(player.Character, ground(spot), spot - out * 10)
	player:SetAttribute("WornSkin", "")
	-- Once through all of them in the dark, so their models are loaded.
	for _, pickaxe in Pickaxes.sorted() do
		player:SetAttribute("EquippedPickaxe", pickaxe.Id)
		task.wait(0.25)
	end
	return clearing()
end

function SETS.Crusher(player)
	local base = plotBase(player)
	stand(player.Character, (base * CFrame.new(0, 0, 76)).Position, base.Position)
	showFullRefinery(player)
	return base
end
SETS.Line = SETS.Crusher

function SETS.Drones(player)
	Config.Drones.StudioCount = Config.Drones.MaxCount
	topUpMeteors(player)
	return SETS.Crusher(player)
end
SETS.Flight = SETS.Drones
SETS.Drill = SETS.Drones

function SETS.Storm(player)
	stand(player.Character, Vector3.new(16, 2, 94), Vector3.new(40, 2, 146)) -- in the village, behind the camera
	return CFrame.new()
end

function SETS.Lights(player)
	WorldEventService.filmLights(true)
	lights = true
	stand(player.Character, Vector3.new(0, 1.6, 29.3), Vector3.new(-1, 0, 0))
	return CFrame.new()
end

function SETS.Rocket(player)
	local owned: Rocket.Owned = {}
	for _, piece in Config.Rocket.Pieces do
		owned[piece.Id] = true
	end
	player:SetAttribute("RocketOwned", Rocket.pack(owned))
	stand(player.Character, ground(Vector3.new(538, 0, -191)), Vector3.new(589, 0, -158))
	return CFrame.new()
end

function SETS.GiantFall(player)
	Workspace:SetAttribute("ShowerPhase", "Active")
	addMiners()
	placeMiners(player, RIM + 3)
	return clearing()
end

function SETS.Giant(player)
	Workspace:SetAttribute("ShowerPhase", "Active")
	addMiners()
	if giant == nil or not MeteorService.isAlive(giant) then
		dropGiant()
	end
	waitForLanding(giant)
	task.wait(0.5)
	placeMiners(player)
	return clearing()
end

-- Meteors from the shot before stay for these.
local KEEP: { [string]: boolean } = { Line = true, Drones = true, Flight = true, Drill = true, Giant = true }

local ROLLS: { [string]: (player: Player) -> () } = {
	Shower = function()
		drop("Shower", spot + out * 14, starToward(out + Vector3.new(0, 0.75, 0)), HERO_HEALTH)
		rainMeteors(16)
	end,
	Sky = function()
		rainMeteors(16)
	end,
	Storm = function()
		local mine = take
		for i = 1, 4 do
			task.wait(if i == 1 then 1.2 else 2.2)
			if take ~= mine then
				return
			end
			-- Direction, distance and shape of the bolt (StormController). The camera looks at 65 degrees.
			Workspace:SetAttribute(
				"Lightning",
				Vector3.new(random:NextNumber(52, 78), random:NextNumber(900, 1500), random:NextInteger(1, 100000))
			)
		end
	end,
	GiantFall = dropGiant,
}

-- Returns false once there is nothing left to hit.
local function hit(player: Player): boolean
	local rock = if giant and MeteorService.isAlive(giant) then giant else hero
	if rock == nil or not MeteorService.isAlive(rock) or not rock.Landed then
		return false
	end
	local damage = if rock.Kind == "Giant" then 1 else math.ceil(rock.MaxHealth / MINE_HITS)
	local dealt, broken = MeteorService.damage(rock, damage, player)
	local held = player:GetAttribute("EquippedPickaxe")
	local pickaxe = if typeof(held) == "string" then Pickaxes.get(held) else nil
	local ore = math.max(1, math.round(dealt * rock.OreMultiplier * (if pickaxe then pickaxe.OreYield else 1)))
	Remotes.get().MeteorHit:FireAllClients(rock.Id, player.UserId, ore, broken, rock.Part.Position)
	return not broken
end

local function breakLayer(player: Player)
	local rock = giant
	if rock and MeteorService.isAlive(rock) and rock.Landed then
		Remotes.get().MeteorHit:FireAllClients(rock.Id, player.UserId, 0, true, rock.Part.Position)
		MeteorService.shrinkGiant(rock, ground(spot), Config.Giant.Layers[2].Size, 1 / (#Config.Giant.Layers - 1))
	end
end

local function start(player: Player): boolean
	if filming or DataService.getData(player) == nil or player.Character == nil then
		return false
	end
	filming = player
	droneCount = Config.Drones.StudioCount
	Workspace:SetAttribute(Film.ATTRIBUTE, true)
	task.wait(1.5) -- showers and events that were going on wind down
	Workspace:SetAttribute("ShowerPhase", "Idle")
	Workspace:SetAttribute("GiantPhase", "Idle")
	Workspace:SetAttribute("FloodLevel", Config.Weather.Flood.Lowest)
	MeteorService.clear()
	setWeather("Clear")
	-- The clearing a giant would get is flat and open, so all of the mining is there.
	local found: Vector3? = nil
	for _ = 1, 10 do
		found = MeteorService.reserveGiantSpot()
		MeteorService.releaseGiantSpot()
		if found then
			break
		end
		task.wait(1) -- old craters are still filling in
	end
	if found == nil then
		warn("[Meteor Rush] Trailer: no free clearing right now. Try again in a moment.")
		return false
	end
	spot = found
	out = (found * FLAT).Unit
	side = out:Cross(Vector3.yAxis)
	return true
end

local function stop()
	local player = filming
	if player == nil then
		return
	end
	filming = nil
	take += 1
	hero, giant = nil, nil
	if lights then
		lights = false
		WorldEventService.filmLights(false)
	end
	removeMiners()
	MeteorService.clear()
	Workspace:SetAttribute("ShowerPhase", "Idle")
	Config.Drones.StudioCount = droneCount
	DayCycle.hold(nil)
	setWeather("Clear")
	Workspace:SetAttribute(Film.ATTRIBUTE, nil)
	for _, other in Players:GetPlayers() do
		DataService.sync(other)
	end
	if player.Parent ~= Players then
		return
	end
	TycoonService.refresh(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local plot = PlotService.getPlot(player)
	local home = plot and plot:FindFirstChild("Spawn")
	if root and root:IsA("BasePart") then
		if home and home:IsA("BasePart") then
			root.CFrame = home.CFrame + Vector3.new(0, 4, 0)
		end
		root.Anchored = false
	end
end

local function set(player: Player, shot: Config.TrailerShot): CFrame
	take += 1
	if not KEEP[shot.Id] then
		MeteorService.clear()
		hero, giant = nil, nil
	end
	if lights and shot.Id ~= "Lights" then
		lights = false
		WorldEventService.filmLights(false)
	end
	if #miners > 0 and shot.Id ~= "GiantFall" and shot.Id ~= "Giant" then
		removeMiners()
	end
	Workspace:SetAttribute("ShowerPhase", "Idle")
	DayCycle.hold(shot.Hour)
	setWeather(if shot.Storm then "Storm" else "Clear")
	local from = SETS[shot.Id](player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		pcall(function()
			player:RequestStreamAroundAsync(root.Position, 5)
		end)
	end
	return from
end

local function onCue(player: Player, action: unknown, number: unknown): any
	if action == "Start" then
		local ok, result = pcall(start, player)
		if not (ok and result) and filming == player then
			stop()
		end
		if not ok then
			warn(`[Meteor Rush] Trailer: {result}`)
		end
		return ok and result
	end
	if filming ~= player then
		return nil
	end
	if action == "Stop" then
		stop()
	elseif action == "Hit" then
		return hit(player)
	elseif action == "Break" then
		breakLayer(player)
	elseif typeof(number) == "number" then
		local shot = tuning.Shots[number]
		if action == "Pick" then
			local pickaxe = Pickaxes.sorted()[number]
			if pickaxe then
				player:SetAttribute("EquippedPickaxe", pickaxe.Id)
			end
		elseif action == "Set" and shot then
			return set(player, shot)
		elseif action == "Roll" and shot and ROLLS[shot.Id] then
			task.spawn(ROLLS[shot.Id], player)
		end
	end
	return nil
end

function TrailerService.init()
	if not (RunService:IsStudio() and tuning.Enabled and Config.Map.World == "Earth") then
		return
	end
	local cue = Instance.new("RemoteFunction")
	cue.Name = "TrailerCue"
	cue.OnServerInvoke = onCue
	cue.Parent = ReplicatedStorage
	Players.PlayerRemoving:Connect(function(player)
		if player == filming then
			stop()
		end
	end)
end

return TrailerService

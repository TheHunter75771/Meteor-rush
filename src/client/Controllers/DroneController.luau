--!strict
--[[
	DroneController: draws every player's mining drones on this device.

	The server only says which trip each drone is on (see DroneService). Where the
	drone is right now, its beam and its cargo are all worked out here. DroneModel
	puts the drone itself together.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local DroneShape = require(ReplicatedStorage.Shared.DroneShape)
local Drones = require(ReplicatedStorage.Shared.Drones)

local DroneModel = require(script.Parent.Parent.DroneModel)
local NatureController = require(script.Parent.NatureController)

local DroneController = {}

local SPARK = Color3.fromRGB(255, 150, 60)
local DUST = Color3.fromRGB(150, 132, 118)
local COIN = Color3.fromRGB(255, 214, 90)

local ORE = Color3.fromRGB(150, 90, 215)
local STAR_ORE = Color3.fromRGB(255, 205, 80)
local ORE_COUNT = 7 -- pieces that fall into the hopper
local ORE_GRAVITY = 40

local REST_SPEED = 0.12 -- how fast the rotors turn on the landing pad, as a share of that
local FOLLOW_SPEED = 12 -- how quickly it slides over when its trip changes in mid-air
local TURN_SPEED = 5 -- how quickly a drone turns to face where it is going

type View = {
	Marker: Instance,
	Key: string, -- of the look it was built with (see DroneModel.key)
	Trip: Drones.Trip,
	Aim: Vector3,
	Phase0: number, -- so they don't all bob together
	Drone: DroneModel.Drone,
	Beam: Beam,
	Target: Attachment, -- the beam's far end
	Sparks: ParticleEmitter,
	Dust: ParticleEmitter,
	Coins: ParticleEmitter, -- a burst when it delivers
	Hum: Sound,
	Yaw: number,
	At: Vector3, -- where it was drawn last
	Shown: boolean,
	Drilling: boolean,
	Turned: number, -- how far its rotors have turned, in seconds at full speed
	Power: number, -- 0 while it rests on its pad, 1 in the air
	Changed: RBXScriptConnection?,
}

-- A piece of ore on its way down into the hopper.
type Falling = { Part: Part, From: Vector3, To: Vector3, StartsAt: number, Time: number, Turn: CFrame }

local falling: { Falling } = {}
local views: { [Instance]: View } = {}
local holder: Folder
local anchor: BasePart -- carries the far ends of the beams

local function numberOf(marker: Instance, name: string): number
	local value = marker:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function vectorOf(marker: Instance, name: string): Vector3
	local value = marker:GetAttribute(name)
	return if typeof(value) == "Vector3" then value else Vector3.zero
end

-- The drone lets go of its ore, which falls into the hopper below it.
local function dropOre(view: View, target: Vector3, isStar: boolean)
	local from = view.At + Vector3.new(0, DroneShape.Cargo.Y * Config.Drones.Size, 0)
	for i = 1, ORE_COUNT do
		local start = from + Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 1.6
		local stop = target + Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 3
		local piece = Instance.new("Part")
		piece.Name = "DroneOrePiece"
		piece.Anchored = true
		piece.CanCollide = false
		piece.CanQuery = false
		piece.CanTouch = false
		piece.CastShadow = false
		piece.Size = Vector3.new(1, 0.85, 0.95) * (0.7 + math.random() * 0.4)
		piece.Color = if isStar then STAR_ORE else ORE
		piece.Material = Enum.Material.Slate
		piece.CFrame = CFrame.new(start)
		piece.Parent = holder
		table.insert(falling, {
			Part = piece,
			From = start,
			To = stop,
			StartsAt = os.clock() + 0.4 + i * 0.09, -- once it hangs still
			Time = math.sqrt(2 * math.max(start.Y - stop.Y, 0.1) / ORE_GRAVITY),
			Turn = CFrame.Angles(math.random() * 6, math.random() * 6, 0),
		})
	end
end

local function stepOre(clock: number)
	for i = #falling, 1, -1 do
		local ore = falling[i]
		local t = math.max(clock - ore.StartsAt, 0) / ore.Time
		if t >= 1 then
			ore.Part:Destroy()
			table.remove(falling, i)
		else
			local flat = ore.From:Lerp(ore.To, t)
			local y = ore.From.Y + (ore.To.Y - ore.From.Y) * t * t
			ore.Part.CFrame = CFrame.new(flat.X, y, flat.Z) * ore.Turn * CFrame.Angles(t * 3, 0, t * 2)
		end
	end
end

local function readTrip(view: View)
	local marker = view.Marker
	local phase = marker:GetAttribute("Phase")
	local before = view.Trip.Phase
	if before ~= phase and view.Shown then
		if phase == "Drop" then
			dropOre(view, vectorOf(marker, "Aim"), marker:GetAttribute("StarHaul") == true)
		elseif before == "Drop" then
			view.Coins:Emit(16)
		end
	end
	local via = marker:GetAttribute("Via")
	view.Trip = {
		Phase = (if typeof(phase) == "string" then phase else "Dock") :: Drones.Phase,
		From = vectorOf(marker, "From"),
		To = vectorOf(marker, "To"),
		StartedAt = numberOf(marker, "StartedAt"),
		Duration = numberOf(marker, "Duration"),
		Via = if typeof(via) == "Vector3" then via else nil,
	}
	view.Aim = vectorOf(marker, "Aim")
	DroneModel.setCargo(view.Drone, Drones.isCarrying(view.Trip.Phase), marker:GetAttribute("StarHaul") == true)
end

local function lookOf(marker: Instance): DroneModel.Look
	local levels: Drones.Levels = {}
	for _, id in Drones.UpgradeIds do
		levels[id] = numberOf(marker, id)
	end
	local skin = marker:GetAttribute("Skin")
	return {
		IsMine = marker:GetAttribute("Owner") == Players.LocalPlayer.UserId,
		Skin = if typeof(skin) == "string" then skin else "",
		Levels = levels,
	}
end

local removeView: (marker: Instance) -> ()

-- `old` is the same drone from before its look changed, so the new one starts there.
local function addView(marker: Instance, old: View?)
	if views[marker] then
		return
	end
	local look = lookOf(marker)
	local drone = DroneModel.build(look)
	local root, light = drone.Root, drone.Glow
	local drill = Drones.levelOf(look.Levels, "Drill")

	local tip = Instance.new("Attachment")
	tip.Position = drone.Tip
	tip.Parent = root
	local target = Instance.new("Attachment")
	target.Parent = anchor
	local beam = Instance.new("Beam")
	beam.Attachment0 = tip
	beam.Attachment1 = target
	beam.Color = ColorSequence.new(Color3.new(1, 1, 1), light)
	beam.Width0 = 0.3 + drill * 0.06
	beam.Width1 = 0.9 + drill * 0.18
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.Transparency = NumberSequence.new(0.1, 0.35)
	beam.Enabled = false
	beam.Parent = root

	local sparks = Instance.new("ParticleEmitter")
	sparks.Color = ColorSequence.new(SPARK, light)
	sparks.LightEmission = 0.8
	sparks.Size = NumberSequence.new(0.5, 0)
	sparks.Lifetime = NumberRange.new(0.3, 0.7)
	sparks.Speed = NumberRange.new(6, 14)
	sparks.SpreadAngle = Vector2.new(70, 70)
	sparks.Acceleration = Vector3.new(0, -30, 0)
	sparks.Rate = 22 + drill * 5
	sparks.Enabled = false
	sparks.Parent = target
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(DUST)
	dust.Size = NumberSequence.new(0.6, 2.4)
	dust.Transparency = NumberSequence.new(0.55, 1)
	dust.Lifetime = NumberRange.new(0.8, 1.5)
	dust.Speed = NumberRange.new(1, 3)
	dust.SpreadAngle = Vector2.new(60, 60)
	dust.Rate = 5
	dust.Enabled = false
	dust.Parent = target
	local coins = Instance.new("ParticleEmitter")
	coins.Color = ColorSequence.new(COIN)
	coins.LightEmission = 0.7
	coins.Size = NumberSequence.new(0.7, 0.2)
	coins.Lifetime = NumberRange.new(0.6, 1.1)
	coins.Speed = NumberRange.new(5, 10)
	coins.SpreadAngle = Vector2.new(180, 180)
	coins.Acceleration = Vector3.new(0, -26, 0)
	coins.Enabled = false
	coins.Parent = root

	local hum = Instance.new("Sound")
	hum.Name = "DroneHum"
	hum.SoundId = Config.Sounds.RefineryHum
	hum.Looped = true
	hum.Volume = Config.Drones.HumVolume
	hum.RollOffMode = Enum.RollOffMode.InverseTapered
	hum.RollOffMinDistance = 6
	hum.RollOffMaxDistance = Config.Drones.HumDistance
	hum.Parent = root

	local view: View = {
		Marker = marker,
		Key = DroneModel.key(look),
		Trip = { Phase = "Dock", From = Vector3.zero, To = Vector3.zero, StartedAt = 0, Duration = 0 },
		Aim = Vector3.zero,
		Phase0 = if old then old.Phase0 else math.random() * 10,
		Drone = drone,
		Beam = beam,
		Target = target,
		Sparks = sparks,
		Dust = dust,
		Coins = coins,
		Hum = hum,
		Yaw = if old then old.Yaw else 0,
		At = Vector3.zero,
		Shown = false,
		Drilling = false,
		Turned = 0,
		Power = if old then old.Power else 0,
		Changed = nil,
	}
	views[marker] = view
	readTrip(view)
	-- Several values change together. Reading them all again each time is cheap.
	view.Changed = marker.AttributeChanged:Connect(function()
		if DroneModel.key(lookOf(marker)) ~= view.Key then
			removeView(marker)
			addView(marker, view)
		else
			readTrip(view)
		end
	end)
end

function removeView(marker: Instance)
	local view = views[marker]
	if view then
		views[marker] = nil
		if view.Changed then
			view.Changed:Disconnect()
		end
		view.Drone.Model:Destroy()
		view.Drone.Decor:Destroy() -- it may be out of the model
		view.Target:Destroy()
	end
end

local function setDrilling(view: View, on: boolean)
	if view.Drilling ~= on then
		view.Drilling = on
		view.Beam.Enabled = on
		view.Sparks.Enabled = on
		view.Dust.Enabled = on
	end
end

local function stepView(view: View, now: number, clock: number, dt: number, camera: Vector3)
	local trip = view.Trip
	local position = Drones.position(trip, now)
	if view.Shown and (position - view.At).Magnitude < 60 then
		position = view.At:Lerp(position, math.min(1, dt * FOLLOW_SPEED))
	end
	view.At = position
	local distance = (position - camera).Magnitude
	local shown = distance < Config.Drones.ViewDistance
	if shown ~= view.Shown then
		view.Shown = shown
		view.Drone.Model.Parent = if shown then holder else nil
	end
	if not shown then
		setDrilling(view, false)
		view.Hum.Playing = false
		return
	end

	-- Face the way it flies, the meteor while it drills, the hopper from the back door on,
	-- and away from the warehouse from just before it lands.
	local phase = trip.Phase
	local ahead = Drones.position(trip, now + 0.1) - Drones.position(trip, now)
	local arriving = (phase == "Back" or phase == "Home" or phase == "Return")
		and now > trip.StartedAt + trip.Duration * 0.7
	local aims = arriving or phase == "Drill" or phase == "Dock" or phase == "In" or phase == "Drop"
	local toward = if aims then view.Aim - position elseif phase == "Home" then ahead else trip.To - trip.From
	if Vector2.new(toward.X, toward.Z).Magnitude > 0.5 then
		local wanted = math.atan2(-toward.X, -toward.Z)
		local turn = (wanted - view.Yaw + math.pi) % (math.pi * 2) - math.pi
		view.Yaw += turn * math.min(1, dt * TURN_SPEED)
	end
	-- Lean into the flight, and bob a little while in the air.
	local power = if trip.Phase == "Dock" then 0 else 1
	view.Power += (power - view.Power) * math.min(1, dt * 2)
	view.Turned += dt * (REST_SPEED + (1 - REST_SPEED) * view.Power)
	local lean = -math.clamp(Vector2.new(ahead.X, ahead.Z).Magnitude / 0.1 / Config.Drones.Speed, 0, 1) * 0.35
	local bob = math.sin((clock + view.Phase0) * 2.2) * 0.25 * Drones.lift(trip, now)
	view.Drone.Root.CFrame = CFrame.new(position + Vector3.new(0, bob, 0))
		* CFrame.Angles(0, view.Yaw, 0)
		* CFrame.Angles(lean, 0, 0)

	-- On low graphics and slow devices the moving parts stop sooner.
	local quality = math.max(0.4, NatureController.quality())
	local dressed = distance < Config.Drones.DecorDistance * quality
	if dressed ~= (view.Drone.Decor.Parent ~= nil) then
		view.Drone.Decor.Parent = if dressed then view.Drone.Model else nil
	end
	local near = distance < Config.Drones.DetailDistance * quality
	if near then
		for i, rotor in view.Drone.Rotors do
			rotor.Weld.C0 = DroneModel.spin(rotor, i, view.Turned)
		end
	end
	-- Silent once its rotors have slowed down on the pad.
	local heard = view.Power > 0.05 and distance < Config.Drones.HumDistance and Config.Drones.HumVolume > 0
	if heard ~= view.Hum.Playing then
		view.Hum.Playing = heard
	end
	if heard then
		-- Higher while it flies, highest while it drills.
		view.Hum.PlaybackSpeed = if trip.Phase == "Drill" then 2.1 else 1.1 + view.Power * 0.6
	end
	local drilling = near and trip.Phase == "Drill"
	if drilling then
		-- The beam wanders over the rock.
		local wander = Vector3.new(math.sin(clock * 3.1 + view.Phase0), 0.6, math.cos(clock * 2.3 + view.Phase0))
		view.Target.WorldPosition = view.Aim + wander + (position - view.Aim).Unit * 2
	end
	setDrilling(view, drilling)
end

-- Where your own drones are right now and what they do, for the trailer mode.
function DroneController.mine(): { { At: Vector3, Aim: Vector3, Trip: Drones.Trip } }
	local list = {}
	for marker, view in views do
		if marker:GetAttribute("Owner") == Players.LocalPlayer.UserId then
			table.insert(list, { At = view.At, Aim = view.Aim, Trip = view.Trip })
		end
	end
	return list
end

function DroneController.init()
	holder = Instance.new("Folder")
	holder.Name = "DroneModels"
	holder.Parent = Workspace
	anchor = Instance.new("Part")
	anchor.Name = "DroneBeams"
	anchor.Anchored = true
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Parent = holder

	task.spawn(function()
		local folder = Workspace:WaitForChild(Drones.FOLDER)
		folder.ChildAdded:Connect(function(marker)
			addView(marker)
		end)
		folder.ChildRemoved:Connect(removeView)
		for _, marker in folder:GetChildren() do
			addView(marker)
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		stepOre(os.clock())
		if camera == nil or next(views) == nil then
			return
		end
		local now, clock, eye = Workspace:GetServerTimeNow(), os.clock(), camera.CFrame.Position
		for _, view in views do
			stepView(view, now, clock, dt, eye)
		end
	end)
end

return DroneController

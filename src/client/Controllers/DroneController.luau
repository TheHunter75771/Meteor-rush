--!strict
--[[
	DroneController: draws every player's mining drones on this device.

	The server only says which trip each drone is on (see DroneService). Where the
	drone is right now, its beam and its cargo are all worked out here. The drone is
	built from plain parts for now.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Drones = require(ReplicatedStorage.Shared.Drones)

local DroneController = {}

local BODY = Color3.fromRGB(236, 240, 246)
local DARK = Color3.fromRGB(52, 56, 66)
local MINE = Color3.fromRGB(80, 220, 255) -- your own drones
local OTHERS = Color3.fromRGB(255, 170, 70)
local ORE = Color3.fromRGB(255, 150, 60)

local ROTOR_SPEED = 26 -- radians per second
local FOLLOW_SPEED = 12 -- how quickly it slides over when its trip changes in mid-air
local TURN_SPEED = 5 -- how quickly a drone turns to face where it is going

type View = {
	Marker: Instance,
	Trip: Drones.Trip,
	Aim: Vector3,
	Phase0: number, -- so they don't all bob together
	Model: Model,
	Root: BasePart,
	Rotors: { Weld },
	Cargo: BasePart,
	Beam: Beam,
	Target: Attachment, -- the beam's far end
	Sparks: ParticleEmitter,
	Yaw: number,
	At: Vector3, -- where it was drawn last
	Shown: boolean,
	Drilling: boolean,
}

local views: { [Instance]: View } = {}
local holder: Folder
local anchor: BasePart -- carries the far ends of the beams

local function part(name: string, size: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.Shape = shape or Enum.PartType.Block
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function attach(root: BasePart, p: BasePart, offset: CFrame): Weld
	local weld = Instance.new("Weld")
	weld.Part0 = root
	weld.Part1 = p
	weld.C0 = offset
	weld.Parent = p
	p.Parent = root.Parent
	return weld
end

local function build(isMine: boolean): (Model, BasePart, { Weld }, BasePart)
	local light = if isMine then MINE else OTHERS
	local model = Instance.new("Model")
	model.Name = "MiningDrone"
	local root = part("Body", Vector3.new(2.6, 1.3, 3), BODY, Enum.Material.SmoothPlastic)
	root.Anchored = true
	root.CastShadow = true
	root.Parent = model
	model.PrimaryPart = root

	attach(root, part("Belly", Vector3.new(1.9, 0.6, 2.2), DARK, Enum.Material.Metal), CFrame.new(0, -0.85, 0))
	attach(root, part("Top", Vector3.new(1.5, 0.4, 1.8), light, Enum.Material.SmoothPlastic), CFrame.new(0, 0.8, 0.2))
	attach(
		root,
		part("Eye", Vector3.new(1, 1, 1), light, Enum.Material.Neon, Enum.PartType.Ball),
		CFrame.new(0, 0, -1.45)
	)
	-- A cylinder lies along X, so it is turned to point down.
	attach(
		root,
		part("Drill", Vector3.new(1.1, 0.6, 0.6), light, Enum.Material.Neon, Enum.PartType.Cylinder),
		CFrame.new(0, -1.5, -0.6) * CFrame.Angles(0, 0, math.rad(90))
	)

	local rotors: { Weld } = {}
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local corner = CFrame.new(x * 2.1, 0.35, z * 1.9)
			local arm = CFrame.lookAt(Vector3.zero, Vector3.new(x * 2.1, 0, z * 1.9))
			attach(
				root,
				part("Arm", Vector3.new(0.35, 0.3, 3), DARK, Enum.Material.Metal),
				arm * CFrame.new(0, 0.2, -1.5)
			)
			local spin =
				attach(root, part("Rotor", Vector3.new(2.2, 0.1, 0.3), DARK, Enum.Material.SmoothPlastic), corner)
			spin.C0 = corner * CFrame.new(0, 0.3, 0)
			table.insert(rotors, spin)
		end
	end

	local cargo = part("Cargo", Vector3.new(1.4, 1.2, 1.5), ORE, Enum.Material.Slate)
	cargo.Transparency = 1
	attach(root, cargo, CFrame.new(0, -1.7, 0.5) * CFrame.Angles(0.4, 0.7, 0.2))
	return model, root, rotors, cargo
end

local function numberOf(marker: Instance, name: string): number
	local value = marker:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function vectorOf(marker: Instance, name: string): Vector3
	local value = marker:GetAttribute(name)
	return if typeof(value) == "Vector3" then value else Vector3.zero
end

local function readTrip(view: View)
	local marker = view.Marker
	local phase = marker:GetAttribute("Phase")
	view.Trip = {
		Phase = (if typeof(phase) == "string" then phase else "Dock") :: Drones.Phase,
		From = vectorOf(marker, "From"),
		To = vectorOf(marker, "To"),
		StartedAt = numberOf(marker, "StartedAt"),
		Duration = numberOf(marker, "Duration"),
	}
	view.Aim = vectorOf(marker, "Aim")
	view.Cargo.Transparency = if phase == "Back" then 0 else 1
end

local function addView(marker: Instance)
	if views[marker] then
		return
	end
	local model, root, rotors, cargo = build(marker:GetAttribute("Owner") == Players.LocalPlayer.UserId)

	local tip = Instance.new("Attachment")
	tip.Position = Vector3.new(0, -2, -0.6)
	tip.Parent = root
	local target = Instance.new("Attachment")
	target.Parent = anchor
	local light = if marker:GetAttribute("Owner") == Players.LocalPlayer.UserId then MINE else OTHERS
	local beam = Instance.new("Beam")
	beam.Attachment0 = tip
	beam.Attachment1 = target
	beam.Color = ColorSequence.new(light)
	beam.Width0 = 0.35
	beam.Width1 = 0.8
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.Transparency = NumberSequence.new(0.2)
	beam.Enabled = false
	beam.Parent = root
	local sparks = Instance.new("ParticleEmitter")
	sparks.Color = ColorSequence.new(ORE, light)
	sparks.LightEmission = 0.8
	sparks.Size = NumberSequence.new(0.5, 0)
	sparks.Lifetime = NumberRange.new(0.3, 0.7)
	sparks.Speed = NumberRange.new(6, 14)
	sparks.SpreadAngle = Vector2.new(70, 70)
	sparks.Acceleration = Vector3.new(0, -30, 0)
	sparks.Rate = 22
	sparks.Enabled = false
	sparks.Parent = target

	local view: View = {
		Marker = marker,
		Trip = { Phase = "Dock", From = Vector3.zero, To = Vector3.zero, StartedAt = 0, Duration = 0 },
		Aim = Vector3.zero,
		Phase0 = math.random() * 10,
		Model = model,
		Root = root,
		Rotors = rotors,
		Cargo = cargo,
		Beam = beam,
		Target = target,
		Sparks = sparks,
		Yaw = 0,
		At = Vector3.zero,
		Shown = false,
		Drilling = false,
	}
	views[marker] = view
	readTrip(view)
	-- Several values change together. Reading them all again each time is cheap.
	marker.AttributeChanged:Connect(function()
		readTrip(view)
	end)
end

local function removeView(marker: Instance)
	local view = views[marker]
	if view then
		views[marker] = nil
		view.Model:Destroy()
		view.Target:Destroy()
	end
end

local function setDrilling(view: View, on: boolean)
	if view.Drilling ~= on then
		view.Drilling = on
		view.Beam.Enabled = on
		view.Sparks.Enabled = on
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
		view.Model.Parent = if shown then holder else nil
	end
	if not shown then
		setDrilling(view, false)
		return
	end

	-- Face the way it flies, or the meteor while it drills.
	local toward = if trip.Phase == "Drill" then view.Aim - position else trip.To - trip.From
	if Vector2.new(toward.X, toward.Z).Magnitude > 0.5 then
		local wanted = math.atan2(-toward.X, -toward.Z)
		local turn = (wanted - view.Yaw + math.pi) % (math.pi * 2) - math.pi
		view.Yaw += turn * math.min(1, dt * TURN_SPEED)
	end
	-- Lean into the flight, and bob a little all the time.
	local ahead = Drones.position(trip, now + 0.1) - Drones.position(trip, now)
	local lean = -math.clamp(Vector2.new(ahead.X, ahead.Z).Magnitude / 0.1 / Config.Drones.Speed, 0, 1) * 0.35
	local bob = math.sin((clock + view.Phase0) * 2.2) * 0.25
	view.Root.CFrame = CFrame.new(position + Vector3.new(0, bob, 0))
		* CFrame.Angles(0, view.Yaw, 0)
		* CFrame.Angles(lean, 0, 0)

	local near = distance < Config.Drones.DetailDistance
	if near then
		for i, rotor in view.Rotors do
			local way = if i % 2 == 0 then 1 else -1
			rotor.C0 = CFrame.new(rotor.C0.Position) * CFrame.Angles(0, clock * ROTOR_SPEED * way, 0)
		end
	end
	local drilling = near and trip.Phase == "Drill"
	if drilling then
		-- The beam wanders over the rock.
		local wander = Vector3.new(math.sin(clock * 3.1 + view.Phase0), 0.6, math.cos(clock * 2.3 + view.Phase0))
		view.Target.WorldPosition = view.Aim + wander + (position - view.Aim).Unit * 2
	end
	setDrilling(view, drilling)
end

function DroneController.init()
	holder = Instance.new("Folder")
	holder.Name = "DroneModels"
	holder.Parent = Workspace
	anchor = part("DroneBeams", Vector3.one, DARK, Enum.Material.SmoothPlastic)
	anchor.Anchored = true
	anchor.Transparency = 1
	anchor.Parent = holder

	task.spawn(function()
		local folder = Workspace:WaitForChild(Drones.FOLDER)
		folder.ChildAdded:Connect(addView)
		folder.ChildRemoved:Connect(removeView)
		for _, marker in folder:GetChildren() do
			addView(marker)
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		local camera = Workspace.CurrentCamera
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

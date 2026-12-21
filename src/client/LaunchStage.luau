--!strict
--[[
	LaunchStage: the launch as it looks at the launch site.

	Makes a finished rocket from the models in ReplicatedStorage.RocketSite, so
	it also works for players who are still building, then moves it and its fire,
	smoke and steam. Shared/Launch says where everything is at each moment.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Launch = require(ReplicatedStorage.Shared.Launch)
local Rocket = require(ReplicatedStorage.Shared.Rocket)

local LaunchStage = {}

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local PUFF = "rbxasset://textures/particles/explosion01_smoke_main.dds"
local SPARKS = "rbxasset://textures/particles/fire_sparks_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"

type Mover = { Parts: { BasePart }, Homes: { CFrame }, Frames: { CFrame } }
type Flame = { Part: Part, Mesh: SpecialMesh, Width: number, Length: number }

export type Stage = {
	Folder: Folder,
	Rocket: Mover,
	Arm: Mover?,
	Hinge: CFrame,
	Hoses: BasePart?,
	HosesAt: CFrame,
	HosesSize: Vector3,
	RocketAt: CFrame, -- the engines' foot before the launch
	PadAt: CFrame,
	Flames: { Flame },
	Fire: { ParticleEmitter }, -- on while the engines burn
	Ground: { ParticleEmitter }, -- smoke rolling away from the pad
	Steam: { ParticleEmitter },
	Clouds: ParticleEmitter,
	CloudPart: BasePart,
	Exhaust: BasePart,
	Glow: PointLight,
}

local function mover(models: { Instance }): Mover
	local made: Mover = { Parts = {}, Homes = {}, Frames = {} }
	for _, model in models do
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				table.insert(made.Parts, part)
				table.insert(made.Homes, part.CFrame)
				table.insert(made.Frames, part.CFrame)
			end
		end
	end
	return made
end

-- Moves everything as one piece: `by` is how the thing at `origin` moved.
local function move(what: Mover, origin: CFrame, by: CFrame)
	local change = origin * by * origin:Inverse()
	for i, home in what.Homes do
		what.Frames[i] = change * home
	end
	Workspace:BulkMoveTo(what.Parts, what.Frames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function hidden(parent: Instance, name: string, size: Vector3, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Parent = parent
	return part
end

type Look = {
	Texture: string,
	From: Color3,
	To: Color3,
	Small: number,
	Big: number,
	Clear: number, -- how see-through it is at its thickest
	Life: NumberRange,
	Speed: NumberRange,
	Spread: number,
	Rate: number,
	Side: Enum.NormalId,
	Glow: number?, -- 1 = shines by itself
	Drag: number?,
	Lift: number?,
}

local function emitter(parent: Instance, look: Look): ParticleEmitter
	local made = Instance.new("ParticleEmitter")
	made.Texture = look.Texture
	made.Color = ColorSequence.new(look.From, look.To)
	made.Size = NumberSequence.new(look.Small, look.Big)
	made.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.08, look.Clear),
		NumberSequenceKeypoint.new(0.5, look.Clear + (1 - look.Clear) * 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	made.Lifetime = look.Life
	made.Speed = look.Speed
	made.SpreadAngle = Vector2.new(look.Spread, look.Spread)
	made.Rate = look.Rate
	made.EmissionDirection = look.Side
	made.LightEmission = look.Glow or 0
	made.LightInfluence = 1 - (look.Glow or 0)
	made.Drag = look.Drag or 0
	made.Acceleration = Vector3.new(0, look.Lift or 0, 0)
	made.Rotation = NumberRange.new(0, 360)
	made.RotSpeed = NumberRange.new(-25, 25)
	made.Enabled = false
	made.Parent = parent
	return made
end

local function flame(parent: Instance, color: Color3, clear: number, width: number, length: number): Flame
	local part = hidden(parent, "Flame", Vector3.one, CFrame.identity)
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = clear
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.zero
	mesh.Parent = part
	return { Part = part, Mesh = mesh, Width = width, Length = length }
end

-- `shown` lists the groups this player still sees, which need no copy. `mine` are
-- the ones the player has built, so they can be stood on.
function LaunchStage.build(
	site: Instance,
	places: Instance,
	shown: { [string]: boolean },
	mine: { [string]: boolean }
): Stage?
	local padAt, rocketAt = places:GetAttribute("PadAt"), places:GetAttribute("RocketAt")
	local hinge = places:GetAttribute("ArmHinge")
	if typeof(padAt) ~= "CFrame" or typeof(rocketAt) ~= "CFrame" or typeof(hinge) ~= "CFrame" then
		return nil
	end
	local everything: Rocket.Owned = {}
	for _, piece in Config.Rocket.Pieces do
		everything[piece.Id] = true
	end
	local folder = Instance.new("Folder")
	folder.Name = "RocketLaunch"
	local flying: { Instance } = {}
	local arm: Instance? = nil
	local hoses: BasePart? = nil
	for name in Rocket.groups(everything) do
		local original = site:FindFirstChild(name)
		if shown[name] or original == nil then
			continue
		end
		local copy = original:Clone()
		local flies = table.find(Rocket.Flying, name) ~= nil
		for _, part in copy:GetDescendants() do
			if part:IsA("BasePart") and (flies or not mine[name]) then
				part.CanCollide = false
			end
		end
		copy.Parent = folder
		if flies then
			table.insert(flying, copy)
		elseif name == "Tower" then
			arm = copy:FindFirstChild("Arm")
		elseif name == "Umbilicals" then
			hoses = copy:FindFirstChildWhichIsA("BasePart")
		end
	end

	-- Fire under the engines, and the smoke it leaves behind.
	local exhaust = hidden(folder, "Exhaust", Vector3.new(6, 1, 6), rocketAt)
	local down = Enum.NormalId.Bottom
	local white = Color3.fromRGB(236, 234, 230)
	local fire = {
		emitter(exhaust, {
			Texture = FIRE,
			From = Color3.fromRGB(255, 236, 170),
			To = Color3.fromRGB(255, 110, 30),
			Small = 5,
			Big = 8,
			Clear = 0.25,
			Life = NumberRange.new(0.25, 0.5),
			Speed = NumberRange.new(60, 80),
			Spread = 5,
			Rate = 70,
			Side = down,
			Glow = 1,
		}),
		emitter(exhaust, {
			Texture = SPARKS,
			From = Color3.fromRGB(255, 220, 140),
			To = Color3.fromRGB(255, 120, 40),
			Small = 1.6,
			Big = 0.4,
			Clear = 0.1,
			Life = NumberRange.new(0.5, 1.1),
			Speed = NumberRange.new(50, 90),
			Spread = 14,
			Rate = 30,
			Side = down,
			Glow = 1,
		}),
		emitter(exhaust, {
			Texture = PUFF,
			From = Color3.fromRGB(255, 214, 170),
			To = Color3.fromRGB(196, 194, 192),
			Small = 6,
			Big = 15,
			Clear = 0.35,
			Life = NumberRange.new(2.4, 4.6),
			Speed = NumberRange.new(22, 34),
			Spread = 9,
			Rate = 60,
			Side = down,
			Glow = 0.15,
			Drag = 1.2,
		}),
	}
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 176, 96)
	glow.Range = 60
	glow.Brightness = 0
	glow.Shadows = false
	glow.Parent = exhaust

	-- Smoke rolls out of the flame trench at the back and around the pad.
	local ground: { ParticleEmitter } = {}
	local function roll(cframe: CFrame, size: Vector3, speed: number, rate: number)
		table.insert(
			ground,
			emitter(hidden(folder, "PadSmoke", size, padAt * cframe), {
				Texture = PUFF,
				From = Color3.fromRGB(250, 236, 220),
				To = white,
				Small = 6,
				Big = 22,
				Clear = 0.12,
				Life = NumberRange.new(3, 5),
				Speed = NumberRange.new(speed * 0.7, speed),
				Spread = 16,
				Rate = rate,
				Side = Enum.NormalId.Front,
				Drag = 1,
				Lift = 1.6,
			})
		)
	end
	roll(CFrame.new(0, 3, 22) * CFrame.Angles(0, math.rad(180), 0), Vector3.new(8, 4, 1), 62, 46)
	for i = 0, 5 do
		-- Not through the trench, which has its own.
		local angle = math.rad(-125 + i * 50)
		roll(CFrame.Angles(0, angle, 0) * CFrame.new(0, 5, -10), Vector3.new(9, 2, 1), 40, 20)
	end

	-- Cold gas hisses from the rocket's side until it leaves.
	local steam: { ParticleEmitter } = {}
	for i, height in { 16, 33, 58 } do
		local side = CFrame.Angles(0, math.rad(({ 40, -50, 25 })[i]), 0)
		local vent =
			hidden(folder, "Vent", Vector3.one, rocketAt * CFrame.new(0, height, 0) * side * CFrame.new(0, 0, -5))
		table.insert(
			steam,
			emitter(vent, {
				Texture = SMOKE,
				From = Color3.new(1, 1, 1),
				To = Color3.fromRGB(232, 240, 248),
				Small = 1,
				Big = 7,
				Clear = 0.45,
				Life = NumberRange.new(1.2, 2.2),
				Speed = NumberRange.new(9, 15),
				Spread = 10,
				Rate = 16,
				Side = Enum.NormalId.Front,
				Drag = 1.5,
				Lift = -5,
			})
		)
	end

	-- Clouds it flies through. The part stays above the rocket and leaves them hanging.
	local cloudPart = hidden(folder, "CloudMaker", Vector3.new(90, 1, 90), rocketAt)
	local clouds = emitter(cloudPart, {
		Texture = PUFF,
		From = Color3.new(1, 1, 1),
		To = Color3.fromRGB(240, 246, 252),
		Small = 18,
		Big = 26,
		Clear = 0.1,
		Life = NumberRange.new(1.6, 2.2),
		Speed = NumberRange.new(0, 3),
		Spread = 180,
		Rate = 90,
		Side = Enum.NormalId.Top,
	})

	folder.Parent = Workspace
	return {
		Folder = folder,
		Rocket = mover(flying),
		Arm = if arm then mover({ arm }) else nil,
		Hinge = hinge,
		Hoses = hoses,
		HosesAt = if hoses then hoses.CFrame else CFrame.identity,
		HosesSize = if hoses then hoses.Size else Vector3.one,
		RocketAt = rocketAt,
		PadAt = padAt,
		Flames = {
			flame(folder, Color3.fromRGB(255, 128, 40), 0.45, 9.5, 48),
			flame(folder, Color3.fromRGB(255, 206, 110), 0.2, 6.4, 31),
			flame(folder, Color3.fromRGB(255, 250, 232), 0, 3.8, 17),
		},
		Fire = fire,
		Ground = ground,
		Steam = steam,
		Clouds = clouds,
		CloudPart = cloudPart,
		Exhaust = exhaust,
		Glow = glow,
	}
end

local function switch(emitters: { ParticleEmitter }, on: boolean)
	for _, item in emitters do
		if item.Enabled ~= on then
			item.Enabled = on
		end
	end
end

function LaunchStage.update(stage: Stage, t: number)
	local by = Launch.flight(t)
	local thrust = Launch.thrust(t)
	local up = Launch.height(t)
	local foot = stage.RocketAt * by
	if t >= Launch.Fire then
		move(stage.Rocket, stage.RocketAt, by)
	end
	if stage.Arm then
		move(stage.Arm, stage.Hinge, CFrame.Angles(0, -math.rad(Launch.arm(t)), 0))
	end

	-- The hoses shorten toward the tower, which is on their right.
	local hoses = stage.Hoses
	if hoses then
		local left = 1 - 0.85 * Launch.hoses(t)
		local size = stage.HosesSize
		hoses.Size = Vector3.new(size.X * left, size.Y, size.Z)
		-- Measured along the pad, because an uploaded piece is turned around.
		local aside = stage.PadAt:VectorToWorldSpace(Vector3.new(size.X * (1 - left) / 2, 0, 0))
		hoses.CFrame = stage.HosesAt + aside
	end

	stage.Exhaust.CFrame = foot
	stage.Glow.Brightness = 4 * thrust * (0.85 + 0.15 * math.noise(t * 14, 2.3))
	-- On the pad there is no room for a long flame: it is a wide ball of fire at first.
	local room = math.clamp(0.2 + up / 30, 0, 1)
	local wide = thrust * (1.5 - 0.5 * room)
	for i, item in stage.Flames do
		local flicker = 1 + 0.16 * math.noise(t * 17, i * 5.1) + 0.05 * math.sin(t * 61 + i)
		local length = item.Length * thrust * room * flicker
		item.Mesh.Scale = Vector3.new(item.Width * wide, length, item.Width * wide)
		item.Part.CFrame = foot * CFrame.new(0, 0.8 - length * 0.42, 0)
	end
	switch(stage.Fire, thrust > 0)
	switch(stage.Ground, thrust > 0 and up < 90)
	switch(stage.Steam, t < Launch.Lift)

	local cloudy = t > Launch.Space - 3.2
	stage.CloudPart.CFrame = foot * CFrame.new(0, 175, 0)
	stage.Clouds.Enabled = cloudy and t < Launch.Space
end

-- The rocket is out of sight. What stands on the site stays until the launch ends.
function LaunchStage.vanish(stage: Stage)
	switch(stage.Fire, false)
	switch(stage.Ground, false)
	switch(stage.Steam, false)
	stage.Clouds.Enabled = false
	stage.Glow.Brightness = 0
	for _, item in stage.Flames do
		item.Part.Transparency = 1
	end
	for _, part in stage.Rocket.Parts do
		part:Destroy()
	end
end

function LaunchStage.destroy(stage: Stage)
	stage.Folder:Destroy()
end

return LaunchStage

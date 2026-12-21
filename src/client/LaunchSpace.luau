--!strict
--[[
	LaunchSpace: the end of a launch, which only the pilot sees.

	A little stage high above the map: a black box with stars, Earth, the first
	planet and a small copy of the rocket. Shared/Launch says where everything is
	at each moment.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Launch = require(ReplicatedStorage.Shared.Launch)

local LaunchSpace = {}

local MIDDLE = Vector3.new(0, 4000, 0)
local ROOM = 420 -- studs from the middle to each black wall
local STARS = 260
local EARTH = Vector3.new(46, -214, 118)

export type Space = {
	Folder: Folder,
	At: CFrame,
	Booster: Model,
	Capsule: Model,
	Planet: Model?,
	Puff: ParticleEmitter,
	Split: boolean,
}

local function plain(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.Neon -- the same color from every side, whatever the light
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

-- Turns the stage so the sun shines from the side, a little from behind the
-- camera of the last shot.
local function facingSun(): CFrame
	local sun = Lighting:GetSunDirection() * Vector3.new(1, 0, 1)
	if sun.Magnitude < 0.01 then
		return CFrame.new(MIDDLE)
	end
	return CFrame.lookAt(MIDDLE, MIDDLE - sun) * CFrame.Angles(0, math.rad(55), 0)
end

-- Copies some of the rocket's parts as one small model that turns around `foot`.
local function shrink(parent: Instance, site: Instance, groups: { string }, foot: CFrame): Model
	local model = Instance.new("Model")
	model.Name = "SmallRocket"
	for _, name in groups do
		local original = site:FindFirstChild(name)
		if original then
			for _, part in original:GetChildren() do
				if part:IsA("BasePart") and part.Transparency < 1 then
					local copy = part:Clone()
					copy.CanCollide = false
					copy.Parent = model
				end
			end
		end
	end
	model.WorldPivot = foot
	model:ScaleTo(Launch.SpaceScale)
	model.Parent = parent
	return model
end

local function gas(parent: Instance): ParticleEmitter
	local puff = Instance.new("ParticleEmitter")
	puff.Texture = "rbxasset://textures/particles/smoke_main.dds"
	puff.Color = ColorSequence.new(Color3.fromRGB(236, 242, 250))
	puff.LightEmission = 0.5
	puff.Size = NumberSequence.new(0.5, 3)
	puff.Transparency = NumberSequence.new(0.5, 1)
	puff.Lifetime = NumberRange.new(0.6, 1.3)
	puff.Speed = NumberRange.new(3, 8)
	puff.SpreadAngle = Vector2.new(85, 85)
	puff.Enabled = false
	puff.Parent = parent
	return puff
end

-- Call after the sky has changed to space, because it looks where the sun is.
function LaunchSpace.build(site: Instance, places: Instance): Space?
	local rocketAt, capsuleAt = places:GetAttribute("RocketAt"), places:GetAttribute("CapsuleAt")
	if typeof(rocketAt) ~= "CFrame" or typeof(capsuleAt) ~= "CFrame" then
		return nil
	end
	local at = facingSun()
	local folder = Instance.new("Folder")
	folder.Name = "LaunchSpace"
	local across, thick = ROOM * 2 + 8, 4
	for _, side in { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis } do
		for _, sign in { -1, 1 } do
			local size = Vector3.one * across - side * (across - thick)
			plain(folder, "Black", size, at * CFrame.new(side * ROOM * sign), Color3.new())
		end
	end
	local random = Random.new(11)
	for _ = 1, STARS do
		local size = 0.7 + 1.7 * random:NextNumber() ^ 3
		local star = plain(
			folder,
			"Star",
			Vector3.one * size,
			at * CFrame.new(random:NextUnitVector() * (ROOM - 12)),
			Color3.fromRGB(190, 214, 255):Lerp(Color3.fromRGB(255, 240, 214), random:NextNumber())
		)
		star.Shape = Enum.PartType.Ball
	end

	local planet: Model? = nil
	local globes = site:FindFirstChild("Space")
	if globes then
		for _, original in globes:GetChildren() do
			local copy = original:Clone() :: Model
			copy.Parent = folder
			if copy.Name == "Earth" then
				copy:PivotTo(at * CFrame.new(EARTH) * CFrame.Angles(math.rad(-14), math.rad(30), math.rad(8)))
			else
				planet = copy
			end
		end
	end

	local booster = shrink(folder, site, { "EnginePad", "HullPad" }, rocketAt)
	local capsule = shrink(folder, site, { "CapsulePad" }, capsuleAt)
	local joint = plain(folder, "Joint", Vector3.new(3, 0.4, 3), at, Color3.new())
	joint.Transparency = 1
	folder.Parent = Workspace
	return {
		Folder = folder,
		At = at,
		Booster = booster,
		Capsule = capsule,
		Planet = planet,
		Puff = gas(joint),
		Split = false,
	}
end

function LaunchSpace.update(space: Space, s: number)
	local at = space.At
	space.Booster:PivotTo(at * Launch.booster(s))
	space.Capsule:PivotTo(at * Launch.capsule(s))
	local joint = space.Puff.Parent :: BasePart
	joint.CFrame = at * Launch.capsule(s)
	if space.Planet then
		-- The mesh shows its -Z side, so it is turned to face the rocket.
		space.Planet:PivotTo(at * CFrame.new(Launch.planet(s)) * CFrame.Angles(0, math.rad(180 + 1.5 * s), 0))
	end
	if not space.Split and s >= Launch.Split then
		space.Split = true
		space.Puff:Emit(34)
	end
end

function LaunchSpace.destroy(space: Space)
	space.Folder:Destroy()
end

return LaunchSpace

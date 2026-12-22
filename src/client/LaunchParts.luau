--!strict
--[[
	LaunchParts: what the acts of the launch film are made of: groups of parts that
	move as one, flames, and emitters of smoke, fire and dust.
]]

local Workspace = game:GetService("Workspace")

local LaunchParts = {}

LaunchParts.SMOKE = "rbxasset://textures/particles/smoke_main.dds"
LaunchParts.PUFF = "rbxasset://textures/particles/explosion01_smoke_main.dds"
LaunchParts.SPARKS = "rbxasset://textures/particles/fire_sparks_main.dds"
LaunchParts.FIRE = "rbxasset://textures/particles/fire_main.dds"

export type Mover = { Parts: { BasePart }, Homes: { CFrame }, Frames: { CFrame } }
export type Flame = { Part: Part, Mesh: SpecialMesh, Width: number, Length: number }

function LaunchParts.mover(models: { Instance }): Mover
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
function LaunchParts.move(what: Mover, origin: CFrame, by: CFrame)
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
LaunchParts.hidden = hidden

export type Look = {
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
	Fade: number?, -- how much of it is gone halfway through its life
}

function LaunchParts.emitter(parent: Instance, look: Look): ParticleEmitter
	local made = Instance.new("ParticleEmitter")
	made.Texture = look.Texture
	made.Color = ColorSequence.new(look.From, look.To)
	made.Size = NumberSequence.new(look.Small, look.Big)
	made.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.08, look.Clear),
		NumberSequenceKeypoint.new(0.5, look.Clear + (1 - look.Clear) * (look.Fade or 0.35)),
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

function LaunchParts.flame(parent: Instance, color: Color3, clear: number, width: number, length: number): Flame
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

-- Flickering fire below `foot`, which points up. `room` is less than 1 where there is
-- no space for a long flame yet.
function LaunchParts.burn(flames: { Flame }, foot: CFrame, thrust: number, room: number, t: number)
	local wide = thrust * (1.5 - 0.5 * room)
	for i, item in flames do
		local flicker = 1 + 0.16 * math.noise(t * 17, i * 5.1) + 0.05 * math.sin(t * 61 + i)
		local length = item.Length * thrust * room * flicker
		item.Mesh.Scale = Vector3.new(item.Width * wide, length, item.Width * wide)
		item.Part.CFrame = foot * CFrame.new(0, -length * 0.42, 0)
	end
end

function LaunchParts.switch(emitters: { ParticleEmitter }, on: boolean)
	for _, item in emitters do
		if item.Enabled ~= on then
			item.Enabled = on
		end
	end
end

return LaunchParts

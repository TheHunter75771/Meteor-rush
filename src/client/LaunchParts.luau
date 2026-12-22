--!strict
--[[
	LaunchParts: what the acts of the launch film are made of: groups of parts that
	move as one, flames, and emitters of smoke, fire and dust.
]]

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Skin = require(script.Parent.Skin)

local LaunchParts = {}

-- A white puff of our own (scripts/make-smoke.py). Roblox's stands in until it is uploaded.
LaunchParts.SMOKE = Skin.id("Smoke") or "rbxasset://textures/particles/smoke_main.dds"
LaunchParts.SPARKS = "rbxasset://textures/particles/fire_sparks_main.dds"
LaunchParts.FIRE = "rbxasset://textures/particles/fire_main.dds"

export type Mover = { Parts: { BasePart }, Homes: { CFrame }, Frames: { CFrame } }
export type Flame = {
	Part: Part, -- its top is where the fire comes out, and it burns downward
	Tip: Attachment,
	Beams: { Beam },
	Shares: { number }, -- how wide each beam is, compared to the whole flame
	Heart: ParticleEmitter,
	Width: number,
	Length: number,
	Tail: number,
}
export type Fire = {
	Edge: Color3,
	Core: Color3,
	Width: number,
	Length: number,
	Tail: number, -- how wide the far end is: 1 = as wide as the top
	Strength: number, -- 1 = you can hardly look through the middle
	Soft: boolean?, -- it starts slowly, for air that glows instead of an engine
	Glow: number, -- 1 only adds light, for a dark sky; less keeps its color by day
	Bright: number?, -- more than 1 shines enough to glow around the edges
}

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

-- How bright smoke is now. Thick smoke turns almost black if Roblox lights it, because it
-- shades itself, so it gets the light of the hour from here instead.
local function daylight(): number
	local high = math.sin((Lighting.ClockTime - 6) / 12 * math.pi) -- of the sun: 1 = noon
	return 0.3 + 0.7 * math.clamp(high * 2.5, 0, 1)
end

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
	made.LightInfluence = 0
	local glow = look.Glow or 0
	made.Brightness = glow + (1 - glow) * daylight()
	made.Drag = look.Drag or 0
	made.Acceleration = Vector3.new(0, look.Lift or 0, 0)
	made.Rotation = NumberRange.new(0, 360)
	made.RotSpeed = NumberRange.new(-25, 25)
	made.Enabled = false
	made.Parent = parent
	return made
end

-- Fire without a hard edge: see-through beams inside each other that always face the
-- camera. Where they overlap it gets brighter, so it glows from the middle outward.
local LAYERS = 13

function LaunchParts.flame(parent: Instance, look: Fire): Flame
	local part = hidden(parent, "Flame", Vector3.one, CFrame.identity)
	local top = Instance.new("Attachment")
	top.Name = "Top"
	top.Parent = part
	local tip = Instance.new("Attachment")
	tip.Name = "Tip"
	tip.Parent = part
	local beams: { Beam } = {}
	local shares: { number } = {}
	for i = 1, LAYERS do
		local inward = (i - 1) / (LAYERS - 1) -- 0 = the outside, 1 = the white heart
		local thick = look.Strength * (0.03 + 0.3 * inward * inward)
		local reach = 1 - 0.55 * inward -- the hot middle burns out sooner
		local beam = Instance.new("Beam")
		beam.Attachment0 = top
		beam.Attachment1 = tip
		beam.FaceCamera = true
		beam.Segments = 20 -- it only fades smoothly along the flame if it is cut up
		beam.Color =
			ColorSequence.new(look.Edge:Lerp(look.Core, inward), look.Edge:Lerp(look.Core, inward * inward * 0.5))
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1 - thick * (if look.Soft then 0 else 0.5)),
			NumberSequenceKeypoint.new(if look.Soft then 0.17 else 0.06, 1 - thick),
			NumberSequenceKeypoint.new(reach * 0.45, 1 - thick * 0.7),
			NumberSequenceKeypoint.new(reach * 0.75, 1 - thick * 0.25),
			NumberSequenceKeypoint.new(reach - 0.01, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
		beam.LightEmission = look.Glow
		beam.LightInfluence = 0
		beam.Brightness = look.Bright or 1
		beam.Enabled = false
		beam.Parent = part
		beams[i] = beam
		shares[i] = 1 - 0.84 * inward
	end
	-- A round glow at the top, so it also looks right from behind.
	local heart = LaunchParts.emitter(part, {
		Texture = LaunchParts.SMOKE,
		From = look.Core,
		To = look.Edge,
		Small = look.Width * 0.8,
		Big = look.Width * 1.25,
		Clear = 1 - 0.25 * look.Strength,
		Life = NumberRange.new(0.12, 0.22),
		Speed = NumberRange.new(0, 0),
		Spread = 0,
		Rate = 30,
		Side = Enum.NormalId.Bottom,
		Glow = look.Glow,
	})
	heart.LockedToPart = true
	return {
		Part = part,
		Tip = tip,
		Beams = beams,
		Shares = shares,
		Heart = heart,
		Width = look.Width,
		Length = look.Length,
		Tail = look.Tail,
	}
end

-- Flickering fire below `foot`, which points up. `room` is less than 1 where there is
-- no space for a long flame yet.
-- `air` is how dense the air around it is: in thin air nothing holds the fire together,
-- so it spreads out.
function LaunchParts.burn(flame: Flame, foot: CFrame, thrust: number, room: number, t: number, air: number?)
	local on = thrust > 0.01
	if flame.Heart.Enabled ~= on then
		flame.Heart.Enabled = on
		for _, beam in flame.Beams do
			beam.Enabled = on
		end
	end
	if not on then
		return
	end
	local tail = flame.Tail * (1 + 1.5 * (1 - (air or 1)))
	local wide = flame.Width * thrust * (1.5 - 0.5 * room)
	local length = flame.Length * thrust * room * (1 + 0.12 * math.noise(t * 17, 5.1) + 0.04 * math.sin(t * 61))
	flame.Part.CFrame = foot
	flame.Tip.Position = Vector3.new(0, -length, 0)
	for i, beam in flame.Beams do
		local flicker = wide * flame.Shares[i] * (1 + 0.22 * math.noise(t * 13, i * 3.7))
		beam.Width0 = flicker
		beam.Width1 = flicker * tail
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

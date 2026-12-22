--!strict
--[[
	Waterfall: a curtain of falling water with foam, spray and mist where it lands.
	Used on Earth (EarthWater) and on Vesper (PlanetBuilder).

	The sheets are meshes from the nature kit. Until those are uploaded, plain sheets
	stand in. The foam gets the tag FallFoam, which WaterController makes swirl.
]]

local CollectionService = game:GetService("CollectionService")

local NatureKit = require(script.Parent.NatureKit)
local WorldParts = require(script.Parent.WorldParts)

local Waterfall = {}

local FOAM = Color3.fromRGB(226, 236, 236)
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

-- A part nobody sees or touches, to hang effects on.
function Waterfall.clearPart(parent: Instance, name: string, size: Vector3, cframe: CFrame): Part
	local p = WorldParts.part({
		Name = name,
		Size = size,
		CFrame = cframe,
		Color = Color3.new(1, 1, 1),
		Transparency = 1,
		CanCollide = false,
		Parent = parent,
	})
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

local clearPart = Waterfall.clearPart

local function particles(parent: Instance, name: string): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Texture = SMOKE
	emitter.Color = ColorSequence.new(FOAM)
	emitter.LightInfluence = 1
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.Parent = parent
	return emitter
end

-- `foot` is where it lands: at the height of the pool, looking the way the water pours
-- (-Z). It is 20 * `wide` studs wide.
function Waterfall.build(model: Instance, foot: CFrame, height: number, wide: number, color: Color3, random: Random)
	-- The curtain: a glassy sheet with ragged white water in front.
	local scale = Vector3.new(wide, height / 40, 1.3)
	local water = Enum.Material.SmoothPlastic
	local sheet = NatureKit.place(model, "FallBack", foot, scale, color, water, false)
	if sheet then
		sheet.Transparency = 0.42
		local front = CFrame.new(0, 0, -0.5)
		for k = 1, 2 do
			-- The second copy is mirrored and wider, so no strand repeats.
			local turn = if k == 1 then front else CFrame.new(1.3, 0, 0.2)
			local size = if k == 1 then scale else scale * Vector3.new(0.86, 1, 0.8)
			local strands = NatureKit.place(model, "FallFront", foot * turn, size, FOAM, water, false)
			if strands then
				strands.Transparency = if k == 1 then 0.35 else 0.55
			end
		end
	else
		for k, layer in { { 22, 0, 0.45 }, { 14, -1, 0.6 } } do
			local plain = clearPart(
				model,
				"WaterfallSheet",
				Vector3.new(layer[1], height, 0.8),
				foot * CFrame.new((k - 2) * 2, height / 2, layer[2])
			)
			plain.Color = color
			plain.Transparency = layer[3]
		end
	end

	-- White water streaming down it, at different speeds so it never looks like a loop.
	local lip = clearPart(model, "WaterfallLip", Vector3.new(24, 1, 4), foot * CFrame.new(0, height, 1))
	for k = 1, 8 do
		local x = (k - 4.5) * 2.35 * wide + random:NextNumber(-0.6, 0.6)
		local from, to = Instance.new("Attachment"), Instance.new("Attachment")
		from.Position = Vector3.new(x, 0, 0)
		to.Position = Vector3.new(x + random:NextNumber(-0.8, 0.8), -height, -5.4)
		from.Parent = lip
		to.Parent = lip
		local stream = Instance.new("Beam")
		stream.Name = "WaterfallStream"
		stream.Attachment0 = from
		stream.Attachment1 = to
		stream.Width0 = random:NextNumber(1.6, 2.6)
		stream.Width1 = random:NextNumber(3, 4.6)
		stream.FaceCamera = true
		stream.Texture = SMOKE
		stream.TextureMode = Enum.TextureMode.Wrap
		stream.TextureLength = random:NextNumber(11, 19)
		stream.TextureSpeed = random:NextNumber(1.7, 2.9)
		stream.Color = ColorSequence.new(FOAM)
		stream.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.75),
			NumberSequenceKeypoint.new(0.25, 0.45),
			NumberSequenceKeypoint.new(1, 0.3),
		})
		stream.LightInfluence = 1
		stream.Segments = 3
		stream.Parent = lip
	end

	-- Clumps of water that come loose and fall, stretched out by their speed.
	local gravity = 62
	local clumps = particles(lip, "Clumps")
	clumps.EmissionDirection = Enum.NormalId.Bottom
	clumps.Orientation = Enum.ParticleOrientation.VelocityParallel
	clumps.Rotation = NumberRange.new(0)
	clumps.Speed = NumberRange.new(2, 7)
	clumps.SpreadAngle = Vector2.new(5, 5)
	clumps.Acceleration = Vector3.new(0, -gravity, 0) + foot.LookVector * 3
	local time = math.sqrt(2 * height / gravity)
	clumps.Lifetime = NumberRange.new(time * 0.8, time * 0.92)
	clumps.Size = NumberSequence.new(1.2, 3.4)
	clumps.Squash = NumberSequence.new(0.6, 1.6)
	clumps.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.45),
		NumberSequenceKeypoint.new(0.85, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	clumps.Rate = 34

	-- Where it lands: boiling foam, spray that jumps up, and mist that hangs.
	for k, ring in { { 0, -6.5, 1, 0.3 }, { 2, -13, 0.8, 0.5 }, { -3, -20, 0.6, 0.65 } } do
		local size = Vector3.new(ring[3] * 1.25, 1, ring[3])
		local at = foot * CFrame.new(ring[1], 0.06 + k * 0.03, ring[2])
		local churn = NatureKit.place(model, "FoamChurn", at, size, FOAM, water, false)
		if churn then
			churn.Transparency = ring[4]
			CollectionService:AddTag(churn, "FallFoam")
		end
	end
	local pool = clearPart(model, "Splash", Vector3.new(21, 0.5, 4), foot * CFrame.new(0, 0.2, -4.6))
	local spray = particles(pool, "Spray")
	spray.Speed = NumberRange.new(9, 19)
	spray.SpreadAngle = Vector2.new(34, 34)
	spray.Acceleration = Vector3.new(0, -34, 0)
	spray.Lifetime = NumberRange.new(0.6, 1.1)
	spray.Size = NumberSequence.new(0.7, 2.6)
	spray.Transparency = NumberSequence.new(0.4, 1)
	spray.Rate = 40
	local mist = particles(pool, "Mist")
	mist.Speed = NumberRange.new(2, 6)
	mist.SpreadAngle = Vector2.new(60, 60)
	mist.Lifetime = NumberRange.new(3, 5)
	mist.Size = NumberSequence.new(6, 17)
	mist.RotSpeed = NumberRange.new(-14, 14)
	mist.Drag = 0.7
	mist.WindAffectsDrag = true
	mist.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.8),
		NumberSequenceKeypoint.new(1, 1),
	})
	mist.Rate = 9
end

return Waterfall

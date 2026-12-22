--!strict
--[[
	LaunchSpace: the flight from Earth to Vesper, which only the pilot sees.

	A stage high above the map: a black room with stars, Earth, Vesper with the
	ringed giant behind it, and small copies of the rocket and the lander.
	Shared/Launch says where everything is at each moment.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Launch = require(ReplicatedStorage.Shared.Launch)
local LaunchParts = require(script.Parent.LaunchParts)

local LaunchSpace = {}

local MIDDLE = Vector3.new(0, 5000, 0)
local ROOM = 1000 -- studs from the middle to each black wall
local STARS = 600
local LINES = 90 -- stars that turn into lines during the crossing
local TURN = CFrame.Angles(0, math.rad(180), 0)

local UNSEEN = 0.985 -- drawn, so its pictures load, but nobody notices

type Unfolding = { Part: BasePart, Size: Vector3, Offset: CFrame }
type Line = { Angle: number, Away: number, Start: number, Length: number }

export type Space = {
	Folder: Folder,
	At: CFrame,
	Booster: Model,
	Capsule: Model,
	Lander: Model?,
	Unfolding: { Unfolding }, -- the lander's legs and ladder
	Earth: Model?,
	Planet: Model?,
	Giant: Folder,
	Flame: LaunchParts.Flame,
	Glow: PointLight,
	Puff: ParticleEmitter,
	Bits: ParticleEmitter,
	Lines: Folder,
	LineParts: { BasePart },
	LineSpots: { Line },
	LineFrames: { CFrame },
	Hidden: { Instance }, -- everything that is at times out of the folder
	PlanetClear: { [BasePart]: number }, -- how see-through its parts are
	Ready: boolean, -- the planet shows as it should
	Split: boolean,
}

local function plain(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = LaunchParts.hidden(parent, name, size, cframe)
	part.Transparency = 0
	part.Color = color
	part.Material = Enum.Material.Neon -- the same color from every side, whatever the light
	return part
end

-- Turns the stage so the sun shines from the side, a little from behind the
-- camera. The shadows on the painted worlds count on this.
local function facingSun(): CFrame
	local sun = Lighting:GetSunDirection() * Vector3.new(1, 0, 1)
	if sun.Magnitude < 0.01 then
		return CFrame.new(MIDDLE)
	end
	return CFrame.lookAt(MIDDLE, MIDDLE - sun) * CFrame.Angles(0, math.rad(55), 0)
end

-- Copies some of the models as one small model that turns around `foot`.
local function shrink(parent: Instance, site: Instance, groups: { string }, foot: CFrame, scale: number): Model
	local model = Instance.new("Model")
	model.Name = "SmallShip"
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
	model:ScaleTo(scale)
	model.Parent = parent
	return model
end

-- Air around a world. The halo is a ball turned inside out, so only its rim shows.
-- A few of them, each a bit bigger, fade out into space.
local function air(parent: Instance, halo: BasePart?, radius: number, color: Color3, shells: number, thick: number)
	for i = 1, if halo then shells else 0 do
		local shell = (halo :: BasePart):Clone()
		shell.Name = "Air"
		shell.Size = Vector3.one * radius * 2 * (1 + thick * (i / shells) ^ 1.8)
		shell.CFrame = CFrame.identity
		shell.Color = color
		shell.Transparency = 0.86 + 0.08 * i / shells
		shell.Parent = parent
	end
end

local function resize(model: Model, radius: number)
	local now = model:GetAttribute("Radius")
	model.WorldPivot = CFrame.identity
	model:ScaleTo(radius / (if typeof(now) == "number" then now else radius))
end

-- A soft band of far light across the sky: big faint clouds that never move.
local function milkyWay(folder: Instance, at: CFrame, random: Random)
	local tilt = at * CFrame.Angles(math.rad(24), math.rad(20), math.rad(28))
	for i = 1, 120 do
		local angle = math.rad(-200 + i * 1.95)
		local spot = tilt * CFrame.Angles(0, angle, 0) * CFrame.new(0, random:NextNumber(-1, 1) ^ 3 * 130, -ROOM + 60)
		local holder = LaunchParts.hidden(folder, "FarLight", Vector3.one, spot)
		local cloud = LaunchParts.emitter(holder, {
			Texture = LaunchParts.SMOKE,
			From = Color3.fromRGB(150, 160, 220):Lerp(Color3.fromRGB(220, 170, 190), random:NextNumber()),
			To = Color3.fromRGB(140, 150, 214),
			Small = random:NextNumber(140, 380),
			Big = 300,
			Clear = 0.9,
			Life = NumberRange.new(60),
			Speed = NumberRange.new(0),
			Spread = 0,
			Rate = 0,
			Side = Enum.NormalId.Front,
			Glow = 1,
		})
		cloud.Transparency = NumberSequence.new(0.975)
		cloud.RotSpeed = NumberRange.new(0)
		cloud:Emit(1)
	end
end

local STRETCHY = { LanderLegs = true, LanderTrim = true, LanderStruts = true, LanderBands = true }
local function makeLander(folder: Instance, site: Instance): (Model?, { Unfolding })
	local unfolding: { Unfolding } = {}
	if site:FindFirstChild("Lander") == nil then
		return nil, unfolding
	end
	local lander = shrink(folder, site, { "Lander" }, CFrame.identity, Launch.LanderScale)
	-- The ramp is folded up against the door for the whole flight.
	local small = Launch.LanderScale
	local fold = Launch.unfoldRamp(0)
	fold = fold.Rotation + fold.Position * small
	for _, part in lander:GetChildren() do
		if part:IsA("BasePart") and Launch.RampParts[part.Name] then
			part.CFrame = fold * part.CFrame
		end
	end
	for _, part in lander:GetChildren() do
		if part:IsA("BasePart") and STRETCHY[part.Name] then
			table.insert(unfolding, { Part = part, Size = part.Size, Offset = part.CFrame })
		end
	end
	for _, item in unfolding do
		item.Part.Parent = folder -- moved by hand, because it stretches
	end
	return lander, unfolding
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
		local size = 1.7 + 4.2 * random:NextNumber() ^ 4
		local star = plain(
			folder,
			"Star",
			Vector3.one * size,
			at * CFrame.new(random:NextUnitVector() * (ROOM - 20)),
			Color3.fromRGB(176, 204, 255):Lerp(Color3.fromRGB(255, 232, 200), random:NextNumber())
		)
		star.Shape = Enum.PartType.Ball
	end

	local earth: Model? = nil
	local planet: Model? = nil
	local globes = site:FindFirstChild("Space")
	if globes then
		local halo = globes:FindFirstChildWhichIsA("BasePart")
		for _, original in globes:GetChildren() do
			if not original:IsA("Model") then
				continue
			end
			local copy = original:Clone()
			if copy.Name == "Earth" then
				earth = copy
				resize(copy, Launch.EarthRadius)
				air(copy, halo, Launch.EarthRadius, Color3.fromRGB(112, 180, 255), 9, 0.05)
			else
				planet = copy
				resize(copy, Launch.PlanetRadius)
				air(copy, halo, Launch.PlanetRadius, Color3.fromRGB(150, 150, 236), 6, 0.05)
			end
			copy.Parent = folder
		end
	end
	if earth then
		earth:PivotTo(at * CFrame.new(Launch.Earth))
	end

	-- The ringed giant, from the same pieces as in Vesper's sky.
	local giant = Instance.new("Folder")
	giant.Name = "Giant"
	local sky = ReplicatedStorage:FindFirstChild("PlanetSky")
	if sky then
		local spot = at * CFrame.new(330, 190, -860) * CFrame.Angles(math.rad(16), 0, math.rad(-22))
		for _, piece in sky:GetChildren() do
			if piece:IsA("BasePart") and piece.Name ~= "Moon" then
				local copy = piece:Clone()
				copy.Size *= 1.25
				copy.CFrame = spot * (piece.CFrame.Rotation + piece.Position * 1.25)
				copy.Parent = giant
			end
		end
	end

	local lines = Instance.new("Folder")
	lines.Name = "Lines"
	local lineParts: { BasePart }, lineSpots: { Line }, lineFrames: { CFrame } = {}, {}, {}
	for i = 1, LINES do
		local tone = Color3.fromRGB(130, 176, 255):Lerp(Color3.new(1, 1, 1), random:NextNumber())
		lineParts[i] = plain(lines, "Line", Vector3.one, at, tone)
		lineSpots[i] = {
			Angle = random:NextNumber(0, math.pi * 2),
			Away = 16 + 150 * random:NextNumber() ^ 1.7,
			Start = random:NextNumber(0, 900),
			Length = random:NextNumber(50, 170),
		}
		lineFrames[i] = at
	end

	local small = Launch.SpaceScale
	local booster = shrink(folder, site, { "EnginePad", "HullPad" }, rocketAt, small)
	local capsule = shrink(folder, site, { "CapsulePad" }, capsuleAt, small)
	local lander, unfolding = makeLander(folder, site)
	local joint = LaunchParts.hidden(folder, "Joint", Vector3.new(3, 0.4, 3), at)
	local puff = LaunchParts.emitter(joint, {
		Texture = LaunchParts.SMOKE,
		From = Color3.fromRGB(236, 242, 250),
		To = Color3.fromRGB(236, 242, 250),
		Small = 2,
		Big = 9,
		Clear = 0.45,
		Life = NumberRange.new(0.6, 1.5),
		Speed = NumberRange.new(4, 10),
		Spread = 88,
		Rate = 0,
		Side = Enum.NormalId.Bottom,
		Glow = 0.5,
	})
	local bits = LaunchParts.emitter(joint, {
		Texture = LaunchParts.SPARKS,
		From = Color3.fromRGB(255, 244, 220),
		To = Color3.fromRGB(210, 220, 240),
		Small = 0.3,
		Big = 0.16,
		Clear = 0,
		Life = NumberRange.new(1.5, 3),
		Speed = NumberRange.new(2, 7),
		Spread = 180,
		Rate = 0,
		Side = Enum.NormalId.Bottom,
		Glow = 0.8,
	})
	local flame = LaunchParts.flame(folder, {
		Edge = Color3.fromRGB(70, 130, 255),
		Core = Color3.fromRGB(236, 244, 255),
		Width = 1.6,
		Length = 13,
		Tail = 0.55,
		Strength = 1,
		Glow = 1,
	})
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(150, 196, 255)
	glow.Range = 14
	glow.Brightness = 0
	glow.Parent = joint
	local hides: { Instance } = { booster, capsule, giant, lines }
	for _, item in { earth or lines, planet or lines, lander or lines } do
		table.insert(hides, item)
	end
	for _, item in unfolding do
		table.insert(hides, item.Part)
	end
	local planetClear: { [BasePart]: number } = {}
	for _, part in if planet then planet:GetDescendants() else {} do
		if part:IsA("BasePart") then
			planetClear[part] = part.Transparency
			part.Transparency = if part.Name == "Air" then 1 else UNSEEN
		end
	end
	folder.Parent = Workspace
	milkyWay(folder, at, random)
	return {
		Folder = folder,
		At = at,
		Booster = booster,
		Capsule = capsule,
		Lander = lander,
		Unfolding = unfolding,
		Earth = earth,
		Planet = planet,
		Giant = giant,
		Flame = flame,
		Glow = glow,
		Puff = puff,
		Bits = bits,
		Lines = lines,
		LineParts = lineParts,
		LineSpots = lineSpots,
		LineFrames = lineFrames,
		Hidden = hides,
		PlanetClear = planetClear,
		Ready = false,
		Split = false,
	}
end

-- Where the cabin has to be, so the pilot looks out along the flight.
function LaunchSpace.cabinAt(space: Space): CFrame
	return space.At * CFrame.new(0, 0, -20)
end

local function show(item: Instance?, parent: Instance, shown: boolean)
	local want = if shown then parent else nil
	if item and item.Parent ~= want then
		item.Parent = want
	end
end

function LaunchSpace.update(space: Space, s: number)
	local at, folder = space.At, space.Folder
	local inside = Launch.shot(Launch.Space + s).Place == "Cabin"
	local early = s < Launch.Jump
	local arrived = s >= Launch.Arrive

	show(space.Booster, folder, s < Launch.Burn + 1 and not inside)
	show(space.Capsule, folder, not inside)
	show(space.Earth, folder, early)
	-- Roblox only loads a picture once something is drawn with it, so Vesper is there
	-- before anyone can see it. Otherwise it is a plain gray ball at first.
	show(space.Planet, folder, s >= Launch.Jump)
	if arrived and not space.Ready then
		space.Ready = true
		for part, clear in space.PlanetClear do
			part.Transparency = clear
		end
	end
	show(space.Giant, folder, arrived)
	space.Booster:PivotTo(at * Launch.booster(s))
	space.Capsule:PivotTo(at * Launch.capsule(s))

	-- The lander comes out of the lower part and stretches its legs.
	local lander = space.Lander
	local foot = at * Launch.lander(s)
	local out = s > Launch.Split and not inside
	show(lander, folder, out)
	if lander then
		lander:PivotTo(foot)
	end
	local wide = 0.5 + 0.5 * Launch.legs(s)
	for _, item in space.Unfolding do
		show(item.Part, folder, out)
		item.Part.Size = item.Size * Vector3.new(wide, 1, wide)
		local offset = item.Offset.Position * Vector3.new(wide, 1, wide)
		item.Part.CFrame = foot * CFrame.new(offset) * item.Offset.Rotation
	end

	local burn = if inside then 0 else Launch.burn(s)
	LaunchParts.burn(space.Flame, foot * CFrame.new(0, 0.7, 0), burn, 1, s)
	space.Glow.Brightness = 1.5 * burn
	local joint = space.Puff.Parent :: BasePart
	joint.CFrame = if s < Launch.Split + 1 then at * Launch.capsule(s) else foot

	if space.Planet then
		-- Its painted side faces the ship, and it turns very slowly.
		local painted = space.Planet:GetAttribute("Painted") == true
		local face = CFrame.Angles(0, math.rad(2 * (s - Launch.Arrive)), 0)
		space.Planet:PivotTo(at * CFrame.new(Launch.planet(s)) * face * (if painted then CFrame.identity else TURN))
	end

	local rush = Launch.rush(s)
	show(space.Lines, folder, rush > 0)
	if rush > 0 then
		for i, line in space.LineSpots do
			local long = line.Length * rush
			local z = (line.Start + 620 * s * (0.25 + 0.75 * rush)) % 900 - 700
			local spot = Vector3.new(math.cos(line.Angle) * line.Away, math.sin(line.Angle) * line.Away, z)
			local thick = 0.1 + line.Away * 0.003
			space.LineParts[i].Size = Vector3.new(thick, thick, math.max(thick, long))
			space.LineFrames[i] = at * CFrame.new(spot)
		end
		Workspace:BulkMoveTo(space.LineParts, space.LineFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end

	if not space.Split and s >= Launch.Split then
		space.Split = true
		space.Puff:Emit(80)
		space.Bits:Emit(60)
	end
end

function LaunchSpace.destroy(space: Space)
	space.Folder:Destroy()
	for _, item in space.Hidden do
		item:Destroy()
	end
end

return LaunchSpace

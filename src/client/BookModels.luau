--!strict
--[[
	BookModels: the small 3D scenes in the collection book. Every find has its own
	model, standing in the kind of place where it turns up.

	Everything is built from plain parts, only on this device and only inside a
	ViewportFrame. Meteors use the real rock meshes once the server has put them in
	ReplicatedStorage (see BookService), and a part-built rock until then.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Book = require(ReplicatedStorage.Shared.Book)

local BookModels = {}

local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local DARK = Color3.fromRGB(30, 24, 82) -- things not found yet
local LENS = 26 -- degrees
local DISTANCE = 11
local SWING = math.rad(32) -- how far the big picture turns to each side

local PLASTIC = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon

type Style = { Material: Enum.Material?, Clear: number? }
type Kit = {
	block: (size: Vector3, at: CFrame, color: Color3, style: Style?) -> Part,
	-- A stretched ball.
	ball: (size: Vector3, at: CFrame, color: Color3, style: Style?) -> Part,
	-- Round, lying along the X axis: length, then width.
	rod: (length: number, width: number, at: CFrame, color: Color3, style: Style?) -> Part,
	-- A pointed crystal standing on `at`, and one with a point at both ends.
	spike: (width: number, height: number, at: CFrame, color: Color3, style: Style?) -> (),
	tip: (width: number, height: number, at: CFrame, color: Color3, style: Style?) -> (), -- only the point
	gem: (width: number, top: number, bottom: number, at: CFrame, color: Color3, style: Style?) -> (),
	add: (Instance) -> (),
}

local function light(color: Color3, share: number): Color3
	return color:Lerp(WHITE, share)
end

local function dark(color: Color3, share: number): Color3
	return color:Lerp(BLACK, share)
end

local function turn(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local function makeKit(parent: Instance, hidden: boolean): Kit
	local function finish(part: BasePart, size: Vector3, at: CFrame, color: Color3, style: Style?)
		part.Size = size
		part.CFrame = at
		part.Color = if hidden then DARK else color
		part.Material = if hidden then PLASTIC else (style and style.Material or PLASTIC)
		part.Transparency = if hidden then 0 else (style and style.Clear or 0)
		part.Anchored = true
		part.CanCollide = false
		part.Parent = parent
	end
	local function block(size: Vector3, at: CFrame, color: Color3, style: Style?): Part
		local part = Instance.new("Part")
		finish(part, size, at, color, style)
		return part
	end
	-- Four corner pieces that meet in one point above `at`.
	local function point(width: number, height: number, at: CFrame, color: Color3, style: Style?)
		for quarter = 0, 3 do
			local piece = Instance.new("CornerWedgePart")
			finish(
				piece,
				Vector3.new(width / 2, height, width / 2),
				at * CFrame.Angles(0, quarter * math.pi / 2, 0) * CFrame.new(-width / 4, height / 2, width / 4),
				color,
				style
			)
		end
	end
	return {
		block = block,
		ball = function(size, at, color, style)
			local part = block(size, at, color, style)
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = part
			return part
		end,
		rod = function(length, width, at, color, style)
			local part = Instance.new("Part")
			part.Shape = Enum.PartType.Cylinder
			finish(part, Vector3.new(length, width, width), at, color, style)
			return part
		end,
		spike = function(width, height, at, color, style)
			local tip = math.min(height * 0.4, width * 1.1)
			local body = height - tip
			block(Vector3.new(width, body, width), at * CFrame.new(0, body / 2, 0), color, style)
			point(width, tip, at * CFrame.new(0, body, 0), light(color, 0.18), style)
		end,
		tip = point,
		gem = function(width, top, bottom, at, color, style)
			point(width, top, at, light(color, 0.12), style)
			point(width, bottom, at * CFrame.Angles(math.pi, 0, 0), dark(color, 0.12), style)
		end,
		add = function(item)
			item.Parent = parent
		end,
	}
end

-- Ores ----------------------------------------------------------------------------
-- Each one is about 3 studs wide, around a middle 1.3 studs above the ground.

local SEE_THROUGH: Style = { Clear = 0.25 }
local GLOW: Style = { Material = NEON }

-- A lump of a few turned blocks, like a rough stone.
local function lump(kit: Kit, middle: CFrame, size: number, color: Color3)
	kit.block(Vector3.new(1.15, 0.95, 1.05) * size, middle * turn(12, 24, 8), color)
	kit.block(Vector3.new(0.95, 1.1, 0.9) * size, middle * turn(-24, 62, 30), light(color, 0.1))
	kit.block(
		Vector3.new(1.2, 0.7, 0.85) * size,
		middle * CFrame.new(0.1, -0.18 * size, 0.1) * turn(6, -30, -14),
		dark(color, 0.12)
	)
end

local ORES: { [string]: (Kit, Color3) -> () } = {
	Mossite = function(kit, color)
		local stone = Color3.fromRGB(126, 128, 124)
		lump(kit, CFrame.new(-0.35, 0.85, 0), 1.5, stone)
		lump(kit, CFrame.new(1, 0.5, 0.35), 0.9, dark(stone, 0.12))
		for _, at in
			{
				Vector3.new(-0.4, 1.72, 0),
				Vector3.new(0.25, 1.45, 0.5),
				Vector3.new(-1, 1.35, 0.4),
				Vector3.new(1.05, 1.02, 0.4),
			}
		do
			kit.ball(Vector3.new(1.1, 0.5, 0.95), CFrame.new(at) * turn(0, at.X * 60, -at.X * 16), color)
			kit.ball(Vector3.new(0.5, 0.36, 0.5), CFrame.new(at + Vector3.new(0.22, 0.17, 0.2)), light(color, 0.28))
		end
	end,
	PineAmber = function(kit, color)
		kit.ball(Vector3.new(1.9, 2.3, 1.7), CFrame.new(0, 1.15, 0) * turn(0, 0, -10), color, { Clear = 0.3 })
		kit.ball(Vector3.new(1.05, 1.5, 1), CFrame.new(0.05, 1.1, 0) * turn(0, 0, -10), light(color, 0.35), GLOW)
		for i = -2, 2 do -- a little pine twig inside
			kit.block(
				Vector3.new(0.75 - math.abs(i) * 0.09, 0.09, 0.09),
				CFrame.new(0.02, 1.15 + i * 0.22, 0.62) * turn(0, 0, 24),
				Color3.fromRGB(70, 92, 40)
			)
		end
		kit.block(Vector3.new(0.09, 1.25, 0.09), CFrame.new(0.02, 1.15, 0.6), Color3.fromRGB(96, 60, 30))
		kit.ball(Vector3.new(0.95, 0.75, 0.9), CFrame.new(1.2, 0.36, 0.4), color, SEE_THROUGH)
		kit.ball(
			Vector3.new(0.3, 0.55, 0.12),
			CFrame.new(-0.42, 1.72, 0.72) * turn(-20, -20, -24),
			light(color, 0.8),
			GLOW
		)
	end,
	Barkstone = function(kit, color)
		local at = CFrame.new(0, 0.95, 0) * turn(0, 58, 0)
		kit.rod(2.5, 1.8, at, dark(color, 0.28))
		for i = 0, 7 do -- ridges of bark
			local ridge = at * CFrame.Angles(i * math.pi / 4, 0, 0) * CFrame.new((i % 3 - 1) * 0.12, 0.86, 0)
			kit.block(Vector3.new(2.3, 0.24, 0.42), ridge, dark(color, if i % 2 == 0 then 0.08 else 0.36))
		end
		for i, width in { 1.62, 1.2, 0.8, 0.4 } do -- rings on the cut end
			kit.rod(2.5 + i * 0.03, width, at, if i % 2 == 0 then color else light(color, 0.36))
		end
		kit.rod(1.3, 0.75, CFrame.new(-0.5, 1.75, -0.35) * turn(0, 20, 62), dark(color, 0.2))
	end,
	FernJade = function(kit, color)
		kit.spike(0.85, 2.7, CFrame.new(0, 0, 0) * turn(0, 30, 0), color, SEE_THROUGH)
		kit.spike(0.4, 2, CFrame.new(0, 0.1, 0) * turn(0, 30, 0), light(color, 0.5), GLOW)
		for i = 0, 4 do
			local out = turn(0, i * 72 + 20, 0) * CFrame.new(0, 0, 0.35) * turn(34, 0, 0)
			kit.spike(0.5, 1.7 - (i % 2) * 0.4, out, if i % 2 == 0 then dark(color, 0.18) else color)
		end
		for i = 0, 5 do -- fern leaves at its foot
			local out = turn(0, i * 60, 0) * CFrame.new(0, 0.18, 1.05) * turn(-16, 0, 0)
			kit.ball(Vector3.new(0.34, 0.1, 1.15), out, Color3.fromRGB(88, 190, 84))
		end
	end,
	HeartwoodOpal = function(kit, color)
		local wood = Color3.fromRGB(122, 74, 48)
		for i = 0, 6 do -- splintered wood holding it
			local out = turn(0, i * 51.4, 0) * CFrame.new(0, 0, 0.72) * turn(18, 0, 0)
			kit.spike(0.52, 1.25 + (i % 3) * 0.28, out, if i % 2 == 0 then wood else light(wood, 0.16))
		end
		local middle = CFrame.new(0, 1.65, 0) * turn(0, 20, 0)
		kit.gem(1.7, 1.25, 1.35, middle, color, SEE_THROUGH)
		kit.gem(0.95, 0.75, 0.8, middle, light(color, 0.55), GLOW)
		for i, tint in { Color3.fromRGB(255, 214, 120), Color3.fromRGB(150, 226, 255), Color3.fromRGB(196, 160, 255) } do
			local at = middle * turn(0, i * 120, 0) * CFrame.new(0, 0.1 + i * 0.12, 1.25)
			kit.gem(0.24, 0.24, 0.24, at, tint, GLOW)
		end
	end,

	Tidestone = function(kit, color)
		kit.ball(Vector3.new(2.7, 1.15, 2.1), CFrame.new(0, 0.55, 0) * turn(0, 14, 0), dark(color, 0.18))
		kit.ball(Vector3.new(2, 0.95, 1.6), CFrame.new(-0.1, 1.3, 0) * turn(0, -20, 5), color)
		kit.ball(Vector3.new(1.3, 0.75, 1.1), CFrame.new(0.1, 1.95, 0) * turn(0, 30, -6), light(color, 0.3))
		kit.ball(Vector3.new(2.03, 0.18, 1.63), CFrame.new(-0.1, 1.34, 0) * turn(0, -20, 5), light(color, 0.72))
		kit.ball(Vector3.new(2.74, 0.16, 2.14), CFrame.new(0, 0.6, 0) * turn(0, 14, 0), light(color, 0.5))
		for i, at in { Vector3.new(0.75, 0.95, 0.9), Vector3.new(-0.55, 1.62, 0.6), Vector3.new(0.3, 2.2, 0.36) } do
			kit.ball(Vector3.one * (0.2 + i * 0.03), CFrame.new(at), Color3.fromRGB(206, 242, 255), GLOW)
		end
	end,
	RippleQuartz = function(kit, color)
		local at = CFrame.new(0, 1.3, 0) * turn(0, -66, 0) -- a round slice, facing us
		for i, width in { 2.5, 2.05, 1.6, 1.15, 0.7, 0.3 } do
			kit.rod(0.42 + i * 0.07, width, at, if i % 2 == 0 then light(color, 0.6) else dark(color, 0.22))
		end
		for i = 0, 5 do
			local out = turn(0, i * 60 + 10, 0) * CFrame.new(0, 0, 0.45) * turn(40, 0, 0)
			kit.spike(0.36, 0.95, out, light(color, 0.2))
		end
	end,
	PebblePearl = function(kit, color)
		local shell = Color3.fromRGB(236, 168, 170)
		for i = -3, 3 do -- an open shell, made of ribs
			local rib = CFrame.new(0, 0.35, -0.55) * turn(0, 0, -i * 22) * turn(-14, 0, 0)
			kit.ball(
				Vector3.new(0.62, 2.35, 0.36),
				rib * CFrame.new(0, 1, 0),
				if i % 2 == 0 then shell else light(shell, 0.35)
			)
			local low = CFrame.new(0, 0.28, -0.55) * turn(0, i * 22, 0)
			kit.ball(
				Vector3.new(0.62, 0.34, 2.1),
				low * CFrame.new(0, 0, 0.9),
				if i % 2 == 0 then dark(shell, 0.12) else shell
			)
		end
		kit.ball(Vector3.one * 1.15, CFrame.new(0, 0.95, 0.35), color)
		kit.ball(Vector3.one * 0.3, CFrame.new(-0.24, 1.28, 0.78), WHITE, GLOW)
		kit.ball(Vector3.one * 0.5, CFrame.new(0.85, 0.62, 0.7), light(color, 0.3))
		kit.ball(Vector3.one * 0.38, CFrame.new(-0.8, 0.58, 0.85), Color3.fromRGB(214, 226, 255))
	end,
	DrownedSapphire = function(kit, color)
		local middle = CFrame.new(0, 1.55, 0) * turn(0, 24, 0)
		kit.gem(2, 1.15, 1.5, middle, color, SEE_THROUGH)
		kit.gem(1.1, 0.7, 0.9, middle, light(color, 0.42), GLOW)
		kit.block(Vector3.new(2.06, 0.16, 2.06), middle, light(color, 0.35))
		for i = 0, 4 do
			local out = turn(0, i * 72, 0) * CFrame.new(0, 0, 0.85) * turn(38, 0, 0)
			kit.spike(0.42, 1.05, out, if i % 2 == 0 then dark(color, 0.3) else Color3.fromRGB(96, 150, 235))
		end
	end,
	DeepwaterStar = function(kit, color)
		local middle = CFrame.new(0, 1.5, 0) * turn(0, 16, 0)
		for i = 0, 5 do -- a star, facing us
			local ray = middle * turn(0, 0, i * 60) * CFrame.new(0, 0.18, 0)
			kit.gem(0.72, if i % 2 == 0 then 1.55 else 1.1, 0.4, ray, if i % 2 == 0 then color else dark(color, 0.25))
		end
		kit.gem(1, 0.7, 0.7, middle * turn(90, 45, 0), light(color, 0.65), GLOW)
		for i = 0, 6 do
			local around = middle * turn(0, 0, i * 51) * CFrame.new(0, 1.55 + (i % 2) * 0.25, 0.3)
			kit.ball(Vector3.one * (0.12 + (i % 3) * 0.05), around, light(color, 0.6), GLOW)
		end
	end,

	Rustrock = function(kit, color)
		for i, wide in { 2.5, 2.2, 2.35, 1.7, 1.2 } do -- flat layers, each turned a little
			local tint = if i % 2 == 0 then light(color, 0.2) else dark(color, 0.1 + i * 0.02)
			kit.block(
				Vector3.new(wide, 0.5, wide * 0.78),
				CFrame.new((i % 3 - 1) * 0.12, i * 0.44 - 0.2, 0) * turn(0, i * 19, (i % 2) * 5),
				tint
			)
		end
		kit.block(Vector3.new(0.8, 0.7, 0.7), CFrame.new(1.25, 0.3, 0.8) * turn(20, 30, 10), dark(color, 0.25))
		for _, at in { Vector3.new(-0.75, 1.15, 0.86), Vector3.new(0.6, 0.72, 1), Vector3.new(0.15, 1.95, 0.55) } do
			kit.block(Vector3.one * 0.26, CFrame.new(at) * turn(30, 40, 20), Color3.fromRGB(255, 178, 96), GLOW)
		end
	end,
	Sandglass = function(kit, color)
		for i = 0, 4 do -- melted drips, frozen in place
			local out = turn(0, i * 72, 0) * CFrame.new(0, 0, 0.55) * turn(20, 0, 0)
			kit.spike(
				0.62,
				1.5 + (i % 3) * 0.42,
				out,
				if i % 2 == 0 then color else light(color, 0.35),
				{ Clear = 0.32 }
			)
		end
		kit.spike(0.9, 2.6, turn(0, 20, 0), light(color, 0.15), { Clear = 0.35 })
		kit.spike(0.42, 2.1, CFrame.new(0, 0.1, 0) * turn(0, 20, 0), Color3.fromRGB(255, 226, 150), GLOW)
		kit.ball(Vector3.new(2.7, 0.5, 2.5), CFrame.new(0, 0.1, 0), dark(color, 0.12))
	end,
	CopperBloom = function(kit, color)
		local copper = Color3.fromRGB(214, 120, 68)
		for ring = 0, 1 do
			local many = 7 - ring * 2
			for i = 0, many - 1 do
				local petal = CFrame.new(0, 0.85, 0)
					* turn(0, i * 360 / many + ring * 30, 0)
					* turn(-28 - ring * 28, 0, 0)
				local long = 1.5 - ring * 0.35
				kit.ball(Vector3.new(0.86, 0.16, long + 0.12), petal * CFrame.new(0, 0, long * 0.58), color)
				kit.ball(
					Vector3.new(0.64, 0.22, long - 0.16),
					petal * CFrame.new(0, 0.04, long * 0.52),
					light(copper, ring * 0.2)
				)
			end
		end
		kit.ball(Vector3.one * 0.72, CFrame.new(0, 1.2, 0), Color3.fromRGB(255, 196, 110), GLOW)
		kit.rod(0.9, 0.5, CFrame.new(0, 0.4, 0) * turn(0, 0, 90), dark(copper, 0.35))
	end,
	SunfireRuby = function(kit, color)
		local middle = CFrame.new(0, 1.5, 0) * turn(0, 22, 0)
		for i = 0, 7 do -- rays behind it, like a small sun
			local ray = CFrame.new(0, 1.5, -0.45) * turn(0, 0, i * 45) * CFrame.new(0, 0.75, 0)
			kit.gem(0.4, if i % 2 == 0 then 0.95 else 0.6, 0.3, ray, Color3.fromRGB(255, 178, 60), GLOW)
		end
		kit.gem(1.75, 1.05, 1.35, middle, color, { Clear = 0.15 })
		kit.gem(1.05, 0.65, 0.85, middle, Color3.fromRGB(255, 150, 110), GLOW)
		kit.block(Vector3.new(1.81, 0.14, 1.81), middle, light(color, 0.45))
	end,
	ThunderAgate = function(kit, color)
		local at = CFrame.new(0, 1.3, 0) * turn(0, -72, 0) -- a cut stone, facing us
		kit.ball(Vector3.new(1.5, 2.7, 2.7), at * CFrame.new(-0.3, 0, 0), Color3.fromRGB(84, 70, 96))
		for i, width in { 2.5, 2.2, 1.85, 1.5, 1.1, 0.7 } do
			local tint = if i % 2 == 0 then light(color, 0.5) else dark(color, 0.1 * i)
			kit.rod(0.6 + i * 0.05, width, at * CFrame.new(0.25, 0, 0), tint)
		end
		-- A bolt across the middle.
		local face = CFrame.new(0, 1.3, 0) * turn(0, 18, 0) * CFrame.new(0, 0, 0.78)
		local bolt = Color3.fromRGB(255, 236, 120)
		kit.block(Vector3.new(0.24, 0.95, 0.12), face * CFrame.new(0.2, 0.46, 0) * turn(0, 0, -28), bolt, GLOW)
		kit.block(Vector3.new(0.7, 0.2, 0.12), face * turn(0, 0, 10), bolt, GLOW)
		kit.block(Vector3.new(0.24, 0.95, 0.12), face * CFrame.new(-0.2, -0.46, 0) * turn(0, 0, -28), bolt, GLOW)
	end,

	CloverStone = function(kit, color)
		local middle = CFrame.new(0, 1.4, 0) * turn(-12, 14, 0)
		for i = 0, 3 do -- four leaves, two round halves each
			local leaf = middle * turn(0, 0, i * 90 + 45)
			for side = -1, 1, 2 do
				kit.ball(
					Vector3.new(0.82, 1.15, 0.5),
					leaf * CFrame.new(side * 0.24, 0.68, 0) * turn(0, 0, -side * 20),
					if side < 0 then color else light(color, 0.12)
				)
			end
			kit.block(Vector3.new(0.08, 0.72, 0.1), leaf * CFrame.new(0, 0.55, 0.24), light(color, 0.55))
		end
		kit.gem(0.5, 0.35, 0.35, middle * CFrame.new(0, 0, 0.2) * turn(90, 45, 0), Color3.fromRGB(255, 224, 110), GLOW)
		lump(kit, CFrame.new(0, 0.2, -0.1), 0.95, Color3.fromRGB(140, 142, 134))
	end,
	HoneyQuartz = function(kit, color)
		local function comb(x: number, z: number, tall: number, tint: Color3)
			for i = 0, 2 do -- three turned blocks make six sides
				kit.block(Vector3.new(0.88, tall, 0.508), CFrame.new(x, tall / 2, z) * turn(0, i * 60, 0), tint)
			end
			kit.rod(0.06, 0.6, CFrame.new(x, tall + 0.01, z) * turn(0, 0, 90), light(color, 0.55), GLOW)
		end
		comb(0, 0, 2.2, color)
		for i = 0, 5 do
			local a = i * math.pi / 3
			comb(
				math.sin(a) * 0.9,
				math.cos(a) * 0.9,
				1 + (i * 5 % 4) * 0.27,
				if i % 2 == 0 then dark(color, 0.14) else light(color, 0.14)
			)
		end
		kit.ball(Vector3.new(0.3, 0.85, 0.24), CFrame.new(0.1, 1.65, 0.46), Color3.fromRGB(255, 168, 40))
		kit.ball(Vector3.new(0.26, 0.6, 0.22), CFrame.new(-0.2, 1.8, 0.44), Color3.fromRGB(255, 168, 40))
	end,
	DaisyCrystal = function(kit, color)
		local middle = CFrame.new(0, 1.45, 0) * turn(-10, 12, 0)
		for i = 0, 9 do
			local petal = middle * turn(0, 0, i * 36) * CFrame.new(0, 0.42, if i % 2 == 0 then 0 else -0.14)
			kit.spike(0.42, 1.05, petal * turn(0, 45, 0), if i % 2 == 0 then color else dark(color, 0.1))
		end
		kit.ball(Vector3.new(1, 1, 0.6), middle * CFrame.new(0, 0, 0.16), Color3.fromRGB(255, 196, 50))
		kit.ball(Vector3.new(0.6, 0.6, 0.34), middle * CFrame.new(0, 0, 0.36), Color3.fromRGB(255, 226, 120), GLOW)
		kit.rod(1.1, 0.2, CFrame.new(0, 0.45, -0.15) * turn(0, 0, 90), Color3.fromRGB(86, 164, 74))
	end,
	PoppyGarnet = function(kit, color)
		for i = 0, 4 do
			local petal = CFrame.new(0, 0.95, 0) * turn(0, i * 72, 0) * turn(-42, 0, 0)
			kit.ball(
				Vector3.new(1.5, 0.24, 1.55),
				petal * CFrame.new(0, 0, 0.72),
				if i % 2 == 0 then color else light(color, 0.16)
			)
		end
		kit.gem(0.95, 0.75, 0.7, CFrame.new(0, 1.55, 0) * turn(0, 45, 0), dark(color, 0.45))
		kit.gem(0.5, 0.95, 0.4, CFrame.new(0, 1.6, 0), light(color, 0.45), GLOW)
		for i = 0, 5 do
			local a = i * math.pi / 3
			kit.ball(
				Vector3.one * 0.17,
				CFrame.new(math.sin(a) * 0.62, 1.68, math.cos(a) * 0.62),
				Color3.fromRGB(255, 216, 90),
				GLOW
			)
		end
		kit.rod(0.9, 0.24, CFrame.new(0, 0.45, 0) * turn(0, 0, 90), Color3.fromRGB(86, 164, 74))
	end,
	SkyglowDiamond = function(kit, color)
		local middle = CFrame.new(0, 1.85, 0) * turn(0, 14, 0)
		for i = 0, 1 do -- a cut diamond: a flat crown over a long point
			local at = middle * turn(0, i * 45, 0)
			kit.gem(2.1, 0.62, 1.75, at, if i == 0 then color else light(color, 0.3), { Clear = 0.2 })
			kit.block(Vector3.new(1.3, 0.5, 1.3), at * CFrame.new(0, 0.2, 0), light(color, 0.6), SEE_THROUGH)
		end
		kit.gem(1.1, 0.4, 1.1, middle, WHITE, GLOW)
		for i = 0, 4 do -- small clouds around it
			local cloud = middle * turn(0, i * 72 + 30, 0) * CFrame.new(0, -0.95 + (i % 2) * 0.4, 1.35)
			kit.ball(Vector3.new(0.75, 0.34, 0.42), cloud, WHITE)
			kit.ball(Vector3.new(0.4, 0.4, 0.38), cloud * CFrame.new(0.12, 0.14, 0), WHITE)
		end
	end,
}

-- Places ------------------------------------------------------------------------

local function ground(kit: Kit, color: Color3)
	kit.rod(0.5, 7.4, CFrame.new(0, -0.27, -0.4) * turn(0, 0, 90), color)
	kit.rod(0.5, 7.7, CFrame.new(0, -0.5, -0.4) * turn(0, 0, 90), dark(color, 0.35))
end

local PLACES: { [string]: (Kit) -> () } = {
	Forest = function(kit)
		ground(kit, Color3.fromRGB(96, 158, 72))
		for _, spot in
			{
				Vector3.new(-2.5, 1.15, -1.7),
				Vector3.new(2.6, 1, -1.5),
				Vector3.new(-1.2, 0.85, -3),
				Vector3.new(1.3, 0.9, -3.1),
			}
		do
			local size = spot.Y -- how big the pine is
			local foot = CFrame.new(spot.X, 0, spot.Z)
			kit.rod(0.9, 0.3 * size, foot * CFrame.new(0, 0.4, 0) * turn(0, 0, 90), Color3.fromRGB(112, 72, 46))
			for i = 0, 2 do
				kit.tip(
					(1.75 - i * 0.42) * size,
					1.35 * size,
					foot * CFrame.new(0, (0.75 + i * 0.75) * size, 0) * turn(0, i * 30 + spot.X * 20, 0),
					Color3.fromRGB(38 + i * 12, 104 + i * 18, 66)
				)
			end
		end
	end,
	Lake = function(kit)
		ground(kit, Color3.fromRGB(222, 202, 150))
		kit.rod(0.12, 5.6, CFrame.new(0.3, 0.02, -1.2) * turn(0, 0, 90), Color3.fromRGB(70, 164, 224))
		kit.rod(0.14, 4.4, CFrame.new(0.3, 0.02, -1.3) * turn(0, 0, 90), Color3.fromRGB(110, 200, 240))
		for i, spot in
			{
				Vector3.new(-2.5, 0, -0.9),
				Vector3.new(-2.2, 0, -1.4),
				Vector3.new(-2.8, 0, -1.5),
				Vector3.new(2.6, 0, -1.6),
				Vector3.new(2.9, 0, -1.1),
			}
		do
			local tall = 1.7 + (i % 3) * 0.4
			local reed = CFrame.new(spot) * turn(0, 0, (i % 3 - 1) * 7)
			kit.block(Vector3.new(0.12, tall, 0.12), reed * CFrame.new(0, tall / 2, 0), Color3.fromRGB(94, 160, 82))
			kit.rod(0.6, 0.27, reed * CFrame.new(0, tall, 0) * turn(0, 0, 90), Color3.fromRGB(130, 82, 48))
		end
	end,
	Canyon = function(kit)
		ground(kit, Color3.fromRGB(222, 142, 86))
		for i, spot in { Vector3.new(-2.5, 2.5, -1.9), Vector3.new(2.7, 1.9, -1.7), Vector3.new(-1, 1.5, -3.1) } do
			for layer = 0, 3 do -- striped towers of rock
				local high = spot.Y / 4
				local wide = 1.5 - layer * 0.17 + (layer % 2) * 0.14
				kit.block(
					Vector3.new(wide, high, wide * 0.85),
					CFrame.new(spot.X, high * (layer + 0.5), spot.Z) * turn(0, layer * 9 + i * 25, 0),
					if layer % 2 == 0 then Color3.fromRGB(192, 96, 60) else Color3.fromRGB(232, 158, 104)
				)
			end
		end
		local cactus = Color3.fromRGB(84, 158, 88)
		kit.rod(1.5, 0.36, CFrame.new(1.5, 0.75, -2.2) * turn(0, 0, 90), cactus)
		kit.rod(0.6, 0.26, CFrame.new(1.82, 1, -2.2) * turn(0, 0, 60), cactus)
	end,
	Meadow = function(kit)
		ground(kit, Color3.fromRGB(134, 190, 76))
		kit.ball(Vector3.new(5, 1.5, 2.4), CFrame.new(-1.6, 0, -3), Color3.fromRGB(112, 172, 70))
		kit.ball(Vector3.new(4, 1.1, 2), CFrame.new(2, 0, -2.9), Color3.fromRGB(150, 204, 88))
		local colors =
			{ Color3.fromRGB(255, 110, 130), Color3.fromRGB(255, 226, 90), WHITE, Color3.fromRGB(190, 140, 255) }
		for i = 0, 11 do
			local a = math.rad(100 + i * 29)
			local away = 2.35 + (i % 3) * 0.35
			local foot = CFrame.new(math.cos(a) * away, 0, math.sin(a) * away * 0.7 - 0.5)
			local tall = 0.45 + (i % 4) * 0.16
			kit.block(Vector3.new(0.07, tall, 0.07), foot * CFrame.new(0, tall / 2, 0), Color3.fromRGB(80, 146, 62))
			kit.ball(Vector3.new(0.36, 0.22, 0.36), foot * CFrame.new(0, tall, 0), colors[i % 4 + 1])
			kit.ball(Vector3.one * 0.15, foot * CFrame.new(0, tall + 0.1, 0.04), Color3.fromRGB(255, 190, 60))
		end
	end,
}

-- Meteors -----------------------------------------------------------------------

type Rock = {
	Mesh: string, -- its name in ReplicatedStorage.BookRocks
	Color: Color3?, -- instead of the painted rock
	Material: Enum.Material?,
	Landed: boolean?, -- lies on the ground instead of falling
}

local ROCKS: { [string]: Rock } = {
	Normal = { Mesh = "Rock1" },
	Shower = { Mesh = "Rock3" },
	Golden = { Mesh = "Rock4", Color = Color3.fromRGB(246, 190, 60) },
	Obsidian = { Mesh = "Rock1", Color = Color3.fromRGB(46, 36, 66), Material = Enum.Material.Glass, Landed = true },
	Giant = { Mesh = "Giant", Landed = true },
	Moonlit = { Mesh = "Rock3", Color = Color3.fromRGB(206, 214, 238), Material = Enum.Material.Marble },
	Frozen = { Mesh = "Rock4", Color = Color3.fromRGB(150, 216, 246), Material = Enum.Material.Ice },
	Prism = { Mesh = "Rock1", Color = Color3.fromRGB(255, 130, 225) },
}

local function rockMesh(name: string): MeshPart?
	local folder = ReplicatedStorage:FindFirstChild("BookRocks")
	local mesh = folder and (folder:FindFirstChild(name) or folder:FindFirstChild("Rock1"))
	return if mesh and mesh:IsA("MeshPart") then mesh else nil
end

local function meteor(kit: Kit, id: string, glow: Color3, hidden: boolean)
	local info = ROCKS[id] or ROCKS.Normal
	local size = if id == "Giant" then 3.7 elseif info.Landed then 2.7 else 2.15
	local middle = if info.Landed then CFrame.new(0, size * 0.32, 0) else CFrame.new(-0.55, 0.85, 0)
	local original = rockMesh(info.Mesh)
	if original then
		local mesh = original:Clone()
		local longest = math.max(mesh.Size.X, mesh.Size.Y, mesh.Size.Z)
		mesh.Size *= size * 1.1 / longest
		mesh.CFrame = middle * turn(20, 35, 10)
		if info.Color or hidden then
			mesh.TextureID = ""
			for _, item in mesh:GetChildren() do
				if item:IsA("SurfaceAppearance") then
					item:Destroy()
				end
			end
			mesh.Color = if hidden then DARK else info.Color or WHITE
			mesh.Material = if hidden then PLASTIC else info.Material or PLASTIC
		end
		kit.add(mesh)
	else
		local color = info.Color or Color3.fromRGB(104, 80, 78)
		kit.ball(Vector3.one * size * 0.94, middle, color)
		for i = 0, 9 do
			local out = middle * turn(i * 77, i * 137, 0) * CFrame.new(0, 0, size * 0.4)
			kit.block(
				Vector3.one * size * (0.3 + (i % 3) * 0.06),
				out * turn(20, 30, i * 40),
				if i % 2 == 0 then light(color, 0.08) else dark(color, 0.16)
			)
		end
	end

	if info.Landed then
		-- In its crater, with loose stones around it.
		ground(kit, Color3.fromRGB(104, 84, 78))
		for i = 0, 10 do
			local out = turn(0, i * 33, 0) * CFrame.new(0, 0.05, size * 0.5 + 0.75 + (i % 2) * 0.2)
			kit.block(
				Vector3.new(0.8, 0.5, 0.6) * (0.7 + (i % 3) * 0.2),
				out * turn(i * 20, 10, 14),
				if i % 3 == 0 then Color3.fromRGB(74, 58, 58) else Color3.fromRGB(128, 100, 88)
			)
		end
		for i = 0, if id == "Obsidian" then 4 else 6 do
			local out = turn(0, i * 57 - 50, 0) * CFrame.new(0, 0, size * 0.52)
			if id == "Obsidian" then
				kit.spike(0.34, 0.95 + (i % 2) * 0.4, out * turn(22, 0, 0), light(glow, 0.3), GLOW)
			else
				kit.ball(
					Vector3.new(0.5, 0.14, 0.5),
					out * CFrame.new(0, 0.05, 0.1),
					Color3.fromRGB(255, 140, 50),
					GLOW
				)
			end
		end
		return
	end

	-- Dark hills far below.
	for i, hill in { Vector3.new(-2.8, 2.3, -3), Vector3.new(0.6, 1.7, -3.4), Vector3.new(3.3, 2.8, -3.2) } do
		local color = DARK:Lerp(glow, if hidden then 0.06 else 0.12 + i * 0.05)
		kit.ball(Vector3.new(6.4, hill.Y, 2.4), CFrame.new(hill.X, -1.75, hill.Z), color)
	end

	-- Falling, with a tail of fire that gets thinner and clearer.
	if hidden then
		return
	end
	local away = Vector3.new(0.72, 0.66, -0.2).Unit
	local tail = CFrame.lookAt(middle.Position, middle.Position + away)
	for i = 0, 5 do
		local share = i / 5
		local wide = size * (1.02 - share * 0.72)
		kit.ball(
			Vector3.new(wide, wide, size * (1.25 + share * 0.5)),
			tail * CFrame.new(0, 0, -(0.95 + i * 0.58)),
			if id == "Prism" then Color3.fromHSV(share * 0.8, 0.5, 1) else glow:Lerp(light(glow, 0.45), 1 - share),
			{ Material = NEON, Clear = 0.5 + share * 0.36 }
		)
	end
	for i = 0, 8 do
		local side = turn(0, 0, i * 137) * Vector3.new(0.5 + (i % 3) * 0.22, 0, 0)
		local spark = tail * CFrame.new(side.X, side.Y, -(1 + i * 0.36))
		kit.block(Vector3.one * (0.1 + (i % 3) * 0.05), spark * turn(30, 40, 0), light(glow, 0.5), GLOW)
	end
end

-- Pictures ------------------------------------------------------------------------

export type Picture = {
	view: ViewportFrame,
	show: (find: Book.Find, known: boolean) -> (),
	turn: (time: number) -> (), -- looks at it from side to side
}

function BookModels.picture(parent: Instance, size: UDim2, position: UDim2): Picture
	local view = Instance.new("ViewportFrame")
	view.Name = "Picture"
	view.Size = size
	view.Position = position
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(176, 176, 196)
	view.LightColor = Color3.fromRGB(255, 246, 226)
	view.LightDirection = Vector3.new(-0.7, -1.4, -1)
	view.Parent = parent
	local camera = Instance.new("Camera")
	camera.FieldOfView = LENS
	camera.Parent = view
	view.CurrentCamera = camera
	local world: Model? = nil
	local swing = SWING

	local function look(angle: number)
		local middle = Vector3.new(0, 1.15, 0)
		local from = middle + Vector3.new(math.sin(angle), 0.3, math.cos(angle)).Unit * DISTANCE
		camera.CFrame = CFrame.lookAt(from, middle)
	end
	look(0)

	return {
		view = view,
		show = function(find, known)
			if world then
				world:Destroy()
			end
			local model = Instance.new("Model")
			world = model
			local page = Book.pageOf(find.Id)
			local kit = makeKit(model, not known)
			local ore = ORES[find.Id]
			if ore then
				ore(kit, find.Color)
			else
				meteor(kit, find.Id, find.Color, not known)
			end
			local place = if page then PLACES[page.Id] else nil
			if place then
				place(makeKit(model, false))
			end
			view.ImageColor3 = if known then WHITE else Color3.fromRGB(128, 124, 190)
			swing = if place or ROCKS[find.Id] and ROCKS[find.Id].Landed then SWING else SWING * 0.4
			model.Parent = view
			look(0)
		end,
		turn = function(time)
			look(swing * math.sin(time * 0.8))
		end,
	}
end

return BookModels

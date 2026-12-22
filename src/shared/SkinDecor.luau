--!strict
--[[
	SkinDecor: the ornaments of each pickaxe skin, built from small parts.

	SkinFinish calls SkinDecor.build after it has recolored the pickaxe. Everything
	is placed by the pickaxe's own measurements in `Kit`, so it fits all ten pickaxes.
	The handle runs along Y with its middle at 0, and the head's arms point along Z.
]]

local Cosmetics = require(script.Parent.Cosmetics)

local SkinDecor = {}

export type Kit = {
	Add: (size: Vector3, offset: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?) -> Part,
	Top: number, -- how high the head reaches
	Reach: number, -- how far each arm of the head reaches
	Grip: number, -- how thick the handle is, from its middle
	Skin: Cosmetics.Skin,
}

local M = Enum.Material
local BALL, CYLINDER, WEDGE = Enum.PartType.Ball, Enum.PartType.Cylinder, Enum.PartType.Wedge
local rgb = Color3.fromRGB
local WHITE = rgb(255, 255, 255)

local SIDES = { -1, 1 }
local QUARTER = math.pi / 2

-- Shapes ----------------------------------------------------------------------------

-- A point on top of an arm. `share` is 0 at the middle of the head and 1 at the tip.
local function arm(kit: Kit, side: number, share: number, up: number?): CFrame
	local drop = 0.14 + 0.62 * share * share
	return CFrame.new(0, kit.Top - drop + (up or 0), side * share * kit.Reach)
		* CFrame.Angles(side * share * 0.75, 0, 0)
end

-- The middle of the head's flat side, with X pointing away from the pickaxe.
local function face(kit: Kit, side: number): CFrame
	return CFrame.new(side * 0.26, kit.Top - 0.48, 0) * CFrame.Angles(0, if side < 0 then math.pi else 0, 0)
end

-- A hoop of short bars around Y, or part of one. Angles in turns (1 = all the way around).
local function hoop(
	kit: Kit,
	at: CFrame,
	radius: number,
	count: number,
	thick: number,
	color: Color3,
	material: Enum.Material,
	from: number?,
	to: number?
)
	local first, last = from or 0, to or 1
	local length = 2 * math.pi * radius * (last - first) / count * 1.12
	for i = 1, count do
		local turn = (first + (last - first) * (i - 0.5) / count) * 2 * math.pi
		local spot = at * CFrame.Angles(0, turn, 0) * CFrame.new(0, 0, radius)
		kit.Add(Vector3.new(length, thick, thick), spot, color, material)
	end
end

-- A band that winds around the handle between two heights.
local function wind(
	kit: Kit,
	low: number,
	high: number,
	turns: number,
	count: number,
	thick: number,
	colors: { Color3 },
	material: Enum.Material
)
	local radius = kit.Grip + thick * 0.2
	local around = 2 * math.pi * radius * turns / count
	local rise = (high - low) / count
	local length = math.sqrt(around * around + rise * rise) * 1.15
	local slope = math.atan2(rise, around)
	for i = 1, count do
		local turn = (i - 0.5) / count * turns * 2 * math.pi
		local spot = CFrame.new(0, low + rise * (i - 0.5), 0)
			* CFrame.Angles(0, turn, 0)
			* CFrame.new(0, 0, radius)
			* CFrame.Angles(0, 0, slope)
		kit.Add(Vector3.new(length, thick, thick), spot, colors[(i - 1) % #colors + 1], material)
	end
end

-- A flat pointed blade standing on `foot`, wide along Z.
local function blade(
	kit: Kit,
	foot: CFrame,
	tall: number,
	wide: number,
	color: Color3,
	material: Enum.Material,
	thick: number?
)
	for _, turn in { 0, math.pi } do
		kit.Add(
			Vector3.new(thick or 0.08, tall, wide / 2),
			foot * CFrame.new(0, tall / 2, 0) * CFrame.Angles(0, turn, 0) * CFrame.new(0, 0, -wide / 4),
			color,
			material,
			WEDGE
		)
	end
end

-- A leaf or petal: two blades, one up and one down.
local function leaf(kit: Kit, at: CFrame, size: number, color: Color3, material: Enum.Material)
	blade(kit, at, size * 0.62, size * 0.6, color, material, 0.05)
	blade(kit, at * CFrame.Angles(math.pi, 0, 0), size * 0.38, size * 0.6, color, material, 0.05)
end

local function ball(kit: Kit, at: CFrame, size: number, color: Color3, material: Enum.Material)
	kit.Add(Vector3.one * size, at, color, material, BALL)
end

-- A disc facing away from the pickaxe (see `face`).
local function disc(kit: Kit, at: CFrame, width: number, thick: number, color: Color3, material: Enum.Material)
	kit.Add(Vector3.new(thick, width, width), at, color, material, CYLINDER)
end

local function star(kit: Kit, at: CFrame, size: number, color: Color3)
	for i = 0, 1 do
		local turned = at * CFrame.Angles(i * math.pi / 4, 0, 0)
		kit.Add(Vector3.new(0.06, size, size), turned, color, M.Neon)
	end
end

-- The skins -------------------------------------------------------------------------

local BUILD: { [string]: (kit: Kit) -> () } = {
	SkinMoss = function(kit)
		-- A vine up the handle, with leaves, and toadstools on the head.
		local stem, light, dark = rgb(92, 122, 58), rgb(150, 196, 84), rgb(88, 142, 62)
		wind(kit, -1.3, 0.8, 2.6, 26, 0.07, { stem }, M.Grass)
		for i = 0, 8 do
			local turn = CFrame.Angles(0, i * 1.9, 0)
			local at = CFrame.new(0, -1.15 + i * 0.23, 0) * turn * CFrame.new(kit.Grip + 0.08, 0, 0)
			local tint = if i % 2 == 0 then light else dark
			leaf(kit, at * CFrame.Angles(0.5, 0, -0.9), 0.34, tint, M.Grass)
		end
		for _, side in SIDES do
			for n, share in { 0.3, 0.46, 0.62 } do
				ball(kit, arm(kit, side, share, -0.06), 0.34 - n * 0.05, if n == 2 then light else dark, M.LeafyGrass)
			end
			local foot = arm(kit, side, 0.38, 0.1)
			local up = CFrame.Angles(0, 0, QUARTER)
			kit.Add(Vector3.new(0.24, 0.1, 0.1), foot * up, rgb(240, 228, 200), M.SmoothPlastic, CYLINDER)
			disc(kit, foot * CFrame.new(0, 0.14, 0) * up, 0.34, 0.1, rgb(206, 58, 46), M.SmoothPlastic)
			disc(kit, foot * CFrame.new(0, 0.2, 0) * up, 0.22, 0.08, rgb(206, 58, 46), M.SmoothPlastic)
			for i = 0, 2 do
				local dot = CFrame.Angles(0, i * 2.1, 0) * CFrame.new(0, 0.17, 0.12)
				ball(kit, foot * dot, 0.07, WHITE, M.SmoothPlastic)
			end
			-- A daisy on each side.
			local at = face(kit, side)
			for i = 1, 6 do
				local petal = at * CFrame.Angles(i * math.pi / 3, 0, 0) * CFrame.new(0.05, 0.17, 0)
				kit.Add(Vector3.new(0.05, 0.2, 0.13), petal, WHITE, M.SmoothPlastic)
			end
			disc(kit, at * CFrame.new(0.06, 0, 0), 0.17, 0.1, rgb(255, 206, 70), M.SmoothPlastic)
		end
	end,

	SkinCopper = function(kit)
		-- Gears on both sides, rivets, and a copper pipe along the handle.
		local bright, old = rgb(226, 140, 88), kit.Skin.Glow
		for _, side in SIDES do
			local at = face(kit, side)
			disc(kit, at, 0.46, 0.12, bright, M.Metal)
			for i = 1, 8 do
				local tooth = at * CFrame.Angles(i * math.pi / 4, 0, 0) * CFrame.new(0, 0.26, 0)
				kit.Add(Vector3.new(0.11, 0.12, 0.11), tooth, bright, M.Metal)
			end
			disc(kit, at * CFrame.new(0.05, 0, 0), 0.28, 0.1, old, M.CorrodedMetal)
			disc(kit, at * CFrame.new(0.1, 0, 0), 0.11, 0.1, rgb(66, 44, 36), M.Metal)
			for n, share in { 0.26, 0.42, 0.58 } do
				local spot = arm(kit, side, share, -0.16)
				local wide = 0.36 - n * 0.03
				kit.Add(Vector3.new(wide, 0.34, 0.08), spot, if n == 2 then old else bright, M.Metal)
				for _, x in SIDES do
					ball(kit, spot * CFrame.new(x * wide / 2, 0.04, 0), 0.09, old, M.Metal)
				end
			end
		end
		local pipe = CFrame.new(kit.Grip + 0.06, -0.2, 0) * CFrame.Angles(0, 0, QUARTER)
		kit.Add(Vector3.new(1.7, 0.1, 0.1), pipe, bright, M.Metal, CYLINDER)
		for i = 0, 3 do
			local at = CFrame.new(0, -1 + i * 0.52, 0)
			hoop(kit, at, kit.Grip + 0.03, 8, 0.09, if i % 2 == 0 then old else bright, M.Metal)
			ball(kit, at * CFrame.new(kit.Grip + 0.12, 0, 0), 0.11, old, M.Metal)
		end
	end,

	SkinCandy = function(kit)
		-- A candy cane handle, lollipops on the sides and sprinkles on the arms.
		local pink, mint = rgb(244, 70, 110), kit.Skin.Glow
		wind(kit, -1.4, 0.85, 4, 40, 0.09, { pink }, M.SmoothPlastic)
		local colors = { rgb(255, 226, 92), mint, WHITE, rgb(170, 120, 255), rgb(255, 150, 70) }
		for _, side in SIDES do
			local at = face(kit, side)
			disc(kit, at, 0.62, 0.12, WHITE, M.SmoothPlastic)
			for i = 1, 14 do
				-- The swirl.
				local out = 0.03 + i * 0.017
				local spot = at * CFrame.Angles(i * 0.72, 0, 0) * CFrame.new(0.06, out, 0)
				kit.Add(Vector3.new(0.06, 0.09, 0.05 + i * 0.012), spot, pink, M.SmoothPlastic)
			end
			for i = 0, 9 do
				local share = 0.24 + i * 0.05
				local spot = arm(kit, side, share, 0.01) * CFrame.new((i % 3 - 1) * 0.1, 0, 0)
				local turned = spot * CFrame.Angles(0, i * 1.3, 0)
				kit.Add(Vector3.new(0.17, 0.06, 0.06), turned, colors[i % #colors + 1], M.SmoothPlastic, CYLINDER)
			end
			-- Icing over the shoulder of each arm.
			for i = 0, 2 do
				local drip = arm(kit, side, 0.2 + i * 0.1, -0.12) * CFrame.new(0.13, 0, 0)
				kit.Add(
					Vector3.new(0.3 - i * 0.05, 0.1, 0.1),
					drip * CFrame.Angles(0, 0, QUARTER),
					WHITE,
					M.SmoothPlastic,
					CYLINDER
				)
			end
		end
		ball(kit, CFrame.new(0, kit.Top + 0.04, 0), 0.34, rgb(214, 30, 62), M.SmoothPlastic) -- the cherry
		local stalk = CFrame.new(0, kit.Top + 0.28, 0.04) * CFrame.Angles(0.35, 0, 0)
		kit.Add(Vector3.new(0.04, 0.24, 0.04), stalk, rgb(96, 132, 60), M.SmoothPlastic)
	end,

	SkinMidnight = function(kit)
		-- A crescent moon on each side, stars on the arms and silver thread.
		local silver, night = rgb(214, 224, 248), rgb(52, 66, 130)
		for _, side in SIDES do
			local at = face(kit, side)
			disc(kit, at, 0.64, 0.1, night, M.Metal)
			for i = -4, 4 do
				local tall = 0.17 - math.abs(i) * 0.03
				local spot = at * CFrame.Angles(i * 0.33, 0, 0) * CFrame.new(0.07, 0, -0.18)
				kit.Add(Vector3.new(0.06, 0.09, tall), spot, silver, M.Neon)
			end
			star(kit, at * CFrame.new(0.07, 0.06, 0.1), 0.09, WHITE)
			for i, share in { 0.28, 0.42, 0.56, 0.68 } do
				for _, x in SIDES do
					local spot = arm(kit, side, share, -0.14 - (i % 2) * 0.05)
						* CFrame.new(x * (0.15 - i * 0.012), 0, 0)
					star(kit, spot, if i % 2 == 0 then 0.06 else 0.1, silver)
				end
			end
		end
		wind(kit, -1.25, 0.7, 3, 30, 0.05, { silver, silver, rgb(120, 140, 200) }, M.Metal)
		hoop(kit, CFrame.new(0, 0.75, 0), kit.Grip + 0.07, 10, 0.07, silver, M.Metal)
		star(kit, CFrame.new(0, kit.Top + 0.24, 0), 0.2, WHITE)
		star(kit, CFrame.new(0, kit.Top + 0.24, 0) * CFrame.Angles(0, QUARTER, 0), 0.2, WHITE)
	end,

	SkinEmber = function(kit)
		-- Flames along the head, coals in it, and embers winding up the handle.
		local red, orange, yellow = rgb(232, 60, 24), rgb(255, 136, 36), rgb(255, 220, 96)
		for i = -5, 5 do
			local side = if i < 0 then -1 else 1
			local share = math.abs(i) * 0.12
			local tall = (0.62 - math.abs(i) * 0.075) * (if i % 2 == 0 then 1 else 0.72)
			local foot = arm(kit, side, share, -0.08) * CFrame.Angles(side * 0.2, 0, 0)
			blade(kit, foot, tall, 0.24, red, M.Neon, 0.1)
			blade(kit, foot, tall * 0.72, 0.17, orange, M.Neon, 0.14)
			blade(kit, foot, tall * 0.42, 0.1, yellow, M.Neon, 0.18)
		end
		for _, side in SIDES do
			local at = face(kit, side)
			for i = 1, 7 do
				local spot = at * CFrame.Angles(i * 0.9, 0, 0) * CFrame.new(0, 0.2, 0) * CFrame.Angles(i, 0.3, 0.2)
				kit.Add(Vector3.one * 0.17, spot, rgb(46, 38, 38), M.Slate)
			end
			ball(kit, at, 0.3, orange, M.Neon)
			ball(kit, at * CFrame.new(0.06, 0, 0), 0.22, yellow, M.Neon)
			for i, share in { 0.32, 0.48, 0.62 } do
				local coal = arm(kit, side, share, -0.2) * CFrame.Angles(i, 0.4, i * 0.6)
				kit.Add(Vector3.new(0.36, 0.13, 0.13), coal, rgb(46, 38, 38), M.Slate)
			end
		end
		wind(kit, -1.2, 0.7, 1.6, 18, 0.06, { orange, red, yellow }, M.Neon)
	end,

	SkinGlacier = function(kit)
		-- Icicles under the arms, snow on top and frozen shards around the grip.
		local ice, pale, snow = rgb(140, 214, 250), rgb(214, 246, 255), rgb(246, 252, 255)
		for _, side in SIDES do
			for i = 0, 5 do
				local share = 0.24 + i * 0.09
				local long = if i % 2 == 0 then 0.44 - i * 0.04 else 0.24
				local spot = arm(kit, side, share, -0.24)
				local down = CFrame.new(spot.Position) * CFrame.Angles(math.pi, 0, 0)
				blade(kit, down, long, 0.12, if i % 2 == 0 then ice else pale, M.Glass, 0.1)
				ball(kit, arm(kit, side, share, -0.03), 0.32 - i * 0.025, snow, M.Sand)
			end
			-- A snowflake on each side.
			local at = face(kit, side)
			disc(kit, at, 0.62, 0.08, rgb(70, 130, 196), M.Glass)
			for i = 0, 2 do
				local bar = at * CFrame.new(0.06, 0, 0) * CFrame.Angles(i * math.pi / 3, 0, 0)
				kit.Add(Vector3.new(0.06, 0.52, 0.05), bar, snow, M.Neon)
				for _, up in SIDES do
					local tick = bar * CFrame.new(0, up * 0.17, 0)
					for _, lean in SIDES do
						local tilted = tick * CFrame.Angles(lean * 0.8, 0, 0) * CFrame.new(0, up * 0.05, 0)
						kit.Add(Vector3.new(0.05, 0.12, 0.035), tilted, snow, M.Neon)
					end
				end
			end
		end
		for i = 0, 7 do
			local turn = CFrame.new(0, 0.72 - (i % 2) * 0.12, 0) * CFrame.Angles(0, i * math.pi / 4, 0)
			local foot = turn * CFrame.new(0, 0, kit.Grip) * CFrame.Angles(0.7, 0, 0)
			blade(kit, foot, 0.36 - (i % 2) * 0.1, 0.12, if i % 2 == 0 then ice else pale, M.Glass)
		end
		wind(kit, -1.3, 0.4, 2, 20, 0.05, { pale }, M.Glass)
	end,

	SkinGilded = function(kit)
		-- A crown on top, a big cut ruby on each side and gold rope down the handle.
		local gold, deep, ruby = rgb(255, 206, 84), rgb(204, 146, 40), rgb(228, 40, 66)
		local rim = CFrame.new(0, kit.Top + 0.06, 0)
		hoop(kit, rim, 0.32, 12, 0.11, gold, M.Metal)
		hoop(kit, rim * CFrame.new(0, -0.08, 0), 0.34, 12, 0.05, deep, M.Metal)
		for i = 1, 6 do
			local spot = rim * CFrame.Angles(0, i * math.pi / 3, 0) * CFrame.new(0, 0.04, 0.32)
			blade(kit, spot * CFrame.Angles(0, QUARTER, 0), 0.3, 0.24, gold, M.Metal, 0.07)
			ball(kit, spot * CFrame.new(0, 0.33, 0), 0.1, if i % 2 == 0 then ruby else WHITE, M.Neon)
		end
		for _, side in SIDES do
			local at = face(kit, side)
			disc(kit, at, 0.6, 0.1, gold, M.Metal)
			for i = 1, 10 do
				ball(kit, at * CFrame.Angles(i * math.pi / 5, 0, 0) * CFrame.new(0.05, 0.27, 0), 0.08, deep, M.Metal)
			end
			for i = 0, 1 do
				local cut = at * CFrame.new(0.06 + i * 0.04, 0, 0) * CFrame.Angles(math.pi / 4, 0, 0)
				local size = 0.28 - i * 0.1
				kit.Add(Vector3.new(0.1, size, size), cut, if i == 0 then ruby else rgb(255, 128, 146), M.Glass)
			end
			for i, share in { 0.28, 0.43, 0.58 } do
				local spot = arm(kit, side, share, -0.02)
				local size = 0.2 - i * 0.02
				ball(kit, spot, size, ruby, M.Neon)
				disc(kit, spot * CFrame.Angles(0, 0, QUARTER), size * 1.5, 0.08, gold, M.Metal)
			end
		end
		wind(kit, -1.25, 0.65, 3, 24, 0.07, { gold, deep }, M.Metal)
		for _, y in { -1.32, 0.76 } do
			hoop(kit, CFrame.new(0, y, 0), kit.Grip + 0.06, 10, 0.12, gold, M.Metal)
		end
	end,

	SkinToxic = function(kit)
		-- Slime running over the head and down the handle, with bubbles and a warning sign.
		local slime, bright, black = rgb(104, 224, 44), rgb(196, 255, 110), rgb(30, 32, 30)
		for _, side in SIDES do
			for i = 0, 5 do
				local spot = arm(kit, side, 0.16 + i * 0.1, -0.02)
				ball(kit, spot, 0.34 - i * 0.025, slime, M.Neon)
				if i < 5 then
					local long = 0.3 + (i * 7 % 5) * 0.08
					local drip = CFrame.new(spot.Position + Vector3.new(0.15, -long / 2, 0))
					kit.Add(Vector3.new(long, 0.09, 0.09), drip * CFrame.Angles(0, 0, QUARTER), slime, M.Neon, CYLINDER)
					ball(kit, drip * CFrame.new(0, -long / 2, 0), 0.14, slime, M.Neon)
				end
			end
			local at = face(kit, side)
			disc(kit, at, 0.64, 0.1, rgb(255, 214, 40), M.SmoothPlastic)
			disc(kit, at * CFrame.new(0.03, 0, 0), 0.54, 0.1, black, M.SmoothPlastic)
			for i = 0, 2 do
				local wing = at * CFrame.Angles(i * 2 * math.pi / 3, 0, 0) * CFrame.new(0.09, 0.07, 0)
				blade(
					kit,
					wing * CFrame.new(0, 0.17, 0) * CFrame.Angles(math.pi, 0, 0),
					0.17,
					0.24,
					bright,
					M.Neon,
					0.06
				)
			end
			disc(kit, at * CFrame.new(0.1, 0, 0), 0.09, 0.06, bright, M.Neon)
		end
		for i, spot in { { 0.1, 0.16, 0.1 }, { -0.1, 0.3, -0.12 }, { 0.06, 0.48, 0.02 }, { -0.04, 0.62, 0.16 } } do
			ball(kit, CFrame.new(spot[1], kit.Top + spot[2], spot[3]), 0.22 - i * 0.035, bright, M.Glass)
		end
		wind(kit, -0.3, 0.8, 1.5, 16, 0.08, { slime }, M.Neon)
		for i = 0, 3 do
			local at = CFrame.new(0, -1.25 + i * 0.13, 0)
			hoop(kit, at, kit.Grip + 0.04, 8, 0.12, if i % 2 == 0 then rgb(255, 214, 40) else black, M.SmoothPlastic)
		end
	end,

	SkinThunder = function(kit)
		-- Lightning bolts on the sides and arms, a storm cloud on top and charged coils.
		local yellow, pale, cloud = rgb(255, 226, 60), rgb(255, 250, 200), rgb(96, 106, 142)
		for i, spot in
			{ { 0, 0.06, 0.46 }, { 0.3, 0, 0.38 }, { -0.3, 0, 0.38 }, { 0.14, 0.2, 0.36 }, { -0.16, 0.17, 0.32 } }
		do
			local shade = cloud:Lerp(WHITE, (i % 3) * 0.12)
			ball(kit, CFrame.new(0, kit.Top + spot[2] + 0.04, spot[1]), spot[3], shade, M.SmoothPlastic)
		end
		local function bolt(at: CFrame, size: number)
			-- Three slanted bars, like a Z on its side.
			for i, bar in { { 0.24, 0.05, 0.42, 0.42 }, { 0, 0, 0.3, -1.15 }, { -0.24, -0.05, 0.42, 0.42 } } do
				local spot = at * CFrame.new(0, bar[1] * size, bar[2] * size) * CFrame.Angles(bar[4], 0, 0)
				local wide = if i == 2 then 0.1 else 0.13
				kit.Add(Vector3.new(0.08, bar[3] * size, wide * size), spot, yellow, M.Neon)
			end
		end
		for _, side in SIDES do
			local at = face(kit, side)
			disc(kit, at, 0.66, 0.08, rgb(40, 46, 78), M.DiamondPlate)
			hoop(kit, at * CFrame.Angles(0, 0, QUARTER), 0.33, 12, 0.07, yellow, M.Neon)
			bolt(at * CFrame.new(0.07, 0, 0), 0.62)
			for i, share in { 0.3, 0.5, 0.68 } do
				local spot = arm(kit, side, share, 0.18 - i * 0.02)
				bolt(spot * CFrame.Angles(side * 0.5, 0, 0), 0.62 - i * 0.1)
				kit.Add(Vector3.new(0.34 - i * 0.03, 0.3, 0.06), arm(kit, side, share - 0.05, -0.15), pale, M.Neon)
			end
		end
		for i = 0, 5 do
			local y = 0.78 - i * 0.13
			hoop(kit, CFrame.new(0, y, 0), kit.Grip + 0.05, 8, 0.06, if i % 2 == 0 then yellow else cloud, M.Metal)
		end
		wind(kit, -1.3, -0.1, 1.4, 14, 0.06, { yellow, pale }, M.Neon)
	end,

	SkinRose = function(kit)
		-- A rose on each side, petals along the arms and a thorny stem around the handle.
		local deep, pink, pale, green = rgb(214, 54, 122), rgb(255, 130, 186), rgb(255, 206, 228), rgb(86, 140, 84)
		for _, side in SIDES do
			local at = face(kit, side)
			for _, lean in { 2.2, 4.1 } do
				leaf(kit, at * CFrame.Angles(lean, 0, 0) * CFrame.new(-0.02, 0.32, 0), 0.4, green, M.Grass)
			end
			for ringIndex, row in { { 7, 0.27, 0.27, pale }, { 6, 0.18, 0.22, pink }, { 4, 0.09, 0.16, deep } } do
				local count, out, size, color = row[1] :: number, row[2] :: number, row[3] :: number, row[4] :: any
				for i = 1, count do
					local turn = at * CFrame.Angles((i + ringIndex * 0.4) * 2 * math.pi / count, 0, 0)
					local petal = turn * CFrame.new(0.02 + ringIndex * 0.05, out, 0) * CFrame.Angles(0, 0, 0.45)
					kit.Add(Vector3.new(0.07, size, size), petal, color, M.SmoothPlastic, CYLINDER)
				end
			end
			ball(kit, at * CFrame.new(0.2, 0, 0), 0.13, deep, M.Neon)
			for i = 0, 2 do
				local spot = arm(kit, side, 0.32 + i * 0.14, -0.04) * CFrame.new((i % 2 - 0.5) * 0.16, 0, 0)
				local petal = spot * CFrame.Angles(side * 0.9, i * 1.1, 0)
				leaf(kit, petal, 0.3 - i * 0.02, if i % 2 == 0 then pink else pale, M.SmoothPlastic)
			end
		end
		wind(kit, -1.3, 0.8, 2.4, 18, 0.07, { green }, M.Grass)
		for i = 0, 6 do
			local at = CFrame.new(0, -1.1 + i * 0.28, 0) * CFrame.Angles(0, i * 2.2, 0) * CFrame.new(kit.Grip, 0, 0)
			if i % 2 == 0 then
				leaf(kit, at * CFrame.new(0.06, 0, 0) * CFrame.Angles(0.4, 0, -0.9), 0.3, green, M.Grass)
			else
				blade(kit, at * CFrame.Angles(0, 0, -1.2), 0.18, 0.1, deep, M.SmoothPlastic)
			end
		end
	end,

	SkinSupernova = function(kit)
		-- A burst of rays behind the head, a white-hot core and rings thrown outward.
		local core, orange, red = rgb(255, 250, 220), rgb(255, 170, 60), rgb(255, 84, 40)
		local middle = CFrame.new(0, kit.Top - 0.4, 0)
		for i = 0, 15 do
			local turn = middle * CFrame.Angles(i * math.pi / 8, 0, 0)
			local long = if i % 2 == 0 then 0.62 else 0.38
			local color = if i % 4 == 0 then core elseif i % 2 == 0 then orange else red
			blade(kit, turn * CFrame.new(0, 0.34, 0), long, 0.17, color, M.Neon, 0.07)
		end
		for _, side in SIDES do
			local at = face(kit, side)
			disc(kit, at, 0.66, 0.08, red, M.Neon)
			disc(kit, at * CFrame.new(0.03, 0, 0), 0.52, 0.08, orange, M.Neon)
			ball(kit, at, 0.36, core, M.Neon)
			for i = 0, 3 do
				local spot = arm(kit, side, 0.42 + i * 0.1, 0.02)
				blade(
					kit,
					spot * CFrame.Angles(side * 0.8, 0, 0),
					0.36 - i * 0.05,
					0.13,
					if i % 2 == 0 then orange else core,
					M.Neon
				)
			end
		end
		for i, tilt in { 0.35, -0.35 } do
			local at = CFrame.new(0, 0.42 - i * 0.12, 0) * CFrame.Angles(tilt, 0, tilt * 0.6)
			hoop(kit, at, 0.42, 16, 0.045, if i == 1 then core else orange, M.Neon)
		end
		wind(kit, -1.3, 0.1, 2, 20, 0.06, { orange, red, core }, M.Neon)
	end,

	SkinGalaxy = function(kit)
		-- A spiral galaxy on each side, a ringed planet in orbit and stars up the handle.
		local cyan, violet, pink = kit.Skin.Glow, rgb(150, 92, 255), rgb(255, 120, 220)
		for _, side in SIDES do
			local at = face(kit, side)
			disc(kit, at, 0.72, 0.08, rgb(26, 20, 66), M.Foil)
			hoop(kit, at * CFrame.Angles(0, 0, QUARTER), 0.36, 10, 0.05, violet, M.Neon)
			for armIndex = 0, 1 do
				for i = 1, 8 do
					local spot = at
						* CFrame.Angles(armIndex * math.pi + i * 0.42, 0, 0)
						* CFrame.new(0.06, 0.04 + i * 0.034, 0)
					local color = if i < 4 then WHITE elseif i < 6 then cyan else pink
					ball(kit, spot, 0.13 - i * 0.008, color, M.Neon)
				end
			end
			ball(kit, at * CFrame.new(0.05, 0, 0), 0.16, WHITE, M.Neon)
			for i = 0, 5 do
				local x = if i % 2 == 0 then 0.13 else -0.13
				local spot = arm(kit, side, 0.26 + i * 0.08, -0.12 - (i % 3) * 0.05) * CFrame.new(x, 0, 0)
				star(kit, spot, 0.06 + (i % 3) * 0.02, if i % 3 == 0 then pink else cyan)
			end
		end
		-- The orbit around the neck, with two planets on it.
		local orbit = CFrame.new(0, kit.Top - 1.35, 0) * CFrame.Angles(0.3, 0, 0.2)
		hoop(kit, orbit, 0.5, 14, 0.03, violet, M.Neon)
		local planet = orbit * CFrame.Angles(0, 0.9, 0) * CFrame.new(0, 0, 0.5)
		ball(kit, planet, 0.24, pink, M.SmoothPlastic)
		hoop(kit, planet * CFrame.Angles(0.5, 0, 0.3), 0.2, 12, 0.03, rgb(255, 226, 150), M.Neon)
		ball(kit, orbit * CFrame.Angles(0, 3.6, 0) * CFrame.new(0, 0, 0.5), 0.16, cyan, M.SmoothPlastic)
		wind(kit, -1.3, 0.1, 2.2, 18, 0.055, { violet, cyan, violet, pink }, M.Neon)
	end,

	SkinMeteorHeart = function(kit)
		-- A glowing heart in a gold claw on each side, cracks of light along the arms and
		-- bits of the meteor still circling the neck.
		local glow, pale, gold = kit.Skin.Glow, rgb(206, 255, 246), rgb(255, 196, 76)
		local rock, dark = rgb(104, 96, 122), rgb(50, 46, 64)
		for _, side in SIDES do
			local at = face(kit, side)
			disc(kit, at, 0.7, 0.1, dark, M.Basalt)
			hoop(kit, at * CFrame.Angles(0, 0, QUARTER), 0.34, 12, 0.08, gold, M.Metal)
			ball(kit, at * CFrame.new(0.02, 0, 0), 0.48, glow, M.Neon)
			ball(kit, at * CFrame.new(0.16, 0.05, 0.05), 0.24, pale, M.Neon)
			for i = 0, 6 do
				local claw = at * CFrame.Angles(i * 2 * math.pi / 7, 0, 0) * CFrame.new(0.08, 0.36, 0)
				blade(kit, claw * CFrame.Angles(math.pi, 0, -0.35), 0.17, 0.11, gold, M.Metal, 0.09)
			end
			for i = 0, 4 do
				-- Rough lumps along the arm, with light between them.
				local share = 0.24 + i * 0.11
				local size = 0.25 - i * 0.025
				local lump = arm(kit, side, share, -0.05) * CFrame.Angles(i * 1.3, i * 0.7, 0.4)
				kit.Add(Vector3.new(size * 1.2, size, size * 0.8), lump, if i % 2 == 0 then rock else dark, M.Basalt)
				local crack = arm(kit, side, share + 0.05, -0.17)
					* CFrame.Angles(if i % 2 == 0 then 0.6 else -0.6, 0, 0)
				kit.Add(Vector3.new(0.34 - i * 0.03, 0.2, 0.035), crack, glow, M.Neon)
			end
			for i = 0, 1 do
				local foot = arm(kit, side, 0.3 + i * 0.2, 0.02) * CFrame.Angles(side * 0.35, 0, 0)
				blade(kit, foot, 0.42 - i * 0.12, 0.15, if i == 0 then glow else pale, M.Neon, 0.1)
			end
		end
		-- The ring of rocks, tilted.
		local orbit = CFrame.new(0, kit.Top - 1.3, 0) * CFrame.Angles(0.24, 0, 0.16)
		hoop(kit, orbit, 0.54, 18, 0.025, pale, M.Neon)
		for i = 0, 6 do
			local size = 0.12 + (i * 3 % 4) * 0.035
			local spot = orbit * CFrame.Angles(0, i * 0.9, 0) * CFrame.new(0, 0, 0.54) * CFrame.Angles(i, i * 2, 0)
			kit.Add(
				Vector3.new(size, size * 0.8, size * 1.1),
				spot,
				if i % 3 == 0 then glow else rock,
				if i % 3 == 0 then M.Neon else M.Basalt
			)
		end
		wind(kit, -1.25, 0.65, 2.4, 24, 0.07, { gold, gold, glow }, M.Metal)
		for _, y in { -1.32, 0.76 } do
			hoop(kit, CFrame.new(0, y, 0), kit.Grip + 0.06, 10, 0.11, gold, M.Metal)
		end
	end,

	SkinRocketeer = function(kit)
		-- A porthole on each side, red stripes and nose cones on the arms, and fins with a
		-- burning engine at the foot of the handle.
		local red, steel, dark = kit.Skin.Grip, rgb(150, 160, 176), rgb(58, 64, 78)
		local flame, hot = kit.Skin.Glow, rgb(255, 236, 160)
		for _, side in SIDES do
			local at = face(kit, side)
			disc(kit, at, 0.74, 0.1, dark, M.Metal)
			hoop(kit, at * CFrame.Angles(0, 0, QUARTER), 0.35, 14, 0.1, steel, M.Metal)
			disc(kit, at * CFrame.new(0.05, 0, 0), 0.58, 0.08, rgb(70, 178, 240), M.Neon)
			ball(kit, at * CFrame.new(0.08, 0.13, 0.12), 0.13, WHITE, M.Neon)
			for i = 0, 7 do
				local bolt = at * CFrame.Angles(i * math.pi / 4, 0, 0) * CFrame.new(0.08, 0.35, 0)
				ball(kit, bolt, 0.075, WHITE, M.Metal)
			end
			for i = 0, 2 do
				local stripe = arm(kit, side, 0.34 + i * 0.16, -0.14)
				kit.Add(
					Vector3.new(0.34 - i * 0.04, 0.36 - i * 0.05, 0.1),
					stripe,
					if i == 1 then dark else red,
					M.SmoothPlastic
				)
			end
			blade(
				kit,
				arm(kit, side, 0.86, -0.1) * CFrame.Angles(side * QUARTER, 0, 0),
				0.5,
				0.3,
				red,
				M.SmoothPlastic,
				0.2
			)
		end
		for i = 0, 3 do
			local turn = CFrame.Angles(0, i * QUARTER, 0)
			local fin = CFrame.new(0, -1.42, 0) * turn * CFrame.new(0, 0, kit.Grip + 0.14)
			kit.Add(Vector3.new(0.07, 0.62, 0.34), fin * CFrame.Angles(0, math.pi, 0), red, M.SmoothPlastic, WEDGE)
			kit.Add(Vector3.new(0.08, 0.08, 0.36), fin * CFrame.new(0, -0.33, 0), WHITE, M.SmoothPlastic)
		end
		for _, y in { -1.02, 0.7 } do
			hoop(kit, CFrame.new(0, y, 0), kit.Grip + 0.05, 10, 0.1, steel, M.Metal)
		end
		-- The engine bell and its flame.
		for i = 0, 2 do
			hoop(kit, CFrame.new(0, -1.66 - i * 0.08, 0), kit.Grip * (0.8 + i * 0.25), 10, 0.1, dark, M.Metal)
		end
		for i = 0, 2 do
			local down = CFrame.new(0, -1.78, 0) * CFrame.Angles(0, i * math.pi / 3, 0) * CFrame.Angles(math.pi, 0, 0)
			blade(kit, down, 0.72, 0.36, flame, M.Neon, 0.07)
			blade(kit, down, 0.42, 0.22, hot, M.Neon, 0.1)
		end
		wind(kit, -0.95, 0.62, 2, 20, 0.06, { WHITE, steel }, M.SmoothPlastic)
	end,

	SkinOvertime = function(kit)
		-- A clock on each side with a mark for every prize, brass gears along the arms and
		-- an hourglass at the foot of the handle.
		local glow, brass, dark = kit.Skin.Glow, rgb(222, 168, 76), rgb(38, 34, 40)
		local ivory, sand = rgb(248, 238, 214), rgb(255, 214, 130)
		for _, side in SIDES do
			local at = face(kit, side)
			disc(kit, at, 0.84, 0.1, dark, M.Metal)
			disc(kit, at * CFrame.new(0.04, 0, 0), 0.72, 0.08, ivory, M.SmoothPlastic)
			hoop(kit, at * CFrame.Angles(0, 0, QUARTER), 0.41, 16, 0.12, brass, M.Metal)
			for i = 0, 11 do
				local long = if i % 3 == 0 then 0.12 else 0.07
				local mark = at * CFrame.Angles(i * math.pi / 6, 0, 0) * CFrame.new(0.09, 0.27, 0)
				kit.Add(Vector3.new(0.03, long, 0.035), mark, dark, M.SmoothPlastic)
			end
			for _, hand in { { turn = 0.18, long = 0.27, wide = 0.05 }, { turn = -1.05, long = 0.19, wide = 0.07 } } do
				local spot = at * CFrame.Angles(hand.turn, 0, 0) * CFrame.new(0.11, hand.long / 2, 0)
				kit.Add(Vector3.new(0.03, hand.long, hand.wide), spot, rgb(196, 52, 40), M.SmoothPlastic)
			end
			ball(kit, at * CFrame.new(0.12, 0, 0), 0.11, brass, M.Metal)
			for i = 0, 1 do
				-- Gears: a wheel with teeth and a lit hub, seen from both sides.
				local wheel = arm(kit, side, 0.42 + i * 0.27, -0.12) * CFrame.Angles(i * 0.3, 0, 0)
				local size = 0.44 - i * 0.12
				disc(kit, wheel, size, 0.3 - i * 0.06, brass, M.Metal)
				disc(kit, wheel, size * 0.42, 0.34 - i * 0.06, glow, M.Neon)
				for tooth = 0, 7 do
					local spot = wheel * CFrame.Angles(tooth * math.pi / 4, 0, 0) * CFrame.new(0, size / 2, 0)
					kit.Add(Vector3.new(0.24 - i * 0.05, 0.1, 0.1), spot, brass, M.Metal)
				end
			end
		end
		for _, y in { -1.36, -2.02 } do
			disc(kit, CFrame.new(0, y, 0) * CFrame.Angles(0, 0, QUARTER), kit.Grip * 2 + 0.3, 0.08, brass, M.Metal)
		end
		ball(kit, CFrame.new(0, -1.54, 0), 0.3, ivory, M.Glass)
		ball(kit, CFrame.new(0, -1.84, 0), 0.3, ivory, M.Glass)
		ball(kit, CFrame.new(0, -1.87, 0), 0.24, sand, M.Neon)
		for i = 0, 3 do
			local post = CFrame.Angles(0, (i + 0.5) * QUARTER, 0) * CFrame.new(0, -1.69, kit.Grip + 0.08)
			kit.Add(Vector3.new(0.05, 0.62, 0.05), post, brass, M.Metal)
		end
		wind(kit, -1.15, 0.6, 2.2, 22, 0.065, { brass, brass, dark }, M.Metal)
		for _, y in { -1.24, 0.7 } do
			hoop(kit, CFrame.new(0, y, 0), kit.Grip + 0.05, 10, 0.1, brass, M.Metal)
		end
	end,
}

-- Adds the ornaments. Returns false for a skin that has none of its own.
function SkinDecor.build(kit: Kit): boolean
	local build = BUILD[kit.Skin.Id]
	if build == nil then
		return false
	end
	build(kit)
	return true
end

return SkinDecor

--!strict
--[[
	CosmeticPicture: 3D pictures of skins, trails, paint, drones and the Star Crate, for
	the Skin Stall screen.

	Skins and trails are shown on the pickaxe the player holds, which the server keeps in
	ReplicatedStorage.SkinModels. The crate is a copy of the one at the stall
	(ReplicatedStorage.StarCrate). Those can be missing for a moment after joining: the
	picture then shows a flat pickaxe and keeps trying.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Drones = require(ReplicatedStorage.Shared.Drones)
local SkinFinish = require(ReplicatedStorage.Shared.SkinFinish)
local DroneModel = require(script.Parent.DroneModel)
local Gear = require(script.Parent.Gear)
local Ui = require(script.Parent.Ui)

local CosmeticPicture = {}

local player = Players.LocalPlayer
local M = Enum.Material
local rgb = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)
local LENS = 30 -- degrees
local TRY_EVERY = 0.4 -- seconds, while a model isn't there yet

-- Where the camera stands. Angles are in degrees, lengths in studs.
type Pose = {
	Middle: Vector3, -- what it looks at
	Away: number,
	Yaw: number, -- 0 looks from +Z, 90 from +X
	Pitch: number,
	Roll: number,
	Sway: number, -- how far it swings to each side when turning
}
type Shown = { Model: Model, Pose: Pose, Lid: ((open: number) -> ())? }

export type Picture = {
	Frame: Frame,
	-- "Crate" or a cosmetic. `plain` leaves out the small ornaments of a skin.
	show: (what: Cosmetics.Item | "Crate", plain: boolean?) -> (),
	turn: (clock: number) -> (), -- call it every frame to move the camera
	setLid: (open: number) -> (), -- of a crate on show: 0 = shut, 1 = wide open, as it stands at the stall
}

local function newPart(
	parent: Instance,
	size: Vector3,
	at: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = material or M.SmoothPlastic
	p.Shape = shape or Enum.PartType.Block
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Puts the handle in the middle, upright, and every part where it belongs. Welds don't
-- move parts in a ViewportFrame.
local function settle(model: Model, handle: BasePart)
	local home = handle.CFrame:Inverse()
	local places: { [BasePart]: CFrame } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") and places[item] == nil then
			places[item] = home * item.CFrame
		elseif item:IsA("Weld") and item.Part0 == handle then
			local held = item.Part1
			if held then
				places[held] = item.C0 * item.C1:Inverse()
			end
		end
	end
	for _, item in model:GetDescendants() do
		if item:IsA("JointInstance") or item:IsA("WeldConstraint") or item:IsA("ParticleEmitter") then
			item:Destroy()
		end
	end
	for part, place in places do
		part.Anchored = true
		part.CFrame = place
	end
end

-- The pickaxe the player holds, ready for a skin.
local function heldPickaxe(): Model?
	local models = ReplicatedStorage:FindFirstChild("SkinModels") -- see PickaxeService
	local equipped = player:GetAttribute("EquippedPickaxe")
	local original = if models and typeof(equipped) == "string" then models:FindFirstChild(equipped) else nil
	if original and original:IsA("Model") and original.PrimaryPart then
		return original:Clone()
	end
	return nil
end

-- `close` looks at the head only, for small pictures.
local function skinned(skin: Cosmetics.Skin, plain: boolean, close: boolean): Shown?
	local model = heldPickaxe()
	local handle = model and model.PrimaryPart
	if model == nil or handle == nil then
		return nil
	end
	SkinFinish.apply(model, skin)
	if not plain then
		SkinFinish.decorate(model, skin)
	end
	settle(model, handle)
	local long = handle.Size.Y
	return {
		Model = model,
		Pose = {
			Middle = Vector3.new(0, long * (if close then 0.32 else 0.15), 0),
			Away = long * (if close then 1.75 else 2.4),
			Yaw = 64,
			Pitch = -8,
			Roll = 34,
			Sway = 48,
		},
	}
end

-- The pickaxe in the middle of a swing, with the trail behind it.
local function swinging(trail: Cosmetics.Trail): Shown?
	local equipped = player:GetAttribute("EquippedPickaxe")
	local worn = player:GetAttribute("WornSkin")
	local skin = if typeof(worn) == "string" then Cosmetics.skin(worn) else nil
	local model = if skin == nil and typeof(equipped) == "string" then Gear.pickaxe(equipped) else nil
	if model == nil then
		model = heldPickaxe()
		if model and skin then
			SkinFinish.apply(model, skin)
		end
	end
	local handle = model and model.PrimaryPart
	if model == nil or handle == nil then
		return nil
	end
	settle(model, handle)

	-- A band that bends around the hand and gets thinner, with a bright core.
	local long = handle.Size.Y
	local hand = CFrame.new(0, -long * 0.4, 0)
	local reach = long * 0.86 -- from the hand to the head
	local sweep = math.rad(math.min(150, 96 + trail.Length * 22))
	local steps = 26
	local band = Instance.new("Folder")
	band.Name = "Trail"
	band.Parent = model
	local step = 2 * reach * 1.25 * math.tan(sweep / steps / 2) * 1.04
	for i = 1, steps do
		local t = (i - 0.5) / steps
		local at = t * (#trail.Colors - 1) + 1
		local from = trail.Colors[math.floor(at)]
		local color = from:Lerp(trail.Colors[math.min(#trail.Colors, math.floor(at) + 1)], at % 1)
		local turn = hand * CFrame.Angles(-(0.12 + t * sweep), 0, 0)
		local wide = long * (0.6 - 0.46 * t)
		for layer, share in { 1, 0.36 } do
			local size = Vector3.new(long * 0.012 * layer, wide * share, step)
			local ribbon =
				newPart(band, size, turn * CFrame.new(0, reach, 0), color:Lerp(WHITE, (layer - 1) * 0.55), M.Neon)
			ribbon.Transparency = math.min(0.95, 0.12 + t * t * 0.8)
			ribbon.CastShadow = false
		end
	end
	local random = Random.new(7)
	for i = 1, 16 do
		local angle = -(0.2 + random:NextNumber() * sweep)
		local out = reach + long * random:NextNumber(-0.42, 0.42)
		local size = Vector3.one * long * random:NextNumber(0.018, 0.05)
		local color = trail.Colors[i % #trail.Colors + 1]:Lerp(WHITE, 0.45)
		local place = hand * CFrame.Angles(angle, 0, 0) * CFrame.new(long * random:NextNumber(-0.1, 0.1), out, 0)
		newPart(band, size, place * CFrame.Angles(i, i * 2, 0), color, M.Neon)
	end
	return {
		Model = model,
		Pose = {
			Middle = Vector3.new(0, long * 0.05, long * -0.36),
			Away = long * 3.5,
			Yaw = 78,
			Pitch = -4,
			Roll = 0,
			Sway = 20,
		},
	}
end

-- A small model of the warehouse. Its door looks to +Z.
local function warehouse(paint: Cosmetics.Paint, close: boolean): Shown
	local model = Instance.new("Model")
	local wide, tall, deep, peak = 6, 2.6, 7.4, 1.25
	local dark, steel, glass = rgb(44, 48, 60), rgb(150, 158, 172), rgb(255, 226, 150)
	local rib = paint.Wall:Lerp(Color3.new(), 0.16)
	local function add(size: Vector3, at: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
		return newPart(model, size, at, color, material, shape)
	end
	local function box(sx: number, sy: number, sz: number, x: number, y: number, z: number, color: Color3): Part
		return add(Vector3.new(sx, sy, sz), CFrame.new(x, y, z), color)
	end

	-- A round lawn with a yard, a road and a few trees.
	local lawn = CFrame.new(0, -0.36, 0) * CFrame.Angles(0, 0, math.pi / 2)
	add(Vector3.new(0.5, 16, 16), lawn, rgb(104, 176, 84), M.Grass, Enum.PartType.Cylinder)
	add(Vector3.new(0.9, 15.4, 15.4), lawn * CFrame.new(-0.6, 0, 0), rgb(120, 84, 58), nil, Enum.PartType.Cylinder)
	box(wide + 1.6, 0.16, deep + 1.8, 0, -0.06, 0.2, rgb(126, 134, 152))
	box(2.9, 0.14, 2.8, 0, -0.06, 6.1, rgb(92, 98, 114))
	for i = 0, 1 do
		box(0.2, 0.16, 0.7, 0, -0.05, 5.5 + i * 1.2, rgb(255, 214, 90))
	end
	for i, spot in { { -5.6, 1.6, 1 }, { 5.7, 0.4, 0.85 }, { -4.9, -3.6, 1.15 }, { 5, -4, 1.05 }, { -4.4, 5, 0.7 } } do
		local size = spot[3]
		box(0.34 * size, 1.4 * size, 0.34 * size, spot[1], 0.6 * size, spot[2], rgb(122, 82, 52))
		for level = 0, 2 do
			local ball = Vector3.one * (2 - level * 0.42) * size
			local green = rgb(76, 150, 74):Lerp(rgb(150, 206, 96), level * 0.3 + i % 2 * 0.1)
			add(ball, CFrame.new(spot[1], (1.5 + level * 0.72) * size, spot[2]), green, nil, Enum.PartType.Ball)
		end
	end
	box(wide + 0.1, 0.5, deep + 0.1, 0, 0.25, 0, rgb(176, 168, 152)) -- stone foot
	box(wide, tall, deep, 0, tall / 2, 0, paint.Wall)
	for _, side in { -1, 1 } do
		-- The gable, as deep as the building, and the roof on it.
		local half = CFrame.new(side * wide / 4, tall + peak / 2, 0) * CFrame.Angles(0, math.rad(-90 * side), 0)
		add(Vector3.new(deep, peak, wide / 2), half, paint.Wall, nil, Enum.PartType.Wedge)
		local slope = math.atan2(peak, wide / 2)
		local length = wide / 2 / math.cos(slope) + 0.34
		local top = CFrame.new(side * wide / 4, tall + peak / 2 + 0.1, 0) * CFrame.Angles(0, 0, -slope * side)
		add(Vector3.new(length, 0.16, deep + 0.4), top * CFrame.new(side * 0.1, 0, 0), paint.Roof)
		for i = -3, 3 do
			local line = top * CFrame.new(side * 0.1, 0.1, i * 1.1)
			add(Vector3.new(length, 0.08, 0.14), line, paint.Roof:Lerp(WHITE, 0.2))
		end
		for _, face in { -1, 1 } do
			local edge = top * CFrame.new(side * 0.1, 0, face * (deep / 2 + 0.22))
			add(Vector3.new(length, 0.26, 0.14), edge, paint.Trim)
			box(0.34, tall, 0.34, side * wide / 2, tall / 2, face * deep / 2, paint.Trim)
		end
		-- Ribs, a row of windows and a lamp on the long walls.
		for i = -5, 5 do
			box(0.08, tall - 0.6, 0.14, side * (wide / 2 + 0.03), tall / 2 + 0.2, i * 0.62, rib)
		end
		box(0.12, 0.66, deep - 1.2, side * (wide / 2 + 0.04), 1.82, 0, dark)
		for i = -3, 3 do
			box(0.1, 0.5, 0.68, side * (wide / 2 + 0.08), 1.82, i * 0.84, glass)
		end
		box(0.12, 0.16, deep, side * (wide / 2 + 0.05), tall - 0.12, 0, paint.Trim)
		for i = -1, 1, 2 do
			box(0.08, tall - 0.6, 0.1, side * 2.45 + i * 0.22, tall / 2 + 0.2, deep / 2 + 0.03, rib)
		end
	end
	-- The front: a door with slats, a striped canopy, a sign and lamps.
	local front = deep / 2
	box(3.3, 2.06, 0.12, 0, 1.03, front + 0.04, paint.Trim)
	box(2.9, 1.86, 0.16, 0, 0.93, front + 0.06, dark)
	for i = 0, 3 do
		box(2.8, 0.1, 0.2, 0, 1.76 - i * 0.2, front + 0.07, steel)
	end
	for i = 0, 7 do
		local stripe = CFrame.new(-1.75 + i * 0.5, 2.2, front + 0.5) * CFrame.Angles(0.35, 0, 0)
		add(Vector3.new(0.5, 0.1, 1), stripe, if i % 2 == 0 then rgb(255, 200, 70) else dark)
	end
	box(2, 0.62, 0.14, 0, 2.94, front + 0.05, dark)
	box(1.7, 0.36, 0.16, 0, 2.94, front + 0.07, paint.Trim)
	for _, x in { -1.9, 1.9 } do
		box(0.24, 0.9, 0.24, x, 0.45, front + 0.9, rgb(255, 200, 70)) -- posts
		box(0.26, 0.2, 0.26, x, 0.5, front + 0.9, dark)
	end
	-- A brick chimney with two white rings, and a vent.
	local stack = CFrame.new(1.9, 3.3, -2) * CFrame.Angles(0, 0, math.pi / 2)
	add(Vector3.new(3.4, 0.7, 0.7), stack, rgb(158, 84, 64), nil, Enum.PartType.Cylinder)
	for i = 0, 1 do
		local ring = stack * CFrame.new(1.45 - i * 0.55, 0, 0)
		add(Vector3.new(0.26, 0.76, 0.76), ring, WHITE, nil, Enum.PartType.Cylinder)
	end
	box(0.9, 0.5, 0.9, -1.5, 3.7, -1.2, steel)
	return {
		Model = model,
		Pose = {
			Middle = Vector3.new(0, 1.35, 0),
			Away = if close then 21 else 25,
			Yaw = 38,
			Pitch = -20,
			Roll = 0,
			Sway = 40,
		},
	}
end

local function starCrate(): Shown?
	local original = ReplicatedStorage:FindFirstChild("StarCrate") -- see SkinStall
	if original == nil or not original:IsA("Model") or #original:GetChildren() == 0 then
		return nil
	end
	local model = original:Clone()
	local hingeAt, wideOpen = model:GetAttribute("Hinge"), model:GetAttribute("LidOpen")
	local hinge = if typeof(hingeAt) == "CFrame" then hingeAt else CFrame.identity
	local wide = if typeof(wideOpen) == "number" then wideOpen else 0
	local lid: { [BasePart]: CFrame } = {} -- each piece of it, and where it is when open
	local shards: { [BasePart]: number } = {}
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			if part:GetAttribute("OnLid") then
				lid[part] = part.CFrame
			elseif part.Name == "StarShard" then
				shards[part] = part.Transparency
			end
		end
	end
	return {
		Model = model,
		Pose = { Middle = Vector3.new(0, 1.22, 0.3), Away = 8.6, Yaw = 204, Pitch = -17, Roll = 0, Sway = 22 },
		Lid = function(open)
			local turn = hinge * CFrame.Angles(wide * (open - 1), 0, 0) * hinge:Inverse()
			for part, at in lid do
				part.CFrame = turn * at
			end
			for part, clear in shards do
				part.Transparency = if open < 0.6 then 1 else clear -- they would stick out of a shut lid
			end
		end,
	}
end

local function build(what: Cosmetics.Item | "Crate", plain: boolean, close: boolean): Shown?
	if typeof(what) == "string" then
		return starCrate()
	end
	local skin, trail, paint = Cosmetics.skin(what.Id), Cosmetics.trail(what.Id), Cosmetics.paint(what.Id)
	if skin then
		return skinned(skin, plain, close)
	elseif trail then
		return swinging(trail)
	elseif paint then
		return warehouse(paint, close)
	end
	return nil
end

-- What your drones look like in a skin.
local function droneLook(id: string): DroneModel.Look
	local levels: { [string]: number } = {}
	for _, upgrade in Drones.UpgradeIds do
		local level = player:GetAttribute("Drone" .. upgrade)
		levels[upgrade] = if typeof(level) == "number" then level else 0
	end
	return { IsMine = true, Skin = id, Levels = levels }
end

-- What a picture depends on: the same text means it needn't be made again.
local function keyOf(what: Cosmetics.Item | "Crate", plain: boolean): string
	if typeof(what) == "string" then
		return what
	elseif what.Kind == "Paint" then
		return what.Id
	elseif what.Kind == "Drone" then
		return DroneModel.key(droneLook(what.Id))
	end
	local skin = if what.Kind == "Trail" then player:GetAttribute("WornSkin") else ""
	return `{what.Id} {player:GetAttribute("EquippedPickaxe")} {skin} {plain}`
end

-- A picture that fills `parent`. `close` is for small ones: it zooms in more.
function CosmeticPicture.new(parent: Instance, close: boolean?): Picture
	local frame = Instance.new("Frame")
	frame.Name = "Picture"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.ZIndex = 2
	frame.Parent = parent
	local view = Instance.new("ViewportFrame")
	view.Name = "View"
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundTransparency = 1
	view.Ambient = rgb(176, 176, 196)
	view.LightColor = rgb(255, 250, 235)
	view.Parent = frame
	local camera = Instance.new("Camera")
	camera.FieldOfView = LENS
	camera.Parent = view
	view.CurrentCamera = camera
	local flat = Ui.pickIcon({
		Size = 40,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = frame,
	})
	flat.Visible = false

	local drone: DroneModel.View? = nil
	local shown: Shown? = nil
	local key = ""

	local function aim(turned: number)
		if shown then
			local pose = shown.Pose
			local spin = CFrame.new(pose.Middle) * CFrame.Angles(0, math.rad(pose.Yaw + turned), 0)
			camera.CFrame = spin
				* CFrame.Angles(math.rad(pose.Pitch), 0, 0)
				* CFrame.new(0, 0, pose.Away)
				* CFrame.Angles(0, 0, math.rad(pose.Roll))
			-- The light comes over the camera's left shoulder.
			view.LightDirection = spin:VectorToWorldSpace(Vector3.new(0.8, -1.2, -1))
		end
	end

	local picture = {} :: any
	picture.Frame = frame
	function picture.show(what: Cosmetics.Item | "Crate", plain: boolean?)
		local simple = plain == true
		local wanted = keyOf(what, simple)
		if wanted == key then
			return
		end
		key = wanted
		if shown then
			shown.Model:Destroy()
			shown = nil
		end
		local isDrone = typeof(what) ~= "string" and what.Kind == "Drone"
		view.Visible = not isDrone
		flat.Visible = false
		if drone then
			drone.Frame.Visible = isDrone
		end
		if isDrone and typeof(what) ~= "string" then
			local turning = drone or DroneModel.viewport(frame)
			drone = turning
			turning.Show(droneLook(what.Id))
			turning.Step(0.9)
			return
		end
		local function try(): boolean
			local made = build(what, simple, close == true)
			flat.Visible = made == nil
			if made then
				made.Model.Parent = view
				shown = made
				aim(0)
			end
			return made ~= nil
		end
		if not try() then
			task.spawn(function()
				repeat
					task.wait(TRY_EVERY)
				until key ~= wanted or frame.Parent == nil or try()
			end)
		end
	end
	function picture.setLid(open: number)
		if shown and shown.Lid then
			shown.Lid(open)
		end
	end
	function picture.turn(clock: number)
		if drone and drone.Frame.Visible then
			drone.Step(clock)
		elseif shown then
			aim(math.sin(clock * 0.8) * shown.Pose.Sway)
		end
	end
	return picture
end

return CosmeticPicture

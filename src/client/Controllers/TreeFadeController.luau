--!strict
--[[
	TreeFadeController: you can always see your character in the woods.

	Leaves are not solid, so the camera can end up inside a tree. Any tree that the
	camera is in, or that stands between the camera and you, turns see-through on
	this device until it is out of the way.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TreeFadeController = {}

local FADED = 0.86 -- how see-through a tree in the way gets
local FADE_TIME = 0.18 -- seconds to get there
local LOOK_EVERY = 0.4 -- seconds between looking which trees are near
local NEAR = 60 -- studs; wider than the camera can be from you
local STEPS = 7 -- places checked between the camera and you

type Tree = {
	Parts: { BasePart },
	Middle: Vector3,
	Half: Vector3, -- half the size of the leaves
	Cone: boolean, -- pines get narrower towards the top
	Fade: number,
}

local trees: { [Instance]: Tree } = {}

local function measure(model: Instance): Tree?
	local parts: { BasePart } = {}
	local low = Vector3.one * math.huge
	local high = Vector3.one * -math.huge
	local cone = false
	for _, child in model:GetChildren() do
		if not child:IsA("BasePart") or child.Transparency >= 1 then
			continue
		end
		table.insert(parts, child)
		-- Wide pieces are the leaves (or the branches that hold them).
		if child.Name ~= "Trunk" and child.Name ~= "Branch" then
			-- Trees may be turned, so take the widest side both ways.
			local wide = math.max(child.Size.X, child.Size.Z) / 2
			local reach = Vector3.new(wide, child.Size.Y / 2, wide)
			low = low:Min(child.Position - reach)
			high = high:Max(child.Position + reach)
		end
		if string.sub(child.Name, 1, 4) == "Pine" then
			cone = true
		end
	end
	if #parts == 0 or low.X > high.X then
		return nil
	end
	return { Parts = parts, Middle = (low + high) / 2, Half = (high - low) / 2, Cone = cone, Fade = 0 }
end

local function show(tree: Tree, fade: number)
	tree.Fade = fade
	for _, part in tree.Parts do
		part.LocalTransparencyModifier = fade
	end
end

local function findNear(eye: Vector3)
	local found: { [Instance]: boolean } = {}
	for _, model in CollectionService:GetTagged("SwayTree") do
		local trunk = model:FindFirstChild("Trunk")
		if trunk and trunk:IsA("BasePart") and (trunk.Position - eye).Magnitude < NEAR then
			found[model] = true
			local known = trees[model]
			local count = #model:GetChildren()
			-- Leaves can stream in after the trunk, so measure again until all are here.
			if known == nil or (known.Fade == 0 and #known.Parts < count - 1) then
				trees[model] = measure(model)
			end
		end
	end
	for model, tree in trees do
		if not found[model] then
			if tree.Fade > 0 then
				show(tree, 0)
			end
			trees[model] = nil
		end
	end
end

local function covers(tree: Tree, point: Vector3): boolean
	local offset = point - tree.Middle
	local up = offset.Y / tree.Half.Y -- -1 at the bottom, 1 at the top
	if math.abs(up) > 1 then
		return false
	end
	local width = if tree.Cone then (1 - up) / 2 else math.sqrt(1 - up * up)
	return Vector2.new(offset.X, offset.Z).Magnitude < tree.Half.X * width + 0.8
end

function TreeFadeController.init()
	local player = Players.LocalPlayer
	local sinceLook = LOOK_EVERY
	RunService:BindToRenderStep("TreeFade", Enum.RenderPriority.Camera.Value + 2, function(dt)
		local camera = Workspace.CurrentCamera
		local character = player.Character
		local head = character and character:FindFirstChild("Head")
		if camera == nil then
			return
		end
		local eye = camera.CFrame.Position
		sinceLook += dt
		if sinceLook >= LOOK_EVERY then
			sinceLook = 0
			findNear(eye)
		end
		local target = eye
		-- When the camera shows something else (a shop, a film), only its own place counts.
		if head and head:IsA("BasePart") and (head.Position - eye).Magnitude < NEAR then
			target = head.Position
		end
		for _, tree in trees do
			local blocked = false
			for k = 0, STEPS - 1 do
				if covers(tree, eye:Lerp(target, k / STEPS)) then
					blocked = true
					break
				end
			end
			local goal = if blocked then FADED else 0
			if tree.Fade ~= goal then
				local step = dt * FADED / FADE_TIME
				show(tree, tree.Fade + math.clamp(goal - tree.Fade, -step, step))
			end
		end
	end)
end

return TreeFadeController

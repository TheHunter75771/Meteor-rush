--!strict
--[[
	LaunchPilot: your own character in the launch film.

	The real one waits out of sight on the server. This is a copy of it, clothes,
	pickaxe and backpack included, that walks, sits and stands where the film wants.
]]

local Workspace = game:GetService("Workspace")

local LaunchPilot = {}

-- Roblox's own animations, which every game may use. R6 is the old, blocky body.
local POSES = {
	[Enum.HumanoidRigType.R15] = {
		Walk = "rbxassetid://507777826",
		Sit = "rbxassetid://2506281703",
		Stand = "rbxassetid://507766388",
	},
	[Enum.HumanoidRigType.R6] = {
		Walk = "rbxassetid://180426354",
		Sit = "rbxassetid://178130996",
		Stand = "rbxassetid://180435571",
	},
}
local SITTING = 1.35 -- how far the body's middle is above the seat
local AWAY = CFrame.new(0, 6600, 0) -- above the space scene
local WALK_SPEED = 0.62 -- a calm step

export type Double = {
	Model: Model,
	Root: BasePart,
	Height: number, -- of the body's middle above its feet
	Tracks: { [string]: AnimationTrack },
	Pose: string,
	Bulky: { BasePart }, -- what doesn't fit into the seat: wings, giant hats, the pickaxe
}

-- Whatever sticks out from the body would fill the whole cabin, so it stays outside.
local ROOMY = 2.4 -- studs
local ROOMY_HEAD = 4.4 -- hair, hats and hoods may be bigger, or the pilot looks bald
local ON_HEAD = {
	[Enum.AccessoryType.Hat] = true,
	[Enum.AccessoryType.Hair] = true,
	[Enum.AccessoryType.Face] = true,
	[Enum.AccessoryType.Neck] = true,
}
local WORN_OUTSIDE = {
	[Enum.AccessoryType.Back] = true,
	[Enum.AccessoryType.Shoulder] = true,
	[Enum.AccessoryType.Waist] = true,
	[Enum.AccessoryType.Front] = true,
}
local function findBulky(model: Model): { BasePart }
	local bulky: { BasePart } = {}
	for _, item in model:GetDescendants() do
		if not item:IsA("BasePart") or item.Parent == model then
			continue -- the body itself
		end
		if item:FindFirstChildOfClass("WrapLayer") then
			continue -- clothes
		end
		local worn = item:FindFirstAncestorOfClass("Accessory")
		local size = math.max(item.Size.X, item.Size.Y, item.Size.Z)
		local room = if worn and ON_HEAD[worn.AccessoryType] then ROOMY_HEAD else ROOMY
		if worn == nil or size > room or WORN_OUTSIDE[worn.AccessoryType] then
			table.insert(bulky, item)
		end
	end
	return bulky
end

function LaunchPilot.build(character: Model?): Double?
	if character == nil then
		return nil
	end
	local could = character.Archivable
	character.Archivable = true
	local model = character:Clone()
	character.Archivable = could
	if model == nil then
		return nil
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or root == nil or not root:IsA("BasePart") then
		model:Destroy()
		return nil
	end
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = false
			item.LocalTransparencyModifier = 0 -- it was hidden if you play in first person
		elseif item:IsA("LuaSourceContainer") or item:IsA("Sound") or item:IsA("BillboardGui") then
			item:Destroy()
		end
	end
	model.Name = "LaunchPilot"
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.EvaluateStateMachine = false -- the film moves it
	root.Anchored = true
	local height = humanoid.HipHeight + root.Size.Y / 2
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		height += 2 -- old bodies count their legs separately
	end
	model.Parent = Workspace

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator then
		animator:Destroy() -- a copied one still thinks of the old animations
	end
	local fresh = Instance.new("Animator")
	fresh.Parent = humanoid
	local tracks: { [string]: AnimationTrack } = {}
	for name, id in POSES[humanoid.RigType] or POSES[Enum.HumanoidRigType.R15] do
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		local ok, track = pcall(function()
			return fresh:LoadAnimation(animation)
		end)
		if ok then
			track.Looped = true
			track.Priority = Enum.AnimationPriority.Action
			tracks[name] = track
		end
	end
	return { Model = model, Root = root, Height = height, Tracks = tracks, Pose = "", Bulky = findBulky(model) }
end

-- `at` is the pilot's place in the world, or nil when nobody sees them.
function LaunchPilot.update(double: Double, pose: string, at: CFrame?)
	if at == nil then
		-- Out of sight, but still in the world, or its animations would stop working.
		double.Root.CFrame = AWAY
		double.Pose = ""
		return
	end
	local up = if pose == "Sit" then SITTING * double.Root.Size.Y / 2 else double.Height
	double.Root.CFrame = at * CFrame.new(0, up, 0)
	if pose ~= double.Pose then
		for _, part in double.Bulky do
			part.LocalTransparencyModifier = if pose == "Sit" then 1 else 0
		end
		local fade = if double.Pose == "" then 0 else 0.25
		for name, track in double.Tracks do
			if name == pose then
				track:Play(fade, 1, if name == "Walk" then WALK_SPEED else 1)
			else
				track:Stop(fade)
			end
		end
		double.Pose = pose
	end
end

function LaunchPilot.destroy(double: Double)
	double.Model:Destroy()
end

return LaunchPilot

--!strict
--[[
	Villager: one person of the village, with working knees, elbows and hands.

	Drawn only on this player's device, so villagers cost the server nothing.
	Call pose() to put one somewhere and bend its limbs. VillagerBody picks the
	modeled pieces; VillagerBlocks stands in until they are uploaded.
]]

local Workspace = game:GetService("Workspace")

local VillagerBlocks = require(script.Parent.VillagerBlocks)
local VillagerBody = require(script.Parent.VillagerBody)
local VillagerTypes = require(script.Parent.VillagerTypes)

type Look = VillagerTypes.Look
type Pose = VillagerTypes.Pose
type Rig = VillagerTypes.Rig

local Villager = {}

export type Villager = {
	model: Model, -- its PrimaryPart is the head, to hang speech bubbles, markers and prompts on
	look: Look,
	rig: Rig,
	-- The body comes first, then the details, then the finest ones, so that what is
	-- hidden is always at the end. Hidden parts are not moved either.
	parts: { BasePart },
	offsets: { CFrame }, -- where each part sits on its limb
	limbs: { string }, -- which limb each part belongs to
	upTo: { { BasePart } }, -- the parts to move at each level of detail
	level: number, -- 1 = body only, 2 = with details, 3 = with the finest ones too
	hair: { BasePart }, -- casts a shadow only up close, since the head has nearly the same one
	eyelids: BasePart?,
	eyeShine: BasePart?,
	blink: number, -- when the next blink starts
	line: number?, -- where the fishing line is in `parts`. The float comes after it
	waterY: number?, -- how high the water is, so the float sits on it
	last: { CFrame }, -- where each part was drawn last
	easeFrom: { CFrame }?, -- moving smoothly from here into a new pose
	easeStart: number,
}

local BLINK_TIME = 0.13 -- seconds the eyes stay shut
local TOES_OUT = 0.16 -- how far each foot points outward
local EASE_TIME = 0.4 -- seconds to change from one pose to a very different one
local FISHING_LINE = 4.6 -- studs from the tip of the rod to the float while waterY isn't known
local ROD_TIP = Vector3.new(0, -0.14, -6.2)

function Villager.new(look: Look, parent: Instance): Villager
	local modeled = VillagerBody.ready()
	local model = Instance.new("Model")
	model.Name = "Villager"
	local villager: Villager = {
		model = model,
		look = look,
		rig = if modeled then VillagerBody.rig(look) else VillagerBlocks.Rig,
		parts = {},
		offsets = {},
		limbs = {},
		upTo = {},
		level = 3,
		hair = {},
		eyelids = nil,
		eyeShine = nil,
		blink = 0,
		line = nil,
		waterY = nil,
		last = {},
		easeFrom = nil,
		easeStart = 0,
	}

	type Piece = { part: BasePart, offset: CFrame, limb: string }
	local levels: { { Piece } } = { {}, {}, {} }
	local function addPart(limb: string, part: BasePart, offset: CFrame, detail: boolean?, fine: boolean?)
		part.Name = limb
		part.Size *= look.Scale
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Parent = model
		table.insert(levels[if fine then 3 elseif detail then 2 else 1], {
			part = part,
			offset = CFrame.new(offset.Position * look.Scale) * offset.Rotation,
			limb = limb,
		})
		if limb == "Head" and model.PrimaryPart == nil then
			model.PrimaryPart = part
		end
	end

	if modeled then
		VillagerBody.build(look, function(limb, part, offset, detail, fine)
			if part.Name == "Eyelids" then
				villager.eyelids = part
				part.Transparency = 1
			elseif part.Name == "EyeShine" then
				villager.eyeShine = part
			elseif part.CastShadow and (part.Name:sub(1, 4) == "Hair" or part.Name:sub(1, 5) == "Beard") then
				table.insert(villager.hair, part)
			end
			addPart(limb, part, offset, detail, fine)
		end)
	else
		VillagerBlocks.build(look, addPart)
	end
	if look.Tool == "Rod" then
		local line = Instance.new("Part")
		line.Size = Vector3.new(0.03, FISHING_LINE, 0.03)
		line.Color = Color3.fromRGB(226, 224, 214)
		line.CastShadow = false
		addPart("Line", line, CFrame.identity, true)
		local float = Instance.new("Part")
		float.Shape = Enum.PartType.Ball
		float.Size = Vector3.one * 0.26
		float.Color = Color3.fromRGB(176, 58, 46)
		float.CastShadow = false
		addPart("Line", float, CFrame.identity, true)
	end
	for level, pieces in levels do
		for _, piece in pieces do
			table.insert(villager.parts, piece.part)
			table.insert(villager.offsets, piece.offset)
			table.insert(villager.limbs, piece.limb)
		end
		villager.upTo[level] = table.clone(villager.parts)
	end
	villager.line = table.find(villager.limbs, "Line")

	model.Parent = parent
	return villager
end

-- Hides or shows the smallest parts, which nobody can see from far away. 1 = body
-- only, 2 = with eyes and patterns, 3 = with stitches and laces too. Call pose()
-- right after it, because hidden parts stay behind.
function Villager.setLevel(villager: Villager, level: number)
	local was = villager.level
	if was == level then
		return
	end
	villager.level = level
	for _, part in villager.hair do
		part.CastShadow = level == 3
	end
	for i = #villager.upTo[math.min(was, level)] + 1, #villager.upTo[math.max(was, level)] do
		local part = villager.parts[i]
		-- Open eyes: blinkEyes shuts the lids.
		part.Transparency = if level > was and part ~= villager.eyelids then 0 else 1
	end
end

-- Shuts the eyes for a moment every few seconds. Call it every frame up close.
function Villager.blinkEyes(villager: Villager, now: number)
	local lids, shine = villager.eyelids, villager.eyeShine
	if lids == nil or shine == nil or villager.level == 1 then
		return
	end
	if now > villager.blink + BLINK_TIME then
		-- Now and then two blinks come close together.
		villager.blink = now + (if math.random() < 0.15 then 0.12 else 1.8 + math.random() * 4)
	end
	local shut = now >= villager.blink
	local see = if shut then 0 else 1
	if lids.Transparency ~= see then
		lids.Transparency = see
		shine.Transparency = 1 - see
	end
end

-- Call this when switching to a very different pose, such as from working to
-- talking. The body then moves over smoothly instead of jumping.
function Villager.ease(villager: Villager)
	if #villager.last > 0 then
		villager.easeFrom = villager.last
		villager.easeStart = os.clock()
	end
end

-- Turns the head toward a point. `amount` goes from 0 (the pose decides) to 1.
function Villager.lookAt(villager: Villager, ground: CFrame, pose: Pose, point: Vector3, amount: number)
	local there = ground:PointToObjectSpace(point)
	local eyes = ((pose.Seat or villager.rig.Hips) + villager.rig.Neck + 0.8) * villager.look.Scale
	local turn = math.clamp(math.atan2(-there.X, -there.Z), -1.1, 1.1) - (pose.Turn or 0)
	local away = math.max(1, math.sqrt(there.X ^ 2 + there.Z ^ 2))
	local nod = math.clamp(math.atan2(eyes - there.Y, away), -0.5, 0.5) - (pose.Lean or 0)
	pose.HeadTurn = (pose.HeadTurn or 0) * (1 - amount) + turn * amount
	pose.HeadNod = (pose.HeadNod or 0) * (1 - amount) + nod * amount
end

-- Bends an arm so that the hand reaches `target`. Returns the shoulder and elbow
-- joints. `side` is -1 for the left arm. `grip` is the direction a held tool points,
-- and `amount` how far the hand is turned toward it.
local function reach(
	shoulder: Vector3,
	target: Vector3,
	upper: number,
	lower: number,
	body: CFrame,
	side: number,
	grip: Vector3?,
	amount: number?
): (CFrame, CFrame)
	local line = target - shoulder
	local far = math.clamp(line.Magnitude, math.abs(upper - lower) + 0.01, upper + lower - 0.001)
	local toward = line.Unit
	-- Elbows point down, a little out and back.
	local outward = body:VectorToWorldSpace(Vector3.new(side * 0.55, -1, 0.35))
	outward = (outward - toward * outward:Dot(toward)).Unit
	local along = (upper ^ 2 - lower ^ 2 + far ^ 2) / (2 * far)
	local elbow = shoulder + toward * along + outward * math.sqrt(math.max(0, upper ^ 2 - along ^ 2))
	local hand = shoulder + toward * far

	local function bone(from: Vector3, to: Vector3, back: Vector3): CFrame
		local up = (from - to).Unit
		local right = up:Cross(back).Unit
		return CFrame.fromMatrix(from, right, up, right:Cross(up))
	end
	-- The inside of the elbow faces the way the forearm folds.
	return bone(shoulder, elbow, outward), bone(elbow, hand, if grip then outward:Lerp(-grip, amount or 1) else outward)
end

-- Stands a villager on `ground`, facing its -Z.
function Villager.pose(villager: Villager, ground: CFrame, pose: Pose)
	local s, rig, look = villager.look.Scale, villager.rig, villager.look
	local function joint(x: number, y: number, z: number): CFrame
		return CFrame.new(x * s, y * s, z * s)
	end

	-- A long skirt only leaves room for short steps.
	local step = if look.Dress and not pose.Seat then 0.5 else 1
	local leftHip, rightHip = (pose.LeftLeg or 0) * step, (pose.RightLeg or 0) * step
	local leftBend, rightBend = (pose.LeftKnee or 0) * step, (pose.RightKnee or 0) * step
	local height = pose.Seat or 0
	if not pose.Seat then
		-- Whichever foot reaches lower stands on the ground.
		local left = rig.Thigh * math.cos(leftHip) + rig.Shin * math.cos(leftHip + leftBend)
		local right = rig.Thigh * math.cos(rightHip) + rig.Shin * math.cos(rightHip + rightBend)
		height = math.max(left, right) + rig.Foot + (pose.Lift or 0)
	end

	local shift = pose.Shift or 0
	local hips = ground * joint(shift, height, 0)
	local lean = (pose.Lean or 0) + look.Stoop
	local body = hips * CFrame.Angles(-lean, pose.Turn or 0, pose.Tip or 0)
	local shoulder = rig.Shoulder
	local leftShoulder = body * joint(-shoulder.X, shoulder.Y, shoulder.Z)
	local rightShoulder = body * joint(shoulder.X, shoulder.Y, shoulder.Z)
	local leftArm = leftShoulder * CFrame.Angles(pose.LeftArm or 0, 0, -(pose.LeftOut or 0.1))
	local rightArm = rightShoulder * CFrame.Angles(pose.RightArm or 0, 0, pose.RightOut or 0.1)
	local leftElbow = leftArm * joint(0, -rig.UpperArm, 0) * CFrame.Angles(pose.LeftElbow or 0.22, 0, 0)
	local rightElbow = rightArm * joint(0, -rig.UpperArm, 0) * CFrame.Angles(pose.RightElbow or 0.22, 0, 0)

	local upper, lower = rig.UpperArm * s, rig.Forearm * s
	local held = if pose.Tool then ground * CFrame.new(pose.Tool.Position * s) * pose.Tool.Rotation else nil
	if held then
		rightArm, rightElbow = reach(rightShoulder.Position, held.Position, upper, lower, body, 1, held.LookVector)
	elseif pose.RightHand then
		local target = body * (pose.RightHand * s)
		rightArm, rightElbow =
			reach(rightShoulder.Position, target, upper, lower, body, 1, body.RightVector, pose.PalmOut or 0)
	end
	if held and pose.ToolReach then
		local target = held * joint(0, 0, -pose.ToolReach)
		leftArm, leftElbow = reach(leftShoulder.Position, target.Position, upper, lower, body, -1, held.LookVector)
	elseif pose.LeftHand then
		leftArm, leftElbow = reach(leftShoulder.Position, body * (pose.LeftHand * s), upper, lower, body, -1)
	end
	local leftHand = leftElbow * joint(0, -rig.Forearm, 0)
	local tool = held or rightElbow * joint(0, -rig.Forearm, 0)

	-- The legs slant so that both feet stay put while the hips move over one of them.
	local slant = if pose.Seat then 0 else math.atan(shift / math.max(1, height - rig.Foot))
	local leftLeg = hips * joint(-rig.HipSide, 0, 0) * CFrame.Angles(0, 0, -slant) * CFrame.Angles(leftHip, 0, 0)
	local rightLeg = hips * joint(rig.HipSide, 0, 0) * CFrame.Angles(0, 0, -slant) * CFrame.Angles(rightHip, 0, 0)
	local leftKnee = leftLeg * joint(0, -rig.Thigh, 0) * CFrame.Angles(leftBend, 0, 0)
	local rightKnee = rightLeg * joint(0, -rig.Thigh, 0) * CFrame.Angles(rightBend, 0, 0)
	-- Feet stay flat, except that the toes hang while a bent leg swings through.
	local toes = if pose.Seat then 0 else TOES_OUT
	local function foot(knee: CFrame, hip: number, bend: number, side: number): CFrame
		local flat = if pose.Seat then 1 else 1 - math.clamp(-bend, 0, 0.8) * 0.55
		return knee
			* joint(0, -rig.Shin, 0)
			* CFrame.Angles(-(hip + bend) * flat, 0, 0)
			* CFrame.Angles(0, -side * toes, slant)
	end

	local rodTip = (tool * CFrame.new(ROD_TIP * s)).Position
	if villager.line then
		local long = if villager.waterY then math.max(0.5, rodTip.Y - villager.waterY) else FISHING_LINE
		villager.parts[villager.line].Size = Vector3.new(0.03, long, 0.03)
		villager.offsets[villager.line] = CFrame.new(0, -long / 2, 0)
		villager.offsets[villager.line + 1] = CFrame.new(0, -long, 0)
	end

	local joints: { [string]: CFrame } = {
		-- The skirt sways a little with each step.
		Hips = hips * CFrame.Angles((leftHip + rightHip) * 0.25, 0, (rightHip - leftHip) * 0.03),
		Body = body,
		Head = body
			* joint(0, rig.Neck, 0)
			* CFrame.Angles(-((pose.HeadNod or 0) - look.Stoop * 0.8), pose.HeadTurn or 0, pose.HeadTip or 0),
		LeftArm = leftArm,
		RightArm = rightArm,
		LeftElbow = leftElbow,
		RightElbow = rightElbow,
		LeftHang = CFrame.new(leftHand.Position) * ground.Rotation, -- a basket hangs straight down
		LeftLeg = leftLeg,
		RightLeg = rightLeg,
		LeftKnee = leftKnee,
		RightKnee = rightKnee,
		LeftFoot = foot(leftKnee, leftHip, leftBend, -1),
		RightFoot = foot(rightKnee, rightHip, rightBend, 1),
		Tool = tool,
		Line = CFrame.new(rodTip),
	}
	local cframes: { CFrame } = {}
	local parts = villager.upTo[villager.level]
	for i = 1, #parts do
		cframes[i] = joints[villager.limbs[i]] * villager.offsets[i]
	end
	local from = villager.easeFrom
	if from then
		local t = (os.clock() - villager.easeStart) / EASE_TIME
		if t < 1 then
			local share = t * t * (3 - 2 * t)
			for i, cframe in cframes do
				-- Details that just came into view have no last place.
				cframes[i] = if from[i] then from[i]:Lerp(cframe, share) else cframe
			end
		else
			villager.easeFrom = nil
		end
	end
	villager.last = cframes
	Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

return Villager

--!strict
--[[
	BodyRig: bends a player's character on top of its animations (inverse
	kinematics). Give it a place for a foot or a hand, and the knee or elbow
	follows. BodyController decides what the feet, head and hand should do.

	Roblox has an instance for this, IKControl, but its result changes with the
	limits of the newer character joints (AnimationConstraint), and it can't lower
	the hips. So this does what Roblox's joint page suggests: it adds to each
	joint's Transform just before physics, after the animations have written theirs.
	That works the same for the old joints (Motor6D).
]]

local BodyRig = {}

type Joint = {
	Object: any, -- Motor6D or AnimationConstraint: both have a Transform
	Part: BasePart, -- the part it moves
	Before: CFrame, -- where the joint sits on the part it hangs from
	After: CFrame, -- from the joint to the middle of `Part`
	Base: CFrame, -- what the animation wants
	Written: CFrame?, -- what we made of it. nil = the joint is as the animation left it
}

export type Rig = {
	Root: BasePart,
	Humanoid: Humanoid,
	Joints: { [string]: Joint },
	Leg: number, -- how long a leg is, from hip to ankle
	Ankle: number, -- how high the ankle is above the sole
}

export type FootPlan = {
	Rise: number, -- studs higher (or lower) than on flat ground
	Tilt: CFrame, -- turns the sole to the slope
}

export type Plan = {
	Forward: Vector3, -- studs the body will move before this is drawn
	Drop: number, -- studs the hips go down, 0 or less
	Left: FootPlan?, -- nil = the animation decides
	Right: FootPlan?,
	Yaw: number, -- where to look, from straight ahead. Positive is left and up
	Pitch: number,
	Look: number, -- how much the head follows that, 0 to 1
	Hand: Vector3?, -- what the left hand reaches for
	Reach: number, -- how much it does, 0 to 1
}

-- Every joint we need: the part it moves, and the part that one hangs from.
local JOINTS: { [string]: { string } } = {
	Root = { "LowerTorso", "HumanoidRootPart" },
	Waist = { "UpperTorso", "LowerTorso" },
	Neck = { "Head", "UpperTorso" },
	LeftHip = { "LeftUpperLeg", "LowerTorso" },
	LeftKnee = { "LeftLowerLeg", "LeftUpperLeg" },
	LeftAnkle = { "LeftFoot", "LeftLowerLeg" },
	RightHip = { "RightUpperLeg", "LowerTorso" },
	RightKnee = { "RightLowerLeg", "RightUpperLeg" },
	RightAnkle = { "RightFoot", "RightLowerLeg" },
	LeftShoulder = { "LeftUpperArm", "UpperTorso" },
	LeftElbow = { "LeftLowerArm", "LeftUpperArm" },
	LeftWrist = { "LeftHand", "LeftLowerArm" },
}
local STRETCH = 0.999 -- a leg never gets quite straight, or the knee could flip
local ARM_STRETCH = 0.94 -- a reaching arm keeps a little bend
local KNEE_FORWARD = 0.12 -- which way a straight leg bends first
local SAME = 1e-4

-- Finds one joint. Some avatars carry a second part with the same name (hats have
-- been seen with a "Head"), so the part must really hang from the right one.
local function findJoint(character: Model, name: string, from: string): Joint?
	for _, part in character:GetChildren() do
		if part.Name ~= name or not part:IsA("BasePart") then
			continue
		end
		for _, item in part:GetChildren() do
			local before: CFrame, after: CFrame
			local parent: Instance?
			if item:IsA("Motor6D") then
				if item.Part1 ~= part then
					continue
				end
				parent, before, after = item.Part0, item.C0, item.C1
			elseif item:IsA("AnimationConstraint") then
				local a, b = item.Attachment0, item.Attachment1
				if a == nil or b == nil or b.Parent ~= part then
					continue
				end
				parent, before, after = a.Parent, a.CFrame, b.CFrame
			else
				continue
			end
			if parent and parent.Name == from and parent.Parent == character then
				return {
					Object = item,
					Part = part,
					Before = before,
					After = after:Inverse(),
					Base = CFrame.identity,
					Written = nil,
				}
			end
		end
	end
	return nil
end

-- Reads a character's joints. Do it again now and then, because Roblox swaps body
-- parts when an avatar changes; `old` keeps what we did to joints that stayed.
-- nil for old blocky bodies (R6), which have no knees, and unfinished ones.
function BodyRig.read(character: Model, old: Rig?): Rig?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or root == nil or not root:IsA("BasePart") then
		return nil
	end
	local joints: { [string]: Joint } = {}
	for name, parts in JOINTS do
		local joint = findJoint(character, parts[1], parts[2])
		if joint == nil then
			return nil
		end
		local before = old and old.Joints[name]
		if before and before.Object == joint.Object then
			joint.Base, joint.Written = before.Base, before.Written
		end
		joints[name] = joint
	end
	local function bone(upper: Joint, lower: Joint): number
		return (upper.After * lower.Before).Position.Magnitude
	end
	local ankle = joints.LeftAnkle
	return {
		Root = root,
		Humanoid = humanoid,
		Joints = joints,
		Leg = bone(joints.LeftHip, joints.LeftKnee) + bone(joints.LeftKnee, joints.LeftAnkle),
		Ankle = math.max(0.05, ankle.Part.Size.Y / 2 - ankle.After.Position.Y),
	}
end

-- What the animation wants. The Animator doesn't write every joint every frame (far
-- away it skips some), and then our own result is still there.
local function animated(joint: Joint): CFrame
	local now: CFrame = joint.Object.Transform
	local written = joint.Written
	if written == nil or not now:FuzzyEq(written, SAME) then
		joint.Base = now
		joint.Written = nil
	end
	return joint.Base
end

local function write(joint: Joint, transform: CFrame)
	joint.Object.Transform = transform
	joint.Written = transform
end

-- Hands a joint back to the animation.
local function leave(joint: Joint)
	if joint.Written then
		local base = animated(joint)
		if joint.Written then
			joint.Object.Transform = base
			joint.Written = nil
		end
	end
end

-- Hands the whole body back to the animations.
function BodyRig.release(rig: Rig)
	for _, joint in rig.Joints do
		leave(joint)
	end
end

local function rotationBetween(from: Vector3, to: Vector3): CFrame
	local a, b = from.Unit, to.Unit
	local axis = a:Cross(b)
	if axis.Magnitude < 1e-5 then
		return CFrame.identity
	end
	return CFrame.fromAxisAngle(axis.Unit, math.atan2(axis.Magnitude, a:Dot(b)))
end

-- Turns `part` by `turn`, and moves its point `from` to `to`.
local function swing(part: CFrame, turn: CFrame, from: Vector3, to: Vector3): CFrame
	return CFrame.new(to) * turn * CFrame.new(-from) * part
end

type Bent = { Upper: CFrame, Lower: CFrame, Finish: Vector3 }

-- Bends an arm or a leg so that its end comes to `target`. The joint in the middle
-- stays on the side where the animation has it, or toward `pole` when it is straight.
local function bend(
	upper: CFrame,
	lower: CFrame,
	start: Vector3,
	middle: Vector3,
	finish: Vector3,
	target: Vector3,
	pole: Vector3,
	stretch: number
): Bent
	local a, b = (middle - start).Magnitude, (finish - middle).Magnitude
	local line = target - start
	local far = math.clamp(line.Magnitude, math.abs(a - b) + 0.01, (a + b) * stretch)
	local toward = if line.Magnitude > 1e-3 then line.Unit else (finish - start).Unit
	local was = (finish - start).Unit
	local side = (middle - start) - was * (middle - start):Dot(was) + pole * a
	side -= toward * side:Dot(toward)
	side = if side.Magnitude > 1e-4 then side.Unit else Vector3.zero
	local along = (a ^ 2 - b ^ 2 + far ^ 2) / (2 * far)
	local newMiddle = start + toward * along + side * math.sqrt(math.max(0, a ^ 2 - along ^ 2))
	local newFinish = start + toward * far
	return {
		Upper = swing(upper, rotationBetween(middle - start, newMiddle - start), start, start),
		Lower = swing(lower, rotationBetween(finish - middle, newFinish - newMiddle), middle, newMiddle),
		Finish = newFinish,
	}
end

-- Poses the body. Call it in RunService.PreSimulation.
function BodyRig.apply(rig: Rig, plan: Plan)
	local joints = rig.Joints
	local place = rig.Root.CFrame + plan.Forward
	local up = Vector3.yAxis

	-- Where a part is when it hangs from `parent`, and where its joint is.
	local function hang(parent: CFrame, joint: Joint): (CFrame, Vector3)
		local at = parent * joint.Before * animated(joint)
		return at * joint.After, at.Position
	end
	-- Moves a part there, seen from the part it hangs from.
	local function set(joint: Joint, parent: CFrame, part: CFrame)
		write(joint, (parent * joint.Before):Inverse() * part * joint.After:Inverse())
	end

	local hips = hang(place, joints.Root)
	if plan.Drop < -SAME then
		hips += up * plan.Drop
		set(joints.Root, place, hips)
	else
		leave(joints.Root)
	end

	local forward = place.LookVector
	local function leg(hip: Joint, knee: Joint, ankle: Joint, foot: FootPlan?)
		if foot == nil then
			leave(hip)
			leave(knee)
			leave(ankle)
			return
		end
		local upper, start = hang(hips, hip)
		local lower, middle = hang(upper, knee)
		local sole, finish = hang(lower, ankle)
		-- The hips went down with everything below them, so the foot comes back up by that.
		local target = finish + up * (foot.Rise - plan.Drop)
		local bent = bend(upper, lower, start, middle, finish, target, forward * KNEE_FORWARD, STRETCH)
		set(hip, hips, bent.Upper)
		set(knee, bent.Upper, bent.Lower)
		set(ankle, bent.Lower, swing(sole, foot.Tilt, finish, bent.Finish))
	end
	leg(joints.LeftHip, joints.LeftKnee, joints.LeftAnkle, plan.Left)
	leg(joints.RightHip, joints.RightKnee, joints.RightAnkle, plan.Right)

	local chest = hang(hips, joints.Waist)
	if plan.Look > 0.001 then
		local head, neck = hang(chest, joints.Neck)
		-- Only the part of the turn that the animation hasn't made already.
		local ahead = place:VectorToObjectSpace(head.LookVector)
		local yaw = (plan.Yaw - math.atan2(-ahead.X, -ahead.Z)) * plan.Look
		local pitch = (plan.Pitch - math.asin(math.clamp(ahead.Y, -1, 1))) * plan.Look
		local facing = place.Rotation * CFrame.Angles(0, plan.Yaw, 0)
		local turn = facing * CFrame.Angles(pitch, 0, 0) * facing:Inverse() * CFrame.fromAxisAngle(up, yaw)
		set(joints.Neck, chest, swing(head, turn, neck, neck))
	else
		leave(joints.Neck)
	end

	local hand = plan.Hand
	if hand and plan.Reach > 0.001 then
		local upper, start = hang(chest, joints.LeftShoulder)
		local lower, middle = hang(upper, joints.LeftElbow)
		local palm, finish = hang(lower, joints.LeftWrist)
		-- Elbows point down and a little out.
		local pole = place:VectorToWorldSpace(Vector3.new(-0.35, -0.5, 0.1)) * plan.Reach
		local target = finish:Lerp(hand, plan.Reach)
		local stretch = STRETCH + (ARM_STRETCH - STRETCH) * plan.Reach
		local bent = bend(upper, lower, start, middle, finish, target, pole, stretch)
		-- The hand stays in line with the forearm.
		local turn = bent.Lower.Rotation * lower.Rotation:Inverse()
		set(joints.LeftShoulder, chest, bent.Upper)
		set(joints.LeftElbow, bent.Upper, bent.Lower)
		set(joints.LeftWrist, bent.Lower, swing(palm, turn, finish, bent.Finish))
	else
		leave(joints.LeftShoulder)
		leave(joints.LeftElbow)
		leave(joints.LeftWrist)
	end
end

return BodyRig

--!strict
--[[
	Launch: what happens when during a rocket launch, and where things are then.

	Nothing here makes parts. Give it `t`, the seconds since the launch began, and
	it answers with positions, so every device draws the same launch.
	LaunchStage and LaunchSpace draw it; LaunchService on the server starts it.

	The launch site is measured from the middle of the pad on the ground: X is the
	tower's side and -Z the village's. Space is its own little stage where the
	rocket flies toward -Z.
]]

local Config = require(script.Parent.Config)

local Launch = {}

local tuning = Config.Rocket.Launch

-- Moments, in seconds since the start.
Launch.Lift = tuning.BoardTime + tuning.CountTime -- the rocket lets go
Launch.Fire = Launch.Lift - tuning.FireLead -- the engines light
Launch.Space = Launch.Lift + tuning.FlightTime -- the view cuts to space
Launch.Finish = Launch.Space + tuning.SpaceTime

Launch.SpaceScale = 0.35 -- the rocket in space, compared to the real one
Launch.Split = tuning.SpaceTime * 0.42 -- seconds into space when the capsule lets go

export type Shot = { Eye: Vector3, Look: Vector3, Fov: number }

-- 0 before `from`, 1 after `to`, with a soft start and end.
local function ease(t: number, from: number, to: number): number
	local x = math.clamp((t - from) / (to - from), 0, 1)
	return x * x * (3 - 2 * x)
end
Launch.ease = ease

-- The number the countdown shows, or nil.
function Launch.count(t: number): number?
	local left = Launch.Lift - t
	if left <= 0 or left > tuning.CountTime then
		return nil
	end
	return math.ceil(left)
end

-- How high the rocket is above its mount. Slow at first, then faster and faster.
function Launch.height(t: number): number
	local f = math.max(0, t - Launch.Lift)
	return 1.3 * f ^ 2 + 0.34 * f ^ 3
end

-- How the rocket has moved from where it stood: up, and leaning over a little.
function Launch.flight(t: number): CFrame
	local lean = ease(t, Launch.Lift + 4, Launch.Space + 2)
	return CFrame.new(0, Launch.height(t), lean * 40) * CFrame.Angles(math.rad(11) * lean, 0, 0)
end

-- How far the bridge has swung aside, in degrees.
function Launch.arm(t: number): number
	return 84 * ease(t, tuning.BoardTime * 0.35, tuning.BoardTime + 1.2)
end

-- How far the hoses have pulled back to the tower, 0 to 1.
function Launch.hoses(t: number): number
	return ease(t, Launch.Lift - 1.1, Launch.Lift - 0.1)
end

-- How hard the engines burn, 0 to 1.
function Launch.thrust(t: number): number
	if t < Launch.Fire then
		return 0
	end
	return 0.35 + 0.65 * ease(t, Launch.Fire + 0.3, Launch.Lift)
end

-- The pilot's view at the launch site.
function Launch.siteShot(t: number): Shot
	local lift = Launch.Lift
	local up = Launch.height(t)
	if t < tuning.BoardTime then -- the bridge swings away from the capsule
		local k = ease(t, 0, tuning.BoardTime)
		return { Eye = Vector3.new(-14 - 4 * k, 80 + 3 * k, -33), Look = Vector3.new(7, 72, 0), Fov = 62 }
	elseif t < lift - 2.4 then -- the whole rocket from the foot of the pad
		local k = (t - tuning.BoardTime) / (lift - 2.4 - tuning.BoardTime)
		return { Eye = Vector3.new(-19 + 4 * k, 6, -45 + 4 * k), Look = Vector3.new(2, 41, 0), Fov = 76 }
	elseif t < lift + 0.9 then -- the engines light
		return { Eye = Vector3.new(-21, 6.5, -18), Look = Vector3.new(0, 10 + up, 0), Fov = 66 }
	elseif t < lift + 5 then -- it rises, seen from behind the pad, where the smoke comes out
		local eye = Vector3.new(-40, 7, 62)
		return { Eye = eye, Look = Vector3.new(0, 36 + up * 0.92, 0), Fov = 70 }
	elseif t < lift + 7.6 then -- next to it, looking down at the land
		local at = Launch.flight(t).Position
		local k = (t - lift - 5) / 2.6
		return { Eye = at + Vector3.new(-30 + 6 * k, 104 - 10 * k, -34), Look = at + Vector3.new(2, 40, 0), Fov = 72 }
	end
	-- From below, going through the clouds.
	local at = Launch.flight(t).Position
	return { Eye = at + Vector3.new(-34, -14, -44), Look = at + Vector3.new(0, 36, 2), Fov = 74 }
end

-- Space. `s` is seconds since the cut to space ------------------------------------------

-- The foot of the lower part (engines and body) and of the capsule. Both point to -Z.
local NOSE_FIRST = CFrame.Angles(math.rad(-90), 0, 0)
local CAPSULE_UP = 59.8 -- how far the capsule sits above the engines' foot

function Launch.booster(s: number): CFrame
	local after = math.max(0, s - Launch.Split)
	return CFrame.new(0, -1.1 * after ^ 1.4, 10 - 3 * s + 3.4 * after)
		* CFrame.Angles(math.rad(-7) * after, 0, 0)
		* NOSE_FIRST
end

function Launch.capsule(s: number): CFrame
	local after = math.max(0, s - Launch.Split)
	local z = 10 - 3 * s - CAPSULE_UP * Launch.SpaceScale - 1.5 * after ^ 1.5
	return CFrame.new(0, 0, z) * CFrame.Angles(0, 0, math.rad(9) * after) * NOSE_FIRST
end

-- The middle of the planet ahead.
function Launch.planet(s: number): Vector3
	return Vector3.new(-14, 10, -262 + 9 * s)
end

function Launch.spaceShot(s: number): Shot
	local split = Launch.Split
	local capsule = Launch.capsule(s).Position
	if s < split - 0.7 then -- the rocket flies past, with Earth below
		return {
			Eye = Vector3.new(-19 + 1.2 * s, 9, -40),
			Look = Vector3.new(1, -5, -4 - 2 * s),
			Fov = 62,
		}
	elseif s < split + 1.4 then -- the capsule lets go
		return { Eye = capsule + Vector3.new(-17, 5, -5), Look = capsule + Vector3.new(0, -0.5, 2), Fov = 58 }
	end
	local k = s - split - 1.4 -- on to the planet
	return {
		Eye = capsule + Vector3.new(9 - 0.6 * k, 4.5, 13 + k),
		Look = Launch.planet(s) * Vector3.new(0.6, 0.7, 1),
		Fov = 46,
	}
end

return Launch

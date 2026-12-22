--!strict
--[[
	Launch: what happens when during the trip to Vesper, and where things are then.

	Nothing here makes parts. Give it `t`, the seconds since the launch began, and
	it answers with positions, so every device draws the same trip. LaunchStage,
	LaunchCabin, LaunchSpace and LaunchLanding draw it; LaunchService on the server
	starts it. How the ship moves through the air comes from Shared/Flight.

	The film has three acts, each measured from its own middle:
	- the launch site, from the middle of the pad on the ground: X is the tower's
	  side and -Z the village's.
	- space, a little stage of its own where the ship flies toward -Z.
	- the landing, from the middle of Vesper's landing platform, which looks to -Z.
	Now and then the camera is inside the capsule, measured from the cabin's floor.
]]

local Config = require(script.Parent.Config)
local Flight = require(script.Parent.Flight)

local Launch = {}

local tuning = Config.Rocket.Launch
local rad = math.rad

-- Moments, in seconds since the start.
Launch.Seated = tuning.WalkTime -- the pilot has walked in, and the camera follows
Launch.Lift = tuning.BoardTime + tuning.CountTime -- the rocket lets go
Launch.Fire = Launch.Lift - tuning.FireLead -- the engines light
Launch.Space = Launch.Lift + tuning.FlightTime -- the view cuts to space
Launch.Land = Launch.Space + tuning.SpaceTime -- and to the sky over Vesper
Launch.Finish = Launch.Land + tuning.LandTime -- the player takes over

export type Place = "Site" | "Cabin" | "Space" | "Land"
export type Shot = { Place: Place, Eye: Vector3, Look: Vector3, Fov: number, Shake: number }
export type Pilot = { Place: Place, At: CFrame, Pose: "Walk" | "Sit" | "Stand" }

-- 0 before `from`, 1 after `to`, with a soft start and end.
local function ease(t: number, from: number, to: number): number
	local x = math.clamp((t - from) / (to - from), 0, 1)
	return x * x * (3 - 2 * x)
end
Launch.ease = ease

-- Up to 1 and back to 0 around a moment.
local function pulse(t: number, at: number, before: number, after: number): number
	return if t < at then ease(t, at - before, at) else 1 - ease(t, at, at + after)
end
Launch.pulse = pulse

local function shot(place: Place, eye: Vector3, look: Vector3, fov: number, shake: number): Shot
	return { Place = place, Eye = eye, Look = look, Fov = fov, Shake = shake }
end

-- The launch site ----------------------------------------------------------------------

local BRIDGE = 68.6 -- the floor of the bridge to the capsule

-- The number the countdown shows, or nil.
function Launch.count(t: number): number?
	local left = Launch.Lift - t
	if left <= 0 or left > tuning.CountTime then
		return nil
	end
	return math.ceil(left)
end

-- How high the rocket is above its mount.
function Launch.height(t: number): number
	return Flight.climb(t - Launch.Lift).Height
end

-- How the rocket has moved from where it stood: up, and leaning over a little.
function Launch.flight(t: number): CFrame
	local now = Flight.climb(t - Launch.Lift)
	return CFrame.new(0, now.Height, now.Side) * CFrame.Angles(now.Tilt, 0, 0)
end

-- How dense the air around the rocket is, 1 = on the ground. Its flames spread out as
-- the air gets thin.
function Launch.air(t: number): number
	return Flight.climb(t - Launch.Lift).Air
end

-- How the ship shakes on the way up: the engines close to the ground, then the wind,
-- most where the air presses hardest.
local function climbShake(t: number): number
	local now = Flight.climb(t - Launch.Lift)
	return Launch.thrust(t) * (0.25 + 0.75 * now.Air) + 1.1 * now.Press * now.Press
end

-- How far the bridge has swung aside, in degrees. It waits until the pilot is inside.
function Launch.arm(t: number): number
	return 84 * ease(t, Launch.Seated + 0.2, Launch.Seated + 4.8)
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

-- The cone of mist around the rocket where the air presses hardest, 0 to 1.
Launch.Boom = Launch.Lift + Flight.MostPress
function Launch.vapor(t: number): number
	return pulse(t, Launch.Boom, 0.35, 0.8)
end

-- Inside the capsule, with the pilot's face in view.
local function faceShot(since: number, shake: number): Shot
	return shot("Cabin", Vector3.new(-1.9 + since * 0.12, 4.9, -2.75), Vector3.new(0.35, 4.35, 1.6), 66, shake)
end

local function siteShot(t: number): Shot
	local lift = Launch.Lift
	local up = Launch.height(t)
	local shake = climbShake(t)
	if t < Launch.Seated then -- the pilot walks over the bridge, high above the land
		local k = ease(t, -0.6, Launch.Seated + 0.6)
		return shot(
			"Site",
			Vector3.new(3 + 2 * k, BRIDGE + 7.5 - k, -19 + 4 * k),
			Vector3.new(15 - 5 * k, BRIDGE + 3, 1),
			60,
			0
		)
	elseif t < lift - 3.6 then -- in the seat
		return faceShot(t - Launch.Seated, 0)
	elseif t < lift - 2 then -- the whole rocket from the foot of the pad
		local k = (t - (lift - 3.6)) / 1.6
		return shot("Site", Vector3.new(-15 + 3 * k, 5, -38 + 2 * k), Vector3.new(3, 39, 0), 80, 0)
	elseif t < lift + 1 then -- the engines light
		local k = (t - (lift - 2)) / 3
		return shot("Site", Vector3.new(-23 - 2 * k, 6, -19 - 2 * k), Vector3.new(0, 10.5 + up, 0), 64, shake * 1.3)
	elseif t < lift + 4.4 then -- it rises, seen from above the smoke, which stays below the view
		return shot("Site", Vector3.new(-73, 36, -38), Vector3.new(0, 36 + up * 0.92, 0), 66, shake)
	elseif t < lift + 6 then -- pressed into the seat
		return faceShot(t - lift - 4.4, shake * 1.4)
	elseif t < lift + 8.2 then -- next to it, looking down at the land
		local at = Launch.flight(t).Position
		local k = (t - lift - 6) / 2.2
		return shot(
			"Site",
			at + Vector3.new(-33 + 7 * k, 100 - 14 * k, -36),
			at + Vector3.new(2, 36, 0),
			72,
			shake * 0.7
		)
	end
	-- From below, going into the clouds.
	local at = Launch.flight(t).Position
	return shot("Site", at + Vector3.new(-34, -14, -44), at + Vector3.new(0, 36, 2), 74, shake * 0.7)
end

-- Space. `s` is seconds since the cut to space ------------------------------------------

Launch.SpaceScale = 0.35 -- the ship in space, compared to the real one
Launch.LanderScale = 0.245 -- the lander too. It has to fit inside the lower part.
Launch.Split = 2 -- the lower part lets go
Launch.Unfold = 3 -- the lander under the capsule stretches its legs
Launch.Burn = 4.1 -- its engine lights
local INSIDE = 5 -- the view cuts to the cabin
Launch.Jump = 5.9 -- the stars turn into lines
local OUTSIDE = 7.2 -- and back outside
Launch.Arrive = 9 -- Vesper ahead
Launch.Release = 10.3 -- the lander leaves the capsule

Launch.EarthRadius = 300
Launch.PlanetRadius = 150
-- The painted side of Earth looks up and back, toward the camera.
Launch.Earth = Vector3.new(-40, -338, -262)

local NOSE_FIRST = CFrame.Angles(rad(-90), 0, 0) -- upright things then point to -Z
local CAPSULE_UP = 59.8 -- how far the capsule sits above the engines' foot
local LANDER_TALL = 14.4 -- from its feet to where the capsule rests

local function forward(s: number): number
	if s >= INSIDE then
		return 0 -- from here on the view moves along with it
	end
	return 3 * s + 5 * math.max(0, s - Launch.Burn) ^ 2
end

-- Springs push two parts of the ship away from each other. After that nothing slows them
-- down out here, so they keep their speed. Answers how far they are apart at a speed of 1.
local SPRING = 0.12 -- how long the push takes
local function drift(since: number): number
	local a = math.max(0, since)
	return a - SPRING * (1 - math.exp(-a / SPRING))
end

-- The foot of the lower part (engines and body).
function Launch.booster(s: number): CFrame
	local after = drift(s - Launch.Split)
	return CFrame.new(0.5 * after, -1.3 * after, CAPSULE_UP * Launch.SpaceScale - 3 * s + 5.2 * after)
		* CFrame.Angles(rad(-6) * after, rad(3) * after, rad(5) * after)
		* NOSE_FIRST
end

-- The foot of the capsule.
function Launch.capsule(s: number): CFrame
	local away = drift(s - Launch.Release)
	return CFrame.new(0.8 * away, 2.1 * away, 1.2 * away - forward(s))
		* CFrame.Angles(rad(5) * away, 0, rad(4) * s)
		* NOSE_FIRST
end

-- The lander's feet. It hangs under the capsule until they part.
function Launch.lander(s: number): CFrame
	local hang = CFrame.new(0, 0, LANDER_TALL * Launch.LanderScale)
	local away = drift(s - Launch.Release)
	if away == 0 then
		local at = Launch.capsule(s)
		return CFrame.new(at.Position) * CFrame.Angles(0, 0, rad(4) * s) * hang * NOSE_FIRST
	end
	-- Then its own engine pushes it, always as hard.
	local pushed = math.max(0, s - Launch.Release - 0.5)
	local turn = ease(s, Launch.Release, Launch.Release + 2.4)
	return CFrame.new(-1.5 * away, -2.4 * away, -1.2 * away - 3.6 * pushed ^ 2)
		* CFrame.Angles(rad(-16) * turn, rad(12) * turn, rad(4) * s)
		* hang
		* NOSE_FIRST
end

-- How far the lander's legs are out, 0 to 1.
function Launch.legs(s: number): number
	return ease(s, Launch.Unfold, Launch.Unfold + 1)
end

-- How hard its engine burns in space, 0 to 1.
function Launch.burn(s: number): number
	if s < Launch.Arrive then
		return ease(s, Launch.Burn, Launch.Burn + 0.4)
	end
	return 0.8 * ease(s, Launch.Release + 0.3, Launch.Release + 0.8)
end

-- How fast the stars streak past, 0 to 1.
function Launch.rush(s: number): number
	return ease(s, Launch.Jump, Launch.Jump + 1) * (1 - ease(s, Launch.Arrive - 0.12, Launch.Arrive))
end

-- The middle of the planet ahead.
function Launch.planet(s: number): Vector3
	local k = math.max(0, s - Launch.Arrive)
	return Vector3.new(-62, -8, -640) + Vector3.new(4, -1, 62) * k + Vector3.new(0, 0, 9) * k * k
end

local function spaceShot(s: number): Shot
	local capsule = Launch.capsule(s).Position
	if s < Launch.Split - 0.35 then -- the rocket glides over Earth
		return shot("Space", Vector3.new(-25 + 1.4 * s, 7, 16), Vector3.new(2, -3.5, -13 - 3 * s), 64, 0)
	elseif s < INSIDE then -- it comes apart, and the lander unfolds
		local k = s - Launch.Split
		local eye = Vector3.new(-13 + 0.5 * k, 4.2 + 0.3 * k, -7 - 3 * Launch.Split - 2.6 * k)
		return shot("Space", eye, Vector3.new(0, -0.6, capsule.Z + 3.5), 58, 0.5 * pulse(s, Launch.Split, 0.05, 0.4))
	elseif s < OUTSIDE then -- over the pilot's shoulder
		local k = s - INSIDE
		return shot(
			"Cabin",
			Vector3.new(2.9 - 0.1 * k, 6.1, 1.8 - 0.2 * k),
			Vector3.new(-0.3, 3.7, -4),
			70,
			0.9 * Launch.rush(s)
		)
	elseif s < Launch.Arrive then -- the ship among the lines
		local k = (s - OUTSIDE) / (Launch.Arrive - OUTSIDE)
		return shot("Space", Vector3.new(9 - 3 * k, 3.2, -15 + 26 * k), Vector3.new(0, -0.4, -1.5), 60 + 22 * k, 0.5)
	end
	local lander = Launch.lander(s).Position -- down to Vesper
	local k = s - Launch.Arrive
	local follow = capsule:Lerp(lander, ease(s, Launch.Release + 0.2, Launch.Release + 1.4))
	return shot("Space", follow + Vector3.new(6.5 - 0.7 * k, 3.4, 13), follow + Vector3.new(-6, -0.6, -30), 58, 0.12)
end

-- The landing. `l` is seconds since the cut to Vesper's sky ---------------------------------

local ENTRY = 4 -- the fall through the upper air, until the glow is gone
Launch.Touch = 8.2 -- the feet touch the platform
local CLOSE = 6.4 -- the camera moves next to the legs
local OUT = 9.7 -- the door
local WALK_FROM, WALK_TO = 9.9, 13

local REST = CFrame.new(0, -0.05, 2) -- where the lander stands on the platform

local COMES_FROM = Vector3.new(-0.43, 0, 0.9).Unit -- where in the sky, seen from the platform
local LEANS = Vector3.new(0, 1, 0):Cross(COMES_FROM) -- leaning around this tips it back that way

local function falling(l: number): Flight.Fall
	return Flight.fall(Launch.Touch - l)
end

-- The lander's feet. Its belly always points where it is going, as the air pushes it.
function Launch.descent(l: number): CFrame
	local now = falling(l)
	local at = COMES_FROM * -now.Along + Vector3.yAxis * (now.Height - Flight.legs(l - Launch.Touch))
	local settled = ease(l, Launch.Touch, Launch.Touch + 0.35) -- it comes to stand on all its legs
	return REST * CFrame.new(at) * CFrame.fromAxisAngle(LEANS, (now.Lean + now.Rock) * (1 - settled))
end

-- The glow of the hot air around it, 0 to 1. The heat peaks first, and the air still
-- glows while it presses hardest.
function Launch.heat(l: number): number
	if l >= ENTRY then
		return 0
	end
	local now = falling(l)
	return math.max(now.Heat, 0.9 * now.Drag)
end

-- How hard its engine brakes, 0 to 1.
function Launch.brake(l: number): number
	return falling(l).Burn * (1 - ease(l, Launch.Touch, Launch.Touch + 0.25))
end

-- The ramp is folded up against the door until the lander stands. `RampHinge` is where
-- it hangs, measured from the lander's feet.
Launch.RampParts = {} :: { [string]: boolean }
Launch.RampParts.LanderRamp, Launch.RampParts.LanderTreads = true, true
--X{ LanderRamp = true, LanderTreads = true }
Launch.RampHinge = CFrame.new(0, 4.5, -4.85)
local RAMP_FOLDED = rad(128)

-- How the ramp has turned from where it lies in the end.
function Launch.unfoldRamp(l: number): CFrame
	local down = ease(l, Launch.Touch + 0.35, Launch.Touch + 1.3)
	return Launch.RampHinge * CFrame.Angles(RAMP_FOLDED * (1 - down), 0, 0) * Launch.RampHinge:Inverse()
end

local DOOR = Vector3.new(0, 4.4, -2.8) -- the threshold, and the way down from there
local FOOT = Vector3.new(0, 0, -9)
Launch.Stand = CFrame.new(0, 0, -16) -- where the player takes over, facing the valley

local function strideOut(l: number): Vector3
	local slope, flat = (FOOT - DOOR).Magnitude, FOOT.Z - Launch.Stand.Position.Z
	local x = math.clamp((l - WALK_FROM) / (WALK_TO - WALK_FROM), 0, 1)
	local done = (1 - (1 - x) ^ 1.25) * (slope + flat) -- slows down at the end
	if done < slope then
		return DOOR:Lerp(FOOT, done / slope)
	end
	return FOOT - Vector3.zAxis * (done - slope)
end

local function landShot(l: number): Shot
	local at = Launch.descent(l).Position
	if l < ENTRY then -- falling next to it, with the whole valley below
		local k = l / ENTRY
		return shot(
			"Land",
			at + Vector3.new(24 - 6 * k, 15, 27),
			at + Vector3.new(4, 1, -8),
			66,
			0.15 + 1.9 * falling(l).Drag
		)
	elseif l < CLOSE then -- from the valley, with the mountains behind it
		local shake = 0.7 * falling(l).Drag + 0.4 * Launch.brake(l)
		local look = Vector3.new(at.X * 0.8, 7 + at.Y * 0.8, at.Z)
		return shot("Land", Vector3.new(-42, 15, -84), look, 26 + 10 * ease(l, ENTRY, CLOSE), shake)
	elseif l < OUT then -- next to the feet
		local k = (l - CLOSE) / (OUT - CLOSE)
		local bump = 1.4 * pulse(l, Launch.Touch + 0.05, 0.05, 0.5)
		return shot(
			"Land",
			Vector3.new(-11 - 0.6 * k, 3.4, -10.4),
			Vector3.new(0.5, 5.2 + at.Y * 0.5, 1),
			68,
			Launch.brake(l) * 0.8 + bump
		)
	end
	-- Out of the door, then around the pilot, to where the game's own camera will be.
	local feet = strideOut(l)
	local k = ease(l, OUT + 1, Launch.Finish - Launch.Land - 0.15)
	local turn = rad(152 - 130 * k) -- from in front of the pilot to behind
	local away = 11 + 1.5 * k
	local eye = feet + Vector3.new(math.sin(turn) * away, 2.6 + 3.9 * k, math.cos(turn) * away)
	return shot("Land", eye, feet + Vector3.new(0, 3.4 + 1.1 * k, 0), 62 + 8 * k, 0)
end

-- The whole film -----------------------------------------------------------------------------

function Launch.shot(t: number): Shot
	if t < Launch.Space then
		return siteShot(t)
	elseif t < Launch.Land then
		return spaceShot(t - Launch.Space)
	end
	return landShot(t - Launch.Land)
end

-- Where the pilot's double is: the feet, or the seat's top while sitting. Nil = out of sight.
Launch.Seat = CFrame.new(0, 1.7, 0.1)

function Launch.pilot(t: number): Pilot?
	local view = Launch.shot(t).Place
	if view == "Cabin" then
		return { Place = "Cabin", At = Launch.Seat, Pose = "Sit" }
	elseif t < Launch.Seated then
		local x = 21 - (21 - 6.5) * t / Launch.Seated
		return { Place = "Site", At = CFrame.new(x, BRIDGE, 0) * CFrame.Angles(0, rad(90), 0), Pose = "Walk" }
	elseif t >= Launch.Land + WALK_FROM - 0.2 then
		local l = t - Launch.Land
		return {
			Place = "Land",
			At = CFrame.new(strideOut(l)),
			Pose = if l > WALK_FROM and l < WALK_TO - 0.15 then "Walk" else "Stand",
		}
	end
	return nil
end

-- What the pilot feels, in Earth's gravity, or nil while standing on the ground.
function Launch.force(t: number): number?
	local s, l = t - Launch.Space, t - Launch.Land
	if t < Launch.Lift or l > Launch.Touch then
		return nil
	elseif s < 0 then
		return Flight.climb(t - Launch.Lift).Force
	elseif l < 0 then
		return Launch.burn(s) * 0.8 -- without the engine they float
	end
	return falling(l).Force
end

-- What is going on, in a word or two for the panel.
function Launch.phase(t: number): string
	local s, l = t - Launch.Space, t - Launch.Land
	if s < 0 then
		return if math.abs(t - Launch.Boom) < 1 then "MOST AIR PRESSURE" else "CLIMBING"
	elseif l < 0 then
		return if Launch.burn(s) > 0 then "ENGINE ON" else "FLOATING"
	end
	return if Launch.brake(l) > 0 then "ENGINE BRAKES" else "AIR BRAKES"
end

-- What covers the picture for a moment: how much, and its color.
function Launch.cover(t: number): (number, Color3)
	local black = 1 - ease(t, 0, 0.6)
	if black > 0 then
		return black, Color3.new()
	end
	local best, color = 0, Color3.new(1, 1, 1)
	local function flash(at: number, before: number, after: number, tone: Color3)
		local much = pulse(t, at, before, after)
		if much > best then
			best, color = much, tone
		end
	end
	flash(Launch.Space, 0.9, 1.1, Color3.fromRGB(250, 252, 255)) -- through the clouds
	flash(Launch.Space + Launch.Arrive, 0.25, 0.7, Color3.fromRGB(214, 232, 255)) -- out of the lines
	flash(Launch.Land, 0.6, 0.7, Color3.fromRGB(255, 176, 104)) -- into the fire
	return best, color
end

return Launch

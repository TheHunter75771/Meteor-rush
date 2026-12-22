--!strict
--[[
	Flight: the physics of the trip to Vesper.

	Two flights are worked out once, in small fixed steps, when the game starts. After
	that everyone looks up the same numbers, so the trip is the same on every device
	and can be joined or skipped at any moment. Nothing here is eased or drawn by hand:
	- climb: an engine with constant thrust, a rocket that gets lighter as it burns its
	  fuel, gravity, and air drag. Drag grows with the square of the speed and with the
	  density of the air, which thins out with height. The rocket leans a little and
	  gravity then bends its path.
	- fall: the lander hits Vesper's air fast. Drag slows it most where the air gets
	  thick, and it glows by the usual rule for hot air (the root of the density times
	  the cube of the speed). Its engine lights at the last moment that still stops it.

	Distances are in studs and times in film seconds. The air is only a few hundred studs
	deep instead of a hundred kilometers, so the flights fit the map. That only changes
	the scale. The numbers to change are in Config.Rocket.Physics.
]]

local Config = require(script.Parent.Config)

local Flight = {}

local numbers = Config.Rocket.Physics
local STEP = 1 / 120

-- Climbing out ------------------------------------------------------------------------------

export type Climb = {
	Height: number,
	Side: number, -- how far it has gone sideways
	Tilt: number, -- how far it leans, in radians
	Speed: number,
	Force: number, -- what the pilot feels, in Earth's gravity
	Press: number, -- how hard the air presses on it: 1 = the most of the whole climb
	Air: number, -- how dense the air is: 1 = on the ground
}

local function air(height: number, depth: number): number
	return math.exp(-math.max(0, height) / depth)
end

local function fly(): ({ Climb }, number)
	local c, g = numbers.Climb, numbers.EarthGravity
	local steps: { Climb } = {}
	local side, height, sideways, upward, tilt = 0, 0, 0, 0, 0
	local most, mostAt = 0, 0
	for i = 0, math.ceil(c.Time / STEP) do
		local t = i * STEP
		local mass = 1 - c.Burn * t -- 1 = full tanks
		local speed = math.sqrt(sideways * sideways + upward * upward)
		local density = air(height, c.AirDepth)
		local press = density * speed * speed
		if press > most then
			most, mostAt = press, t
		end
		if t < c.TurnAt then
			tilt = 0
		elseif t < c.TurnAt + c.TurnTime then
			tilt = c.Turn * (t - c.TurnAt) / c.TurnTime -- it steers for a moment
		else
			tilt = math.atan2(sideways, upward) -- and then follows its own path
		end
		local push = (c.Thrust * g - c.Drag * press) / mass
		steps[i + 1] = {
			Height = height,
			Side = side,
			Tilt = tilt,
			Speed = speed,
			Force = push / g,
			Press = press,
			Air = density,
		}
		sideways += push * math.sin(tilt) * STEP
		upward += (push * math.cos(tilt) - g) * STEP
		side += sideways * STEP
		height += upward * STEP
	end
	for _, step in steps do
		step.Press /= most
	end
	return steps, mostAt
end

local climb, climbPress = fly()
Flight.MostPress = climbPress -- seconds after liftoff when the air presses hardest

-- Between two steps, so it moves smoothly at any frame rate.
local function between<T>(steps: { T }, t: number): T
	local at = math.clamp(t / STEP, 0, #steps - 1)
	local i = math.min(math.floor(at), #steps - 2)
	local k = at - i
	local from, to = steps[i + 1] :: any, steps[i + 2] :: any
	local made = {}
	for name, value in from do
		made[name] = value + (to[name] - value) * k
	end
	return made :: any
end

-- `f` is seconds since liftoff.
function Flight.climb(f: number): Climb
	return between(climb, f)
end

-- Coming down -------------------------------------------------------------------------------

export type Fall = {
	Along: number, -- how far it still has to go sideways (negative), 0 = over the platform
	Height: number,
	Lean: number, -- how far it leans from upright, in radians
	Speed: number,
	Drag: number, -- 1 = the most of the whole fall
	Heat: number, -- the same for the glow
	Burn: number, -- the engine, 0 to 1
	Force: number, -- what the pilot feels, in Earth's gravity
	Rock: number, -- how it rocks in the wind, in radians
}
type State = { X: number, H: number, VX: number, VH: number }

local f, g = numbers.Fall, numbers.VesperGravity

-- One step under gravity, drag and `burn` of its engine. Drag works straight against the
-- way it moves. The engine first takes off the speed sideways, so it lands upright.
-- Answers the drag, the speed and how far it leans.
local function step(s: State, burn: number): (number, number, number)
	local speed = math.max(0.01, math.sqrt(s.VX * s.VX + s.VH * s.VH))
	local drag = f.Drag * air(s.H, f.AirDepth) * speed * speed
	local sideways = s.VX / speed
	if burn > 0 then
		sideways = math.min(f.MostLean, s.VX * f.Straighten / f.Engine)
	end
	local lean = math.asin(sideways)
	local engine = f.Engine * burn
	s.VX -= (drag * s.VX / speed + engine * sideways) * STEP
	s.VH -= (drag * s.VH / speed - engine * math.cos(lean) + g) * STEP
	s.X += s.VX * STEP
	s.H += s.VH * STEP
	return drag, speed, lean
end

local function start(): State
	return { X = 0, H = f.Height, VX = f.Speed * math.sin(f.Lean), VH = -f.Speed * math.cos(f.Lean) }
end

-- Falls until `lightAt`, then brakes until it is slow enough to touch down.
-- Answers how high it is then.
local function stopsAt(lightAt: number): number
	local s = start()
	while s.H > lightAt do
		step(s, 0)
	end
	local lit = 0
	while s.VH < -f.TouchSpeed and s.H > -200 do
		lit += STEP
		step(s, math.min(1, lit / f.EngineStart))
	end
	return s.H
end

local function land(): ({ Fall }, number, number)
	-- The latest height for the engine to light, found by trying.
	local low, high = 0, f.Height / 3
	for _ = 1, 22 do
		local middle = (low + high) / 2
		if stopsAt(middle) > 0 then
			high = middle
		else
			low = middle
		end
	end
	local s = start()
	local steps: { Fall } = {}
	local lit, burnAt, phase, mostDrag, mostHeat, peakAt = 0, 0, 0, 0, 0, 0
	while s.VH < -f.TouchSpeed or s.H > high do
		local t = #steps * STEP
		if s.H <= high then
			if lit == 0 then
				burnAt = t
			end
			lit += STEP
		end
		local burn = math.min(1, lit / f.EngineStart)
		local along, height = s.X, s.H
		local drag, speed, lean = step(s, burn)
		local heat = math.sqrt(air(height, f.AirDepth)) * speed ^ 3
		if drag > mostDrag then
			mostDrag, peakAt = drag, t
		end
		mostHeat = math.max(mostHeat, heat)
		-- The air turns its belly forward again and again, faster where it presses harder.
		phase += f.Rock * math.sqrt(drag) * STEP
		table.insert(steps, {
			Along = along,
			Height = height,
			Lean = lean,
			Speed = speed,
			Drag = drag,
			Heat = heat,
			Burn = burn,
			Force = (drag + f.Engine * burn) / numbers.EarthGravity,
			Rock = math.sin(phase) * math.min(0.12, 0.09 / (1 + drag) ^ 0.25) * (1 - burn),
		})
	end
	for _, item in steps do
		item.Along -= s.X
		item.Height -= s.H
		item.Drag /= mostDrag
		item.Heat /= mostHeat
	end
	return steps, burnAt, peakAt
end

local fall, burnAt, peakAt = land()
local fallTime = (#fall - 1) * STEP
Flight.FallTime = fallTime
Flight.BurnTime = fallTime - burnAt -- how long before the touchdown its engine lights
Flight.PeakTime = fallTime - peakAt -- and when the air brakes hardest

-- `left` is seconds until the feet touch the ground.
function Flight.fall(left: number): Fall
	return between(fall, fallTime - left)
end

-- How far the legs give after the touchdown: a spring with a damper that takes up the
-- last speed.
function Flight.legs(since: number): number
	if since <= 0 then
		return 0
	end
	local swing = f.LegSpring * math.sqrt(1 - f.LegDamping ^ 2)
	return f.TouchSpeed / swing * math.exp(-f.LegDamping * f.LegSpring * since) * math.sin(swing * since)
end

return Flight

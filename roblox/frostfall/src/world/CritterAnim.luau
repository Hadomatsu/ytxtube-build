--!strict
-- Moves the fox and the owl by posing their parts in code, no uploaded animations needed.
-- Parts are found by name: Body, Head, Tail, FootFL, FootFR, FootBL, FootBR, FootL, FootR, WingL, WingR.
-- Missing parts are fine, and any other part simply moves along with the body.
local Build = require(script.Parent.Build)

export type Kind = "Fox" | "Owl"
type State = "idle" | "walk" | "run" | "fly" | "hover"

-- An offset (x right, y up, z back) and then a turn (rx nose up, ry left, rz right side up).
type Move = { x: number, y: number, z: number, rx: number, ry: number, rz: number }

export type Motion = {
	kind: Kind,
	seed: number,
	time: number,
	phase: number, -- the step or wing beat cycle
	speed: number,
	turn: number,
	weights: { [State]: number },
	pose: { [string]: Move },
	pick: number?, -- seconds into picking up a snowflake
	rest: number, -- seconds until the next one
	still: number, -- seconds spent standing
	airborne: boolean,
	-- hold: 0 is lying free, 1 is in the mouth or the talons.
	flake: { size: number, hold: number, spin: number },
}

type Piece = { part: BasePart, key: string, rest: CFrame }
export type Rig = {
	kind: Kind,
	unit: number, -- studs per unit of the design below
	joints: { [string]: Vector3 },
	pieces: { Piece },
	flake: Model?,
	folded: boolean, -- the wings are modelled lying along the body, not spread
	beak: Vector3, -- where an owl holds a snowflake when it stands
}

local CritterAnim = {}

local PICK_TIME = 2.4
local ICE = Color3.fromRGB(214, 238, 255)

-- Where each part turns. at: in design units, for the built-in shapes. share: as a share of the
-- part's size from its middle, for imported meshes, so any import scale works.
type Joint = { at: { number }, share: { number } }
local JOINTS: { [Kind]: { [string]: Joint } } = {
	Fox = {
		Body = { at = { 0, 0.9, 0 }, share = { 0.018, -0.231, 0.074 } },
		Head = { at = { 0, 2.15, -0.15 }, share = { 0, -0.395, 0.188 } },
		Tail = { at = { 0, 1.5, 1.15 }, share = { 0, -0.067, -0.374 } },
		FootFL = { at = { -0.68, 0.42, -0.68 }, share = { 0, 0.34, 0 } },
		FootFR = { at = { 0.68, 0.42, -0.68 }, share = { 0, 0.34, 0 } },
		FootBL = { at = { -0.68, 0.42, 0.64 }, share = { 0, 0.34, 0 } },
		FootBR = { at = { 0.68, 0.42, 0.64 }, share = { 0, 0.34, 0 } },
	},
	Owl = {
		Body = { at = { 0, 0, 0 }, share = { 0, -0.096, -0.039 } },
		Head = { at = { 0, 0.5, 0 }, share = { 0, -0.4, 0 } },
		Tail = { at = { 0, -0.75, 0.7 }, share = { 0, 0.4, -0.4 } },
		WingL = { at = { -0.8, 0.28, 0.1 }, share = { 0.412, 0.052, -0.045 } },
		WingR = { at = { 0.8, 0.28, 0.1 }, share = { -0.412, 0.052, -0.045 } },
		FootL = { at = { -0.4, -1.15, -0.12 }, share = { 0, 0.218, 0.199 } },
		FootR = { at = { 0.4, -1.15, -0.12 }, share = { 0, 0.218, 0.199 } },
	},
}
-- The same for wings modelled lying along the body. The right one; the left is its mirror image.
local FOLDED_WING = { 0.127, 0.328, -0.194 }
-- How spread wings are turned to rest along the body.
local FOLD_UP, FOLD_BACK = -0.35, 1.25
local BODY_HEIGHT: { [Kind]: number } = { Fox = 2.6, Owl = 3.68 }
-- The point the whole animal tips about.
local CENTRE: { [Kind]: number } = { Fox = 1, Owl = 0 }

-- Moves that ride on another part's move. Everything rides on Root.
local ON_BODY: { [string]: boolean } = { Head = true, Tail = true, WingL = true, WingR = true }

local STATES: { State } = { "idle", "walk", "run", "fly", "hover" }
local KEYS = { "Root", "Body", "Head", "Tail", "WingL", "WingR", "FootL", "FootR", "FootFL", "FootFR", "FootBL", "FootBR" }

local sin, cos, max, min, exp = math.sin, math.cos, math.max, math.min, math.exp

---------------------------------------------------------------------------------------------------
-- Motion: plain numbers only
---------------------------------------------------------------------------------------------------

local function smooth(x: number): number
	x = max(0, min(1, x))
	return x * x * (3 - 2 * x)
end

-- Rises from 0 to 1 between a and b, and falls again between c and d.
local function during(t: number, a: number, b: number, c: number, d: number): number
	return smooth((t - a) / (b - a)) * (1 - smooth((t - c) / (d - c)))
end

local function chance(x: number): number
	return (sin(x * 127.1 + 311.7) * 43758.5453) % 1
end

-- Looks somewhere new every few seconds, with a quick turn and a long hold. -1 to 1.
local function glance(t: number, seed: number, every: number): number
	local n = t // every
	local from = if chance(n - 1 + seed) < 0.3 then 0 else chance(n - 1 + seed * 2) * 2 - 1
	local to = if chance(n + seed) < 0.3 then 0 else chance(n + seed * 2) * 2 - 1
	return from + (to - from) * smooth((t % every) / 0.35)
end

local function add(m: Motion, key: string, w: number, x: number, y: number, z: number, rx: number, ry: number, rz: number)
	local p = m.pose[key]
	p.x += w * x
	p.y += w * y
	p.z += w * z
	p.rx += w * rx
	p.ry += w * ry
	p.rz += w * rz
end

local function wings(m: Motion, w: number, up: number, back: number, twist: number)
	add(m, "WingR", w, 0, 0, 0, twist, -back, up)
	add(m, "WingL", w, 0, 0, 0, twist, back, -up)
end

type Pose = (Motion, number) -> ()

local function foxStep(m: Motion, w: number, key: string, p: number, reach: number, lift: number)
	add(m, key, w, 0, max(0, sin(p)) * lift, cos(p) * reach, max(0, sin(p)) * -0.35, 0, 0)
end

local FOX: { [State]: Pose } = {
	idle = function(m, w)
		local t = m.time
		local breath = sin(t * 2.2)
		local look = glance(t, m.seed, 2.3)
		local tilt = glance(t, m.seed + 5, 3.7)
		add(m, "Body", w, 0, 0.03 + 0.03 * breath, 0, 0.012 * breath, 0, 0)
		add(m, "Head", w, 0, 0.02 * sin(t * 2.2 - 0.6), 0, 0.05 * tilt, 0.45 * look, 0.16 * tilt)
		add(m, "Tail", w, 0, 0, 0, 0.05 * sin(t * 1.7), 0.3 * sin(t * 2.6), 0)
	end,
	walk = function(m, w)
		local p = m.phase
		add(m, "Body", w, 0, 0.05 + 0.05 * cos(p * 2), 0, 0.02 * sin(p * 2), 0.05 * cos(p), 0.06 * sin(p))
		add(m, "Head", w, 0, 0, 0, 0.05 * sin(p * 2 - 0.7), -0.04 * cos(p), -0.05 * sin(p))
		add(m, "Tail", w, 0, 0, 0, 0.06 * sin(p * 2 - 1), 0.22 * sin(p - 0.8), 0)
		foxStep(m, w, "FootFL", p, 0.24, 0.2)
		foxStep(m, w, "FootBR", p, 0.24, 0.2)
		foxStep(m, w, "FootFR", p + math.pi, 0.24, 0.2)
		foxStep(m, w, "FootBL", p + math.pi, 0.24, 0.2)
	end,
	run = function(m, w)
		local p = m.phase
		-- Off the ground in the first half of the cycle, gathering for the next bound in the second.
		local air, land = max(0, sin(p)), max(0, -sin(p))
		add(m, "Root", w, 0, 0.75 * air, 0, 0.17 * cos(p), 0, 0)
		add(m, "Body", w, 0, -0.1 * land, 0, 0, 0, 0)
		add(m, "Head", w, 0, 0.05 * sin(p - 0.9), -0.05, -0.11 * cos(p - 0.5) + 0.02, 0, 0)
		add(m, "Tail", w, 0, 0, 0, 0.32 * cos(p - 0.7) - 0.08, 0.1 * sin(p * 0.5), 0)
		for _, side in { "L", "R" } do
			add(m, "FootF" .. side, w, 0, 0.08 * air, 0.36 * cos(p + 0.35) - 0.06, 0.45 * air, 0, 0)
			add(m, "FootB" .. side, w, 0, 0.04 * air, 0.36 * cos(p - 0.7) + 0.06, -0.6 * air, 0, 0)
		end
	end,
	-- Never sent by the server today; a stretched glide in case a fox is ever off the ground.
	fly = function(m, w)
		local t = m.time
		add(m, "Root", w, 0, 0.1 * sin(t * 3), 0, 0.06 * sin(t * 3 + 1), 0, 0.05 * sin(t * 2.3))
		add(m, "Head", w, 0, 0, 0, 0.1, 0, 0)
		add(m, "Tail", w, 0, 0, 0, -0.15 + 0.1 * sin(t * 7), 0.12 * sin(t * 5), 0)
		for _, side in { "L", "R" } do
			add(m, "FootF" .. side, w, 0, 0.05, -0.32, 0.8, 0, 0)
			add(m, "FootB" .. side, w, 0, 0.05, 0.32, -0.9, 0, 0)
		end
	end,
}
FOX.hover = FOX.fly

local OWL: { [State]: Pose } = {
	-- Standing, wings folded along the sides.
	idle = function(m, w)
		local t = m.time
		local breath = sin(t * 2)
		local look, tilt = glance(t, m.seed, 2.1), glance(t, m.seed + 5, 3.3)
		add(m, "Body", w, 0, 0.03 * breath, 0, 0.015 * breath, 0.5 * look, 0.14 * tilt)
		wings(m, w, FOLD_UP + 0.03 * breath, FOLD_BACK, 0)
	end,
	walk = function(m, w)
		local p = m.phase
		add(m, "Body", w, 0, 0.05 * cos(p * 2) + 0.05, 0, -0.04, 0.1 * cos(p), 0.13 * sin(p))
		wings(m, w, -0.3 + 0.07 * sin(p * 2), 1.15, 0)
		add(m, "FootL", w, 0, 0.2 * max(0, sin(p)), 0.18 * cos(p), 0.3 * max(0, sin(p)), 0, 0)
		add(m, "FootR", w, 0, 0.2 * max(0, -sin(p)), -0.18 * cos(p), 0.3 * max(0, -sin(p)), 0, 0)
	end,
	-- A hurried scurry with the wings half out for balance.
	run = function(m, w)
		local p = m.phase
		add(m, "Root", w, 0, 0.16 * math.abs(sin(p)), 0, 0, 0, 0)
		add(m, "Body", w, 0, 0, 0, -0.22, 0.08 * cos(p), 0.12 * sin(p))
		wings(m, w, -0.1 + 0.28 * sin(p * 2), 0.45, 0)
		add(m, "FootL", w, 0, 0.24 * max(0, sin(p)), 0.3 * cos(p), 0.4 * max(0, sin(p)), 0, 0)
		add(m, "FootR", w, 0, 0.24 * max(0, -sin(p)), -0.3 * cos(p), 0.4 * max(0, -sin(p)), 0, 0)
	end,
	-- A few strong beats, then a glide.
	fly = function(m, w)
		local p, t = m.phase, m.time
		local beat = during((t + m.seed) % 3.4, 0, 0.35, 2, 2.5)
		add(m, "Root", w, 0, -0.2 * beat * sin(p) + 0.12 * sin(t * 1.3), 0, -0.42, 0, 0)
		add(m, "Body", w, 0, 0, 0, 0.05 * beat * cos(p), 0, 0)
		wings(m, w, beat * (0.12 + 0.62 * sin(p)) + (1 - beat) * (0.2 + 0.03 * sin(t * 5)), 0.12, beat * -0.28 * cos(p))
		for _, side in { "L", "R" } do
			add(m, "Foot" .. side, w, 0, 0.04, 0.12, -0.85, 0, 0)
		end
	end,
	-- Upright on the spot in the air, feet dangling.
	hover = function(m, w)
		local p, t = m.phase, m.time
		add(m, "Root", w, 0.1 * sin(t * 1.1), -0.13 * sin(p) + 0.15 * sin(t * 1.7), 0, 0.1, 0, 0.04 * sin(t * 1.1))
		add(m, "Body", w, 0, 0, 0, 0, 0.3 * glance(t, m.seed, 2.4), 0)
		wings(m, w, 0.1 + 0.5 * sin(p), 0.1, -0.22 * cos(p))
		add(m, "FootL", w, 0, 0, 0, -0.3 + 0.12 * sin(t * 3), 0, 0)
		add(m, "FootR", w, 0, 0, 0, -0.3 + 0.12 * sin(t * 3 + 1), 0, 0)
	end,
}

-- A snowflake appears, is taken, and the animal does a happy wiggle. Goes on top of the pose.
local function pickUp(m: Motion, t: number, strength: number)
	local dip = during(t, 0, 0.45, 0.65, 1) * strength
	local joy = during(t, 1, 1.15, 1.9, 2.2) * strength
	local wiggle = sin((t - 1) * 19)
	m.flake.size = during(t, 0.05, 0.35, 1.95, 2.3)
	m.flake.hold = smooth((t - 0.45) / 0.3)
	m.flake.spin = t * 2.4 * (1 - smooth((t - 0.45) / 0.3)) + 1.2 * m.flake.hold
	if m.kind == "Fox" then
		add(m, "Body", dip, 0, 0, -0.12, -0.24, 0, 0)
		add(m, "Head", dip, 0, -0.06, -0.12, -0.32, 0, 0)
		add(m, "Tail", dip, 0, 0, 0, -0.3, 0, 0)
		add(m, "Body", joy, 0, 0.07 * math.abs(wiggle), 0, 0.04, 0.05 * wiggle, 0.07 * wiggle)
		add(m, "Head", joy, 0, 0, 0, 0.14, 0, -0.12 * wiggle)
		add(m, "Tail", joy, 0, 0, 0, -0.12, 0.5 * wiggle, 0)
	elseif m.airborne then
		add(m, "Root", dip, 0, -0.45, 0, 0.12, 0, 0)
		wings(m, dip, 0.25, 0, 0)
		for _, side in { "L", "R" } do
			add(m, "Foot" .. side, dip + joy, 0, -0.05, -0.05, 0.25, 0, 0)
		end
		add(m, "Root", joy, 0, 0.1, 0, 0, 0, 0.1 * wiggle)
	else
		add(m, "Body", dip, 0, -0.1, -0.1, -0.55, 0, 0)
		wings(m, dip, 0.3, 0, 0)
		add(m, "Body", joy, 0, 0.06 * math.abs(wiggle), 0, 0.08, 0, 0.09 * wiggle)
		wings(m, joy, 0.3 + 0.2 * wiggle, -0.6, 0)
	end
end

function CritterAnim.motion(kind: Kind, seed: number): Motion
	local pose: { [string]: Move } = {}
	for _, key in KEYS do
		pose[key] = { x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0 }
	end
	return {
		kind = kind,
		seed = seed,
		time = seed * 1.7,
		phase = seed,
		speed = 0,
		turn = 0,
		weights = { idle = 1, walk = 0, run = 0, fly = 0, hover = 0 },
		pose = pose,
		pick = nil,
		rest = 2 + chance(seed) * 4,
		still = 0,
		airborne = false,
		flake = { size = 0, hold = 0, spin = 0 },
	}
end

-- speed in studs a second over the ground, turn in radians a second (left is positive).
function CritterAnim.step(m: Motion, dt: number, speed: number, turn: number, airborne: boolean)
	local ease = 1 - exp(-7 * dt)
	m.time += dt
	m.speed += (speed - m.speed) * ease
	m.turn += (turn - m.turn) * (1 - exp(-4 * dt))
	m.airborne = airborne

	local state: State
	if airborne then
		state = if m.speed > 4 then "fly" else "hover"
	else
		state = if m.speed > 8 then "run" elseif m.speed > 0.6 then "walk" else "idle"
	end
	local w = m.weights
	for _, name in STATES do
		w[name] += ((if name == state then 1 else 0) - w[name]) * ease
	end
	local pace = min(m.speed, 24)
	m.phase += dt * (w.walk * (5 + 0.8 * pace) + w.run * (9 + 0.4 * pace) + w.fly * 11 + w.hover * 10)

	for _, key in KEYS do
		local p = m.pose[key]
		p.x, p.y, p.z, p.rx, p.ry, p.rz = 0, 0, 0, 0, 0, 0
	end
	local poses = if m.kind == "Fox" then FOX else OWL
	for _, name in STATES do
		if w[name] > 0.002 then poses[name](m, w[name]) end
	end

	-- Lean into turns: a little on foot, a lot in the air.
	local lean = max(-1, min(1, m.turn * 0.4)) * min(1, m.speed / 6)
	add(m, "Root", lean, 0, 0, 0, 0, 0, if airborne then 0.6 else 0.14)
	add(m, "Head", lean, 0, 0, 0, 0, 0.25, 0)
	add(m, "Tail", lean, 0, 0, 0, 0, 0.3, 0)

	-- Pick something up soon after stopping, or now and then along the way.
	m.rest -= dt
	m.still = if m.speed < 0.6 then m.still + dt else 0
	if not m.pick and (m.rest <= 0 or (m.still > 0.8 and m.rest < 4)) then
		m.pick = 0
		m.rest = 8 + 5 * chance(m.time)
	end
	m.flake.size = 0
	local pick = m.pick
	if pick then
		pickUp(m, pick, 1 - 0.45 * min(1, m.speed / 8))
		pick += dt
		m.pick = if pick < PICK_TIME then pick else nil
	end
end

---------------------------------------------------------------------------------------------------
-- Rig: the parts in the world
---------------------------------------------------------------------------------------------------

local function vector(v: { number }): Vector3
	return Vector3.new(v[1], v[2], v[3])
end

-- model: an imported mesh model, or (builtIn) shapes placed around the origin, named after the part
-- they move with. Models face -Z.
function CritterAnim.rig(kind: Kind, model: Model, builtIn: boolean): Rig
	local joints: { [string]: Vector3 } = {}
	local pieces: { Piece } = {}
	local parts: { BasePart } = {}
	local body: BasePart?
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide = true, false
			table.insert(parts, d)
			if d.Name == "Body" or not body then body = d end
		end
	end
	for key, joint in JOINTS[kind] do
		joints[key] = vector(joint.at)
	end
	local origin, unit = CFrame.new(), 1
	if body and not builtIn then
		if body.Name == "Body" then unit = body.Size.Y / BODY_HEIGHT[kind] end
		origin = body.CFrame * CFrame.new(body.Size * vector(JOINTS[kind].Body.share))
		if kind == "Fox" then
			-- The fox stands on the ground, so its origin is under its feet.
			local low = math.huge
			for _, part in parts do
				low = min(low, origin:ToObjectSpace(part.CFrame).Y - part.Size.Y / 2)
			end
			origin *= CFrame.new(0, low, 0)
		end
	end
	local folded, beak = false, Vector3.new(0, -0.02, -1.5) * unit
	for _, part in parts do
		local joint = JOINTS[kind][part.Name]
		local rest = origin:ToObjectSpace(part.CFrame)
		if joint and not builtIn then
			local share = vector(joint.share)
			if (part.Name == "WingL" or part.Name == "WingR") and part.Size.Z > part.Size.X then
				folded = true
				share = Vector3.new(if part.Name == "WingL" then FOLDED_WING[1] else -FOLDED_WING[1], FOLDED_WING[2], FOLDED_WING[3])
			end
			joints[part.Name] = rest * (part.Size * share)
		end
		table.insert(pieces, { part = part, key = if joint then part.Name else "Body", rest = rest })
	end
	if folded and body then
		beak = Vector3.new(0, 0.5 * unit, origin:ToObjectSpace(body.CFrame).Z - body.Size.Z / 2 - 0.2 * unit)
	end
	return { kind = kind, unit = unit, joints = joints, pieces = pieces, flake = nil, folded = folded, beak = beak }
end

local function moved(rig: Rig, move: Move, joint: Vector3): CFrame
	return CFrame.new(joint + Vector3.new(move.x, move.y, move.z) * rig.unit)
		* CFrame.Angles(move.rx, move.ry, move.rz)
		* CFrame.new(-joint)
end

-- Swings a folded wing out to the side, where the poses above expect it, and back in at rest.
local function unfolded(rig: Rig, m: Motion, key: string): CFrame
	local side = if key == "WingR" then 1 else -1
	local move, joint = m.pose[key], rig.joints[key]
	local shut = m.weights.idle + m.weights.walk
	local out = Vector3.new(side * 0.3 * (1 - shut) * rig.unit, 0, 0)
	return CFrame.new(joint + out)
		* CFrame.Angles(move.rx, move.ry - side * (math.pi / 2 - FOLD_BACK) * shut, move.rz - side * FOLD_UP * shut)
		* CFrame.Angles(0, side * math.pi / 2, 0)
		* CFrame.new(-joint)
end

-- Every arm of the flake: a long bar and a little V near its tip. { along, across, length, tilt }
local ARM = { { 0.24, 0, 0.48, 0 }, { 0.36, 0.06, 0.18, 0.9 }, { 0.36, -0.06, 0.18, -0.9 } }

local function makeFlake(parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "Snowflake"
	for _ = 1, 6 * #ARM do
		Build.part(model, Vector3.one, CFrame.new(), ICE, Enum.Material.Neon)
	end
	model.Parent = parent
	return model
end

local function placeFlake(flake: Model, at: CFrame, size: number)
	for i, part in flake:GetChildren() do
		local bar = ARM[(i - 1) % #ARM + 1]
		local arm = CFrame.Angles(0, 0, (i - 1) // #ARM * math.pi / 3)
		local p = part :: BasePart
		p.Size = Vector3.new(bar[3], 0.075, 0.075) * size
		p.CFrame = at * arm * CFrame.new(bar[1] * size, bar[2] * size, 0) * CFrame.Angles(0, 0, bar[4])
	end
end

-- Puts every part where the motion says. root: where the animal stands and which way it looks.
function CritterAnim.apply(rig: Rig, m: Motion, root: CFrame)
	local pose, unit = m.pose, rig.unit
	local whole = root * moved(rig, pose.Root, Vector3.new(0, CENTRE[rig.kind] * unit, 0))
	local body = whole * moved(rig, pose.Body, rig.joints.Body)
	local frames: { [string]: CFrame } = { Body = body }
	for _, piece in rig.pieces do
		local key = piece.key
		local frame = frames[key]
		if not frame then
			if rig.folded and (key == "WingL" or key == "WingR") then
				frame = body * unfolded(rig, m, key)
			else
				frame = (if ON_BODY[key] then body else whole) * moved(rig, pose[key], rig.joints[key])
			end
			frames[key] = frame
		end
		piece.part.CFrame = frame * piece.rest
	end

	if m.flake.size > 0.01 then
		local free: CFrame, held: CFrame
		if rig.kind == "Fox" then
			free = root * CFrame.new(0, 0.45 * unit, -2.5 * unit)
			held = (frames.Head or body) * CFrame.new(0, 2.08 * unit, -2.2 * unit)
		elseif m.airborne then
			free = root * CFrame.new(0, -3.4 * unit, -0.4 * unit)
			held = whole * CFrame.new(0, -1.85 * unit, -0.5 * unit)
		else
			free = root * CFrame.new(0, -1.1 * unit, -1.9 * unit)
			held = body * CFrame.new(rig.beak)
		end
		local flake = rig.flake or makeFlake(rig.pieces[1].part.Parent :: Instance)
		rig.flake = flake
		placeFlake(flake, free:Lerp(held, m.flake.hold) * CFrame.Angles(0, 0, m.flake.spin), m.flake.size * unit * 0.8)
	elseif rig.flake then
		rig.flake:Destroy()
		rig.flake = nil
	end
end

return CritterAnim

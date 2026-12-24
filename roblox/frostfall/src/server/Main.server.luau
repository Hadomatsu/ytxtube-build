--!strict
-- Frostfall server: remotes, players, the clock and saving. The rules live in Winter.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TICK = 0.1
local AUTOSAVE = 90
local LOAD_TIMEOUT = 10
local READY_GAP = 0.5
local RESTART_GAP = 2
local CLICK_JITTER = 0.08 -- a click may arrive this early; it does not shorten the next cooldown
local CLICK_RANGE_SLACK = 6 -- studs the character may have moved while the click travelled
local WALL_MARGIN = 12 -- studs between the field and the invisible walls
local TOP_SPEED_SLACK = 2.5 -- a character moving faster than this times its speed freezes nothing

-- Remotes first, so clients waiting for them never see a half-filled folder for long.
local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
local function remote(name: string): RemoteEvent
	local event = Instance.new("RemoteEvent")
	event.Name = name
	event.Parent = remotes
	return event
end
local Snapshot = remote("Snapshot")
local Ready = remote("Ready")
local Froze = remote("Froze")
local Stats = remote("Stats")
local Click = remote("Click")
local ClickFx = remote("ClickFx")
local Buy = remote("Buy")
local Levels = remote("Levels")
local Biome = remote("Biome")
local Nova = remote("Nova")
local NovaFx = remote("NovaFx")
local Helpers = remote("Helpers")
local Finished = remote("Finished")
local Restart = remote("Restart")
remotes.Parent = ReplicatedStorage

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Winter = require(script.Parent.Winter)
local Save = require(script.Parent.Save)

-- Invisible floor, walls and spawn, so nobody falls while the client still builds the scenery.
local function buildFloor()
	local folder = Instance.new("Folder")
	folder.Name = "FrostfallBounds"
	local function solid(name: string, size: Vector3, position: Vector3)
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.Transparency = 1
		part.CastShadow = false
		part.CanQuery = false
		part.Size = size
		part.Position = position
		part.Parent = folder
	end
	local span = Config.GRID * Config.CELL + WALL_MARGIN * 2
	solid("Floor", Vector3.new(span + 40, 8, span + 40), Vector3.new(0, -4, 0))
	for _, side in { -1, 1 } do
		solid("Wall", Vector3.new(4, 200, span + 8), Vector3.new(side * (span / 2 + 2), 96, 0))
		solid("Wall", Vector3.new(span + 8, 200, 4), Vector3.new(0, 96, side * (span / 2 + 2)))
	end
	local spawnPoint = Instance.new("SpawnLocation")
	spawnPoint.Name = "Spawn"
	spawnPoint.Anchored = true
	spawnPoint.Transparency = 1
	spawnPoint.CanCollide = false
	spawnPoint.CanQuery = false
	spawnPoint.CastShadow = false
	spawnPoint.Neutral = true
	spawnPoint.Duration = 0
	spawnPoint.Size = Vector3.new(12, 1, 12)
	spawnPoint.Position = Vector3.new(0, -0.5, 0)
	spawnPoint.Parent = folder
	folder.Parent = workspace
end
buildFloor()

type Session = { lastReady: number, clickReady: number, novaReady: number, lastPosition: Vector3? }
local sessions: { [Player]: Session } = {}
local waiting: { [Player]: boolean } = {} -- asked for a Snapshot before the save was loaded
local loaded = false
local ownerId: number? = nil -- first player who joined; progress is stored under this id
local ownerHere = false -- what friends do after the owner has left is not written over the owner's save
local canSave = false
local saving = false
local lastRestart = 0

local function stats()
	Stats:FireAllClients(math.floor(Winter.flakes), Winter.percent())
end

local function sendSnapshot(player: Player)
	Snapshot:FireClient(player, {
		biome = Winter.biome,
		frozen = Winter.frozenList(),
		flakes = math.floor(Winter.flakes),
		percent = Winter.percent(),
		levels = Winter.levels,
		finished = Winter.finished,
	})
end

local function applySpeed(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = Winter.walkSpeed()
	end
end

-- Everything that changed goes out in an order the clients can apply one by one.
local function flush()
	local events = Winter.takeEvents()
	for source, indices in events.froze do
		Froze:FireAllClients(indices, source)
	end
	if events.levels then
		Levels:FireAllClients(Winter.levels)
		for _, player in Players:GetPlayers() do
			applySpeed(player)
		end
	end
	if events.biome then
		Biome:FireAllClients(Winter.biome)
	end
	if events.stats then
		stats()
	end
	if events.finished then
		Finished:FireAllClients(math.floor(Winter.seconds))
	end
	return events
end

local function save()
	local id = ownerId
	if not (loaded and canSave and ownerHere and id) then
		return
	end
	local data = Winter.serialize()
	while saving do
		task.wait()
	end
	saving = true
	Save.write(id, data)
	saving = false
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function load(player: Player)
	ownerId = player.UserId
	local done = false
	local function start(ok: boolean, data: any)
		if done then
			return
		end
		done = true
		canSave = ok
		Winter.restore(data)
		loaded = true
		for _, everyone in Players:GetPlayers() do
			applySpeed(everyone)
		end
		for asked in waiting do
			if asked.Parent then
				sendSnapshot(asked)
			end
		end
		table.clear(waiting)
	end
	task.delay(LOAD_TIMEOUT, start, false, nil)
	start(Save.load(player.UserId))
end

local function onCharacter(player: Player, character: Model)
	local session = sessions[player]
	if session then
		session.lastPosition = nil
	end
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and player.Character == character then
		applySpeed(player)
	end
end

local function onPlayer(player: Player)
	if sessions[player] then
		return
	end
	sessions[player] = { lastReady = -math.huge, clickReady = 0, novaReady = 0, lastPosition = nil }
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
	if not ownerId then
		ownerHere = true
		load(player)
	elseif player.UserId == ownerId then
		ownerHere = true
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayer, player)
end

Players.PlayerRemoving:Connect(function(player)
	sessions[player] = nil
	waiting[player] = nil
	if player.UserId == ownerId and ownerHere then
		task.spawn(save) -- takes its copy of the progress before the flag below changes
		ownerHere = false
	end
end)

Ready.OnServerEvent:Connect(function(player)
	local session = sessions[player]
	local now = os.clock()
	if not session or now - session.lastReady < READY_GAP then
		return
	end
	session.lastReady = now
	if loaded then
		sendSnapshot(player)
	else
		waiting[player] = true
	end
end)

Click.OnServerEvent:Connect(function(player, point: unknown)
	local session = sessions[player]
	local now = os.clock()
	if not loaded or not session or now < session.clickReady - CLICK_JITTER or typeof(point) ~= "Vector3" then
		return
	end
	local target = Vector3.new(point.X, 0, point.Z)
	local root = rootOf(player)
	if not root then
		return
	end
	local distance = (target - Vector3.new(root.Position.X, 0, root.Position.Z)).Magnitude
	if not (distance <= Config.CLICK_RANGE + CLICK_RANGE_SLACK) then -- written so that NaN fails too
		return
	end
	local radius = Winter.click(target)
	if radius then
		local cooldown = Winter.clickCooldown()
		session.clickReady = math.max(now, session.clickReady) + cooldown
		ClickFx:FireClient(player, target, radius, cooldown)
		flush()
	end
end)

Buy.OnServerEvent:Connect(function(_player, id: unknown)
	if loaded and type(id) == "string" and Winter.buy(id) then
		flush()
	end
end)

Nova.OnServerEvent:Connect(function(player)
	local session = sessions[player]
	local now = os.clock()
	if not loaded or not session or now < session.novaReady then
		return
	end
	local root = rootOf(player)
	if not root then
		return
	end
	local position = Vector3.new(root.Position.X, 0, root.Position.Z)
	local radius = Winter.nova(position)
	if radius then
		session.novaReady = now + Config.NOVA_COOLDOWN
		NovaFx:FireAllClients(position, radius, Config.NOVA_COOLDOWN)
		flush()
	end
end)

Restart.OnServerEvent:Connect(function()
	local now = os.clock()
	if not Winter.finished or now - lastRestart < RESTART_GAP then
		return
	end
	lastRestart = now
	Winter.reset()
	Levels:FireAllClients(Winter.levels)
	Biome:FireAllClients(Winter.biome)
	stats()
	for player in sessions do
		applySpeed(player)
		sendSnapshot(player)
	end
end)

-- Living characters close to the ground that did not just jump across the map.
local function frostPositions(dt: number): { Vector3 }
	local positions = {}
	local limit = Winter.walkSpeed() * TOP_SPEED_SLACK * dt + 4
	for player, session in sessions do
		local root = rootOf(player)
		if root then
			local position = root.Position
			if position.Y < -20 then
				root.AssemblyLinearVelocity = Vector3.zero;
				(player.Character :: Model):PivotTo(CFrame.new(0, 5, 0))
				session.lastPosition = nil
				continue
			end
			local flat = Vector3.new(position.X, 0, position.Z)
			local last = session.lastPosition
			session.lastPosition = flat
			if last and (flat - last).Magnitude <= limit and position.Y < 20 then
				table.insert(positions, flat)
			end
		else
			session.lastPosition = nil
		end
	end
	return positions
end

local helpersShown = false
local function sendHelpers()
	local foxes, owls = Winter.helperPositions()
	local any = #foxes + #owls > 0
	if any or helpersShown then
		Helpers:FireAllClients({ foxes = foxes, owls = owls })
	end
	helpersShown = any
end

local elapsed = 0
RunService.Heartbeat:Connect(function(dt)
	elapsed += dt
	if elapsed < TICK then
		return
	end
	local step = math.min(elapsed, 0.5)
	elapsed = 0
	local players = #Players:GetPlayers()
	if not loaded or players == 0 then
		return
	end
	Winter.step(step, frostPositions(step), players)
	local events = flush()
	sendHelpers()
	if events.biome or events.finished then
		task.spawn(save)
	end
end)

task.spawn(function()
	while true do
		task.wait(AUTOSAVE)
		save()
	end
end)

game:BindToClose(function()
	save()
	while saving do
		task.wait()
	end
end)

--!strict
-- Progress of the shared field, stored under the first player who joined the server.
local DataStoreService = game:GetService("DataStoreService")

local ATTEMPTS = 3

local Save = {}

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore("FrostfallRuns")
	end)
	if ok then
		store = result
	else
		warn("Frostfall: progress will not be saved:", result)
	end
end

local function key(userId: number): string
	return "run_" .. userId
end

-- ok = false means the store could not be read; then nothing may be written over it either.
function Save.load(userId: number): (boolean, any)
	local current = store
	if not current then
		return false, nil
	end
	for attempt = 1, ATTEMPTS do
		local ok, result = pcall(function()
			return current:GetAsync(key(userId))
		end)
		if ok then
			return true, result
		end
		warn("Frostfall: loading failed:", result)
		if attempt < ATTEMPTS then
			task.wait(attempt)
		end
	end
	return false, nil
end

function Save.write(userId: number, data: { [string]: any }): boolean
	local current = store
	if not current then
		return false
	end
	for attempt = 1, ATTEMPTS do
		local ok, result = pcall(function()
			current:SetAsync(key(userId), data, { userId })
		end)
		if ok then
			return true
		end
		warn("Frostfall: saving failed:", result)
		if attempt < ATTEMPTS then
			task.wait(attempt)
		end
	end
	return false
end

return Save

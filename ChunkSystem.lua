local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local CHUNK_SIZE = 64
local RENDER_DISTANCE = 1 -- render distance and if 3 = render = good like minecraft if 1 = renders slowy GIMME LUAU ROLE ALREADY
local UPDATE_INTERVAL = 0.5
local PART_SIZE = Vector3.new(4, 4, 4)
local CHUNK_FOLDER_NAME = "ChunkedWorld"

local chunkFolder = Workspace:FindFirstChild(CHUNK_FOLDER_NAME)
if not chunkFolder then
	chunkFolder = Instance.new("Folder")
	chunkFolder.Name = CHUNK_FOLDER_NAME
	chunkFolder.Parent = Workspace
end

local BIOMES = {
	Plains = { color = BrickColor.new("Bright green"),      height = 1, material = Enum.Material.Grass         },
	Desert = { color = BrickColor.new("Bright yellow"),     height = 1, material = Enum.Material.Sand          },
	Snow   = { color = BrickColor.new("White"),             height = 2, material = Enum.Material.Snow          },
	Forest = { color = BrickColor.new("Dark green"),        height = 3, material = Enum.Material.Grass         },
	Stone  = { color = BrickColor.new("Medium stone grey"), height = 4, material = Enum.Material.SmoothPlastic },
}

local BIOME_LIST = { "Plains", "Desert", "Snow", "Forest", "Stone" }

local function getBiome(cx, cz)
	local seed = math.floor(cx * 73856093 + cz * 19349663)
	local index = (math.abs(seed) % #BIOME_LIST) + 1
	return BIOMES[BIOME_LIST[index]]
end

local function worldToChunk(worldPos)
	local cx = math.floor(worldPos.X / CHUNK_SIZE)
	local cz = math.floor(worldPos.Z / CHUNK_SIZE)
	return cx, cz
end

local function chunkKey(cx, cz)
	return tostring(cx) .. "_" .. tostring(cz)
end

local Chunk = {}
Chunk.__index = Chunk

function Chunk.new(cx, cz)
	local self = setmetatable({}, Chunk)
	self.CX = cx
	self.CZ = cz
	self.Key = chunkKey(cx, cz)
	self.IsLoaded = false
	self.IsGenerating = false
	self.Model = nil
	self.Biome = getBiome(cx, cz)
	return self
end

function Chunk:Generate()
	if self.IsLoaded or self.IsGenerating then return end
	self.IsGenerating = true

	local model = Instance.new("Model")
	model.Name = "Chunk_" .. self.Key

	local biome = self.Biome
	local originX = self.CX * CHUNK_SIZE
	local originZ = self.CZ * CHUNK_SIZE
	local stepSize = PART_SIZE.X
	local columns = CHUNK_SIZE / stepSize

	for x = 0, columns - 1 do
		for z = 0, columns - 1 do
			local worldX = originX + x * stepSize + stepSize / 2
			local worldZ = originZ + z * stepSize + stepSize / 2
			local noiseVal = math.noise(worldX * 0.03, worldZ * 0.03, 42)
			local stackCount = math.max(1, math.floor((noiseVal + 1) * biome.height * 2))

			for y = 0, stackCount - 1 do
				local part = Instance.new("Part")
				part.Size = PART_SIZE
				part.CFrame = CFrame.new(worldX, y * PART_SIZE.Y, worldZ)
				part.BrickColor = biome.color
				part.Material = biome.material
				part.Anchored = true
				part.TopSurface = Enum.SurfaceType.Smooth
				part.BottomSurface = Enum.SurfaceType.Smooth
				part.Parent = model
			end
		end
	end

	model.Parent = chunkFolder
	self.Model = model
	self.IsLoaded = true
	self.IsGenerating = false
end

function Chunk:Unload()
	if not self.IsLoaded then return end
	if self.Model then
		self.Model:Destroy()
		self.Model = nil
	end
	self.IsLoaded = false
	self.IsGenerating = false
end

local PlayerStreamer = {}
PlayerStreamer.__index = PlayerStreamer

function PlayerStreamer.new(player)
	local self = setmetatable({}, PlayerStreamer)
	self.Player = player
	self.LoadedChunks = {}
	self.LastChunkX = nil
	self.LastChunkZ = nil
	self.Active = true
	return self
end

function PlayerStreamer:GetPlayerChunk()
	local char = self.Player.Character
	if not char then return nil, nil end
	local root = char:FindFirstChild("HumanoidRootPart")
	if not root then return nil, nil end
	return worldToChunk(root.Position)
end

function PlayerStreamer:GetChunksInRange(cx, cz)
	local inRange = {}
	for dx = -RENDER_DISTANCE, RENDER_DISTANCE do
		for dz = -RENDER_DISTANCE, RENDER_DISTANCE do
			if math.sqrt(dx * dx + dz * dz) <= RENDER_DISTANCE then
				table.insert(inRange, chunkKey(cx + dx, cz + dz))
			end
		end
	end
	return inRange
end

function PlayerStreamer:Update(chunkCache, allStreamers)
	if not self.Active then return end

	local cx, cz = self:GetPlayerChunk()
	if not cx then return end

	if cx == self.LastChunkX and cz == self.LastChunkZ then return end
	self.LastChunkX = cx
	self.LastChunkZ = cz

	local needed = {}
	for _, key in ipairs(self:GetChunksInRange(cx, cz)) do
		needed[key] = true
	end

	for key in pairs(needed) do
		if not self.LoadedChunks[key] then
			if not chunkCache[key] then
				local parts = string.split(key, "_")
				local ncx = tonumber(parts[1])
				local ncz = tonumber(parts[2])
				if ncx and ncz then
					chunkCache[key] = Chunk.new(ncx, ncz)
				end
			end
			if chunkCache[key] then
				local chunk = chunkCache[key]
				task.spawn(function()
					chunk:Generate()
				end)
				self.LoadedChunks[key] = true
			end
		end
	end

	for key in pairs(self.LoadedChunks) do
		if not needed[key] then
			local othersNeed = false
			for _, other in pairs(allStreamers) do
				if other ~= self and other.LoadedChunks[key] then
					othersNeed = true
					break
				end
			end
			if not othersNeed and chunkCache[key] then
				local chunk = chunkCache[key]
				task.spawn(function()
					chunk:Unload()
				end)
				chunkCache[key] = nil
			end
			self.LoadedChunks[key] = nil
		end
	end
end

function PlayerStreamer:Destroy(chunkCache, allStreamers)
	self.Active = false
	for key in pairs(self.LoadedChunks) do
		local othersNeed = false
		for _, other in pairs(allStreamers) do
			if other ~= self and other.LoadedChunks[key] then
				othersNeed = true
				break
			end
		end
		if not othersNeed and chunkCache[key] then
			chunkCache[key]:Unload()
			chunkCache[key] = nil
		end
	end
	self.LoadedChunks = {}
end

local ChunkSystem = {}
ChunkSystem.__index = ChunkSystem
ChunkSystem._streamers = {}
ChunkSystem._chunkCache = {}
ChunkSystem._running = false

function ChunkSystem:Start()
	if self._running then return end
	self._running = true

	local function setupPlayer(player)
		player.CharacterAdded:Connect(function()
			task.wait(1)
			self._streamers[player.UserId] = PlayerStreamer.new(player)
			print(("[ChunkSystem] Streamer created for %s"):format(player.Name))
		end)
		if player.Character then
			self._streamers[player.UserId] = PlayerStreamer.new(player)
			print(("[ChunkSystem] Streamer created for %s"):format(player.Name))
		end
	end

	for _, player in ipairs(Players:GetPlayers()) do
		setupPlayer(player)
	end

	Players.PlayerAdded:Connect(function(player)
		setupPlayer(player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		local streamer = self._streamers[player.UserId]
		if streamer then
			streamer:Destroy(self._chunkCache, self._streamers)
			self._streamers[player.UserId] = nil
			print(("[ChunkSystem] Streamer removed for %s"):format(player.Name))
		end
	end)

	task.spawn(function()
		while self._running do
			task.wait(UPDATE_INTERVAL)
			for _, streamer in pairs(self._streamers) do
				task.spawn(function()
					streamer:Update(self._chunkCache, self._streamers)
				end)
			end
		end
	end)

	print("[ChunkSystem] Started successfully")
end

function ChunkSystem:Stop()
	self._running = false
	for _, streamer in pairs(self._streamers) do
		streamer:Destroy(self._chunkCache, self._streamers)
	end
	self._streamers = {}
	self._chunkCache = {}
	chunkFolder:ClearAllChildren()
	print("[ChunkSystem] Stopped and cleared all chunks")
end

function ChunkSystem:GetLoadedChunkCount()
	local count = 0
	for _, chunk in pairs(self._chunkCache) do
		if chunk.IsLoaded then
			count += 1
		end
	end
	return count
end

return ChunkSystem

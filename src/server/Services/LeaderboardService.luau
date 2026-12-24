--!strict
-- Classements :
--   1. leaderstats (liste des joueurs de Roblox) : niveau total (Mineur + Forgeron) et recettes secrètes.
--   2. Score mondial : niveau total, écrit dans un OrderedDataStore (clé = UserId). Le même store peut
--      alimenter les onglets Friends / Global de la liste des joueurs (à activer dans le Creator Hub).
--   3. Tableau des records du hub (tag "RecordsBoard") : top 10 mondial + joueurs du serveur (secrets trouvés).

local CollectionService = game:GetService("CollectionService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local DataService = require(script.Parent:WaitForChild("DataService"))

local BOARD_TAG = "RecordsBoard"
-- Studio a son propre classement : un essai ne doit jamais remplacer le vrai score d'un joueur
local STORE_NAME = if RunService:IsStudio() then "TotalLevel_Studio" else "TotalLevel_v1"
local REFRESH_INTERVAL = 60 -- secondes : écriture des scores modifiés, puis lecture du top mondial
local TOP_SIZE = 10

local LeaderboardService = {}

local store = DataStoreService:GetOrderedDataStore(STORE_NAME)
local lastWritten: { [Player]: number } = {} -- dernier score écrit (évite les écritures inutiles)
local topWorld: { { name: string, score: number } }? = nil -- nil tant que la 1re lecture n'a pas réussi
local nameCache: { [number]: string } = {}

local hiddenTotal = 0
for _, recipe in Recipes.List do
	if recipe.hidden then
		hiddenTotal += 1
	end
end

local function totalLevel(profile: DataService.Profile): number
	local total = 0
	for _, progress in profile.professions do
		total += progress.level
	end
	return total
end

local function secretsFound(profile: DataService.Profile): number
	local count = 0
	for _, recipe in Recipes.List do
		if recipe.hidden and profile.discovered[recipe.id] then
			count += 1
		end
	end
	return count
end

-- ===== leaderstats =====

local function stat(folder: Folder, name: string): IntValue
	local existing = folder:FindFirstChild(name)
	if existing and existing:IsA("IntValue") then
		return existing
	end
	local value = Instance.new("IntValue")
	value.Name = name
	value.Parent = folder
	return value
end

local function updateStats(player: Player)
	local profile = DataService.get(player)
	if not profile then
		return
	end
	local folder = player:FindFirstChild("leaderstats")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "leaderstats"
		folder.Parent = player
	end
	stat(folder :: Folder, "Level").Value = totalLevel(profile)
	stat(folder :: Folder, "Secrets").Value = secretsFound(profile)
end

-- ===== Score mondial =====

local function writeScore(player: Player)
	local profile = DataService.get(player)
	if not profile then
		return
	end
	local score = totalLevel(profile)
	if lastWritten[player] == score then
		return
	end
	local ok, err = pcall(function()
		store:SetAsync(tostring(player.UserId), score)
	end)
	if ok then
		lastWritten[player] = score
	else
		warn(`[Leaderboard] Écriture du score de {player.Name} impossible : {err}`)
	end
end

local function nameOf(userId: number): string
	local cached = nameCache[userId]
	if cached then
		return cached
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local result = if ok then name else "Player"
	nameCache[userId] = result
	return result
end

local function readTop()
	local ok, pages = pcall(function()
		return store:GetSortedAsync(false, TOP_SIZE)
	end)
	if not ok then
		warn(`[Leaderboard] Lecture du top impossible : {pages}`)
		return
	end
	local entries = {}
	for _, entry in (pages :: DataStorePages):GetCurrentPage() do
		local userId = tonumber(entry.key)
		if userId and userId > 0 then -- négatif : joueur simulé par un ancien test
			table.insert(entries, { name = nameOf(userId), score = entry.value :: number })
		end
	end
	topWorld = entries
end

-- ===== Tableau du hub =====

local function row(parent: Instance, order: number, left: string, right: string, color: Color3)
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, 56)
	frame.LayoutOrder = order
	frame.Parent = parent
	for i, text in { left, right } do
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Text = text
		label.TextColor3 = color
		label.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
		label.TextScaled = true
		label.TextXAlignment = if i == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
		label.Size = if i == 1 then UDim2.fromScale(0.78, 1) else UDim2.fromScale(0.22, 1)
		label.Position = if i == 1 then UDim2.new() else UDim2.fromScale(0.78, 0)
		label.Parent = frame
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 3
		stroke.Color = Color3.fromHex("#1a0f2e")
		stroke.Parent = label
	end
end

local function column(parent: Instance, x: number, title: string, color: Color3): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = Color3.fromHex("#22173f")
	frame.Size = UDim2.new(0.47, 0, 1, -40)
	frame.Position = UDim2.new(x, 0, 0, 20)
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 30)
	corner.Parent = frame
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 28)
	padding.PaddingRight = UDim.new(0, 28)
	padding.PaddingTop = UDim.new(0, 18)
	padding.Parent = frame
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 6)
	list.Parent = frame
	local header = Instance.new("TextLabel")
	header.BackgroundTransparency = 1
	header.Text = title
	header.TextColor3 = color
	header.FontFace = Font.fromEnum(Enum.Font.LuckiestGuy)
	header.TextScaled = true
	header.Size = UDim2.new(1, 0, 0, 80)
	header.LayoutOrder = 0
	header.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 4
	stroke.Color = Color3.fromHex("#1a0f2e")
	stroke.Parent = header
	return frame
end

local MEDALS = { Color3.fromHex("#ffbf1f"), Color3.fromHex("#d9e2ec"), Color3.fromHex("#e0904a") }

local function drawBoard(board: Instance)
	local screen = if board:IsA("BasePart") then board else board:FindFirstChild("Screen", true)
	if not screen or not screen:IsA("BasePart") then
		return
	end
	local gui = screen:FindFirstChild("RecordsGui")
	if gui then
		gui:Destroy()
	end
	local surface = Instance.new("SurfaceGui")
	surface.Name = "RecordsGui"
	surface.Face = Enum.NormalId.Front
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 50
	surface.LightInfluence = 0.3
	surface.Parent = screen
	local background = Instance.new("Frame")
	background.BackgroundColor3 = Color3.fromHex("#2b1e4d")
	background.Size = UDim2.fromScale(1, 1)
	background.Parent = surface

	local world = column(background, 0.02, "TOP LEVELS", Color3.fromHex("#ffbf1f"))
	if not topWorld or #topWorld == 0 then
		row(world, 1, if topWorld then "No records yet" else "Loading...", "", Color3.fromHex("#b7aade"))
	end
	for i, entry in topWorld or {} do
		row(world, i, `{i}. {entry.name}`, tostring(entry.score), MEDALS[i] or Color3.new(1, 1, 1))
	end

	local here = column(background, 0.51, "SECRETS FOUND", Color3.fromHex("#ff5ec8"))
	local players = {}
	for _, player in Players:GetPlayers() do
		local profile = DataService.get(player)
		if profile then
			table.insert(players, { name = player.DisplayName, score = secretsFound(profile) })
		end
	end
	table.sort(players, function(a, b)
		return a.score > b.score
	end)
	for i, entry in players do
		if i > TOP_SIZE then
			break
		end
		row(here, i, `{i}. {entry.name}`, `{entry.score}/{hiddenTotal}`, MEDALS[i] or Color3.new(1, 1, 1))
	end
end

local function drawAll()
	for _, board in CollectionService:GetTagged(BOARD_TAG) do
		drawBoard(board)
	end
end

function LeaderboardService:Start()
	DataService.onDirty(function(player)
		task.defer(updateStats, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		writeScore(player)
		lastWritten[player] = nil
	end)
	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			task.spawn(writeScore, player)
		end
	end)
	CollectionService:GetInstanceAddedSignal(BOARD_TAG):Connect(drawBoard)

	Players.PlayerAdded:Connect(function()
		task.delay(5, drawAll) -- colonne « joueurs du serveur » à jour sans attendre la boucle
	end)

	while true do
		for _, player in Players:GetPlayers() do
			writeScore(player)
		end
		readTop()
		drawAll()
		task.wait(REFRESH_INTERVAL)
	end
end

return LeaderboardService

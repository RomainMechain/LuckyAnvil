--!strict
-- Outil de récolte en main : chaque joueur reçoit un Tool Roblox avec sa meilleure pioche (ou ses mains).
-- Le Tool sert à trois choses : le modèle visible en main (tout le serveur le voit), l'animation de coup
-- du script Animate par défaut (« toolanim »), et l'entrée universelle (clic, tap, gâchette de manette :
-- Tool.Activated). La logique des coups est dans HarvestService.
--
-- Les modèles 3D des pioches sont préparés une fois en mode édition (MapBuilder.prepareTools) dans
-- ServerStorage.ToolModels, avec le pivot à la poignée.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Economy = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Economy"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local Icons = require(ServerStorage:WaitForChild("Icons"))
local DataService = require(script.Parent:WaitForChild("DataService"))

local TOOL_ATTRIBUTE = "MiningTool" -- id de l'outil (« CopperPickaxe », « BareHands »)
local TOOL_LENGTH = 4.2 -- longueur du modèle en main (studs)
local BARE_HANDS = "BareHands"

local ToolService = {}

-- ===== Puissance =====

-- Meilleur outil possédé (id d'objet), ou « BareHands ».
function ToolService.bestTool(profile: DataService.Profile): string
	local best, bestPower = BARE_HANDS, Economy.Harvest.ToolPower.BareHands
	for _, item in profile.items do
		local power = (Economy.Harvest.ToolPower :: { [string]: number })[item.id]
		if power and power > bestPower then
			best, bestPower = item.id, power
		end
	end
	return best
end

-- Dégâts d'un coup contre une ressource : meilleure pioche, ou outil spécialisé s'il est plus fort.
function ToolService.power(profile: DataService.Profile, resourceId: string): number
	local power = (Economy.Harvest.ToolPower :: { [string]: number })[ToolService.bestTool(profile)]
	for _, item in profile.items do
		local special = (Economy.Harvest.SpecialistPower :: { [string]: { resource: string, power: number } })[item.id]
		if special and special.resource == resourceId and special.power > power then
			power = special.power
		end
	end
	return power
end

-- L'outil de récolte est-il en main ?
function ToolService.isEquipped(player: Player): boolean
	local character = player.Character
	if not character then
		return false
	end
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute(TOOL_ATTRIBUTE) then
			return true
		end
	end
	return false
end

-- ===== Construction du Tool =====

local function buildTool(toolId: string): Tool
	local tool = Instance.new("Tool")
	tool.CanBeDropped = false
	tool:SetAttribute(TOOL_ATTRIBUTE, toolId)

	local recipe = Recipes.ById[toolId]
	tool.Name = if recipe then recipe.name else "Hands"
	local icon = Icons[toolId]
	if icon and icon ~= "" then
		tool.TextureId = icon
	end

	-- Poignée invisible « Handle » : le script Animate ne joue l'animation de coup que si elle existe
	-- (mains nues comprises). Le modèle est soudé dessus, son pivot (la poignée du FBX) à sa place.
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.4, 0.4, 0.4)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Parent = tool

	local models = ServerStorage:FindFirstChild("ToolModels")
	local template = recipe and recipe.model and models and models:FindFirstChild(recipe.model)
	if not template or not template:IsA("Model") then
		if recipe then
			warn(`[Tool] Modèle de {toolId} absent de ServerStorage.ToolModels (MapBuilder.prepareTools)`)
		end
		return tool -- mains nues : coup de poing, sans modèle
	end

	local model = template:Clone()
	local _, size = model:GetBoundingBox()
	model:ScaleTo(model:GetScale() * TOOL_LENGTH / math.max(size.X, size.Y, size.Z))
	handle.CFrame = model:GetPivot()
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = part
			weld.Parent = part
		end
	end
	model.Parent = tool
	-- Modèle construit le long de +Y, poignée à l'origine : manche droit, tête vers l'avant (réglé en jeu).
	tool.Grip = CFrame.Angles(0, math.rad(90), 0)
	return tool
end

-- Donne (ou remplace) l'outil du joueur s'il a changé, puis le met en main.
local function refresh(player: Player)
	local profile = DataService.get(player)
	local character = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not profile or not character or not backpack or not humanoid then
		return
	end
	local wanted = ToolService.bestTool(profile)

	local current: Tool? = nil
	for _, container in { character, backpack } do
		for _, child in container:GetChildren() do
			if child:IsA("Tool") and child:GetAttribute(TOOL_ATTRIBUTE) then
				if child:GetAttribute(TOOL_ATTRIBUTE) == wanted and not current then
					current = child
				else
					child:Destroy() -- ancien outil (ou doublon)
				end
			end
		end
	end
	if current then
		return
	end

	local tool = buildTool(wanted)
	tool.Parent = backpack
	humanoid:EquipTool(tool)
end

function ToolService:Start()
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Humanoid")
			refresh(player)
		end)
		if player.Character then
			task.spawn(refresh, player)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	-- Profil chargé ou nouvel objet forgé : on vérifie si une meilleure pioche est arrivée.
	DataService.onDirty(function(player)
		task.defer(refresh, player)
	end)
end

return ToolService

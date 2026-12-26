--!strict
-- Bouton INVITE du HUD, à côté du 2× XP : ouvre la fenêtre d'invitation de Roblox. Tant que des amis sont sur le
-- serveur, il devient vert et affiche le bonus d'XP (attribut FriendXp, posé par FriendService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Rules = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Economy")).Friends
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local player = Players.LocalPlayer

local FriendsController = {}

local button: Frame
local label: TextButton
local asking = false
local shown = 0 -- bonus déjà annoncé au joueur

local function percent(bonus: number): number
	return math.floor(bonus * 100 + 0.5)
end

-- L'invitation dépend de l'appareil et du compte (âge, réglages) : Roblox dit si elle est permise.
local function invite()
	if asking then
		return
	end
	asking = true
	local ok, allowed = pcall(SocialService.CanSendGameInviteAsync, SocialService, player)
	if ok and allowed then
		local options = Instance.new("ExperienceInviteOptions")
		options.PromptMessage = `+{percent(Rules.XpPerFriend)}% XP for each friend who plays with you!`
		ok = pcall(SocialService.PromptGameInvite, SocialService, player, options)
	end
	if not ok or not allowed then
		UIController.toast("Invites are not available right now.", Theme.Colors.Red)
	end
	asking = false
end

local function refresh()
	local bonus = player:GetAttribute("FriendXp") :: number? or 0
	local together = bonus > 0
	C.setButtonColor(button, if together then Theme.Colors.Green else Theme.Colors.Blue)
	label.Text = if together then `+{percent(bonus)}% XP` else "INVITE"

	if bonus > shown then
		task.spawn(function()
			UIController.waitIdle()
			UIController.toast(`Playing with friends: +{percent(bonus)}% XP!`, Theme.Colors.Green)
		end)
	end
	shown = bonus
end

function FriendsController:Init()
	button, label = C.button({
		text = "INVITE",
		color = Theme.Colors.Blue,
		size = UDim2.fromOffset(170, 56),
		position = UDim2.fromOffset(176, 152),
		textSize = 24,
		radius = 16,
		onClick = invite,
		parent = UIController.layers().hud,
	})
	button.Name = "Invite"
end

function FriendsController:Start()
	refresh()
	player:GetAttributeChangedSignal("FriendXp"):Connect(refresh)
	SocialService.GameInvitePromptClosed:Connect(function(_, recipients: { number })
		if #recipients > 0 then
			UIController.toast("Invite sent!", Theme.Colors.Green)
		end
	end)
end

return FriendsController

--!strict
-- Réglages du joueur (sauvegardés dans son profil) : valeurs par défaut et bornes.

export type Settings = {
	sfx: number, -- volume des bruitages, 0 à 1
	ambience: number, -- volume des ambiances, 0 à 1
	shake: boolean, -- secousses et zooms de caméra
	forgeScene: boolean, -- scène de forge (sinon résultat immédiat)
}

local Settings = {}

Settings.Default = table.freeze({ sfx = 1, ambience = 1, shake = true, forgeScene = true })

-- Reconstruit des réglages propres à partir de ce qu'envoie le client
function Settings.sanitize(payload: unknown): Settings
	local source = (if typeof(payload) == "table" then payload else {}) :: { [string]: unknown }
	local function volume(key: string): number
		local value = source[key]
		-- value == value écarte NaN
		return if typeof(value) == "number" and value == value then math.clamp(value, 0, 1) else 1
	end
	local function flag(key: string): boolean
		return source[key] ~= false
	end
	return {
		sfx = volume("sfx"),
		ambience = volume("ambience"),
		shake = flag("shake"),
		forgeScene = flag("forgeScene"),
	}
end

return table.freeze(Settings)

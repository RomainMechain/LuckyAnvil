--!strict
-- Sons du jeu : sons gratuits du Creator Store (ProSoundEffects, sous licence Roblox ; Daily Sounds).
-- PROVISOIRE : à remplacer par des sons choisis plus tard. Un seul endroit à changer.

export type SoundDef = {
	id: number,
	volume: number,
	pitch: number?, -- 1 par défaut
}

local function sound(id: number, volume: number, pitch: number?): SoundDef
	return table.freeze({ id = id, volume = volume, pitch = pitch })
end

return table.freeze({
	-- Coups sur un nœud, selon sa matière
	HitStone = sound(9118627392, 0.8), -- Rock Impacts 8 (SFX)
	HitOre = sound(9116651255, 0.45, 1.15), -- Metal Hits 2 (SFX)
	HitWood = sound(9113502506, 0.7, 1.1), -- Body Hits 8 (SFX) : planche de bois
	HitCrystal = sound(9116651255, 0.4, 1.6),
	Break = sound(9118588165, 0.9), -- Rock Drop On Concrete Drops Breaks 10 (SFX)
	LuckyHit = sound(138309872562566, 0.6), -- Retro Coin Collect - Daily Sounds
	Collect = sound(106984966606682, 0.7), -- Cartoon Pop - Daily Sounds
	Error = sound(91501650514390, 0.5), -- Error Buzz - Daily Sounds
	Sell = sound(1319346243, 0.7), -- Money, Coins, Drop In Cash Register
	Buy = sound(130378474223829, 0.7), -- Coin Pickup - Daily Sounds
})

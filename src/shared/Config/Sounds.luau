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
	-- Moments forts
	LevelUp = sound(72113358333237, 0.55), -- W18_Level_Up_Fanfare (Iampopo1701)
	Reveal = sound(85343009717356, 0.7), -- VC spin chime 4 (Vanta Systems)
	Quest = sound(85343009717356, 0.55, 1.25),
	Bell = sound(9125485591, 0.7, 0.6), -- Desk Bell Counter Service Single Ringing (SFX)
	Anvil = sound(9113445305, 0.75), -- Blacksmith Anvil Hammer Hits 1 (SFX)
	-- Récolte : gestes et chutes
	Swing = sound(9120972321, 0.35), -- Wood Whoosh Slicing Air Quick Swings 4 (SFX)
	TreeCrack = sound(9120963933, 0.6), -- Wood Splinter 2 (SFX)
	TreeFall = sound(9113805612, 0.9, 0.85), -- Cinder Block Impact Falling To Dirt 6 (SFX)
	-- Ambiances en boucle (AmbienceController)
	AmbientDay = sound(9116971178, 0.22), -- Morning Forest Birds 3 (SFX)
	AmbientNight = sound(9117114084, 0.25), -- Night Jungle 6 (SFX)
	AmbientCave = sound(9120526794, 0.12, 0.6), -- Water Drip Single Drops Into Tin Bucket 5 (SFX)
	River = sound(9120552671, 0.35), -- Waterfall Steady Stream 2 (SFX)
	Waterfall = sound(9120551511, 0.6), -- Waterfall Heavy Water Flow 1 (SFX)
	Buy = sound(130378474223829, 0.7), -- Coin Pickup - Daily Sounds
})

--!strict
-- Déplacement du joueur. PROVISOIRE : à ajuster après les tests.
-- La vallée fait environ 350 studs du village au bord : ~13 s en sprintant, ~22 s en marchant.
return table.freeze({
	WalkSpeed = 16,
	SprintSpeed = 27,
	SprintFov = 9, -- champ de vision élargi (degrés)
})

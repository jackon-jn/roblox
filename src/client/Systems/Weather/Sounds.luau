--!strict
-- Weather sound bank (data only): Creator Store ids used by id (no upload), proven in Studio on 2026-12-10:
-- IsLoaded true, `length` is the measured Sound.TimeLength in seconds. Found with the roblox-sfx search; picked by
-- search rank and a loads-and-length check, not by ear (nobody has listened yet).

export type Entry = { id: number, volume: number, length: number }

return {
	beds = { -- looped, faded with the weather strength
		Storm = { id = 5911952995, volume = 0.5, length = 29.81 }, -- rain loop
		Mist = { id = 93035214379043, volume = 0.5, length = 8.08 }, -- wind loop, played through a low-pass
		SpiritTide = { id = 139763798082071, volume = 0.35, length = 90 }, -- choir pad
	} :: { [string]: Entry },
	thunder = {
		{ id = 139319051979882, volume = 0.7, length = 6.19 },
		{ id = 140089926923698, volume = 0.7, length = 4.96 },
	} :: { Entry },
	chimes = {
		{ id = 9116395089, volume = 0.4, length = 2.46 },
		{ id = 9116394545, volume = 0.4, length = 1.43 },
	} :: { Entry },
}

--!strict
-- Audio sound bank (data only): role -> Creator Store id. Audio/init.luau is the only reader.
-- Every id is free Creator Store audio used by id (no upload), proven in Studio on 2026-12-10: IsLoaded true,
-- and `length` is the measured Sound.TimeLength in seconds. Beds are named amb_<zone> and loop on the music
-- bus; the rest are one-shots on the effects bus. Sources are community uploads unless marked [library].

export type Entry = { id: number, volume: number, length: number, looped: boolean }

local function oneShot(id: number, volume: number, length: number): Entry
	return { id = id, volume = volume, length = length, looped = false }
end

local function bed(id: number, volume: number, length: number): Entry
	return { id = id, volume = volume, length = length, looped = true }
end

local SoundBank: { [string]: Entry } = {
	amb_town = bed(99301366639600, 0.35, 155.000), -- Royal Courtyard [DistrokidOfficial]
	amb_fields = bed(9116969962, 0.5, 46.016), -- Morning Birds 3 (SFX) [ProSoundEffects, library]
	amb_camp = bed(111280053910468, 0.5, 7.385), -- Fire Burning Loop [romaocindasus29]
	amb_cave = bed(1838311778, 0.35, 130.750), -- Hell's Gate [APMOfficial, library]
	ui_click = oneShot(117649901456711, 0.5, 0.551), -- ui_button_click [XHK8sound]
	ui_open = oneShot(78897892629188, 0.5, 0.200), -- ui_menu_open [mdsbrnmsb]
	ui_close = oneShot(78299875784295, 0.5, 0.180), -- ui_menu_close [mdsbrnmsb]
	ui_equip = oneShot(73469074692385, 0.6, 1.525), -- BMBS Armor Pickup 1 [Arad19961]
	player_hurt = oneShot(132677043446218, 0.6, 0.485), -- Bandit Hurt 5 [jevilfor]
	enemy_death = oneShot(123694305184178, 0.6, 2.921), -- Monster_hit_death [Blitzo_Cannolie]
	xp_tick = oneShot(92708987611847, 0.4, 0.321), -- Sols_Hover mouse [lolgatoss]
	level_up = oneShot(72113358333237, 0.7, 1.370), -- W18_Level_Up_Fanfare [Iampopo1701]
	gold_pickup = oneShot(75734523213145, 0.5, 0.653), -- Pickup Coin [Jimbobagain]
	loot_drop = oneShot(85293451280295, 0.6, 1.200), -- Treasure chest opening 2 [EpixTrollofEpicness]
}

return SoundBank

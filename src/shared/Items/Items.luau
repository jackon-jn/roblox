--!strict
-- Item data (starting proposals). Gear stats are fractions added to the affinity's own (0.05 = +5%).
-- An upgrade to level N costs `upgrade.gold * N` gold and `upgrade.materials * N` of each material.
-- Each upgrade level adds `upgradeGain` of the base stats (level 3 = base * (1 + 3 * upgradeGain)).

export type Item = {
	id: string,
	name: string,
	slot: string, -- "Weapon" | "Armor" | "Relic" | "Material"
	level: number, -- player level needed to equip
	stats: { [string]: number },
	maxUpgrade: number,
	upgrade: { gold: number, materials: { [string]: number } },
	maxStack: number,
}

local NONE = { gold = 0, materials = {} :: { [string]: number } }

local list: { Item } = {
	{
		id = "iron_sword",
		name = "Iron Sword",
		slot = "Weapon",
		level = 1,
		stats = { power = 0.04 },
		maxUpgrade = 5,
		upgrade = { gold = 50, materials = { iron_ore = 2 } },
		maxStack = 1,
	},
	{
		id = "steel_blade",
		name = "Steel Blade",
		slot = "Weapon",
		level = 5,
		stats = { power = 0.08, crit = 0.02 },
		maxUpgrade = 5,
		upgrade = { gold = 120, materials = { iron_ore = 4 } },
		maxStack = 1,
	},
	{
		id = "ember_katana",
		name = "Ember Katana",
		slot = "Weapon",
		level = 9,
		stats = { power = 0.12, crit = 0.04 },
		maxUpgrade = 5,
		upgrade = { gold = 250, materials = { iron_ore = 6, spirit_shard = 2 } },
		maxStack = 1,
	},
	{
		id = "leather_vest",
		name = "Leather Vest",
		slot = "Armor",
		level = 1,
		stats = { defense = 0.03, maxHealth = 0.03 },
		maxUpgrade = 5,
		upgrade = { gold = 50, materials = { iron_ore = 2 } },
		maxStack = 1,
	},
	{
		id = "chain_mail",
		name = "Chain Mail",
		slot = "Armor",
		level = 5,
		stats = { defense = 0.06, maxHealth = 0.06 },
		maxUpgrade = 5,
		upgrade = { gold = 120, materials = { iron_ore = 4 } },
		maxStack = 1,
	},
	{
		id = "warden_plate",
		name = "Warden Plate",
		slot = "Armor",
		level = 9,
		stats = { defense = 0.1, maxHealth = 0.1, staggerResist = 0.05 },
		maxUpgrade = 5,
		upgrade = { gold = 250, materials = { iron_ore = 6, spirit_shard = 2 } },
		maxStack = 1,
	},
	{
		id = "swift_charm",
		name = "Swift Charm",
		slot = "Relic",
		level = 2,
		stats = { speed = 0.04, stamina = 0.05 },
		maxUpgrade = 5,
		upgrade = { gold = 80, materials = { spirit_shard = 1 } },
		maxStack = 1,
	},
	{
		id = "mender_bead",
		name = "Mender Bead",
		slot = "Relic",
		level = 6,
		stats = { regen = 0.004, healing = 0.08 },
		maxUpgrade = 5,
		upgrade = { gold = 160, materials = { spirit_shard = 2 } },
		maxStack = 1,
	},
	{
		id = "iron_ore",
		name = "Iron Ore",
		slot = "Material",
		level = 1,
		stats = {},
		maxUpgrade = 0,
		upgrade = NONE,
		maxStack = 99,
	},
	{
		id = "spirit_shard",
		name = "Spirit Shard",
		slot = "Material",
		level = 1,
		stats = {},
		maxUpgrade = 0,
		upgrade = NONE,
		maxStack = 99,
	},
	{
		id = "essence_fire",
		name = "Fire Essence",
		slot = "Material",
		level = 1,
		stats = {},
		maxUpgrade = 0,
		upgrade = NONE,
		maxStack = 99,
	},
	{
		id = "essence_frost",
		name = "Frost Essence",
		slot = "Material",
		level = 1,
		stats = {},
		maxUpgrade = 0,
		upgrade = NONE,
		maxStack = 99,
	},
	{
		id = "charm_forge",
		name = "Forge Charm",
		slot = "Material",
		level = 1,
		stats = {},
		maxUpgrade = 0,
		upgrade = NONE,
		maxStack = 99,
	},
}

local byId: { [string]: Item } = {}
for _, item in list do
	byId[item.id] = item
end

return {
	upgradeGain = 0.2,
	list = list,
	byId = byId, -- lookup of `list` by id
}

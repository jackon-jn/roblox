--!strict
-- Story chapters as code-free data (checked by Chapters.spec.luau). One chapter per world; the server walks a
-- player through `steps` in order. Chapter 1 is a placeholder plot for Mortalis.

export type Line = { speaker: string, line: string }
export type Reward = { xp: number, gold: number } -- no items: Story must not require Inventory
export type Step = {
	id: string,
	text: string,
	event: string, -- talk, reach, kill, level, enterDungeon (Story sees these itself) or a caller-reported event
	key: string?, -- StoryId of the NPC or point, or the enemy kind
	count: number,
	dialogue: { Line }?,
	reward: Reward?,
}
export type Chapter = {
	id: string,
	world: string,
	name: string,
	steps: { Step },
	unlocks: { { id: string, text: string } }?, -- the what-next card
}

local Chapters = {}

Chapters.EVENTS = {
	talk = true,
	reach = true,
	kill = true,
	level = true,
	enterDungeon = true,
	equip = true,
	upgrade = true,
	questDone = true,
	floor = true,
} :: { [string]: boolean }

Chapters.list = {
	{
		id = "mortalis1",
		world = "Mortalis",
		name = "Trouble at the Gate",
		steps = {
			{
				id = "captain",
				text = "Speak to the captain in the plaza.",
				event = "talk",
				key = "captain",
				count = 1,
				dialogue = {
					{ speaker = "Captain", line = "You there. Bandits have been raiding the road past the wild gate." },
					{
						speaker = "Captain",
						line = "My guards cannot leave the walls. Will you go and see for yourself?",
					},
				},
				reward = { xp = 20, gold = 10 },
			},
			{
				id = "gate",
				text = "Walk out to the wild gate.",
				event = "reach",
				key = "wildGate",
				count = 1,
				reward = { xp = 20, gold = 0 },
			},
			{
				id = "bandits",
				text = "Defeat the bandits.",
				event = "kill",
				key = "Bandit",
				count = 3,
				reward = { xp = 40, gold = 30 },
			},
			{
				id = "level2",
				text = "Grow stronger: reach level 2.",
				event = "level",
				count = 2,
				reward = { xp = 0, gold = 25 },
			},
			{
				id = "report",
				text = "Report back to the captain.",
				event = "talk",
				key = "captain",
				count = 1,
				dialogue = {
					{ speaker = "Captain", line = "Three fewer bandits, and the road is quiet again. Well done." },
					{
						speaker = "Captain",
						line = "They came out of a cave in the hills. Something is stirring down there.",
					},
				},
				reward = { xp = 30, gold = 40 },
			},
			{
				id = "cave",
				text = "Find the cave mouth in the hills.",
				event = "reach",
				key = "caveMouth",
				count = 1,
				reward = { xp = 20, gold = 0 },
			},
			{
				id = "enter",
				text = "Enter the dungeon.",
				event = "enterDungeon",
				count = 1,
				reward = { xp = 50, gold = 50 },
			},
		},
		unlocks = {
			{ id = "ascension", text = "Walk the next Ascension tier." },
			{ id = "clans", text = "Start or join a clan." },
			{ id = "endless", text = "Test yourself in the endless dungeon." },
		},
	},
} :: { Chapter }

Chapters.byId = {} :: { [string]: Chapter }
for _, chapter in Chapters.list do
	Chapters.byId[chapter.id] = chapter
end

return Chapters

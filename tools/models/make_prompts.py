"""Writes prompts.json: one avatar-generator prompt per affinity and gender.
Run once: python3 make_prompts.py. After that prompts.json is the source of truth (retries edit it by hand)."""
import json

# id: (role, outfit and features, hair colour, face)
A = {
"Unbound": ("adventurer", "simple cream linen tunic, brown leather vest and belt, plain brown trousers, worn leather boots", "brown", "friendly determined face"),
# Celestial
"Angel": ("angel warrior", "flowing white and ivory robes with polished gold trim and a gold sash, light leather boots, golden glowing eyes", "soft blond", "serene noble face"),
"Archangel": ("archangel knight", "polished white and gold plate breastplate and pauldrons over ivory robes, gold belt, armoured boots, golden glowing eyes", "blond", "calm brave face"),
"Cherubim": ("cherub healer cleric", "soft ivory and sky-blue priestly robes with gold embroidery, a short gold shoulder mantle, sandals, warm golden eyes", "curly golden", "gentle kind face"),
"Seraphim": ("seraphim high angel", "ornate radiant gold and white ceremonial armour with a sunburst chest emblem, layered white robes with flame-gold embroidery, gold crown circlet, glowing golden eyes", "white-gold", "majestic serene face"),
"Valkyrie": ("valkyrie warrior", "silver winged helm, polished silver and gold armour, white battle tabard with blue trim, armoured boots, bright blue eyes", "braided blond", "fierce noble face"),
"Divine": ("divine high priest of the sacred temple", "ornate white and gold temple regalia, tall gold collar, jewelled gold sun pendant, long ivory robes, golden glowing eyes", "platinum blond", "peaceful face"),
"Oracle": ("oracle seer", "white cloth blindfold over the eyes, deep-blue and ivory robes embroidered with gold stars, gold star circlet", "silver", "calm mysterious face"),
# Infernal
"Demon": ("demon warrior", "charcoal black leather and iron armour with crimson cloth, dark red skin, small curved horns, ember-orange glowing eyes", "black", "confident fierce face"),
"Archdemon": ("archdemon warlord", "heavy spiked black iron armour with crimson cloth and ember-glowing cracks, dark red skin, large curved horns, ember-orange glowing eyes", "black", "proud commanding face"),
"Incubus": ("charming demon noble enchanter", "elegant black and crimson noble coat with gold buttons and a high collar, dark trousers and boots, pale red skin, small horns, violet glowing eyes", "dark wine-red", "charming sly smile"),
"Abyssal": ("abyssal demon knight", "ornate obsidian black plate armour with deep purple glowing runes, horned crown helm, dark ash-grey skin, purple glowing eyes", "black", "stern face"),
"Hellborn": ("hellborn fire demon warrior", "ornate blackened armour with molten ember-orange lava cracks, charred dark red skin, curved horns, orange glowing eyes", "flame-orange", "fierce face"),
"Nightmare": ("nightmare shadow demon rogue", "ornate tattered black hooded cloak over dark crimson leather armour, smoky shadow patterns, grey-red skin, horns, pale red glowing eyes", "black", "cunning face"),
"Maleficar": ("demon warlock curse-mage", "ornate black and crimson warlock robes with glowing cursed rune embroidery, bone talismans on the belt, horned hood, dark red skin, ember eyes", "dark purple", "scheming face"),
# Sylvan
"Elf": ("elf ranger", "forest green tunic and hood, brown leather bracers and boots, silver leaf brooch, long pointed ears, green eyes", "light brown", "alert friendly face"),
"HighElf": ("high elf noble mage", "elegant emerald green and silver robes with silver leaf embroidery, silver circlet, long pointed ears, bright green eyes", "pale gold", "graceful proud face"),
"DarkElf": ("dark elf scout", "dark green and black leather armour with silver buckles and a hood, lilac-grey skin, long pointed ears, silver eyes", "white", "sharp watchful face"),
"AetherElf": ("aether elf archmage", "ornate silver and pale teal robes with glowing moonlight runes, crystal circlet, long pointed ears, glowing pale blue eyes", "silver-white", "serene face"),
"Fae": ("fae trickster of the forest", "ornate layered outfit of petals and leaves in green, pink and silver, flower crown, sparkling dust, long pointed ears, bright violet eyes", "lilac pink", "playful mischievous smile"),
"Drow": ("drow assassin", "ornate black and deep purple leather armour with silver spider-web filigree, hooded cloak, obsidian grey skin, long pointed ears, violet eyes", "white", "cold focused face"),
"Moonborn": ("moonborn elf moon knight", "ornate silver and midnight-blue armour with crescent moon emblems, pale blue cape, long pointed ears, pale glowing silver eyes", "silver", "calm noble face"),
# Verdant
"Druid": ("druid", "moss green robe with bark-brown leather, leaf-trimmed shoulder mantle, wooden beads, leather boots, green eyes", "brown", "kind calm face"),
"Archdruid": ("archdruid keeper of the grove", "layered moss green and bark-brown robes wrapped in living vines, leaf mantle, small antler headdress, carved wooden amulet", "auburn", "calm face"),
"Shaman": ("tribal spirit shaman", "earthy brown and moss hide robes with feathers, bone and carved wooden totem charms, teal painted face markings", "dark brown braided", "focused spiritual face"),
"Dryad": ("dryad tree spirit", "ornate outfit of layered leaves, vines and flowers, pale green bark-patterned skin, flowers woven in the hair, glowing green eyes", "leafy green", "gentle serene face"),
"Worldroot": ("worldroot great tree guardian", "ornate heavy armour of thick bark and twisted roots with glowing green sap lines, mossy pauldrons, crown of roots, green glowing eyes", "moss green", "steadfast face"),
"Therian": ("therian wolf-eared beast-folk hunter", "grey wolf ears on top of the head, ornate fur-trimmed leather hunter armour, leather gauntlets, grey fur mantle, amber eyes", "grey-brown shaggy", "confident face"),
"Myconid": ("myconid mushroom-folk sage", "large red and cream spotted mushroom cap hat, ornate robes of fungus frills in purple and moss green, glowing teal spores, pale skin", "cream white", "curious gentle face"),
# Crimson
"Vampire": ("vampire", "black coat with deep red lining and a high collar, white shirt, dark trousers and boots, pale skin, red eyes", "black", "elegant cool face"),
"Bloodlord": ("vampire bloodlord noble", "aristocratic black and crimson armoured coat with gold trim, high red collar, ruby brooch, pale skin, red glowing eyes", "black", "proud aristocratic face"),
"Nosferatu": ("nosferatu night-hunter vampire", "close-fitting dark grey and black hooded leather coat with deep red sash, pointed ears, very pale skin, red eyes", "slicked black", "sharp predatory face"),
"Sanguinar": ("sanguinar vampire blood-knight", "ornate crimson and black plate armour with ruby gems and thorned rose motifs, red cape, high collar, pale skin, red glowing eyes", "dark red", "fierce elegant face"),
"Immortal": ("immortal vampire monarch", "ornate regal black and gold robes with a deep red velvet mantle and high collar, gold crown, pale skin, red eyes", "white", "regal face"),
"Nightstalker": ("nightstalker vampire assassin", "ornate black hooded stealth leather armour with a dark red scarf, belt of daggers, high collar, pale skin, red glowing eyes", "black", "focused shadowed face"),
"Hemophage": ("hemophage vampire blood-alchemist", "ornate dark red and black alchemist coat with a high collar, belt of red potion vials, leather gloves, pale skin, red eyes", "ash blond", "clever intense face"),
# Draconic
"Dragonkin": ("dragon-kin warrior", "green scaled skin, bronze scale-mail armour, red-brown leather kilt and boots, small horns, amber eyes", "dark green", "bold proud face"),
"Drake": ("drake dragon-kin heavy knight", "heavy bronze and dark red scale plate armour with big pauldrons, red scaled skin, thick short horns, amber eyes", "dark red", "tough steady face"),
"Wyvern": ("wyvern dragon-kin sky scout", "light emerald and bronze leather armour with scale patterns, teal-green scaled skin, swept-back horns, yellow eyes", "teal", "daring keen face"),
"Dragonlord": ("dragonlord ruler of dragons", "ornate gold and crimson dragon-scale regalia armour with dragon-head pauldrons, horned crown, red cape, bronze scaled skin, golden eyes", "crimson", "commanding regal face"),
"Leviathan": ("leviathan sea-dragon-kin", "ornate armour of pearl, coral and sea-green scales, deep blue and teal scaled skin, fin-shaped ear crests, aqua glowing eyes", "sea-blue", "calm powerful face"),
"Phoenix": ("phoenix fire-bird warrior", "ornate red, orange and gold feathered armour with a feather mantle, gold beak-shaped circlet, golden glowing eyes", "flame red-orange", "radiant brave face"),
"Stormwyrm": ("stormwyrm storm dragon-kin", "ornate storm-grey and electric blue scale armour with lightning bolt motifs, silver-blue scaled skin, swept horns, glowing blue eyes", "white-blue spiky", "fierce energetic face"),
# Spectral
"Wraith": ("wraith ghost wanderer", "ragged pale teal and grey hooded cloak over tattered cloth wraps, pale grey skin, glowing teal eyes", "pale grey", "calm haunting face"),
"Revenant": ("revenant undead knight", "battered dull grey armour with a torn teal tabard and ragged cloth, pale grey skin, glowing teal eyes", "ash grey", "grim determined face"),
"Eidolon": ("eidolon spirit mage", "flowing misty pale teal and white ragged robes with glowing rune markings, pale skin, glowing white-teal eyes", "white", "dreamy distant face"),
"Lich": ("lich undead mage king", "tarnished gold crown, gaunt bone-white skull-like face, ornate ragged dark teal and grey robes with gold trim, glowing teal eyes", "thin white", "stern face"),
"Reaper": ("reaper soul hunter", "ornate ragged black and grey hooded robe with glowing teal lining, chain belt with an hourglass charm, pale grey skin, glowing teal eyes", "black", "solemn face"),
"Poltergeist": ("poltergeist mischievous ghost", "ornate torn pale grey nobleman clothes with glowing teal edges, broken chains on the wrists, pale skin, glowing teal eyes", "messy white", "mischievous grin"),
"Soulweaver": ("soulweaver spirit healer", "ornate elegant pale teal and silver robes woven with glowing soul-thread patterns, ragged hem, small lantern charm, pale skin, soft glowing teal eyes", "silver-teal", "gentle caring face"),
# Cosmic
"Voidborn": ("voidborn wanderer", "deep indigo hooded robes with violet trim and small silver star patterns, dusky violet skin, glowing violet eyes", "dark indigo", "quiet mysterious face"),
"Astral": ("astral star mage", "indigo and silver robes with constellation patterns, silver star clasps and belt, dusky violet skin, glowing silver eyes", "silver", "thoughtful calm face"),
"Riftborn": ("riftborn void warrior", "dark indigo armour with jagged glowing violet cracks, starfield cloth, dusky violet skin, glowing violet eyes", "violet", "bold intense face"),
"Aeon": ("aeon keeper of time", "ornate indigo and silver regalia with clockwork gear and hourglass motifs, silver crown, starfield cape, glowing silver eyes", "white", "timeless calm face"),
"CelestialStar": ("star-born celestial sovereign", "ornate deep-blue and silver armour and robes covered in bright starfield patterns, silver star crown, glowing white eyes", "midnight blue star-speckled", "radiant serene face"),
"Eldritch": ("eldritch void sorcerer", "ornate dark violet and black robes with curling tentacle-shaped trim and embroidered eye motifs, dusky violet skin, glowing green eyes", "black-violet", "mysterious knowing face"),
"Paradox": ("paradox reality mage", "ornate asymmetric outfit, left half indigo with stars and right half silver, mirrored geometric patterns, one violet eye and one silver eye", "half white half black", "enigmatic smile"),
# Convergent hybrids
"FallenSeraphim": ("fallen seraphim, half angel half demon", "grand ornate armour, one side white and gold, the other side charcoal black with crimson ember cracks, one small curved horn, cracked gold crown, one golden eye and one ember-orange eye", "white fading to black", "sorrowful proud face"),
"Blightweaver": ("blightweaver cursed nature witch, half dryad half demon warlock", "grand robes of withered leaves and thorny vines in moss green and crimson-black, purple blight glow, small horns wrapped in wilted flowers, pale green skin, purple glowing eyes", "dark green", "sly calm face"),
"CrimsonReaper": ("crimson reaper, half vampire knight half soul reaper", "grand ragged black hooded robe with deep red lining over ornate crimson armour, glowing teal soul wisps pattern, chain belt, pale skin, one red eye and one teal eye", "black", "cold elegant face"),
"AstralPhoenix": ("astral phoenix, star fire-bird warrior", "grand feathered armour in indigo, violet and gold with starfield patterns, feather mantle, gold star circlet, glowing golden eyes", "flame fading from violet to gold", "radiant brave face"),
"EternalMonarch": ("eternal monarch, undead vampire king", "grand regal black, gold and dark teal robes with a deep red velvet mantle and high collar, tall tarnished gold crown, bone-white pale skin, glowing teal eyes", "long white", "commanding face"),
"VoidDragon": ("void dragon-kin", "grand black and violet dragon-scale armour with glowing starfield patterns, dark indigo scaled skin, large swept horns, glowing violet eyes", "dark violet", "fierce commanding face"),
"Eclipse": ("eclipse, half moon elf half shadow demon", "grand outfit, one side silver moon armour with crescent emblems, the other side black shadow cloak with a black sun emblem, pointed ears, small horns, one silver eye and one red eye", "half silver half black", "calm dangerous face"),
"Chronowarden": ("chronowarden, time guardian of the world tree", "grand armour of bark and roots inlaid with silver clockwork gears and indigo starfield panels, hourglass chest emblem, root crown, glowing silver-green eyes", "moss green streaked silver", "steadfast timeless face"),
}

out = {}
for aid, (role, outfit, hair, face) in A.items():
    for gender, noun, cut in (("Boy", "young man", "short"), ("Girl", "young woman", "long")):
        r = role.replace("high priest", "high priestess").replace("king", "queen").replace("nobleman", "noblewoman") if gender == "Girl" else role
        o = outfit.replace("nobleman", "noblewoman") if gender == "Girl" else outfit
        out[f"{aid}_{gender}"] = (f"stylized fantasy {noun} {r}, medieval era, {o}, {cut} {hair} hair, {face}, "
                                  "youthful face, tall heroic proportions, fully clothed, clean shapes, rich colours")
assert len(out) == 130
json.dump(out, open("prompts.json", "w"), indent=1)

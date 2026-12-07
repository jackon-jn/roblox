"""Writes extras.json: affinity id -> list of "<Family>.<Piece>" it wears (human-readable copy of the
Default attributes on ServerStorage.AffinityExtras pieces and the Extras attributes on models)."""
import json, re

SRC = open("../../src/shared/Affinity/Affinities.luau").read()
family = dict(re.findall(r'node\(\s*"(\w+)",\s*"[^"]+",\s*"(\w+)"', SRC))
for hid in re.findall(r'hybrid\(\s*"(\w+)"', SRC):
    family[hid] = "Convergent"
assert len(family) == 65

DEFAULTS = {
    "None": [],
    "Celestial": ["Celestial.Wings", "Celestial.Halo"],
    "Infernal": ["Infernal.BatWings", "Infernal.Tail"],  # horns are baked into the Infernal models
    "Sylvan": ["Sylvan.LeafCirclet"],
    "Verdant": ["Verdant.Antlers", "Verdant.ShoulderVines"],
    "Crimson": ["Crimson.Cape"],
    "Draconic": ["Draconic.DragonWings", "Draconic.DragonTail"],
    "Spectral": ["Spectral.Shroud"],
    "Cosmic": ["Cosmic.StarShards", "Cosmic.LightCrown"],
}
# Tier-3 specials, hybrids, and models whose own headwear or cape would clash with a default piece.
OVERRIDES = {
    "Seraphim": ["Celestial.SeraphWings", "Celestial.Halo"],
    "Fae": ["Sylvan.LeafCirclet", "Sylvan.FaeWings"],
    "Phoenix": ["Draconic.PhoenixWings"],
    "Leviathan": ["Draconic.DragonTail"],
    "Lich": ["Spectral.LichCrown"],
    "Nosferatu": ["Crimson.BatWings"],
    "Nightstalker": ["Crimson.BatWings"],
    "Sanguinar": ["Crimson.BatWings"],
    "FallenSeraphim": ["Infernal.BatWings", "Celestial.Halo"],
    "Blightweaver": ["Verdant.Antlers", "Verdant.ShoulderVines"],
    "CrimsonReaper": ["Crimson.BatWings", "Spectral.Shroud"],
    "AstralPhoenix": ["Draconic.PhoenixWings", "Cosmic.LightCrown"],
    "EternalMonarch": ["Crimson.Cape", "Spectral.LichCrown"],
    "VoidDragon": ["Draconic.DragonWings", "Draconic.DragonTail", "Cosmic.LightCrown"],
    "Eclipse": ["Sylvan.LeafCirclet", "Infernal.BatWings"],
    "Chronowarden": ["Cosmic.StarShards", "Verdant.Antlers"],
}
out = {aid: OVERRIDES.get(aid, DEFAULTS.get(fam)) for aid, fam in family.items()}
assert all(v is not None for v in out.values()), "hybrids need an override"
json.dump({"defaults": DEFAULTS, "family": family, "extras": out}, open("extras.json", "w"), indent=1)

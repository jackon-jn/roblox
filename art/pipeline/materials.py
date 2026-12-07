"""Named Principled materials. Import from Blender: from materials import apply_palette, PRESETS.
Hex values are only ones already used in art/fox/build.py and art/rootcrown/v2/scripts/*.py (ART_BIBLE sections 3 and 6
hold none). No textures, no baking. Flat colour per material = one palette-texture workflow later."""
import bpy

def rgb(h):  # sRGB hex -> linear rgba
    c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    lin = [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c]
    return (*lin, 1.0)

# name: (base hex, roughness, metallic, emission hex or None, emission strength)
PRESETS = {
    "stone":          ("#8E909C", 0.85, 0.0, None, 0),         # rc2_mat hide base
    "mossy_stone":    ("#6B6773", 0.90, 0.0, None, 0),         # UNVERIFIED: no green hex exists in the sources; owner to supply moss colour
    "dark_bark":      ("#3A2E29", 0.85, 0.0, None, 0),         # rc2_mat plate/root
    "ornate_gold":    ("#F3B43A", 0.35, 1.0, None, 0),         # fox eye_glow amber-gold; UNVERIFIED as final gold
    "violet_crystal": ("#5A20C0", 0.15, 0.0, "#8E4CFF", 1.5),  # rc2_mat gem
    "blossom":        ("#F3BDE0", 0.55, 0.0, None, 0),         # rc2 blossom pink
    # fox palette (art/fox/build.py)
    "fur": ("#E8742A", 0.8, 0, None, 0), "fur_dark": ("#2B1B16", 0.8, 0, None, 0), "cream": ("#F6E7C8", 0.8, 0, None, 0),
    "leather": ("#D2AE78", 0.7, 0, None, 0), "black": ("#0E0E11", 0.6, 0, None, 0),
}

def make(name):
    base, rough, metal, emit, strength = PRESETS[name]
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = rgb(base)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = rgb(emit)
        b.inputs["Emission Strength"].default_value = strength
    return m

def apply_palette(obj, names):
    """Replace obj's material slots with the named presets (in order). Returns the materials."""
    obj.data.materials.clear()
    mats = [make(n) for n in names]
    for m in mats: obj.data.materials.append(m)
    return mats

"""Generates starter outfit concepts on the mannequin with chroma-green skin (keyed out by tools/looks/custom_layers.py).
Run from the work folder that holds template/: python3 outfits.py
"""
import os, subprocess
STYLE = ("high quality stylized 3D render of a blocky Roblox avatar character made of rectangular blocks, plain dark purple "
         "background, soft studio lighting with gentle shadows, detailed painted textures with fabric folds, seams and shading. ")
SKIN = (" The character is bald and has NO face; ALL exposed skin (head, neck, hands, any bare arms or legs) is painted pure flat "
        "bright green #00FF00 like a chroma key screen.")
OUTFITS = {
    "linen": "Wearing a plain medieval outfit: an off-white linen tunic with rolled sleeves to the elbow, a brown leather belt, brown trousers and brown leather boots.",
    "leather": "Wearing a medieval adventurer outfit: a long-sleeved dark blue shirt under a brown leather vest with laces, a wide belt with a pouch, grey trousers and dark leather boots.",
    "wool": "Wearing a plain medieval traveller outfit: a long-sleeved dark green wool tunic with a hood lying down on the shoulders, a rope belt, brown trousers and wrapped leather boots.",
}
env = dict(os.environ, HF_HUB_OFFLINE="1")
for name, text in OUTFITS.items():
    os.makedirs(name, exist_ok=True)
    for view, words in (("front", "front view. "), ("back", "back view, seen from directly behind. ")):
        out = f"{name}/{view}.png"
        if not os.path.exists(out):
            subprocess.run(["mflux-generate-flux2", "-m", "flux2-klein-4b", "--steps", "4", "--seed", "7", "--width", "1024",
                            "--height", "1024", "--image", f"../template/template_{view}.png", "0.4", "--output", out,
                            "--prompt", STYLE + words + text + SKIN], check=True, env=env,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    print("done", name, flush=True)

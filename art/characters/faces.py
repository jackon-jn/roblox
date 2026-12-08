"""Generates face concepts (bald mannequins, front view only) for the face stickers: 6 expressions per body type.
Run from the work folder that holds template/: python3 faces.py <out folder>
Each <out>/<Body>_<n>.png is cut into a sticker with: custom_layers.py face crops.json <png> <sticker.png>.
"""
import os
import subprocess
import sys

STYLE = ("high quality stylized 3D render of a blocky Roblox avatar character made of rectangular blocks, front view, "
         "plain dark purple background, soft studio lighting. The character is completely bald with plain light peach skin "
         "and wears a plain grey shirt. ")
FACES = ["a friendly smile and warm brown eyes", "a determined frown with thick eyebrows and blue eyes",
         "a confident smirk and green eyes", "a calm gentle expression with half-closed eyes",
         "a big open-mouthed happy grin and bright eyes", "a serious stern look with narrow grey eyes"]
BODIES = {"Boy": "A boy's face with ", "Girl": "A girl's face with long eyelashes, rosy cheeks, pink lips and "}
out = sys.argv[1]
os.makedirs(out, exist_ok=True)
env = dict(os.environ, HF_HUB_OFFLINE="1")
for body, lead in BODIES.items():
    for i, face in enumerate(FACES, 1):
        path = os.path.join(out, f"{body}_{i}.png")
        if not os.path.exists(path):
            subprocess.run(["mflux-generate-flux2", "-m", "flux2-klein-4b", "--steps", "4", "--seed", str(10 + i), "--width",
                            "1024", "--height", "1024", "--image", "template/template_front.png", "0.4", "--output", path,
                            "--prompt", STYLE + lead + face + "."], check=True, env=env,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        print("done", body, i, flush=True)

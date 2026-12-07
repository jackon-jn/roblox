"""Per-asset-class budgets. proposed 2026-11-24, UNVERIFIED on a phone.
Plain Python 3. `python3 budgets.py` prints a Markdown table."""
# proposed 2026-11-24, UNVERIFIED on a phone
BUDGETS = {
    #            tris/mesh  tris total  bones  infl  tex px  height studs (min, max)
    "fighter":   dict(max_tris_per_mesh=10000, max_tris_total=10000, max_bones=26, max_influences=4, texture_px=512,  target_height_studs=(5, 7.5)),
    "critter":   dict(max_tris_per_mesh=3000,  max_tris_total=3000,  max_bones=26, max_influences=4, texture_px=256,  target_height_studs=(2, 4.5)),
    "elite":     dict(max_tris_per_mesh=6000,  max_tris_total=6000,  max_bones=26, max_influences=4, texture_px=512,  target_height_studs=(9, 12)),
    "boss":      dict(max_tris_per_mesh=20000, max_tris_total=30000, max_bones=32, max_influences=4, texture_px=1024, target_height_studs=(18, 22)),
    "prop":      dict(max_tris_per_mesh=400,   max_tris_total=400,   max_bones=0,  max_influences=0, texture_px=0,    target_height_studs=(0.5, 15)),
    "hero_prop": dict(max_tris_per_mesh=3000,  max_tris_total=3000,  max_bones=0,  max_influences=0, texture_px=512,  target_height_studs=(1, 25)),
}

def table():
    cols = list(next(iter(BUDGETS.values())))
    rows = ["| class | " + " | ".join(cols) + " |", "|" + "---|" * (len(cols) + 1)]
    for k, v in BUDGETS.items():
        cell = lambda x: f"{x[0]}-{x[1]}" if isinstance(x, tuple) else str(x)
        rows.append(f"| {k} | " + " | ".join(cell(v[c]) for c in cols) + " |")
    return "\n".join(rows)

if __name__ == "__main__":
    print("Proposed 2026-11-24, UNVERIFIED on a phone.\n")
    print(table())

"""Lines up models (clones wearing their extras) in Workspace.Review for a screenshot, and applies the
Extras attributes from extras.json.  Usage: python3 review.py show Angel_Boy Angel_Girl ... | clear | attrs"""
import json, os, sys, time
from mcp import Studio

HERE = os.path.dirname(os.path.abspath(__file__))
X = json.load(open(os.path.join(HERE, "extras.json")))
s = Studio("AbilityTest.rbxl")
cmd, names = sys.argv[1], sys.argv[2:]

SHOW = """
local names, extras = %s, %s
local SS = game.ServerStorage
local old = workspace:FindFirstChild("Review")
if old then old:Destroy() end
local rev = Instance.new("Folder"); rev.Name = "Review"; rev.Parent = workspace
local missing = {}
for i, name in names do
	local src = SS.AffinityModels:FindFirstChild(name)
	if not src then table.insert(missing, name) continue end
	local m = src:Clone()
	m.Parent = rev
	m:PivotTo(CFrame.new((i - (#names + 1) / 2) * -6, 3.2, -40)) -- first name on the left seen from the front
	for _, path in extras[i] do
		local family, piece = table.unpack(path:split("."))
		local p = SS.AffinityExtras[family][piece]:Clone()
		p.Anchored = true
		p.CFrame = m[p:GetAttribute("Attach")].CFrame * p:GetAttribute("Offset")
		p.Parent = m
	end
end
pcall(function() game:GetService("ContentProvider"):PreloadAsync(rev:GetDescendants()) end) -- load textures before the screenshot
return "missing: " .. table.concat(missing, ",")
"""

if cmd == "show":
    lists = [X["extras"][n.rsplit("_", 1)[0]] for n in names]
    print(s.luau(SHOW % ("{" + ",".join(json.dumps(n) for n in names) + "}",
                         "{" + ",".join("{" + ",".join(json.dumps(e) for e in l) + "}" for l in lists) + "}")))
    time.sleep(25)  # textures of fresh clones need a few seconds before a screenshot
elif cmd == "clear":
    print(s.luau('local r = workspace:FindFirstChild("Review") if r then r:Destroy() end return "cleared"'))
elif cmd == "attrs":
    # Extras attribute only where the list differs from the family defaults (contract with the Avatar system).
    rows = []
    for aid, lst in X["extras"].items():
        fam = X["family"][aid]
        val = "nil" if lst == X["defaults"].get(fam, []) and fam != "Convergent" else json.dumps(",".join(lst))
        rows.append(f"[{json.dumps(aid)}] = {val if val != 'nil' else 'false'}")
    print(s.luau("local want = {" + ",".join(rows) + """}
local n = 0
for _, m in game.ServerStorage.AffinityModels:GetChildren() do
	local id = m.Name:match("^(.+)_%a+$")
	local v = want[id]
	m:SetAttribute("Extras", if v == false then nil else v)
	if v ~= false then n += 1 end
end
return n .. " models carry an Extras override" """))

"""Generates avatars from prompts.json with Studio's AI avatar generator, 2 at a time (the service refuses a third job).
Usage: python3 batch.py all | python3 batch.py Angel_Girl Lich_Boy ...
Skips names already in ServerStorage.AffinityModels (delete a model there to regenerate it).
Finished models are moved from Workspace to ServerStorage.AffinityModels; a late duplicate goes to AffinityModelsAlt."""
import json, os, queue, sys, threading, time
from mcp import Studio

PLACE = "AbilityTest.rbxl"  # never the shared Test place
HERE = os.path.dirname(os.path.abspath(__file__))
PROMPTS = json.load(open(os.path.join(HERE, "prompts.json")))
WAIT_S, TRIES, WORKERS, SAVE_EVERY = 20 * 60, 3, 2, 6

# Moves a finished model (15 MeshParts) out of Workspace. Returns "stored", "have" or "no".
COLLECT = """
local name = %s
local SS = game.ServerStorage
local store = SS.AffinityModels
local found = workspace:FindFirstChild(name)
if found then
	local n = 0
	for _, d in found:GetDescendants() do if d:IsA("MeshPart") then n += 1 end end
	if n < 15 then return "no" end
	if store:FindFirstChild(name) then
		local alt = SS:FindFirstChild("AffinityModelsAlt") or Instance.new("Folder")
		alt.Name = "AffinityModelsAlt"; alt.Parent = SS
		found.Parent = alt
	else
		found.Parent = store
		return "stored"
	end
end
local review = workspace:FindFirstChild("Review") -- models out for a screenshot
return (store:FindFirstChild(name) or (review and review:FindFirstChild(name))) and "have" or "no"
"""

done_count = 0
lock = threading.Lock()


def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)


def worker(q):
    global done_count
    s = Studio(PLACE)
    collect = lambda name: s.luau(COLLECT % json.dumps(name)).strip()
    while True:
        try:
            name = q.get_nowait()
        except queue.Empty:
            return
        if collect(name) in ("have", "stored"):
            log("skip", name)
            continue
        ok, attempt, busy = False, 0, 0
        while attempt < TRIES and not ok:
            t0 = time.time()
            r = s.call("generate_avatar", textPrompt=PROMPTS[name], avatarName=name, pipelineName="npc")
            log("issued", name, "try", attempt + 1, "->", r[:120].replace("\n", " "))
            if "MODERATION" in r:
                break  # the generator refused this prompt; reword it in prompts.json and run again
            if "failed" in r.lower() or "not reachable" in r:
                # Service busy (it runs about 2 jobs at once) or a transient error: wait, do not count a try.
                busy += 1
                if busy > 15:
                    break
                time.sleep(90)
                continue
            attempt += 1
            while time.time() - t0 < WAIT_S and not ok:
                ok = collect(name) in ("have", "stored")
                if not ok:
                    time.sleep(20)
        log("DONE" if ok else "FAILED", name)
        with lock:
            done_count += ok
            if ok and done_count % SAVE_EVERY == 0:
                log("save", s.call("save_place")[:80])


if __name__ == "__main__":
    names = list(PROMPTS) if sys.argv[1:] == ["all"] else sys.argv[1:]
    assert names and all(n in PROMPTS for n in names), "unknown name"
    q = queue.Queue()
    for n in names:
        q.put(n)
    threads = [threading.Thread(target=worker, args=(q,)) for _ in range(min(WORKERS, len(names)))]
    for t in threads:
        t.start()
        time.sleep(5)
    for t in threads:
        t.join()
    log("save", Studio(PLACE).call("save_place")[:80])
    log("ALL DONE")

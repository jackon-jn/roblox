---
name: release-to-test
description: Syncs the latest main into the shared place Test (119765752663302), so Test always runs the current game with the current map - for Team Test and the next publish. Takes a release lock in Test so the two developers never release at once. Use right after a pull request merges, or when the user asks to update Test, release, or play the latest build together. Never publishes to players.
---

# Release main to Test

Rojo is locked to the dev places, so this is the only way scripts reach `Test`. It changes only the script folders Rojo manages (`ServerScriptService.Server`, `ReplicatedStorage.Shared`, `StarterPlayerScripts.Client`); the map is untouched. A script someone made inside Studio in those folders is deleted, which is intended: scripts live in git.

**The lock** is the attribute `ReleaseLock` on `workspace` in `Test`, set to `"<github-login>|<os.time()>"`. Team Create shares it live, so the other person's Claude sees it within seconds. Whenever this skill stops after taking the lock (success, failure or the user cancels), release it: `workspace:SetAttribute("ReleaseLock", nil)`.

1. **Main is green.** Working tree clean, then `git switch main && git pull --ff-only`. `gh run list --branch main --limit 1` must show `success`; never release a red main.
2. **Right place.** The user opens `Test` in Studio. Confirm with Studio MCP `execute_luau` (Edit): `return game.PlaceId` is `119765752663302`.
3. **Take the lock.** Read `workspace:GetAttribute("ReleaseLock")`.
   - Set by the other login and less than 15 minutes old: **stop**. Tell the user who is releasing, and retry after they finish.
   - Empty, yours, or older than 15 minutes (a release that crashed): set it to `"<your login>|<os.time()>"`. Wait 3 seconds, then read it back. If it no longer has your value, the other person took it at the same moment: stop and tell the user.
4. **Serve with a Test-only project:**
   `jq '.servePlaceIds = [119765752663302]' default.project.json > release.project.json` (gitignored), then run `rojo serve release.project.json` in the background.
5. The user clicks **Connect** in the Rojo plugin, then **Accept** on the list of changes (nothing syncs until Accept).
6. **Verify** with `execute_luau`: the children of the three managed folders match `src/server`, `src/shared` and `src/client`. Stamp the build so anyone can see what `Test` runs: `workspace:SetAttribute("BuildCommit", "<short sha of origin/main>")`, then read it back. Check `get_console_output` for errors. A short Play (`get_studio_state` first) with server and client entry scripts running and no script errors is the evidence. Count every CollectionService tag in MVP-SPEC's tag tables in `Test`, not a hand-picked list. Take the names from `grep -oE '^\| \`[A-Za-z]+\`' docs/MVP-SPEC.md | tr -d '|\` ' | sort -u` and run `#CollectionService:GetTagged(t)` for each: a count of 0 means the feature cannot run there, because it was tested in a dev place with throwaway parts. Report it and have the area owner place the markers. (2026-12-10: the world director shipped while Test had no RaidPoint, GrowCamp, StormSite or BreachSite parts. The same day, quests shipped with 0 BountySpawn, SurvivalArena and RescueSite, because only some tags were counted.)
7. **Close:** stop the `rojo serve` process (the plugin disconnects by itself), delete `release.project.json`, and **release the lock**.

Team Create saves `Test` on its own. Nothing reaches players until someone uses **File → Publish**, which needs both people's agreement; never publish as part of this skill. Report the commit `Test` now runs and anything that failed.

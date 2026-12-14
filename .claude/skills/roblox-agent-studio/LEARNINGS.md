# Learnings: roblox-agent-studio

Procedural lessons for [SKILL.md](SKILL.md). Research findings live in [RESEARCH.md](RESEARCH.md); every change is logged in [CHANGELOG.md](CHANGELOG.md); test runs in [TESTS.md](TESTS.md); state in `evergreen.json`. Format and write-time gate: MAINTENANCE.md (LEARNINGS-FORMAT). Retired entries go to LEARNINGS-ARCHIVE.md with a reason.

Write an entry the moment a real signal happens: a user correction, the same error twice, a discovered workaround, an environment fact, a stated preference, a failed test or a failure in use. Check existing entries first, by meaning (`evergreen.py search "<the lesson>" --kinds learnings` finds near-duplicates in every registered unit): add / update / retire / none. Trigger and Hypothesis are required. Promote after three confirmations; retire when harmful > helpful.

## Active

### L-001 · 2026-10-10 · An empty tool list means no Studio has attached, not a broken server
- Trigger: first live probe on the development machine (Studio 0.742 open on its start page, MCP setting not yet turned on). `StudioMCP.exe` from the Studio version folder answered `initialize` ("Studio MCP Proxy - bridges MCP clients with Roblox Studio", tools `listChanged: true`), logged "Timed out waiting for tools to become available", returned 0 tools from `tools/list`, and `list_roblox_studios` returned `{"studios":[]}`. `%LOCALAPPDATA%\Roblox\mcp.bat` did not exist yet.
- Hypothesis: the proxy publishes Studio's tools only after a Studio with the setting on and a place open connects to it, then signals `listChanged`; `mcp.bat` is written when the setting is first enabled.
- Rule: when a client shows the Roblox server connected but with no tools, or `list_roblox_studios` is empty, check in this order: a place is open (not the start page), the MCP setting is on, then restart the client. Do not reinstall or re-register. Until `mcp.bat` exists, `<Studio version folder>\StudioMCP.exe` is the same server for a probe.
- Evidence: SKILL.md Step 5 (first checks); RESEARCH.md R-20261010-6
- Scope: global (Windows; macOS confirmed 2026-11-20 on Studio 0.748: same empty result before the setting was on)
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-11-20

### L-003 · 2026-10-11 · list_roblox_studios names the field id; the other tools call it studio_id
- Trigger: first live connection; the skill told the agent to read a `studio_id` from the list, which has none.
- Hypothesis: the list returns `{"id","name"}` and every other tool's schema asks for `studio_id`.
- Rule: take `id` from `list_roblox_studios` and pass it as `studio_id`. A Claude Code session started before `claude mcp add` does not load the tools; probe over stdio or restart.
- Evidence: T-20261011-1, T-20261011-2
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-10-11

### L-004 · 2026-10-11 · A local-scope MCP entry is keyed by the exact path, drive-letter case and symlinks included
- Trigger: `Roblox_Studio` was registered at local scope for `D:/work/project`; a VS Code session opened as `d:\work\project` listed no Roblox server and loaded no tools, while `claude mcp list` run from the upper-case path showed it connected.
- Hypothesis: Claude Code stores local-scope servers under the project path string in `~/.claude.json` and matches it case-sensitively on Windows; VS Code can hand over a lower-case drive letter.
- Trigger 2 (2026-11-28, macOS): the project folder was renamed to `Projects.nosync` (iCloud opt-out) and `Projects` became a symlink to it. The entry stayed under `~/Desktop/Projects/Roblox`; a session started from the real path `Projects.nosync/Roblox` loaded no Studio tools and ToolSearch found none.
- Rule: when the Studio tools are missing, run `claude mcp list` from the session's own working directory and compare the path under `projects` in `~/.claude.json`; a symlinked folder is a different path. Fix by starting the session from the registered path, by registering the same entry again from the session's real path (`claude mcp add --scope local Roblox_Studio -- <StudioMCP path>`, then `/mcp` or a restart; one entry per path is not a second server), or at project scope (`.mcp.json`). A headless `claude -p --allowedTools mcp__Roblox_Studio` from the right path also works.
- Evidence: T-20261011-2; live session 2026-11-28
- Scope: global (Windows drive-letter case; macOS symlinked folders)
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-11-28

### L-005 · 2026-10-11 · execute_luau returns only the first return value
- Trigger: `return game.Name, game.PlaceId, ...` came back as `Place1` alone.
- Hypothesis: the tool stringifies the first value of the chunk's results.
- Rule: build one string (`string.format` or `table.concat`) and return that.
- Evidence: T-20261011-2
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-10-11

### L-002 · 2026-10-11 · In the 2026 Studio layout, Assistant is a top-right button, not a View menu item
- Trigger: the user looked under View for Assistant and found nothing; it was a button at the top right next to Collaborate.
- Hypothesis: the 2026 UI (menus File, Edit, View, Plugins, Test, Window, Help) moved Assistant out of the menus.
- Rule: send users to the top-right Assistant button with a place open, then `...` and the MCP servers setting.
- Evidence: user screenshot and report 2026-10-11
- Scope: global (Windows; macOS unverified)
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-10-11

### L-006 · 2026-10-11 · Studio attaches to a fresh MCP proxy a few seconds after it starts
- Trigger: a level-building session started `mcp.bat` per command and called `list_roblox_studios` straight after `initialize`; it got `{"studios":[]}` for about 15 minutes although Studio had a place open and "Enable Studio as MCP server" was on (the settings panel read "No clients connected"). Holding one connection open and asking again returned the Studio on the second call, about 4 seconds later.
- Hypothesis: Studio polls for the proxy and connects only after the proxy has been up for a few seconds, so a client that asks once and exits never sees it.
- Rule: after starting the proxy, poll `list_roblox_studios` every 2 seconds for up to 30 before deciding no Studio is attached; check the setting only after that.
- Evidence: live session 2026-10-11 (Studio 0.742, Windows 11); stdio probe 2026-11-20 (Studio 0.748, macOS): empty at once, Studio listed after a 12 s wait
- Scope: global (Windows and macOS)
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-11-20

### L-007 · 2026-10-11 · A plain stdio JSON-RPC client can drive Studio without an agent harness
- Trigger: the Roblox tools were not loaded in the agent session (L-004), so a 60-line Python client spoke MCP to `mcp.bat` directly: `initialize`, `notifications/initialized`, then `tools/call`.
- Hypothesis: the proxy is an ordinary stdio MCP server; nothing in it is tied to one client.
- Rule: when the tools are missing from a session, a script can call them itself. `screen_capture` takes `capture_id`, `camera_position` and `look_at_position` and returns a base64 image to save and inspect. `execute_luau` in Edit accepted code of about 180,000 characters per call and can set `Script.Source`, so a whole generated build (parts in batches, ModuleScripts) can be pushed into the open place, about 10,000 parts in under 2 seconds.
- Evidence: live session 2026-10-11, about 30 calls
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-10-11

### L-008 · 2026-10-11 · screen_capture is black or white while Studio is minimised, Stats freeze, and SurfaceGuis are left out
- Trigger: every capture came back as a blank dark viewport after the user minimised Studio; restoring the window (without focus) fixed it. A sign's SurfaceGui text was missing from every capture although `GetChildren` listed the guis and a plain screenshot of the Studio window showed the text.
- Hypothesis: the tool reads Studio's own viewport, which does not render while minimised and draws world GUIs in a pass the capture skips.
- Rule: if captures are blank, read `IsIconic` on the Studio window. If it is minimised, record the current foreground window, restore Studio with `ShowWindow(hwnd, SW_SHOWNOACTIVATE)`, then read the foreground window again: Studio takes focus on restore despite the flag, so hand it straight back (`AttachThreadInput` to the foreground thread, then `SetForegroundWindow` + `BringWindowToTop` on the user's window). A restored window covered by other windows still captures, so leave it restored behind the user's window. The same goes for performance reads: while minimised, `Stats.SceneTriangleCount` and `SceneDrawcallCount` keep the last rendered frame's value, so restore before measuring and re-read after a camera move. To check SurfaceGui or BillboardGui content, set `workspace.CurrentCamera.CFrame` with execute_luau and screenshot the window instead.
- Evidence: live session 2026-10-11 (restore-without-focus and window-screenshot helpers); Gameeee session 2026-12-14: every capture came back plain white, `IsIconic` was true, `ShowWindow(hwnd, 4)` fixed it; 2026-12-15: white again in Play while the user worked in another window (window state not read), and a retry a few minutes later came back normal with no window change; 2026-12-15 later: `IsIconic` true, `ShowWindow(hwnd, 4)` (with `SetWindowPos HWND_BOTTOM` before and after) left Studio as the foreground window; `AttachThreadInput` + `SetForegroundWindow` (returned false) + `BringWindowToTop` put Windows Terminal back in front, and the next Edit capture behind it was a normal image; 2026-12-15 (B4 perf): Play client Stats read a constant 1,980,959 triangles / 1,163 draw calls at every camera while minimised, then 531,364 / 645 at the spawn view after `ShowWindow(hwnd, 4)`
- Scope: global (Windows)
- Status: active · helpful 5 · harmful 1 · last_confirmed 2026-12-15

### L-009 · 2026-11-28 · character_navigation never turns the camera, so prompts never show and visual checks look the wrong way
- Trigger: 110 E presses at a door did nothing. Its ProximityPrompt (enabled, range 8) never fired PromptShown at 3.9 to 7.6 studs, while side prompts in view did. The camera had kept the spawn's look direction through the walk, so the door was behind it.
- Hypothesis: the tool moves the Humanoid only, the default camera keeps its look vector, and a ProximityPrompt shows only while its part is on screen.
- Rule: after `character_navigation`, turn the camera once in the Client DM with `cam.CFrame = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + dir)`. The camera script reads its own look vector back every frame, so the turn holds through later walks. Check `WorldToViewportPoint` gives onScreen=true before reporting a prompt or visual bug.
- Evidence: Lantern Expedition diag-facing playtest 2026-11-28. After the turn: onScreen=true, PromptShown and PromptTriggered fired, and the keypress won the run.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-11-28

### L-010 · 2026-11-28 · The Device Simulator takes the device first: SetOrientationAsync errors until SetDeviceAsync has picked a phone
- Trigger: a phone-layout playtest called `StudioDeviceSimulatorService:SetOrientationAsync` before choosing a device. It failed with "orientation can only be set on mobile (phone or tablet) devices", so the whole run audited the 850×685 desktop viewport. Roblox's own skill (rbx-device-simulator-lua) says orientation can be pre-set.
- Hypothesis: orientation belongs to the simulated device; with no phone or tablet active there is nothing to rotate.
- Rule: call `SetDeviceAsync(id)` first (ids from `GetDeviceListAsync`, e.g. `samsung_galaxy_a16` 780×360, `iphone_17_pro` 874×402), wait 0.5 s, then `SetOrientationAsync`. Before auditing, prove it from the Client DM: `workspace.CurrentCamera.ViewportSize` changed and `UserInputService.PreferredInput` is Touch. Both setters also work from the Client DM during play. Reset afterwards with `SetOrientationAsync(LandscapeLeft)`, then `StopSimulationAsync()`.
- Evidence: Lantern Expedition phone check 2026-11-28. The orientation-first order kept the desktop viewport; device first gave 685×338 landscape and 359×698 portrait on the Galaxy A16, with Touch input and TouchGui present.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-11-28

### L-011 · 2026-11-28 · execute_luau can yield and leave listeners running, so record client events into attributes; read back the start state first
- Trigger: a playtest needed the client's view of server cues (when a scare cue arrived, whether its target was on screen 0.7 s later). Polling with execute_luau cannot catch a one-frame event. The same run also measured "hub spawn facing" on the floor: a place attribute (a Studio-only solo auto-start) began the run 1.3 s after play, so the hub checks were skipped. `character_navigation` then returned exit code 2 (CharacterNavigationTool:101) because the hub target was unreachable from the floor.
- Hypothesis: each execute_luau chunk runs as a normal thread in its data model. It may `task.wait`, and connections it makes stay alive until the playtest stops.
- Rule: install a listener once from the Client DM (`remote.OnClientEvent:Connect(...)`, `task.delay` inside it for "after" reads) that appends to an attribute on `LocalPlayer`, and read the attribute later. After `start_stop_play`, read back the start state (phase, character position) before the first measurement. Treat a navigation exit code 2 as "target unreachable from here", not as a flaky tool.
- Evidence: Lantern Expedition verify runs 2026-11-28. The listener recorded `[t=99.7 on0=false on1=true turn=88.1]` and the monster cue times across two runs. Navigation returned rc=2 from the floor.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-11-28

### L-012 · 2026-11-28 · A phone layout audit must test buttons against text labels too, and skip billboard UI, whose AbsolutePosition is not screen space
- Trigger: a Device Simulator audit compared AbsolutePosition rects of GuiButtons only. On a Galaxy A16 in landscape (viewport 685x338) it flagged an unnamed `TextButton / TextButton` overlap: a spirit button under the settings gear. It never flagged the same button covering a "Haunt 10" TextLabel. Once labels were added, the ProximityPrompt's "Button" (`PlayerGui.ProximityPrompts`, reported @0,0) "overlapped" top-of-screen labels.
- Hypothesis: a covered label is as broken as a covered button for the player. GuiObjects inside a BillboardGui report AbsolutePosition in the billboard's own space, not the screen's.
- Rule: compare every visible button with every other button and with every visible, non-empty TextLabel outside it. Print the texts of both sides so the pair can be named. Leave `TouchGui` and `ProximityPrompts` (billboard) objects out of screen-space overlap tests.
- Evidence: Lantern Expedition phone checks 2 and 3, 2026-11-28. The fix moved the A16 spirit rows to y 134 and 186; the Haunt label ends at y 120.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-11-28

### L-013 · 2026-11-29 · A pass in a Studio harness is not a pass in normal play: reach the feature from a cold join, with Studio-only switches off, and measure Device Simulator taps per device
- Trigger: on 2026-11-24 three Fox Fury playtests passed in setups no player sees. A new ability's camera and sound passed in the Studio-only training yard (injected loadout, forced Hub mode); the owner played join and tutorial and saw none of it, because the tutorial uses another class and ends at 2 round wins while ultimates unlock in round 4. The Studio-only Training module sets `Training=true`, which Controls treats as combat mode, so the new "Trial" mode passed every Studio test but would have had no casting and no first-person camera in a live server. Under the Device Simulator, `user_mouse_input` taps landed about (-62, -20) px off on the iPhone 17 Pro profile and (0, +18) on a custom 750x381 device (on target with the simulator off); three attempts went by before the offset was found.
- Hypothesis: a harness proves the mechanism, not the player's path. A test switch can produce the outcome under test by itself. The simulator's input offset depends on the device, so a click that does nothing looks like a game bug.
- Rule: SKILL.md Step 4 items 7 to 9. A feature counts as verified only from a cold join through the normal flow, or the report names the gate that keeps it out. Run each new mode once with the Studio-only switches (workspace `Test*` attributes, Training) off. Log `InputBegan` once per device to measure the tap offset before blaming the game.
- Evidence: task-observer observations 0010, 0011, 0012 (2026-11-24); C-20261129-1
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-11-24

### L-014 · 2026-12-06 · Long in-engine measurements run as a background recorder plus short polls, never one long blocking execute_luau call
- Trigger: on 2026-11-26 (Lantern Expedition M1/M2 playtests) `execute_luau` calls with `task.wait` loops of 30 to 100 s dropped with "Target is not reachable"; once the tool schema had to be reloaded. The run kept going meanwhile, so the player went from Living to Fallen and the test was invalid. Polls of 7 to 8 s each, with a Heartbeat monitor left running in the server, worked every time, including a 60 s reveal test.
- Hypothesis: the MCP call has a round-trip limit of roughly 20 s; the server-side run does not stop when the call drops.
- Rule: SKILL.md Step 3, the `execute_luau` wait bullet. Keep each call under about 8 s of waits; start a recorder and poll it; re-check preconditions after a dropped call.
- Evidence: task-observer observation 0019 (2026-11-26, one session); C-20261206-1
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-11-26

### L-015 · 2026-12-09 · Every playtest script starts with a barrier that reads back the start state and refuses to measure when it differs
- Trigger: two setups in one session (2026-11-28) were measured before anyone read back that they took. The Device Simulator orientation was set before a device, so a layout audit measured the 850x685 desktop viewport (L-010). A solo auto-start attribute began the run on the floor 1.3 s after play, so the "hub" facing was read on the floor and `character_navigation` returned exit code 2 (L-011). Both showed only because a log line printed the numbers.
- Hypothesis: a sentence in the skill does not stop a script written in a hurry; a helper every script calls does, because the expected state is written down and compared.
- Rule: run `scripts/start-state.luau` (Client DM) right after `start_stop_play` and before any measurement. It returns `START phase=.. pos=.. vp=.. input=..` or `ABORT <reasons> | ...`; edit its `EXPECT` table per test (character, touch, viewport width, phase, minimum Y). `roblox-ui/scripts/phone-layout-audit.luau` carries the same input and character check for phone layout audits. Selftest of the comparison: `lune run scripts/start-state.luau`. The Studio half is unrun against a live place.
- Evidence: task-observer observations 0046 (two instances) and 0049; C-20261209-1
- Scope: skill
- Status: active · helpful 0 · harmful 0 · last_confirmed 2026-11-28

### L-016 · 2026-12-09 · Parallel sessions in git worktrees share one Studio when the server entry is user scope
- Trigger: on 2026-12-09 the Studio server entry was local scope, keyed to the main checkout, so a `claude -w` session (its folder is `.claude/worktrees/<name>`) would not load it (L-004). After the entry moved to user scope, a worktree session and the main-checkout session, both connected, called `list_roblox_studios` and got the same two Studio ids. The worktree session's earlier call had shown one Studio; the second place was opened in between.
- Hypothesis: a local-scope entry belongs to one exact folder and a worktree is another folder; the Studio server takes several MCP clients and each sees every open Studio.
- Rule: for parallel sessions, register the Studio server once at user scope. Any number of sessions may read Studio; calls that change Studio state go one session at a time behind a lock. `list_roblox_studios` is live, so re-run it after a place is opened instead of trusting an earlier result.
- Evidence: `list_roblox_studios` from the main checkout and from worktree session `test-wt`, 2026-12-09, same ids for `Test` and `jackson dev`
- Scope: skill
- Status: active · helpful 0 · harmful 0 · last_confirmed 2026-12-09

### L-017 · 2026-12-10 · The Rojo widget can be clicked without the user: it is a PluginGui, so pass plugin_gui_id to user_mouse_input
- Trigger: connecting Rojo to a dev place needed the Connect click in the plugin widget (Windows, Studio with the built-in MCP, Rojo 7.7.1). The widget is not in the viewport, so a plain click does not reach it. An old error panel ("Couldn't connect...") sat over it with an Okay button.
- Hypothesis: the widget is a PluginGui under PluginGuiService named "Rojo 7.7.1", and `user_mouse_input` reaches it only when given that gui's id.
- Rule: in Edit mode read the AbsolutePosition of the widget's TextButton and TextBox with `execute_luau`, then click with `user_mouse_input` and `plugin_gui_id` `edit_user_RojoManagedPlugin.rbxm_Rojo 7.7.1`. Click Okay on an old error panel first. No Accept prompt appeared for a sync into a matching tree.
- Evidence: live session 2026-12-10 (Windows, Rojo 7.7.1)
- Scope: env:windows
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-10

### L-018 · 2026-12-10 · A second `rojo serve` fails on port 34872 (os error 10048); use another port, and stop your own serve when you release the Studio lock
- Trigger: another session's serve held 34872, and a second serve failed with os error 10048. A session that released its Studio lock without stopping its own serve caused the same clash for the next session.
- Hypothesis: one process per port; the plugin defaults to 34872.
- Rule: never kill another session's process. Serve with `--port 34873` (or another free port), click the widget's Port TextBox (placeholder 34872), type the port with `user_keyboard_input` and the same `plugin_gui_id` as L-017, then Connect. When you release the Studio lock, stop your own serve first.
- Evidence: live session 2026-12-10 (Windows, Rojo 7.7.1)
- Scope: env:windows
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-10

### L-019 · 2026-12-10 · A client system can rewrite Lighting every frame in Play, so Lighting tuned in Edit mode does not show
- Trigger: Lighting edits made in Edit mode did not appear in Play. A client Ambience system, driven by the Lighting attribute `AmbienceProfile` and a shared Palette module, rewrote Lighting every frame.
- Hypothesis: any client system that owns Lighting overrides the place's saved values at runtime.
- Rule: before tuning Lighting in the place, look for such an attribute or system (grep `Lighting` in `src/client`); change its profile or palette instead, and judge lighting from Play captures, not Edit captures.
- Evidence: live session 2026-12-10
- Scope: repo:roblox
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-10

### L-020 · 2026-12-10 · screen_capture in Play: camera_position is ignored, a call can time out at 120 s, and Studio runs at about 15 fps unfocused
- Trigger: (1) `screen_capture` ignored `camera_position` while in Play. (2) One call hit the 120 s request timeout, moved to a background MCP task and then failed. (3) With the Studio window unfocused it dropped to about 15 fps, so timings felt in Play were slow.
- Hypothesis: in Play the capture uses the player camera; the tool has a fixed request timeout; Studio throttles its frame rate when unfocused.
- Rule: set the camera with `execute_luau` in the Client DM instead of passing `camera_position` in Play. Do not wait on a timed-out capture: move on, or retry once after stopping Play. Measure timings with `os.clock` on the server, not by feel.
- Evidence: live session 2026-12-10 (Windows)
- Scope: env:windows
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-10

### L-021 · 2026-12-10 · user_mouse_input coordinates are viewport pixels, not screenshot pixels
- Trigger: in one case the viewport was 1530x576 and the screenshot 1913x720 (about 0.8x in x, about -58 px in y), so clicks aimed from the screenshot missed.
- Hypothesis: the screenshot includes area or scaling the input viewport does not (compare L-013, the Device Simulator offset).
- Rule: convert screenshot coordinates by the ratio of viewport to screenshot size, or better read the target's AbsolutePosition and click that.
- Evidence: live session 2026-12-10 (Windows)
- Scope: env:windows
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-10

### L-022 · 2026-12-10 · The local studio-lock hook matches the text "rojo serve" anywhere in a shell command
- Trigger: the PreToolUse hook `studio-lock.sh` blocked unrelated shell commands (grep, echo, a heredoc) that only contained the words "rojo serve".
- Hypothesis: the hook greps the whole command string, not the program being run.
- Rule: avoid that phrase in unrelated commands (write "the Rojo server", or put the text in a file with the Write tool).
- Evidence: live session 2026-12-10; hit again the same day by a PR body that mentioned it
- Scope: env:windows
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-10

### L-023 · 2026-12-10 · Counting instances at rest gives a false zero for assets that systems create on demand; grep the code too
- Trigger: issue #81 said the place had zero sounds. The audit counted Sound instances in the DataModel at rest. The audio builder then found `src/client/Systems/Fx/Sfx.luau` and `SoundBank.luau` already playing combat sounds: Fx creates Sound instances only when a hit plays.
- Hypothesis: runtime systems build sounds and effects when needed, so the idle DataModel does not hold them.
- Rule: before reporting that an asset class (sounds, effects) is absent, also grep the code for `SoundId`, `AudioPlayer`, `Sound.new` and `Instance.new("Sound")` (same idea for particles and other effects), not only the DataModel.
- Evidence: issue #81 and the audio builder's finding, 2026-12-10
- Scope: repo:roblox
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-10

### L-024 · 2026-12-10 · Opening a place that is already open in another Studio window closes it in the first window
- Trigger: the lead opened `Test` in a new Studio window while the map builder was working in `Test` in another window. Studio closed the first window's session; the place came back under a new studio_id and the builder lost its window.
- Hypothesis: Studio allows one edit session per place per account on a machine.
- Rule: before launching `RobloxStudioBeta.exe -task EditPlace -placeId <id>`, check `list_roblox_studios` (and the window titles) and never open a place that is already open; use the existing window's studio_id instead.
- Evidence: live session 2026-12-10 (old Test id 6535db3b gone, new id b4095338)
- Scope: env:windows
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-10

### L-025 · 2026-12-10 · A new place in the game needs the user's click; Asset Manager cannot be driven by MCP
- Trigger: asked to add a second dev place. `AssetService:CreatePlaceAsync` fails in Edit ("server script only") and on the play server ("Studio API access is not enabled"). Asset Manager opens with `open_plugin` (AssetManager / Toggle), but its window is native: not in `list_plugin_guis` and not in Windows UI Automation.
- Hypothesis: Asset Manager is a native Studio widget, and CreatePlaceAsync needs the experience setting "Studio API access", which is shared and security-relevant.
- Rule: do not turn on Studio API access for this; open Asset Manager and ask the user to right-click Places → Add New Place. Then rename the place with `open_cloud_invoke` PATCH `/cloud/v2/universes/<u>/places/<p>?updateMask=displayName` (scope `universe.place:write`), and find its ID with `AssetService:GetGamePlacesAsync()`.
- Evidence: live session 2026-12-10, `jackson dev 2` (138182319051292) created by the user, renamed with a 200 OK
- Scope: repo:roblox
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-10

### L-026 · 2026-12-10 · Rojo plugin: typed port did not register; set the TextBox in code, and the sync dialog has a UUID gui id
- Trigger: in a fresh Studio window, a click on the Rojo Port box plus `user_keyboard_input` textInput left `Port.Text` empty, so Connect used the default port and failed. After Connect, the "Sync changes" dialog (`Rojo_DiffSync`) did not accept input under that name.
- Hypothesis: keyboard focus did not reach the plugin TextBox; the dialog's plugin_gui_id is `edit_user_RojoManagedPlugin.rbxm_<uuid>`, not its Name.
- Rule: set the port with execute_luau (`PluginGuiService` → Rojo GUI → TextBox `Port`.Text = "<port>"), then click Connect; for Accept, take the dialog's id from `list_plugin_guis` (the UUID entry) and click the `Accept` label's centre.
- Evidence: live session 2026-12-10 in `jackson dev 2`: Rojo synced (Server 27, Client 41, Shared 44 descendants)
- Scope: env:windows
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-10

### L-027 · 2026-12-10 · In-game GUI clicks: aim by instance_path, not by screenshot pixels; Lighting.Technology is unreadable
- Trigger: in a Play session in `Test`, a click at screenshot pixels divided by 1.25 missed the Character Creator's Confirm button (the screen stayed). In the same session, execute_luau failed on `Lighting.Technology` ("lacking capability RobloxScript").
- Hypothesis: the viewport has a 58 px GUI inset and the screenshot is scaled, so pixel maths drifts; `Technology` is a protected property.
- Rule: for a game GUI button, find its path with execute_luau (Client) and click with `user_mouse_input` `instance_path: "LocalPlayer.PlayerGui.<Gui>.<...>"`. Leave `Lighting.Technology` out of read scripts, and `workspace.StreamingPauseMode` too (not a valid member; read `StreamingEnabled`, `StreamingMinRadius`, `StreamingTargetRadius`, `StreamingIntegrityMode`). `screen_capture` during Play shows the client view with its GUI, which works as UI evidence.
- Evidence: lead session 2026-12-10: an instance_path click on `CharacterCreator.Content.Footer.Confirm` closed the creator (capture UI_ColdJoin_HUD2)
- Scope: env:windows
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-14

### L-028 · 2026-12-14 · Test a ProximityPrompt from execute_luau with InputHoldBegin; separate execute_luau calls run one after another
- Trigger: a waystone trip test needed the prompt fired and the server watched at once. A server watcher sent in the same message as the client trigger ran first, timed out after 20 s, and only then did the trigger run. Triggering the prompt itself worked from the client.
- Hypothesis: the MCP server runs execute_luau calls in order, even when they are sent in parallel; a client execute_luau may call `ProximityPrompt:InputHoldBegin()` / `InputHoldEnd()` like the player's own input.
- Rule: to press a prompt in a test, move the character next to it (server `PivotTo`), then in a Client call run `prompt:InputHoldBegin(); task.wait(prompt.HoldDuration + 0.2); prompt:InputHoldEnd()`. Never rely on two execute_luau calls overlapping: fire the action first, then read the result in the next call (poll inside it with `task.wait`).
- Evidence: Gameeee session 2026-12-14: InputHoldBegin on the bridgehead waystone opened the travel panel (ok=true); the parallel watcher returned `sawTravel=false` before the trigger call ran
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-029 · 2026-12-14 · Play runs on a copy of the place taken at start; Edit changes made meanwhile are not in it
- Trigger: world fixes made in the Edit DataModel while a Play session ran did not show in that session's Server or Client reads, and edits made in Play were gone after Stop.
- Hypothesis: Studio copies the Edit DataModel into the Play DataModels when Play starts, and throws them away at Stop.
- Rule: stop Play, edit in Edit, start Play again to test; never edit the world inside Play and expect it to stay (except throwaway test state such as attributes, which you reset before Stop anyway).
- Evidence: Gameeee session 2026-12-14 (RuneDoor and invisible-wall fixes re-tested after a Play restart)
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-030 · 2026-12-15 · Hold a Play camera for captures with a render-step binding, not one CFrame write
- Trigger: in Gameeee Play captures, a camera set once by Client execute_luau was back on the character in the next capture; the console said the Assistant reset CameraType from Scriptable to Custom after the call.
- Hypothesis: the tool restores the CameraType it saw when the call began (see L-029 in PR 192), so anything set once is undone.
- Rule: bind `RunService:BindToRenderStep("ShotCam", Enum.RenderPriority.Last.Value, fn)` where fn sets `CameraType = Scriptable`, `FieldOfView` and `CFrame` every frame, then call `screen_capture` with no camera arguments; unbind when done. A narrow FieldOfView (about 28) zooms in on a far detail without moving the eye.
- Evidence: Gameeee session 2026-12-15, captures C1_Q1_peaks_try5 and C1_Q1_zoom_left held the bound view at (0, 52, 190) across several calls
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

### L-031 · 2026-12-14 · A script cannot change a MeshPart's CollisionFidelity in Studio; build a new MeshPart and ApplyMesh it
- Trigger: setting `CollisionFidelity` on the uploaded kit MeshParts from execute_luau left them at Default, so walkable pieces (bridges, stairs, altar) kept coarse hulls.
- Hypothesis: CollisionFidelity is fixed when the MeshPart's physics data is built; the property is not script-writable on an existing part.
- Rule: `local mp = AssetService:CreateMeshPartAsync(part.MeshId, { CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition, RenderFidelity = Enum.RenderFidelity.Automatic })`, then `part:ApplyMesh(mp)`; read the property back. Use it only on walkable pieces; everything else keeps Default or Box.
- Evidence: Gameeee session 2026-12-14: before `coll=Default`; after ApplyMesh `PreciseConvexDecomposition/Precise`, size 32 × 8.7 × 32 unchanged
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-032 · 2026-12-15 · Each execute_luau call in Edit is one undo step; ChangeHistoryService:Undo() takes back a bad world edit
- Trigger: an Edit script built a wrong CFrame and moved 10 decor parts about 2000 studs, mirrored to about (−1062, 106). It still reported "clear".
- Hypothesis: the MCP wraps each execute_luau call in its own change-history recording ("Assistant NNNN"), so the whole call undoes as one step.
- Rule: if an Edit write goes wrong, run `game:GetService("ChangeHistoryService"):Undo()` as the next call, before any other write. Read positions back to prove the undo, then redo the fix. Do not trust a script's own "ok" line: read the moved parts back.
- Evidence: Gameeee session 2026-12-15: after Undo the cyber cubes were back near (1060, −110) and the SE crystals beside their pylons; the clean radial push then cleared 2 ThornRoots, 4 GlitchCubes and 4 RiftCrystals
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

### L-033 · 2026-12-15 · Terrain raycasts do not see terrain writes made earlier in the same execute_luau call
- Trigger: a tool banked terrain round 15 footings with `Terrain:FillBlock`, then re-measured them in the same call. Every "before" and "now" pair was identical. A separate call then showed the fill had worked.
- Hypothesis: terrain edits reach the physics/query side only after the current script yields to the engine, so raycasts in the same call read the old voxels.
- Rule: after any `FillBlock`, `FillBall` or `WriteVoxels`, measure in a later execute_luau call. Inside one call, work from the values you sampled before the write (for example the pad height you filled to), never from a re-sample.
- Evidence: Gameeee session 2026-12-15, swap_wilds_rest: the same-call report repeated the before numbers; the next call read all 15 footing exposures at 0.97 stud or less
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

<!-- Example (delete once you have a real entry):
### L-001 · 2026-10-10 · One-line lesson in plain words
- Trigger: what happened, with dates or counts
- Hypothesis: why
- Rule: the shortest instruction that prevents the trigger
- Evidence: C-20261010-1, T-20261010-1, confirmed 2026-10-10
- Scope: skill | repo:<slug> | env:<name> | global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-10-10
-->

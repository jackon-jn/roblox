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
- Trigger: every capture came back as a blank dark viewport after the user minimised Studio; restoring the window (without focus) fixed it. A sign's SurfaceGui text was missing from every capture although `GetChildren` listed the guis and a plain screenshot of the Studio window showed the text. From 2026-12-14 on the blank frame was often pure white (sometimes with only the view cube drawn, which did not move with `camera_position`), with `IsIconic` true.
- Hypothesis: the tool reads Studio's own viewport, which does not render while minimised and draws world GUIs in a pass the capture skips.
- Rule: if captures are blank, read `IsIconic` on the Studio window (RobloxStudioBeta main window). If it is minimised, record the current foreground window, restore Studio with `ShowWindow(hwnd, SW_SHOWNOACTIVATE)` (4; `ShowWindowAsync(hwnd, 4)` from PowerShell also worked), then read the foreground window again: Studio takes focus on restore despite the flag, so hand it straight back (`AttachThreadInput` to the foreground thread, then `SetForegroundWindow` + `BringWindowToTop` on the user's window). A restored window covered by other windows still captures, so leave it restored behind the user's window. The same goes for performance reads: while minimised, `Stats.SceneTriangleCount` and `SceneDrawcallCount` keep the last rendered frame's value, so restore before measuring and re-read after a camera move. To check SurfaceGui or BillboardGui content, set `workspace.CurrentCamera.CFrame` with execute_luau and screenshot the window instead. A pure-white capture with the window not minimised: stop Play, then capture again (L-020).
- Evidence: live session 2026-10-11 (restore-without-focus and window-screenshot helpers); Gameeee 2026-12-14: every capture came back plain white, `IsIconic` was true, `ShowWindow(hwnd, 4)` fixed it; 2026-12-15: white again in Play while the user worked in another window (window state not read), and a retry a few minutes later came back normal with no window change; 2026-12-15 later: `IsIconic` true, `ShowWindow(hwnd, 4)` (with `SetWindowPos HWND_BOTTOM` before and after) left Studio as the foreground window; `AttachThreadInput` + `SetForegroundWindow` (returned false) + `BringWindowToTop` put Windows Terminal back in front, and the next Edit capture behind it was a normal image; 2026-12-15 (B4 perf): Play client Stats read a constant 1,980,959 triangles / 1,163 draw calls at every camera while minimised, then 531,364 / 645 at the spawn view after `ShowWindow(hwnd, 4)`; 2026-12-15 and 2026-12-16: `IsIconic` true twice in one session, `ShowWindow(hwnd, 9)` and `ShowWindowAsync(hwnd, 4)` each fixed the next capture; Gameeee 2026-12-18: white captures again, `ShowWindow(hwnd, 4)` on the minimised Studio window, the next capture showed the scene
- Update (2026-12-26): in a window that had been open for a long run, Edit-mode captures also went blank late on (Gameeee full run).
- Scope: global (Windows)
- Status: active · helpful 8 · harmful 1 · last_confirmed 2026-12-19

### L-009 · 2026-11-28 · character_navigation never turns the camera, so prompts never show and visual checks look the wrong way
- Trigger: 110 E presses at a door did nothing. Its ProximityPrompt (enabled, range 8) never fired PromptShown at 3.9 to 7.6 studs, while side prompts in view did. The camera had kept the spawn's look direction through the walk, so the door was behind it.
- Hypothesis: the tool moves the Humanoid only, the default camera keeps its look vector, and a ProximityPrompt shows only while its part is on screen.
- Rule: after `character_navigation`, turn the camera once in the Client DM with `cam.CFrame = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + dir)`. The camera script reads its own look vector back every frame, so the turn holds through later walks. Check `WorldToViewportPoint` gives onScreen=true before reporting a prompt or visual bug.
- Evidence: Lantern Expedition diag-facing playtest 2026-11-28. After the turn: onScreen=true, PromptShown and PromptTriggered fired, and the keypress won the run. Gameee 2026-12-15: `prompt:InputHoldBegin()` from execute_luau did nothing at 5.6 studs (PromptShown never fired, camera left Scriptable elsewhere); with the camera aimed at the stone, shown=true and the panel opened. The same rule holds for a PivotTo setup, not only `character_navigation`.
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-15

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
- Trigger 2 (2026-12-21, instance_path): a playtester on the Galaxy A06 profile reported the Return button "does nothing". Its `instance_path` clicks on the button arrived (logged by `InputBegan`) 58 px below it, the size of the GUI inset, and coordinate taps arrived 47 px left of where they were aimed; the button itself worked.
- Rule 2: under the Device Simulator, `instance_path` does not aim right either (L-027 holds only with the simulator off). Before calling a button broken, log `InputBegan` positions and `GuiButton.Activated` in the Client DM, tap once, compare the arrival with the button's `AbsolutePosition`, and aim at the button centre plus the measured offset. The button counts as working only when `Activated` fires and its effect is read back.
- Trigger 3 (2026-12-25, iPhone 7 profile): a tap at a button's centre plus the 58 px top-bar inset logged `InputBegan` on the right screen point but fired nothing; the same tap at the raw `AbsolutePosition` centre, with no inset added, fired `Activated` (shop seal, Return button). On that profile aim at the raw centre first.
- Evidence: task-observer observations 0010, 0011, 0012 (2026-11-24); C-20261129-1. Gameeee 2026-12-21: with the offset applied, one tap fired `Activated` and the server logged `Waystones.Travel(Riverbend)`; the player left the trap pit at y -597 for Riverbend.
- Scope: skill
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-21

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
- Rule: in Edit mode read the AbsolutePosition of the widget's TextButton and TextBox with `execute_luau`, then click with `user_mouse_input` and `plugin_gui_id` `edit_user_RojoManagedPlugin.rbxm_Rojo <plugin version>`: the installed Studio plugin's version, not the CLI's (`Rojo 7.7.1` on 2026-12-10; `Rojo 7.8.0` after `rojo plugin install` with Rojo 7.8.0). Click Okay on an old error panel first. No Accept prompt appeared for a sync into a matching tree. Do not measure the click on a `capture_plugin_gui` image: it can be larger than the widget.
- Evidence: live session 2026-12-10 (Windows, Rojo 7.7.1); the plugin names its widget `"Rojo " .. Version.display(Config.version)` (rojo-rbx/rojo `plugin/src/App/init.lua`, v7.7.1 and v7.8.0); Gameeee 2026-12-25: the capture was 1.25x the widget, clicks measured on it did nothing, and `AbsolutePosition + AbsoluteSize/2` worked for Abort, Connect and Disconnect
- Scope: env:windows
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-25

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

### L-020 · 2026-12-10 · screen_capture in Play: camera_position may be ignored, a call can time out at 120 s, and Studio runs at about 15 fps unfocused
- Trigger: (1) `screen_capture` ignored `camera_position` while in Play. (2) One call hit the 120 s request timeout, moved to a background MCP task and then failed. (3) With the Studio window unfocused it dropped to about 15 fps, so timings felt in Play were slow. (4) 2026-12-13/14: in Play, `camera_position` with `look_at_position` set the view correctly in more than 15 captures, so (1) no longer holds every time. (5) 2026-12-14: a capture with `camera_position` showed a hazy second BookTower beside the real one; the game's Skyline copy (a BillboardGui reshaped every RenderStepped for the camera) was still laid out for the previous eye. The same view with the player camera already there showed one tower. (6) 2026-12-15: two client frame samples in the Gameee hub came back as a flat 66.7 ms (p95 68, worst 70) with `Stats.RenderGPUFrameTime` 0.0, while the same scene had measured 18 ms earlier.
- Hypothesis: older Studio builds used the player camera for Play captures; the tool has a fixed request timeout; Studio throttles its frame rate when unfocused. The capture moves the camera and renders before the game's RenderStepped code runs again, so anything the game lays out per frame for the camera is one jump behind.
- Rule: in Play, pass `camera_position` and `look_at_position`, then check the capture shows that view; if it shows the player camera, set `CurrentCamera.CFrame` with `execute_luau` in the Client DM instead (mind L-028). Do not wait on a timed-out capture: move on, or retry once after stopping Play. Measure timings with `os.clock` on the server, not by feel. Before any frame-time read, focus Studio: on Windows `(New-Object -ComObject WScript.Shell).AppActivate(<studio pid>)` in PowerShell (2026-12-17: 15 fps unfocused, 42 fps focused in the same view). A client frame sample with GPU 0.0 and an average pinned at 66.7 ms is this throttle, not the scene: discard it, and report frame time as not measured unless the Studio window is focused. Before judging something the game redraws per frame for the camera (impostors, billboards, camera-facing UI), first bring the real camera to that eye (anchor the HumanoidRootPart there, hide the character with `LocalTransparencyModifier`, wait 1 s), then capture with the same `camera_position`; a ghost or offset seen only after a camera jump is a capture artifact.
- Evidence: live session 2026-12-10 (Windows); gameee captures 2026-12-14 (Play_Skyline2_QL1, Play_Skyline2_QL3_Bridge, Play_Skyline3_QL1; HuntersCamp_QL21 ghost vs Play_HuntersCamp_QL21_settled); Gameee 2026-12-15, the two 66.7 ms samples against the earlier 18.0 ms one (GPU 1.9 ms); Gameeee 2026-12-20, `camera_position` in Play gave the asked view in Sky_11, Sky_1650 and Sky_1650_up
- Scope: env:windows
- Status: active · helpful 5 · harmful 1 · last_confirmed 2026-12-20

### L-021 · 2026-12-10 · user_mouse_input coordinates are viewport pixels, not screenshot pixels
- Trigger: in one case the viewport was 1530x576 and the screenshot 1913x720 (about 0.8x in x, about -58 px in y), so clicks aimed from the screenshot missed.
- Hypothesis: the screenshot includes area or scaling the input viewport does not (compare L-013, the Device Simulator offset).
- Rule: convert screenshot coordinates by the ratio of viewport to screenshot size, or better read the target's AbsolutePosition and click that. A page drawn on a held 3D paper (Gameeee's Map and Journal) has no screen AbsolutePosition: convert the screenshot point (x and y by the ratio, then y minus the 58 px top bar) and click by coordinates, not by `instance_path`.
- Evidence: live session 2026-12-10 (Windows); macOS 2026-12-21 in Gameeee: viewport 1134x653, screenshot 1875x1080 (1.65x) plus the 58 px top bar; clicks sent at a button's `AbsolutePosition + AbsoluteSize/2` landed exactly (an `InputBegan` log read the same point), while screenshot maths and adding `GetGuiInset()` both missed; Windows 2026-12-25 in Gameeee: 1530x548 viewport, 1913 px wide screenshot, a Journal ribbon tab was hit at ratio 0.8 and y minus 58, and without the 58 the click hit the filter below it
- Scope: global
- Status: active · helpful 3 · harmful 0 · last_confirmed 2026-12-25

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
- Evidence: live session 2026-12-10 in `jackson dev 2`: Rojo synced (Server 27, Client 41, Shared 44 descendants); again on macOS 2026-12-21 in Gameeee (Rojo 7.7.1): `Rojo_DiffSync` by name failed, the UUID id from `list_plugin_guis` took the Accept click, and the main widget showed only an empty `ConfirmingPage` meanwhile
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-21

### L-027 · 2026-12-10 · In-game GUI clicks: aim by instance_path, not by screenshot pixels; Lighting.Technology is unreadable
- Trigger: in a Play session in `Test`, a click at screenshot pixels divided by 1.25 missed the Character Creator's Confirm button (the screen stayed). In the same session, execute_luau failed on `Lighting.Technology` ("lacking capability RobloxScript").
- Hypothesis: the viewport has a 58 px GUI inset and the screenshot is scaled, so pixel maths drifts; `Technology` is a protected property.
- Rule: for a game GUI button, find its path with execute_luau (Client) and click with `user_mouse_input` `instance_path: "LocalPlayer.PlayerGui.<Gui>.<...>"`. Leave `Lighting.Technology` out of read scripts (its replacements `Lighting.LightingStyle` and `Lighting.PrioritizeLightingQuality` can be read and set), and `workspace.StreamingPauseMode` too (not a valid member; read `StreamingEnabled`, `StreamingMinRadius`, `StreamingTargetRadius`, `StreamingIntegrityMode`). If several sibling buttons share a name, see L-074. `screen_capture` during Play shows the client view with its GUI, which works as UI evidence.
- Evidence: lead session 2026-12-10: an instance_path click on `CharacterCreator.Content.Footer.Confirm` closed the creator (capture UI_ColdJoin_HUD2)
- Scope: env:windows
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-10

### L-028 · 2026-12-15 · execute_luau puts the camera type back when its call ends, even when game code changed it
- Trigger: a Client call that waited for an intro to finish left the camera Scriptable after the intro had handed it back (Custom). The console said "The execute_luau changed camera type. Resetting from Enum.CameraType.Custom back to Enum.CameraType.Scriptable". The camera then stopped following the character, and a photo prompt 3.5 studs away never showed (off screen, see L-009).
- Hypothesis: the Assistant's execute_luau saves `CameraType` at the start of a call and restores it at the end, whoever changed it in between.
- Rule: never keep one execute_luau call open across a scripted camera change (intro, cutscene, travel); wait for it with short separate calls. To set the camera type yourself, do it in `task.delay(0.5, ...)` so it runs after the call. If a prompt or view check fails, read `CameraType` and the console for that line first.
- Evidence: Gameeee playtest 2026-12-15: after `task.delay` set Custom, PromptShown fired and E opened photo mode (caption "Day 1 · Clear skies · The Diver's Leap")
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-26

### L-029 · 2026-12-15 · A dead prompt can be losing its key to a nearer prompt; InputHoldBegin on it does nothing
- Trigger: a zipline "Ride" prompt (E, range 8) never showed and `InputHoldBegin` moved the player 0 studs. A photo prompt (also E, OnePerButton) sat 6.2 studs away and was nearer to the character, so it held the key.
- Hypothesis: with `Exclusivity` OnePerButton only the best prompt per key shows, and `InputHoldBegin` on a prompt that is not shown is ignored.
- Rule: before calling a prompt broken, list every enabled prompt on the same key whose distance to it is under the sum of both `MaxActivationDistance`s. Fix by moving one so the gap exceeds that sum (or a different key). Test with PromptShown plus a real `user_keyboard_input` keyPress, not `InputHoldBegin`.
- Evidence: Gameeee 2026-12-15: photo spot moved 20.2 studs away; PromptShown "Ride", one E press rode 80 studs to 5 studs from the landing
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

### L-030 · 2026-12-15 · Rojo 7.7 refuses to connect while another person in the place holds its session lock
- Trigger: in a Team Create place, Connect did nothing while the other developer (in the place) had synced from their own project.
- Hypothesis: `ServerStorage.__Rojo_SessionLock` (ObjectValue) names the syncing player; the plugin refuses while `Value` is another player whose `Parent` is set.
- Rule: only with the user's OK, set that `Value` to nil in the Edit DM, then connect. Serve a project with `"$ignoreUnknownInstances": true` on every script folder so the other person's scripts stay, and tell the user that the other person's next connect from a project without it will offer to delete yours.
- Evidence: Gameeee 2026-12-15: after clearing the lock, Connect and Accept synced 11 server and 18 client systems next to the other developer's scripts; stopping `rojo serve` set the lock back to nil
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

### L-031 · 2026-12-17 · user_mouse_input by instance_path fails until the GUI exists; wait for it first
- Trigger: right after `start_stop_play`, a click on `LocalPlayer.PlayerGui.Title.Column.Buttons.Roll` returned "Instance not found"; the title screen had not been built yet.
- Hypothesis: the tool resolves the path once, at call time; it does not wait for the client to create the GUI.
- Rule: before clicking a GUI by `instance_path`, run a Client `execute_luau` that does `PlayerGui:WaitForChild("<Gui>", 20)` and returns whether the button exists, then click.
- Evidence: Gameeee 2026-12-17: the same click succeeded after `WaitForChild("Title")` returned "ready", in two playtests
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-17

### L-032 · 2026-12-17 · With Studio API access off, ProfileStore runs as a mock and DataStore calls only warn
- Trigger: the console showed `StudioAccessToApisNotAllowed` for SetAsync and GetSortedAsync and "[ProfileStore]: Roblox API services unavailable - data will not be saved", while the game ran normally.
- Hypothesis: ProfileStore falls back to an in-memory mock when DataStores are refused, so a session works but nothing persists.
- Rule: in a place with API access off, these lines are expected and are not errors of the change under test; a save or load check needs API access on (Game Settings > Security) in a dev place keyed away from real data.
- Evidence: Gameeee 2026-12-17 playtests: title roll, intro and grove checks all ran with these three warnings and no errors
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-17

### L-033 · 2026-12-17 · get_console_output is cut off by asset-loading warnings; count errors from LogService
- Trigger: in a playtest of a place with many new MaterialVariants and meshes, `get_console_output` came back "[TRUNCATED DUE TO LENGTH LIMIT]" and showed only "Asset content representation is being generated" warnings, so any error was hidden.
- Hypothesis: the tool returns the tail of the log up to a size limit, and freshly uploaded assets each log that warning once or twice while Roblox prepares them.
- Rule: when the console is truncated, run `execute_luau` in both Server and Client that loops `LogService:GetLogHistory()` and returns the count and first lines of `Enum.MessageType.MessageError` entries (and warnings other than the asset one). Report those counts as the console check.
- Evidence: Gameeee 2026-12-17 matte stone playtest: truncated console; LogService read gave 0 errors on Server and Client and 0 other warnings
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-17

### L-034 · 2026-12-17 · Measure a visual change's cost with SceneAnalysisService per graphics level, not with frame time
- Trigger: before and after a visual pass, Studio Play frame time barely moved (it has a floor of about 25 ms and swings with focus), so it could not show whether the change helped.
- Hypothesis: the Studio playtest is not a good stand-in for a player's GPU. Draw calls and triangles from the renderer show the cost on every device.
- Rule:
  - In the Client DM, with a fixed camera, set `settings().Rendering.QualityLevel = Enum.QualityLevel.LevelNN` and wait 3 to 4 s.
  - Read `game:GetService("SceneAnalysisService"):GetTriangleCompositionAsync()` (Client Play only; it returns `Sizes.Drawcalls`, `Sizes.Triangles` and per-category `Children`, shadows included). Do it at levels 21, 8 and 4, before and after.
  - To find what a group costs, set `LocalTransparencyModifier = 1` on its parts and read again.
  - Put `QualityLevel` back to Automatic afterwards.
- Evidence: Gameeee 2026-12-17 spawn view:
  - at level 8, 1,367 → 1,227 draw calls and a shadow pass of 289 → 157 after small and ground-cover parts stopped casting shadows;
  - at level 4, hiding all foliage saved only 13 draw calls, so the opaque buildings are the next target.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-17

### L-035 · 2026-12-17 · AudioEmitter's default curve mutes distant sounds; give one-shots a linear curve
- Trigger: distant ambient one-shots (ravens, gusts) placed 90 to 220 studs from the camera through a new `AudioEmitter` were silent, though their `AudioPlayer` reported IsReady and IsPlaying.
- Hypothesis: an `AudioEmitter` with an empty distance curve uses inverse-square falloff, so anything more than a few dozen studs away is near zero.
- Rule: for a sound meant to carry, call `emitter:SetDistanceAttenuation({ [0] = 1, [range] = 0 })` before parenting it, with `range` past the farthest spawn distance; read it back with `GetDistanceAttenuation()`.
- Evidence: Gameeee 2026-12-17, the Raven emitter read back `0=1, 330=0` after the fix; one-shots spawn at 90 to 220 studs.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-17

### L-036 · 2026-12-17 · Level new sounds by measured RMS in Edit mode, not by ear or the store's volume
- Trigger: twelve new Creator Store sounds ranged from RMS 0.004 (night crickets) to 0.305 (rumble) at the same `Volume`, so one mix value per bus made some inaudible and some harsh.
- Hypothesis: store audio is not normalised, and an agent cannot listen.
- Rule: in Edit mode, wire `AudioPlayer` -> `Wire` -> `AudioAnalyzer`, `Play()`, sample `RmsLevel` and `PeakLevel` every frame for about 4 s, then set each cue's base volume so the products land near each other. `AudioPlayer.Volume` accepts values above 1 (5 read back as 5). Keep the measured numbers in a comment next to the volumes.
- Trigger 2 (2026-12-25): "Water Cave Trickle" fitted a cave best by name and length, passed `IsLoaded` and `TimeLength`, and was nearly silent.
- Rule 2: for an ambience loop average `RmsLevel` over most of its length, not 4 s, next to a sound the game already uses. Drop a candidate far below it, and say in the report that nobody listened.
- Evidence: Gameeee 2026-12-17, AudioMix cue volumes set from the measured table (QuestChime 2.5, StoneCreak 0.12, Hit 0.35). Gameeee 2026-12-25, 52 s averages at volume 1: 0.0011 (rejected), 0.0710 and 0.0173 (used at 0.18 and 0.75); a known sound read 0.0654 against 0.063 on record.
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-25

### L-037 · 2026-12-17 · Read the HUD's occupied rectangles before placing a new card
- Trigger: a new pop-up card placed at the left edge, mid-height, covered the minimap and the quest objective; only the playtest screenshot showed it.
- Hypothesis: the layout was picked from free space in one guess, not from the HUD that already exists.
- Rule: before placing a new ScreenGui element, read the `AbsolutePosition`/`AbsoluteSize` of every visible HUD frame in a Client playtest (and the touch controls' area on phone), then place into a gap and recheck with a screenshot.
- Evidence: Gameeee 2026-12-17, the Moments card moved to bottom centre, 124 px up, clear of the vitals bar, minimap and ability buttons (screenshot after the move).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-17

### L-038 · 2026-12-17 · One CollectionService tag anywhere in a model keeps the whole model out of SLIM
- Trigger: the 35 hub houses (814 parts, the largest opaque draw-call cost) could not take `LevelOfDetail = SLIM`, because each had one window part tagged `NightGlow` that a client system recolours at night.
- Hypothesis: SLIM bakes a static stand-in, so a model whose descendants are tagged, changed at runtime, unanchored or scripted is not a safe candidate; a tag is how the code finds the parts it changes.
- Rule: before setting SLIM, list the tags on every descendant. Move the tagged parts into a sibling model (`<Name>_Glow`), keep their tags, then set SLIM on the rest. Prefer a few large spatial groups to thousands of small SLIM models (the docs warn that thousands hurt performance). `Workspace.EnableSLIMAvatars` errors as "not a valid member" in Studio builds without the beta.
- Evidence: Gameeee 2026-12-17: 35 window parts moved, 35 houses SLIM, `CollectionService:GetTagged("NightGlow")` still 645 in a playtest with no errors; 225 untagged cluster models also set.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-17

### L-039 · 2026-12-17 · Worker subagents have no Studio MCP tools; the lead does the Studio part
- Trigger: a Sonnet worker briefed to measure SFX loudness in Studio returned without measurements; its tool list has no `mcp__Roblox_Studio__*` tools.
- Hypothesis: the `worker` agent type lists only file, shell and web tools.
- Rule: brief workers only for file, shell and web work; keep `execute_luau`, playtests and measurements in the main session, or use the `playtester` agent, which has the Studio tools.
- Evidence: Gameeee 2026-12-17, the measurements were redone in the main session (AudioPlayer, Wire and AudioAnalyzer RMS in Edit).
- Scope: env:claude-code
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-17

### L-040 · 2026-12-17 · The luau-check hook misreports requires in another repo; run that repo's own checks
- Trigger: editing `C:\dev\gameee` files from a session started in `C:\dev\roblox`, the PostToolUse luau-check hook reported "Unknown require: unsupported path" on every sibling `require(script.Parent.X)`.
- Hypothesis: the hook analyses with the session repo's `sourcemap.json`, which does not contain the other repo's files.
- Rule: ignore require errors from the hook on files outside the session repo; run that repo's own stylua, selene, `rojo sourcemap` and `luau-lsp analyze` from its folder before calling it clean. (Since the hook checks a file from its own repo's root, this applies only to a repo without its own sourcemap and config.)
- Evidence: Gameeee 2026-12-17: the hook flagged Waystones; gameee's own luau-lsp analyze, selene and 38/38 specs were clean.
- Scope: env:claude-code
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-18

### L-041 · 2026-12-18 · Fingerprint every script in a shared place before a Rojo sync
- Trigger: before syncing gameee main into the Team Create place Gameeee, a length-and-hash fingerprint of all 283 scripts against main's 259 files found 10 main files changed in the place and 8 new modules (world map art, fog of war, pins, settings, 4 new save keys) that exist in no branch and on no disk of this PC.
- Hypothesis: another machine or session synced unpushed work into the same place; Rojo with `$ignoreUnknownInstances` keeps unknown scripts but overwrites known ones, so a sync from main would have reverted those 10 files under that work.
- Rule: before `rojo serve` into a place another person or machine also syncs into, hash each `LuaSourceContainer` under the project roots in `execute_luau` and compare with the branch; any changed file that is in no branch stops the sync until its owner says.
- Evidence: Gameeee 2026-12-18: 250 matched, 10 of main missing, 33 extra (omivie's Fireball scripts, old Market/ContinentTerrain/Passes leftovers, and the unpushed map work); sync held, user asked.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-18

### L-042 · 2026-12-18 · A/B a render change inside one Play call, switching it on and off in turn
- Trigger: three ways a before/after render measurement in Gameeee was wrong on 2026-12-18:
  - Shadow-pass numbers from two separate runs differed by up to 0.8M triangles at the same camera, more than the change being measured. The client day cycle moves the sun.
  - Setting `MeshPart.RenderFidelity` in the Client DM printed `Cannot change SolidModel RenderFidelity during Run-Time` once per part. The "A/B" read noise as a gain.
  - With Studio in the background, every view and quality level returned the same composition.
- Hypothesis: the scene keeps changing on its own (sun, streaming, mesh LODs). Some properties can only be set in Edit. A Studio window that is not in front stops giving fresh frames to SceneAnalysisService.
- Rule:
  - For a property Play can set (CastShadow, Transparency), switch it on and off in turn, 3 rounds, inside one `execute_luau` call. Hold the camera with a `RenderStepped` connection and average the reads.
  - For RenderFidelity, CollisionFidelity and other Edit-only properties, set them in Edit, start Play again, and compare at quality level 4. Opaque numbers there repeated within 1% across sessions; shadow numbers did not.
  - If every read is identical, Studio is not rendering. `WScript.Shell.AppActivate` can return False. Press and release Alt with `keybd_event`, then call `SetForegroundWindow` on Studio's `MainWindowHandle`, and read again.
- Evidence: Gameeee 2026-12-18:
  - Cutting 757 thin or small shadow casters in the hub saved 0.41-0.43M shadow triangles at level 21 in the in-call A/B, and nothing at level 8.
  - RenderFidelity Performance set in Edit cut level-4 triangles by 9-24% but added 26-47 draw calls, so it was reverted.
- Trigger 2 (2026-12-19, captures): a colour A/B of a glowing tree crown, taken in separate `screen_capture` calls a few minutes apart near dusk, looked different for a reason other than the change: the same amber read gold, then salmon, then blue-grey as the game clock ran from 16:20 to 16:35.
- Rule 2: for a look A/B with screen_capture, pin the game's clock with `execute_luau` right before each capture (in Gameeee, set the `CycleStart` attribute from `WorldClock.elapsedFor(hour)`), take the A and B captures back to back from the same camera, and compare only those pairs.
- Trigger 3 (2026-12-21, frame time): the first trail on/off frame-time A/B of the WayGuide motes looked like "no cost", but a count of visible motes taken in the same call was 0 in both halves: the trail was not showing in that state. Redone with the trail on (5 motes visible), the "on" half averaged 22.3 ms and the "off" half 24.8 ms.
- Rule 3: in every A/B call, read back a count that proves the feature is really on in the "on" half (visible parts, active emitters) and off in the "off" half, and return it with the timings. If the "on" count is 0, the A/B is invalid: set up the state that shows the feature first, then measure again.
- Scope: global
- Status: active · helpful 3 · harmful 0 · last_confirmed 2026-12-21

### L-043 · 2026-12-18 · Teleport the player from the Client DM, not the Server DM
- Trigger: in a Gameeee playtest on 2026-12-18, setting `HumanoidRootPart.CFrame` from the Server DM returned the new position. The Client DM then read the character still at spawn, so the zone mood under test never applied. One later client teleport, made while the join flow was still running, was undone the same way.
- Hypothesis: the client owns its character's physics, so the client's replicated position overwrites a server-side CFrame. The join flow (intro, spawn) can also move the character again after an early teleport.
- Rule: in a playtest, move the local character in the Client DM, set `HumanoidRootPart.Anchored = true` to hold it, and read the position back after the wait. Stream the area in first from the Server DM with `player:RequestStreamAroundAsync(pos)`.
- Evidence: Gameeee 2026-12-18: after the server teleport, the client read the character at 60, 48, 60 and the zone stayed DawnMeadow. After a client teleport with anchoring, it read -2880, 130, 330 and the Noctis night values applied (Ambient #4B5082).
- Counter-evidence (2026-12-19, harmful): in Gameeee the client `PivotTo` was undone by the game's own server-side boundary guard (Frontier), which snaps the player back. A Server DM `player.Character:PivotTo(...)` held once the guard's bypass attribute (`FrontierBypass`) was set and `RequestStreamAroundAsync` had run: the server read 1700, 150.6, -1700, and the client's minimap and capture showed that area. So a game guard can undo either side's move. Look for one in the server code first, set its bypass, and always confirm the position in the Client DM.
- Scope: global
- Status: active · helpful 1 · harmful 1 · last_confirmed 2026-12-19

### L-044 · 2026-12-13 · A Studio window can get a new id when its place closes; list again before retrying
- Trigger: on 2026-12-13 a read of Roblox's Studio MCP guide (create.roblox.com/docs/en-us/studio/mcp) found: "A Studio instance can get a new ID when its place closes, so agents call list_roblox_studios again after closing a place." The same page: each Studio instance has only one place open at a time.
- Hypothesis: a call that fails with a "not found" or stale-target error after a place was closed, reopened or switched used the old id, not a broken connection. Not yet seen to be the cause of a real drop.
- Rule: after a place closes or reopens, and after any Studio tool error that names the target, call `list_roblox_studios` again and use the new `id` as `studio_id` before retrying. Retrying with the old id does not count as a retry.
- Evidence: Roblox's Studio MCP guide, read 2026-12-13 (rows for `close_place` and `open_place`, and the Studio instance ID section). Same effect seen live in L-024 (new studio_id after a window closed).
- Scope: global
- Status: active · helpful 0 · harmful 0 · last_confirmed 2026-12-13

### L-045 · 2026-12-13 · Far landmarks vanish in play captures at Studio's saved QualityLevel 1; Edit captures ignore QualityLevel
- Trigger: in a play client the castle (~1,500 studs away) and other far landmarks were missing from every spawn-view capture, so haze was blamed and Atmosphere.Offset tuned for nothing. `settings().Rendering.QualityLevel` was Level01; at Level21 the same view showed them. In Edit, captures at Level01 and Level05 were identical to Level21. 2026-12-14: at Level01 far terrain is not drawn either (the castle's mountain was missing, so the horizon showed sea and sky), and the castle was still missing at Level03. Also 2026-12-14: a gate pack called the stacked pale boxes in far captures "the spire's low-quality impostor" and the reviewer failed the gate on it; they were a different landmark (a 981-stud book tower, hazed pale blue).
- Hypothesis: play clients cull distant parts and terrain by render quality; Edit renders with `EditQualityLevel` (Automatic), not `QualityLevel`. A hazed far silhouette is easy to mistake for the object you expect.
- Rule: before judging distance or skyline in a play capture, read `settings().Rendering.QualityLevel` (or `UserSettings().GameSettings.SavedQualityLevel`); take evidence at Level21, also check Level01 and Level03 for phones, then restore the user's value, and tell reviewers which look they are seeing. Do not use Edit captures to test quality culling. Before naming a far shape in a capture, find it in the DataModel (bounding boxes and tags of the models near the view ray); never go by its look. To keep a far landmark on low quality, see L-052.
- Evidence: gameee session 2026-12-13, captures SpawnView_Q21_Offset025 vs SpawnView_AfterIntro_v3, G1v2_SpawnView_Q1/Q5; 2026-12-14 Play_FrameSilhouette_QL1 (before the hill was added); Gate 2 round 1 FAIL item 3, where a DataModel read found Landmarks.BookTower (56 parts, centre (-681,490,-1503)) and the round-2 playtest read QualityLevel1
- Scope: skill
- Status: active · helpful 3 · harmful 0 · last_confirmed 2026-12-14

### L-046 · 2026-12-13 · Windows PC: `python` is the Store stub, and there is no ffmpeg
- Trigger: `python` opened the Microsoft Store alias instead of running; frame extraction from the reference mp4s could not use ffmpeg.
- Hypothesis: the Python install registers only the `py` launcher; ffmpeg was never installed.
- Rule: run Python as `py` (for example `py -3`) on this PC; do not plan on ffmpeg (ask before installing it).
- Evidence: gameee session 2026-12-13
- Scope: env:windows
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-13

### L-047 · 2026-12-14 · ChangeHistoryService Cancel does not undo terrain writes
- Trigger: a script painted path terrain with WriteVoxels inside a recording, then errored; `FinishRecording(id, Cancel)` ran, but the paint stayed.
- Hypothesis: terrain voxel writes are not part of the change-history recording the tool can cancel.
- Rule: treat every Terrain write (WriteVoxels, Fill*, ReplaceMaterial) as permanent. Test the maths on one small region first, and re-run only the failed part after an error, never the whole script. Take a `CopyRegion` backup before a risky write.
- Evidence: gameee session 2026-12-14, the path paint persisted after a cancelled "pool" script (raycast spot checks)
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-048 · 2026-12-14 · A flat terrain fill reads about 2 studs above its full cells; the surface sits at the top cell's centre plus occupancy times 4
- Trigger: Gameeee hub terraces built with `Terrain:FillBlock` came out 2 studs higher than planned; cells full up to Y 0 read 2.0 by raycast, full up to -16 read -14.2. A deck laid on a slope stayed buried: full cells up to y 40 rendered the ground near 40, and the deck at 36.4 was inside it. Buildings placed at the height the terrain script wrote sank into the ground (a fill to y 20 read 21.8).
- Hypothesis: the smooth-terrain mesher puts a flat surface above the top of the full cells (roughly full top + 2 + 4 x occupancy of the cell above), measured from the top voxel's centre, not the cell boundary.
- Rule: to get a walkable surface at Y = S on a 4-stud grid, fill full cells to S - 2, or end with a top cell at 0.5 occupancy. To put terrain flush under a part at height h, write the cell below full and the cell containing h with occupancy (h - its centre) / 4, Air above. After writing terrain, raycast down at a few build spots and correct by the measured offset instead of trusting the number written. Check the raycast in a later call (L-049).
- Evidence: Gameeee 2026-12-14: terraces fixed with 0.5-occupancy top cells; dock floor full to -16 read -14.2 in a later call. 2026-12-15: occupancy 0.6 in the cell centred at 34 put the surface at 36.4 under the deck; `aev_terrain` fills to h - 2 (`LIFT = 2`) and in Play a character on the hub read root y 23, so the ground sat at the intended 20
- Scope: global
- Status: active · helpful 3 · harmful 0 · last_confirmed 2026-12-15

### L-049 · 2026-12-14 · Raycasts and casts right after a terrain write in the same execute_luau call still see the old voxels
- Trigger: a tool banked terrain round 15 footings with `Terrain:FillBlock`, then re-measured them in the same call. Every "before" and "now" pair was identical; a separate call showed the fill had worked. A Blockcast in the same call as a `FillRegion(Air)` reported terrain in the carved shaft; `ReadVoxels` and a Blockcast in the next call showed it empty.
- Hypothesis: terrain edits reach the physics/query side only after the current script yields to the engine, so queries in the same call read the old voxels.
- Rule: after any `FillBlock`, `FillBall`, `FillRegion` or `WriteVoxels`, measure in a later execute_luau call (or after a `task.wait()`), or check with `ReadVoxels`, before deciding the edit failed. Inside one call, work from the values you sampled before the write (for example the pad height you filled to), never from a re-sample.
- Evidence: Gameeee 2026-12-14 to 2026-12-16: swap_wilds_rest, the same-call report repeated the before numbers and the next call read all 15 footing exposures at 0.97 stud or less; forest well shaft, the hit at (-904, -0.4, 892.2) was gone in the next call
- Scope: skill
- Status: active · helpful 3 · harmful 0 · last_confirmed 2026-12-16

### L-050 · 2026-12-14 · Terrain water: measure ground by raycast first, check for a breach, and read Size from the ReadVoxelChannels result table
- Trigger: water written at a level computed from solid occupancy (`y0 + occ*4`) sat about 2.3 studs below the real ground, and one pool rendered no water. `ReadVoxelChannels(...).SolidMaterial.Size` was nil.
- Hypothesis: the rendered surface of a partly filled voxel is higher than its linear occupancy height (L-048); liquid in the top voxel of an almost full solid voxel (<= 0.16) does not render.
- Rule: measure real ground heights by raycast (Include Terrain, IgnoreWater) before writing water or building on terrain. Before writing LiquidOccupancy at level w, check the ring of columns just outside the pool for any surface lower than w + 0.2 (a breach). If the water does not render, lower the floor voxel under it. Read `Size` from the ReadVoxelChannels result table (`ch.Size`); ReadVoxels' `mats.Size` does exist.
- Rule 2 (2026-12-25): set `ch.Size = nil` before handing a table from `ReadVoxelChannels` back to `WriteVoxelChannels`; with the key in it the write stops with "Unknown channel id 'Size'" (gameee `WorldCaves`, PR #164). A table built by hand, as in L-086, does not have the key.
- Evidence: gameee session 2026-12-14: pond at w -3.0 (138 wet columns, 0 breaches) and east arena pool fixed by deepening the floor voxel, both checked by raycast probes
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-051 · 2026-12-14 · Terrain:FillBlock(part.CFrame, part.Size) comes out about 2 studs bigger than the part
- Trigger: blockout ridges turned into terrain with FillBlock stood 2.0 to 2.8 studs above the part tops and bulged about 2 studs past the faces, so the walkable surface no longer matched the invisible collider kept for flood proofs. A plaza hump cut with FillBlock Air and refilled with a Grass block ending mid-cell twice read higher than before (3.9 instead of 2.0).
- Hypothesis: voxel smoothing rounds the fill up to the 4-stud grid; `FillBlock` keeps the larger occupancy in a partly covered cell, and an Air fill does not lower a half cell either.
- Rule: to match a collider, clear the area with FillBlock(Air) first, then fill with `part.Size - Vector3.new(4, 4, 4)`; check with raycasts (terrain vs part top within about +-1.5) and re-run the reachability flood afterwards. To make a patch match the flat ground beside it, `ReadVoxels` one column of that ground (resolution 4), then `WriteVoxels` the same materials and occupancies over the patch's grid-aligned region, with a `CopyRegion` backup first.
- Evidence: gameee session 2026-12-14: after the refit, WestRidgeN terrain-part -1.4..0.1, WestRidgeS -0.4..1.1; flood from the trail base reached both tops and no cell above 80. Plaza patch: neighbour column Grass 1.0 in cell y -4..0 and Air above; written over x -96..-68, z -84..-72, it read 2.0 at every sample from z -79 to -71
- Scope: skill
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-14

### L-052 · 2026-12-14 · Far-landmark copy for low QualityLevel: a ViewportFrame in a BillboardGui draws nothing, plain Frames do and get hazed
- Trigger: a BillboardGui with a ViewportFrame copy of a far castle showed only the frame border at Level01 (parented to a part), only the background in PlayerGui with Adornee set, and nothing as a SurfaceGui; the same ViewportFrame in a ScreenGui rendered. A terrain silhouette failed too: Client `ReadVoxels` at the castle (beyond the 1024 streaming radius) returned only Air while the server had Rock and Slate.
- Hypothesis: ViewportFrames render only in ScreenGuis; the client holds no terrain beyond its streaming radius.
- Rule: for a landmark that must show at low QualityLevel, make it Persistent and draw a flat copy from plain Frames in a BillboardGui (LightInfluence 0, MaxDistance huge, AlwaysOnTop false) anchored behind the model: one Frame per part at its projected outline, plus a stepped shape for any terrain it stands on. The engine applies Atmosphere haze to the billboard, and the real model hides it wherever it is drawn. Never plan on client terrain or a ViewportFrame for it.
- Evidence: gameee `src/client/Systems/Ambience/Skyline.luau`; captures Play_Skyline3_QL1 (copy visible), Play_Skyline2_QL21 and Play_Skyline2_QL3_WestBook_Eye (no double image); a green test Frame at about 1,900 studs looked teal through the haze
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-053 · 2026-12-14 · screen_capture leaves out Fire and ParticleEmitters
- Trigger: forge fire and spark emitters that were Enabled and visible in the running client were missing from every MCP capture of the same view.
- Hypothesis: the capture renders a frame without particle systems.
- Rule: do not judge particles from a capture. Read their properties (Enabled, Rate, parent visible) with `execute_luau`, and ask the user to look when the look matters.
- Evidence: gameee session 2026-12-13/14, forge and brazier captures
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-054 · 2026-12-14 · A WedgePart (and Terrain:FillWedge) rises toward its own +Z
- Trigger: stair parapets and ramp wedges in the Gameeee greybox needed their orientation checked before they matched the steps.
- Hypothesis: the wedge's tall vertical face is its +Z face and the slope runs down toward -Z, for both the part and `FillWedge`.
- Rule: point the wedge's +Z (rotate the CFrame) at the high end of the stair or ramp; with an unrotated CFrame the top is at the larger Z.
- Evidence: Gameeee session 2026-12-14: grand-stair and east-stair parapets placed with unrotated wedges rising toward +Z matched the steps in screenshots
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-055 · 2026-12-14 · An imported Blender kit's meshes carry a 180 degree Y turn; check facing on an asymmetric piece before placing
- Trigger: the Gameeee kit (five GLB uploads, 229 meshes) placed from the GLB coordinates came out mirrored: Stair_A rises toward -Z in the GLB but toward +Z in the imported MeshPart's own frame.
- Hypothesis: the Roblox importer bakes a 180 degree turn about Y into the mesh data, so the part frame and the source file's frame differ by that turn.
- Rule: map source coordinates to the place with `part.CFrame.Rotation * CFrame.Angles(0, math.pi, 0)`. Prove it on one piece whose front differs from its back (stairs, a door) before placing a whole kit.
- Evidence: Gameeee session 2026-12-14, `tools/world/assemble_kit.luau` (gameee repo): 75 kit models built with the turn, doors and stairs face the right way in captures.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-056 · 2026-12-14 · Uploaded meshes collide as coarse convex pieces; walkable meshes get invisible box colliders
- Trigger: on the Bridge_A kit mesh the default collision sloped from the deck up to the parapets, so a character walking the deck rode up the sides. Thin lamp posts had the same kind of oversized hulls.
- Hypothesis: a MeshPart's collision is a few convex hulls (the default CollisionFidelity), which cannot follow a flat deck between two walls.
- Rule: set `CanCollide = false` on the mesh and add invisible, anchored box parts for what players stand on or bump into (deck, parapets, piers, a lamp pole); or, for a few walkable pieces, rebuild the mesh with precise collision (L-060). Purely decorative pieces (grass, flowers, reeds, far mountains) need no collision and no queries at all.
- Evidence: Gameeee playtest 2026-12-14: a character set down at three points on the bridge settled at Y 2.7 with `FloorMaterial` Cobblestone (the DeckCollider), state Running.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-057 · 2026-12-14 · Test a ProximityPrompt from execute_luau with InputHoldBegin once it is shown; separate execute_luau calls run one after another
- Trigger: a waystone trip test needed the prompt fired and the server watched at once. A server watcher sent in the same message as the client trigger ran first, timed out after 20 s, and only then did the trigger run. Triggering the prompt itself worked from the client.
- Hypothesis: the MCP server runs execute_luau calls in order, even when they are sent in parallel; a client execute_luau may call `ProximityPrompt:InputHoldBegin()` / `InputHoldEnd()` like the player's own input, but only for a prompt that is shown (L-029) and on screen (L-009).
- Rule: to press a prompt in a test, move the character next to it (server `PivotTo`), aim the camera at it, then in a Client call run `prompt:InputHoldBegin(); task.wait(prompt.HoldDuration + 0.2); prompt:InputHoldEnd()`. Never rely on two execute_luau calls overlapping: fire the action first, then read the result in the next call (poll inside it with `task.wait`).
- Evidence: Gameeee session 2026-12-14: InputHoldBegin on the bridgehead waystone opened the travel panel (ok=true); the parallel watcher returned `sawTravel=false` before the trigger call ran
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-058 · 2026-12-14 · Play runs on a copy of the place taken at start; Edit changes made meanwhile are not in it
- Trigger: world fixes made in the Edit DataModel while a Play session ran did not show in that session's Server or Client reads, and edits made in Play were gone after Stop.
- Hypothesis: Studio copies the Edit DataModel into the Play DataModels when Play starts, and throws them away at Stop.
- Rule: stop Play, edit in Edit, start Play again to test; never edit the world inside Play and expect it to stay (except throwaway test state such as attributes, which you reset before Stop anyway).
- Evidence: Gameeee session 2026-12-14 (RuneDoor and invisible-wall fixes re-tested after a Play restart)
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-059 · 2026-12-15 · Hold a Play camera for captures with a render-step binding, not one CFrame write
- Trigger: in Gameeee Play captures, a camera set once by Client execute_luau was back on the character in the next capture; the console said the Assistant reset CameraType from Scriptable to Custom after the call.
- Hypothesis: the tool restores the CameraType it saw when the call began (L-028), so anything set once is undone.
- Rule: bind `RunService:BindToRenderStep("ShotCam", Enum.RenderPriority.Last.Value, fn)` where fn sets `CameraType = Scriptable`, `FieldOfView` and `CFrame` every frame, then call `screen_capture` with no camera arguments; unbind when done. A narrow FieldOfView (about 28) zooms in on a far detail without moving the eye.
- Evidence: Gameeee session 2026-12-15, captures C1_Q1_peaks_try5 and C1_Q1_zoom_left held the bound view at (0, 52, 190) across several calls; Gameeee 2026-12-20, two single Client CFrame writes for sky shots were reset to the player camera before the capture (Sky_1010, Sky_1050 showed grass); `camera_position` worked instead
- Scope: skill
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-20

### L-060 · 2026-12-14 · A script cannot change a MeshPart's CollisionFidelity in Studio; build a new MeshPart and ApplyMesh it
- Trigger: setting `CollisionFidelity` on the uploaded kit MeshParts from execute_luau left them at Default, so walkable pieces (bridges, stairs, altar) kept coarse hulls.
- Hypothesis: CollisionFidelity is fixed when the MeshPart's physics data is built; the property is not script-writable on an existing part.
- Rule: `local mp = AssetService:CreateMeshPartAsync(part.MeshId, { CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition, RenderFidelity = Enum.RenderFidelity.Automatic })`, then `part:ApplyMesh(mp)`; read the property back. Use it only on walkable pieces; everything else keeps Default or Box.
- Evidence: Gameeee session 2026-12-14: before `coll=Default`; after ApplyMesh `PreciseConvexDecomposition/Precise`, size 32 x 8.7 x 32 unchanged
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-061 · 2026-12-15 · Each execute_luau call in Edit is one undo step; ChangeHistoryService:Undo() takes back a bad world edit
- Trigger: an Edit script built a wrong CFrame and moved 10 decor parts about 2000 studs, mirrored to about (-1062, 106). It still reported "clear". Separately (2026-12-16) a script wrapped in `TryBeginRecording` / `FinishRecording` ended with "Argument 1 missing or nil": `TryBeginRecording` returned nil, yet every edit before the error had applied.
- Hypothesis: the MCP wraps each execute_luau call in its own change-history recording ("Assistant NNNN"), so the whole call undoes as one step, and a nested recording is refused.
- Rule: if an Edit write goes wrong, run `game:GetService("ChangeHistoryService"):Undo()` as the next call, before any other write. Read positions back to prove the undo, then redo the fix. Do not wrap `execute_luau` edits in your own recording, and do not trust a script's own "ok" line: after an error, read the state back before re-running so nothing applies twice. Terrain writes are not undone (L-047).
- Evidence: Gameeee session 2026-12-15: after Undo the cyber cubes were back near (1060, -110) and the SE crystals beside their pylons. 2026-12-16: chains, shield, photo spots and rune stones read back at their new positions after the nil-recording error
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-16

### L-062 · 2026-12-15 · Edit-mode captures show Edit's lighting, not what a client sees
- Trigger: Gameee hub visual QA 2026-12-15: a fresh reviewer judged the hub "cool blue, no golden morning" from Edit captures. Edit's Lighting.ClockTime was 16.8; in play the WorldClock starts at 7:30 and a client palette sets brightness, ambient and Atmosphere.
- Hypothesis: `screen_capture` in Edit renders the saved Lighting; runtime clock and palette code runs only in a playtest.
- Rule: when the game sets lighting at runtime, take review captures in play (wait for the intro to end, then a Scriptable camera in the Client DM) or first set Edit's Lighting to the runtime key; tell the reviewer which it is.
- Evidence: Gameee place 92802777016008: Edit ClockTime 16.80 vs client ClockTime 7.63, Atmosphere haze 1.00 vs 1.56; the play capture showed the warm haze and motes.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

### L-063 · 2026-12-15 · A darker Neon colour still renders as a full-bright band
- Trigger: Gameee spawn rune rings in Neon (255,200,50) read as UI selection rings; changing the colour to (230,165,60) looked the same on screen in play.
- Hypothesis: Neon renders its colour as emission that clips under Future lighting and bloom, so moderate colour changes barely show.
- Rule: for an inlay or trim that must read as material rather than a glow, use a non-Neon material (Metal or Foil with a gold colour); keep Neon for things meant to glow or guide.
- Evidence: Gameee commit 97a2f0c; the play capture after the change shows a gold metal inlay.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

### L-064 · 2026-12-15 · execute_luau keeps a ModuleScript's first require result across calls; a clone needs a parent to load
- Trigger: Rojo synced an edit to a world-building ModuleScript (`ServerStorage.WorldTools.aev_layout`), but the next execute_luau that required it built the old layout (plateau radius 118 instead of the new 96). Later (2026-12-17) `require(mod:Clone())` of a running HUD module failed with "Requested module experienced an error while loading" at its first `script.Parent...` require, because the clone had no parent; a rename made before the failure stayed in the game until undone by hand.
- Hypothesis: execute_luau's require cache is separate from the running game's (so `require(mod)` already gives a copy whose state the game cannot see or change), but it persists between execute_luau calls in the same DataModel, so a module is loaded once per Studio session. A clone carries no parent, so relative requires fail.
- Rule: for tool modules you edit and re-run, call `require(module:Clone())` and have that module require its own dependencies through `:Clone()` too. For a module with `script.Parent` requires, `require(mod)` on the original gives the separate copy for hook tests; if it is stale after an edit, parent the clone next to the original before requiring it (not yet tried) and destroy it afterwards. Never conclude an edit "did nothing" before ruling out the cache. Put any rename or other change to the running game after the last call that can fail, or undo it in a `pcall` cleanup.
- Evidence: Gameeee 2026-12-15: with `:Clone()` the rebuild read HUB_FLAT 96 and the plateau shrank as edited. 2026-12-17: `require(mod)` of CombatHud gave a separate copy whose `start()` built a second HUD; `setSlot` before `start`, `setUltCharge(0.9995)` and a cancelled cooldown were measured on it and the running HUD was untouched Again 2026-12-20: `require(Shared.Chapters:Clone())` on the client failed at its first sibling require ("attempt to index nil with 'StoryQuest'"); `require(Shared.Chapters)` gave the separate copy. Again 2026-12-21: after a narrow Rojo sync, `require(MapBuilder.WorldBarriers)(Kit)` ran the old module ("attempt to index nil with 'north'"); a clone parented in ServerStorage, required and then destroyed, ran the synced code (5 cyber seals).
- Scope: global
- Status: active · helpful 4 · harmful 0 · last_confirmed 2026-12-21

### L-065 · 2026-12-15 · CollectionService tags travel with archived instances; GetTagged still returns them from ServerStorage
- Trigger: the old map moved to `ServerStorage.MapArchive` still carried tags (Waystone 9, NightGlow 214, FrontierSeal 22, TrainingDummy 4, IntroCamera 3); server systems that use GetTagged would have registered the old waystones and seals.
- Hypothesis: GetTagged covers the whole DataModel the script can see, not only Workspace.
- Rule: when archiving tagged world content, strip every tag in the archive in the same step (or keep a record of them in an attribute), and count tags under Workspace only when auditing a map.
- Evidence: Gameeee 2026-12-15: one pass over the archive folders removed the tags; GetTagged counts then matched the new greybox only Again 2026-12-20: a seal check counted 49 `FrontierSeal` parts where the map had 5; the other 44 were a test's stash copies in ServerStorage. Filter with `IsDescendantOf(workspace)` when counting the live map.
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-20

### L-066 · 2026-12-15 · generate_material makes 4 variants at StudsPerTile 10 and may add ornament; ask for plain surfaces and tune the tile size
- Trigger: building a 15-material library, 4 of 19 generations came back with busy patterns (a lattice on cloth, swirls on iron, floral relief on gold, an orange dirt), and cobbles at StudsPerTile 10 read as small tiles.
- Hypothesis: the generator favours decorative detail unless the prompt rules it out; it always writes `MaterialService.AssistantMaterials["Material: <name>"]` with `<name>` plus `<name>1..3`, all at StudsPerTile 10.
- Rule: put "plain, no pattern, no ornament" in the prompt for base materials; judge each on a sample board with a 5-stud reference block at 10 and 40 studs; set StudsPerTile on all four variants per material (cobbles 18); delete rejected folders; `Part.Color` tints a variant, so keep maps neutral and tint in code.
- Evidence: Gameeee 2026-12-15: the four plain regenerations passed the board; cobbles read right at 18; a Studio read confirmed every variant the look table names exists with the expected BaseMaterial
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

### L-067 · 2026-12-16 · A model uploaded through Open Cloud and inserted with insert_asset arrives as a package
- Trigger: every GLB uploaded with `open_cloud_invoke` POST `/assets/v1/assets` (assetType Model) and inserted with `insert_asset` came back with `isPackage: true` and a PackageLink inside.
- Hypothesis: the Assets API publishes the model as a package asset, so Studio links the copy to it.
- Rule: right after the insert, destroy every `PackageLink` under the model (execute_luau, Edit DM), then move, split or restyle it. Poll GET `/assets/v1/operations/{id}` until `done` and moderation is Approved before the insert.
- Evidence: Gameeee 2026-12-16: six GLB imports (trees, props, golem, mounts, stag, trees v2) all returned `isPackage: true`; after the links were removed, assembly split 131 meshes into kit models with no unmatched mesh.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-16

### L-068 · 2026-12-16 · user_keyboard_input Escape opens the Roblox menu instead of closing game UI
- Trigger: in Play, a keyPress of Escape to close the game's full-screen map opened the Roblox escape menu, and the map stayed open under it.
- Hypothesis: the core scripts take Escape before game input sees it.
- Rule: close game UI with the game's own key or button (here M, the map's toggle); if the escape menu opened, press Escape again to close it before the next step.
- Evidence: Gameeee 2026-12-15 map test: Escape opened the menu; M closed the map.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

### L-069 · 2026-12-16 · Missing-asset checks: PreloadAsync and GetAssetFetchStatus report Failure for meshes and images that load fine
- Trigger: a missing-asset check ran `ContentProvider:PreloadAsync` on 961 content id strings; 172 ids were then marked Failure and the console printed "Asset type does not match requested type" for each. All 533 meshes still opened with `AssetService:CreateEditableMeshAsync` and every flagged image with `CreateEditableImageAsync`. Likewise a world-map image came back `Failure` from PreloadAsync with a raw "rbxassetid://" string (as did a public Roblox image) while a screenshot showed it drawn on screen.
- Hypothesis: a bare id string carries no asset type, so the preload fetches a mesh as the wrong type and caches that failure; re-preloading fails again in 0.2 s. In the Studio play client PreloadAsync on raw content strings does not reflect what an ImageLabel can load.
- Rule: never judge missing assets by `PreloadAsync` on id strings or by `GetAssetFetchStatus` after it. Open each unique id with `CreateEditableMeshAsync(Content.fromUri(id), {FixedSize = true})` or `CreateEditableImageAsync`, in batches that stop near 80 s and return the next index (this also gives `#GetFaces()` for triangle budgets). For a UI image, open the UI, take a screenshot, and read `ImageLabel.IsLoaded` if you need a number.
- Evidence: Gameeee 2026-12-16: 533 meshes in 5 batches, 0 failed, largest 9,928 triangles; 35 images all opened. PreloadAsync Failure on image 117112162176674 while the WorldMap screenshot showed the heightmap with its kingdom tints
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-16

### L-070 · 2026-12-16 · A prompt parented to a tall part sits at its centre, off screen from standing height
- Trigger: E at the foot of a 31.8-stud portal plane did nothing; its ProximityPrompt (parented to the plane) hung at the plane's centre, 15 studs up, and was off screen with the default camera (L-009). A player would see no prompt at all.
- Hypothesis: a prompt shows at its parent's position, and a part's position is its centre.
- Rule: for any part taller than about 8 studs, parent the prompt to an Attachment about 4 studs above the part's foot (`Position = Vector3.new(0, 4 - size.Y / 2, 0)`), and keep the server's range check against the part. Prove it with the default camera, not a camera set by script.
- Evidence: Gameeee 2026-12-16: attachment at (307.5, 39.7, -38) onScreen=true with the default camera; E opened the portal menu
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-16

### L-071 · 2026-12-16 · `rojo serve` exits when a watched file vanishes; restart it and reconnect from the plugin widget
- Trigger: during a long build, `rojo serve` stopped with "Os NotFound" at `change_processor.rs` line 172 after an agent's temporary file in the served tree was deleted; Studio kept the old scripts and showed the Rojo error panel.
- Hypothesis: Rojo 7.7 treats a file that disappears between the change event and its read as fatal.
- Rule: when synced code stops updating, check that the serve task is alive first. Restart it on the same port, then in the Rojo widget click Okay on the error panel and Connect; confirm `ServerStorage.__Rojo_SessionLock` names you and a changed file's `Source` arrived before trusting a test. Keep scratch files out of the served folders, and stop the serve before a `git checkout` or pull that changes the served tree (a branch switch triggers the same crash).
- Evidence: Gameeee 2026-12-16: after restart and Connect the widget showed localhost:34890, and an edited builder's new `Source` was readable in Studio within 1 s; Gameeee 2026-12-17: `git checkout main` after a merge crashed the serve at `change_processor.rs` line 179, restart + Okay + Connect recovered it
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-17

### L-072 · 2026-12-16 · In Claude Code auto mode, an execute_luau sent in parallel with a Bash call can come back with no verdict
- Trigger: an execute_luau batched in one message with a Bash call returned a "no verdict" refusal from the auto-mode check instead of running.
- Hypothesis: the auto-mode reviewer judges the batch together and gave up on the mixed pair.
- Rule: send a Studio call that changes or reads the place in its own message when the first try returns no verdict; do not rewrite it or route it another way.
- Evidence: Gameeee 2026-12-16: the same execute_luau, re-sent alone, ran
- Scope: env:claude-code-auto-mode
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-16

### L-073 · 2026-12-16 · A test teleport into a landmark's collision drops the character through the terrain
- Trigger: a server-side PivotTo to a point in the Sylvana kingdom sent the character to y -205 and once to -1990 (respawn); it looked like unstreamed terrain. The point was 66 studs from the World Tree's axis, inside its trunk, whose collision is one convex Hull 150 studs in radius; physics pushed the character down through terrain that is only about 20 studs thick. A point 300 studs away held at once.
- Hypothesis: a character placed inside an anchored part's collision is ejected along the shortest way out, which can be down through a thin terrain layer.
- Rule: before calling a fall after a test teleport a world bug, check the target is clear: `workspace:GetPartsInPart` with a small probe part at the target (bounding-box queries like GetPartBoundsInBox are not enough: they use bounding boxes). Pick targets on open ground, and stream first (`RequestStreamAroundAsync`) with the root anchored. Teleport from the Client DM (L-043).
- Evidence: Gameeee 2026-12-16: (2350, 2050) fell, (2200, 2300) and (600, 600) stood on the ground in the same session
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-16

### L-074 · 2026-12-17 · An `instance_path` click hits the first child with that name: give the button a unique name first
- Trigger: `user_mouse_input` with `instance_path` `...Cover.TextButton` left a book on page 1; three sibling buttons (Back, Next, Close) were all named `TextButton`, so the click went to the first (the hidden Back). A coordinate click from `AbsolutePosition` plus the GUI inset also missed. Keyboard input bound through InputActions (T, G, B, Z) worked.
- Hypothesis: the tool resolves the path like `FindFirstChild`, and its viewport coordinates are not the GUI's AbsolutePosition space.
- Rule: in the playtest Client, rename the target button to a unique name with execute_luau (the rename is lost when Play stops), then click it by `instance_path`; read the state change (page label, `Visible`) to prove it.
- Evidence: Gameeee 2026-12-17: after renaming "Next >" to `QaNext`, two `instance_path` clicks moved the MemoryBook from "Page 1 of 3" to "Page 3 of 3"; earlier four click/key attempts on the shared name had left it on page 1
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-17

### L-075 · 2026-12-17 · `Humanoid:MoveTo` from the Server does not walk a player's character; call it in the Client
- Trigger: a walk test (can a character climb the hub dais without jumping) ran `MoveTo` on the server for 12 s and the character never moved.
- Hypothesis: the player's client owns its character's physics and its control script keeps overriding the move target.
- Rule: run walk tests in the Client DataModel and repeat `MoveTo` every ~0.3 s inside the loop; count `Humanoid.StateChanged` to `Jumping` to prove no jump happened.
- Evidence: Gameeee 2026-12-17: server MoveTo stayed at x -45 for 12 s; client MoveTo reached the dais deck (feet 52.00) from three sides in 1.5-2.2 s with 0 jumps
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-17

### L-076 · 2026-12-17 · Studio Play has a frame-time floor: compare a performance A/B with a no-map baseline, and remove content only in a throwaway session
- Trigger: the Gameeee hub view measured 42.4 ms (23.6 FPS) in Play at quality Level21. With the whole map removed on the client it was still 21.6 ms (46 FPS), so Studio could never show 60 FPS there. Moving the map on the client also left the sky black for the rest of that play session.
- Hypothesis: Studio's editor adds a fixed cost to every frame on this PC. Client-side reparenting of streamed content breaks streaming and lighting state until play restarts.
- Rule: for a frame-time A/B in Studio, measure RenderStepped over 4-5 s together with `Stats.RenderCPUFrameTime`, `Stats.RenderGPUFrameTime` and the client's BasePart count. First take a no-map baseline in a throwaway play session, restart play, then report every result against that baseline. Never claim 60 FPS from Studio. Try `workspace.StreamingTargetRadius` early: it was the largest single cost. See also L-034 and L-042 for render-cost measures that do not depend on frame time.
- Evidence: Gameeee 2026-12-17, same two views: radius 2500 gave 40.4/45.2 ms with 40,304/47,664 parts streamed; 1024 gave 22.9/22.8 ms with 12,998/15,341 parts, and the screenshots looked nearly the same.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-17

### L-077 · 2026-12-17 · Under the Device Simulator, size a HUD from a full-screen ScreenGui's AbsoluteSize, not the camera, and pick devices by id
- Trigger: on the iPad the HUD took its small-phone layout and overlapped the touch jump button: when the layout code ran, `workspace.CurrentCamera.ViewportSize` still held the previous device's size. Device names in the simulator were shown in Korean, so matching by name failed.
- Hypothesis: the camera's viewport size updates a frame or more after a device switch, and the ScreenGui is laid out first. Device names follow Studio's language; ids do not.
- Rule: compute screen-size layout branches from a ScreenGui that covers the screen below the top bar (`CoreUISafeInsets`), using `AbsoluteSize`. A `TopbarSafeInsets` gui is only the top bar strip (58 px high), so it cannot measure height. Choose devices with ids from `GetDeviceListAsync` (`iphone_17_pro`, `samsung_galaxy_a06`, `ipad_pro_M5_13in`).
- Evidence: Gameeee 2026-12-17: switching the check to `screen.AbsoluteSize` put the iPad on the large layout with no overlap; the A06 below-topbar gui read 705x280. 2026-12-21: `SetDeviceAsync("iPhone 17 Pro")` failed again (the list holds "iPhone 17 프로"); the A06 Return-button check ran by its id `samsung_galaxy_a06`.
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-21

### L-078 · 2026-12-17 · Movement tests: user_keyboard_input lags about 0.3 s, so test air moves from high up, and steer runs with camera waypoints
- Trigger: a double jump then glide test from the ground missed its timing every time, because each key reached the game about 0.3 s late and the character had landed. A sprint run through a hub drifted off the route, because the movement is camera-relative and the camera kept turning.
- Hypothesis: the tool's input is queued through the Studio window; a short jump is shorter than the delay.
- Rule: test air inputs (double jump, glide, air dash) after teleporting the character about 900 studs up, so there is time for several delayed keys. For a timed run, hold W and set `workspace.CurrentCamera.CFrame` to face each waypoint in turn from `execute_luau`, using short separate calls (see L-057). Send a jump as `keyDown`, a `wait` of about 120 ms, then `keyUp`: a `keyPress` (down and up at once) fired no `JumpRequest` at all. The gap between two tool calls is not bounded (about 4.7 s was seen), while waits inside one keyboard call keep their spacing: when a test needs a set moment, have `execute_luau` connect a one-shot `JumpRequest` or `InputBegan` handler that does the setup (teleport, velocity, Freefall) when the first key arrives.
- Evidence: Gameeee 2026-12-17: from +900 studs, jump, double jump and glide all registered; the steered sprint run reached the first waystone in 21.6 s. Later the same day, two `keyPress` Space steps in the air gave 0 JumpRequests, while two 120 ms holds gave exactly 2. 2026-12-22: a vine let-go, double jump and glide test landed before its first key; with the one-shot handler, every key came at a known offset.
- Scope: global
- Status: active · helpful 3 · harmful 0 · last_confirmed 2026-12-22

### L-079 · 2026-12-18 · A narrow Rojo sync can add a second script next to the one already in the place; check for duplicate names after each sync
- Trigger: a narrow sync project (`$ignoreUnknownInstances` at every level) gained a new `$path` for the client Waystones module. After Connect, the place held two `Waystones` ModuleScripts side by side: the old one (14,344 bytes) and the synced one (14,686).
- Hypothesis: Rojo adopts an existing instance only when it is already in its tree. With `$ignoreUnknownInstances`, a same-named script it did not create stays "unknown", so Rojo adds its own copy beside it. `require` then picks either one.
- Rule: after every narrow or partial sync, list children with the same Name and ClassName under each synced parent in `execute_luau`. Destroy the copy whose fingerprint does not match the branch (see L-041), then check again before playtesting.
- Evidence: Gameeee 2026-12-18: the old copy was destroyed. A rescan found no other duplicates, and all 8 synced fingerprints matched the branch. 2026-12-20: it happened again when the shared and client `Ecosystem` modules were added to a running narrow project: both old copies stayed beside the synced ones. They were destroyed by fingerprint, and a rescan found none.
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-20

### L-080 · 2026-12-19 · Walk the test character with PathfindingService waypoints, not one MoveTo
- Trigger: in a Gameeee lift test, `Humanoid:MoveTo(platformCentre)` stopped at a railing beside the platform, so the ride started without the player. A single straight MoveTo from spawn to a far station also hit walls.
- Hypothesis: `MoveTo` walks a straight line and gives up after 8 s when it is blocked. It does not route around railings or through gaps.
- Rule: when a playtest checks that a player can walk somewhere, compute a path in the Client DM with `PathfindingService:CreatePath({AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4})`. MoveTo each waypoint in turn, with `MoveToFinished` and a timeout, and jump on the `Jump` waypoint action. Paths across thousands of studs fail with "path request is too long". For those, teleport near the target (see L-043), then pathfind the last stretch.
- Evidence: Gameeee 2026-12-19: the path from spawn to the Sky Lift station took 26 waypoints in 5.8 s. After pathfinding onto the platform, the player rode with it at a relative offset of (0.4, 3.7, 1.0). All three lifts passed this way.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-19

### L-081 · 2026-12-19 · A black shape filling part of a capture can be the camera inside a small part; raycast from the camera before blaming a mesh
- Trigger: every capture from one camera position near a waystone showed a black quad over the lower half of a distant tree. Hiding the suspect crown mesh, swapping its material and turning off the client code changed nothing. Four captures and a wrong theory ("the crown mesh renders black") were spent first.
- Hypothesis: `camera_position` was inside a thin rune part of the waystone obelisk. Its back faces cull, but the inner faces facing away from the camera draw as a dark quad.
- Rule: when part of a capture is solid black or one flat colour that no setting changes, raycast in `execute_luau` from the camera position toward the look-at point (and a few nearby directions). A hit at a distance near 0 means the camera is inside geometry: move it a few studs, away from small parts, and capture again before investigating the scene.
- Evidence: Gameeee 2026-12-19: the raycast from (1900, 150, 1940) hit `HRune` parts of the RuneObelisk at t ≈ 0; at (1886, 152, 1926) the quad was gone and the tree drew whole.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-19

### L-082 · 2026-12-19 · `Humanoid:Move` from the Client DM does nothing in a playtest; use `MoveTo`
- Trigger: in a Gameeee shaft test, six scripted walks called `Humanoid:Move(direction)` every frame for 4 s. Every character ended exactly where it started, so the first round looked like six passes.
- Hypothesis: the default PlayerModule ControlModule calls `Humanoid:Move` with the player's (empty) input every frame and overwrites the script's call. `MoveTo` sets a walk target, and the empty input does not overwrite it.
- Rule: walk the test character with `MoveTo`, or with pathfinding waypoints (see L-080), never with `Move`. Always log how far it actually moved: a walk that never moved must count as a failed test, not as "blocked".
- Evidence: Gameeee 2026-12-19: with `Move`, the end distances equalled the start distances (16.0, 17.7, 15.0, 25.0). With `MoveTo`, the same six runs walked up to the rails and stopped at 11.5-11.9 from the centre.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-19

### L-083 · 2026-12-19 · Blockcast and Shapecast stop at 1,024 studs; chunk longer casts
- Trigger: a hole scan called `workspace:Blockcast(cf, size, Vector3.new(0, -2000, 0), params)` and errored. The scan then had to be rerun.
- Hypothesis: the shape casts (`Blockcast`, `Spherecast`, `Shapecast`) refuse a direction longer than 1,024 studs.
- Rule: keep a shape-cast direction at most 1,000 studs long. For a deeper drop, cast again from the end of the last cast, or use `Raycast`, which still worked with the 1,500-stud downward rays in the same session.
- Evidence: Gameeee 2026-12-19: the cast at 2,000 errored. The same cast at 1,000 and at 300 ran.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-19

### L-084 · 2026-12-20 · A glowing sky object drawn as a BillboardGui goes dark at night; raise its Brightness
- Trigger: a Blood Moon drawn as a BillboardGui disc (`LightInfluence` 0) read as a dim maroon smudge in the night sky, though its colours were bright red.
- Hypothesis: the night colour grade and exposure darken world GUIs too, even with `LightInfluence` 0. `BillboardGui.Brightness` multiplies the GUI past that.
- Rule: give a BillboardGui that must glow at night `Brightness` above 1 (4 worked), and check it in a Play capture at night (an Edit capture shows Edit's lighting, L-062), not in a daytime one.
- Evidence: Gameeee 2026-12-20: at `Brightness` 1 the moon was a smudge; at 4 it read as a red moon in the Noctis night capture. Same day, by day: a far landmark copy (gold Frames, 1,000+ studs out) under a denser Atmosphere (Density 0.26 to 0.28, Haze 2 to 2.25) read plain grey at `Brightness` 1.5 and grey-tan at 3; at 4 it kept a warm crown at noon and in the golden hour. Under the old thin haze 5 was a bright yellow blob, so the right value depends on the haze: tune it last, under the final Atmosphere, in a Play capture.
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-20

### L-085 · 2026-12-20 · `rojo serve` does not reload its project file; restart it after adding a path
- Trigger: a narrow project file got a new `$path` entry (a world tool in ServerStorage) while `rojo serve` ran on it. Edits to files already in the project kept syncing, but the new script stayed at main's version in Studio, by fingerprint.
- Hypothesis: serve reads the project file once at start and watches only the paths it found then.
- Rule: after any change to the served `*.project.json` (a new or removed path, a new `$ignoreUnknownInstances`), stop the serve task, start it again on the same port and reconnect from the Rojo widget (L-071); then fingerprint one script from the new path before trusting a test.
- Evidence: Gameeee 2026-12-20: before the restart the place copy of `landmark_dress` matched main; after the restart and Connect it matched the branch (length 30174, same hash as the file).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-20

### L-086 · 2026-12-22 · Legacy ReadVoxels/WriteVoxels drops the water from cells that hold solid and water
- Trigger: a material-only repaint (Ground to Grass) read 136-stud chunks with `ReadVoxels` and wrote them back with `WriteVoxels`. A review flagged the pair; a test then showed the loss.
- Hypothesis: the legacy pair carries one material and one occupancy per cell, so a cell's `LiquidOccupancy` is not read and is written back as 0, even in cells whose material was not changed.
- Rule: to change terrain materials, use `ReadVoxelChannels(region, 4, {"SolidMaterial"})` and `WriteVoxelChannels(region, 4, {SolidMaterial = mats})`: writing only that channel leaves occupancy and water as they are. Use the legacy pair (and L-051's patch copy) only where the region holds no water. Count cells with both `SolidOccupancy` and `LiquidOccupancy` above 0 before any wide write.
- Evidence: Gameeee 2026-12-22, in a playtest server: one cell at solid 0.5 and water 0.5; `ReadVoxels` gave Ground 0.5; after `WriteVoxels` both the changed and the unchanged cell read water 0.00. The repaint was then moved to the channel API (gameee PR #74).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-22

### L-088 · 2026-12-21 · Mapping a system folder for a narrow sync rewrites its unchanged siblings too; fingerprint every file in it first
- Trigger: a narrow project file for a Gameeee sync mapped `src/client/Systems/Ambience/init.luau` by `$path` with its changed sibling as a child node; `rojo build` failed ("could not be turned into a Roblox Instance"). The Rojo widget was also closed (`Enabled` false, absent from `list_plugin_guis`).
- Hypothesis: Rojo treats `init.*` only as the body of its folder, never as a file of its own.
- Rule: the folder form (PR #216: a `$path` straight at `init.luau` fails) also rewrites the folder's other files, so first fingerprint every file in that folder in the place, not only the changed ones. Test the project with `rojo build -o <scratch>.rbxlx` before serving. A closed widget opens from execute_luau (Edit): `PluginGuiService["Rojo <version>"].Enabled = true`, then click Connect (L-017).
- Evidence: Gameeee 2026-12-21, place version 551: Ambience (init, Moods, Palettes, Skyline) and Seascape (init, Wake) fingerprinted against main, synced, and read back with the branch's lengths and hashes; systems count unchanged (47)
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-21

### L-089 · 2026-12-21 · Terrain water hides a part that is wholly under its surface; a "swimming under water" shape has to break the surface
- Trigger: dark fish and whale shapes 0.8 to 16 studs under a terrain sea never showed in Play captures, at any transparency. A depth ladder of test parts showed only the ones that broke the surface, even 0.3 studs down was hidden. A 0.3-thick disc lying across the surface showed, but wave crests (Terrain.WaterWaveSize 0.15) cut a 37-stud disc into blobs; 0.6 thick read as one shape.
- Hypothesis: terrain water draws over submerged parts rather than blending them.
- Rule: for shapes "under" terrain water, use thin discs centred on the water level, thicker than twice WaterWaveSize, with transparency 0.5 to 0.6 and a dark colour; never place them below the surface. Pin the capture camera with `BindToRenderStep(name, Enum.RenderPriority.Last.Value, fn)`, since the game camera resets a Scriptable camera each frame.
- Evidence: Gameeee 2026-12-21, place versions 560 to 572; SeaLife captures before and after.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-21

### L-090 · 2026-12-21 · A thin dark line across a far sea horizon can be the far terrain drawing a shallow floor; deepen it, don't move the parts
- Trigger: a 1 to 3 px dark line ran across the horizon where a terrain sea met client ocean tiles 2,400 studs away. Tile height (flush, above, below), thickness and colour, and 128 studs more water past the seam, all left it; poles at known z put it on the edge reef, 4 studs under the surface. Only at distance (none in a close-up), and only once the far terrain had loaded (it streams in over about 20 s).
- Hypothesis: the far terrain is drawn coarse, and a floor a few studs under the water reads there as a darker band.
- Rule: keep a terrain sea floor at least about 24 studs under the surface wherever it can be seen from far away; measure a horizon line by pixel contrast (darkest row against the median in a column), and wait for far terrain to load (20 s or more) before capturing. Place marker poles at known coordinates to locate a line before changing anything.
- Evidence: Gameeee 2026-12-21: contrast 125/133/79 with the reef 4 under, 36/42/30 at 16 under, 23/26/13 at 24 under.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-21

### L-091 · 2026-12-21 · The Rojo widget's Host box is easy to fill by mistake; check Host and Port before Connect
- Trigger: a port number typed into the Host TextBox made Connect fail after a serve restart.
- Rule: after a serve restart, click Okay on the error page, read the `Host` and `Port` TextBoxes under `PluginGuiService["Rojo <version>"]` from execute_luau, set Host to "" and Port to the serve port, then click Connect (L-071) and read one synced script back.
- Evidence: Gameeee 2026-12-21, two serve restarts on port 34900.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-21

### L-092 · 2026-12-21 · On a phone, Roblox's own tool hotbar takes taps meant for game buttons under it; find it with `CoreGui:GetGuiObjectsAtPosition`
- Trigger: in the Device Simulator (iPhone 17 Pro, Play), a tap at the centre of a touch-row button reached UserInputService with gameProcessed true, but the button got no InputBegan. The same button moved higher worked, and a button at the right end of the same row worked. The player held three Tools, so `CoreGui.RobloxGui.Backpack.Hotbar` (3 slots, about 200 px, bottom centre) lay over the left half of the row. `PlayerGui:GetGuiObjectsAtPosition` listed only the game's button on top, because it does not see CoreGui.
- Hypothesis: CoreGui takes input before PlayerGui, and the built-in Backpack hotbar slots are active.
- Rule: when a phone tap misses a button, log `InputBegan` (position and gameProcessed) and the button's own `InputBegan`. Then list `game:GetService("CoreGui"):GetGuiObjectsAtPosition(x, y)` (from the Client DM) at a failing point and a working point, and compare. Keep touch buttons out of the bottom-centre hotbar band whenever the Backpack core GUI is on and players carry Tools. Keyboard input during a phone test switches `PreferredInput` to KeyboardAndMouse and hides touch-only buttons, so drive phone tests by taps only. On this device the tap offset was a constant (-62, -20) (L-010): send target + (62, 20), and confirm the landing point in an InputBegan log. `instance_path` targeting missed too.
- Evidence: Gameeee 2026-12-21, place version 573: Map (x 617) got the tap; Dash (x 361) and Surf (x 297, 315) did not; Surf moved to (364-420, 144-200) started a ride.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-21

### L-093 · 2026-12-21 · Rewriting terrain with WriteVoxels leaves old ground inside cells it turns to water; write the voxel channels instead
- Trigger: a WorldTerrain rebuild over existing coast (Gameeee, #53) turned old reef cells into water through `WriteVoxels`. A strip of sand 36 studs wide stayed floating on the water along the whole west edge: `ReadVoxels` showed Sand 0.89 at y -12 over a water column from -36 to -16, although the new floor was at -37. Cells written as Air were cleared as expected.
- Hypothesis: with Shorelines terrain a cell holds solid and liquid apart; a Water write sets the liquid and keeps the old solid.
- Rule: a terrain rebuild that can put water where ground was writes `WriteVoxelChannels` with `SolidMaterial`, `SolidOccupancy` and `LiquidOccupancy` (water cells: Air, 0, the water fill). After a rebuild, raycast with `IgnoreWater = true` along the shore and compare with the height function, looking for a straight band at the water line. A build from cleared terrain never shows this.
- Evidence: Gameeee v585; the band was gone after the channel write (ground -30 at (-3980, 0)).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-21

### L-094 · 2026-12-21 · A title screen that tweens the camera overrides screen_capture's camera and a BindToRenderStep camera; go through the normal flow first
- Trigger: in Gameeee Play, the title screen sways the camera with a looping `TweenService` tween on `Camera.CFrame` (Intro/init.luau). `screen_capture` with `camera_position`, and a `BindToRenderStep` at `RenderPriority.Last + 10` that set `CFrame`, both still captured the title view. After pressing the title's Begin button (`user_mouse_input` at its `AbsolutePosition` + half its size, with no top inset added on desktop) and waiting for `CameraType` Custom, the same binding worked. The Assistant resets `CameraType` to Custom after each execute_luau that changed it, so the binding sets `Scriptable` every frame.
- Rule: for capture shots in Play, first get past any title or intro to the normal camera, then hide the ScreenGuis and pin the camera with a RenderStep binding. Check the camera height against the ground at that point before capturing: a camera below the ground makes a picture that looks like a terrain bug.
- Evidence: captures 2026-12-21, Gameeee v585.
- Scope: repo:gameee
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-21

### L-095 · 2026-12-21 · After a terrain height change, derive the chunks to rebuild from an old-vs-new height diff, and check steep faces for gaps under the surface
- Trigger: Gameeee #53 rebuilt the edge terrain from a hand-picked chunk list, and every check sampled surface heights (raycasts vs the height function). Fable Gate 2 then found two misses by running the height module under lune:
  - One chunk row whose ground had dropped 41 studs was never rebuilt, leaving a straight scarp along the chunk edge.
  - On cliffs, 42% of north-shore columns had open slits: each column kept a fixed 20 studs of rock, so where neighbouring 4-stud columns differ by more, the slabs did not meet.
- Hypothesis: surface probes and a hand-made list check only what the author expected to change. Gaps under a cliff surface leave its top intact, so a surface probe never sees them.
- Rule: when a height function changes, run the old and new versions side by side offline (lune, with `git show <base>:<file>` as the old one) and rebuild every chunk where they differ. For a shell-fill terrain writer, make each column's fill reach below its neighbour (depth at least slope × cell size + margin), and count open layers between neighbouring columns before and after.
- Evidence: Gameeee #53 gate run (computed 858/2048 open columns on the north shore before the slope-aware depth, 0 after).
- Scope: repo:gameee
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-21

### L-096 · 2026-12-22 · When MCP `start_stop_play` is stuck on "Start play hasn't finished yet", start Play with StudioTestService
- Trigger: in Gameeee, `start_stop_play` failed for both start and stop with "Start play hasn't finished yet", while `get_studio_state` said Edit and Studio's log showed no Play attempt. The same block followed a start that hung on a small "Initializing plugins..." window.
- Hypothesis: the MCP tool keeps an old unfinished start in its own state; Studio itself is not blocked.
- Rule: if a start has not finished in about 60 s, stop calling `start_stop_play` and look for an open Assistant Settings or other dialog. Check `get_studio_state` says Edit, then from the Edit DM run `task.spawn(function() game:GetService("StudioTestService"):ExecutePlayModeAsync({}) end)` (it yields until the test ends, so never call it inline). Stop from the Server DM with `task.delay(0.5, function() game:GetService("StudioTestService"):EndTest("done") end)`, then check for Edit again before `save_place`. `ExecuteMultiplayerTestAsync(2, {})` gives a server and two clients, and `EndTest` ends it too, but use it in a small or local place only: in the large shared place the windows may never become reachable. Poll `list_roblox_studios` for at most 3 minutes, then close only the test's own processes (match `-editpid` in `ps`) and use a local copy.
- Evidence: Gameeee 2026-12-22, two Play runs started and ended this way, then saved as v643; a two-client run in a local test place (gameee PR #76). The same day in Gameeee (about 1.5 GB of server memory), three multiplayer test windows stayed `responsive: false` for 7 minutes and had to be closed by pid.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-22

### L-097 · 2026-12-23 · In Edit, `screen_capture` draws terrain at the detail of `Camera.Focus`, not of the capture camera: set the focus on the subject first
- Trigger: in Gameeee, Edit captures showed a gold rune circle 0.1 studs over the terrain raycast hit as hidden, even from straight above, and showed a waystone base buried under a terrain slab with the camera beneath it. The Edit camera's Focus was about 4,700 studs away. With `workspace.CurrentCamera.Focus` set on the subject, the same circle at +0.1 and the same waystone rendered right, from the same camera.
- Hypothesis: smooth-terrain level of detail in Edit follows Camera.Focus. `screen_capture`'s `camera_position` moves the view but not the focus, so terrain far from the focus is drawn as a coarse mesh that can sit several studs off the surface a raycast hits.
- Rule: before an Edit `screen_capture` of anything near the ground, run `workspace.CurrentCamera.Focus = CFrame.new(<subject>)` in `execute_luau` and wait about 3 s. A capture that shows a gap or a burial while the focus is elsewhere proves nothing about the build; never raise or re-seat parts to fix it.
- Evidence: Gameeee 2026-12-23, gameee #85: the WyvernRoost updraft circle at +0.1 and the SunkenNave waystone, captured with the focus 4,700 studs away and then on the subject.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-23

### L-098 · 2026-12-23 · A MaterialService base-material override restyles Parts as well as Terrain
- Trigger: in Gameeee, every Part with Material Rock and no MaterialVariant (kit boulders, a tall crag) rendered near-black. The same shape in Sandstone rendered right.
- Hypothesis: the place sets MaterialService base overrides (Rock to a variant named Terrain_Rock, and Sandstone, Limestone, Slate and Basalt the same way) for its terrain look, and an override applies to every Part of that material with an empty MaterialVariant, not only to Terrain.
- Rule: before using a base material on Parts, read `MaterialService:GetBaseMaterialOverride(material)`. If it is set, pick another material, set the Part's own MaterialVariant, or tint the colour, and check with a capture. Do not change a shared place's overrides without telling its owners.
- Evidence: Gameeee 2026-12-23, gameee #85: the roost crag rebuilt in Sandstone, and kit rock tinted (196, 188, 176), both compared in captures from one camera.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-23

### L-099 · 2026-12-20 · Release the Studio lock from the session's own folder, and switch a served checkout to swap the synced code
- Trigger: (1) `bash ~/.claude/hooks/studio-lock.sh release` run after `cd C:/dev/gameee` printed "This folder holds no Studio lock", while `status` still listed the lock under the session's start folder C:/dev/roblox. A peer session's execute_luau was refused for about 90 s until the release ran from C:/dev/roblox. Two sessions with the same name (`lead`) made `status` impossible to read. (2) To take a branch's synced scripts back out of a place, `git switch main` in the checkout the Rojo server was watching pushed main's versions of every served file within seconds; all 7 changed files then fingerprint-matched main.
- Hypothesis: the hook files a lock by the folder the session started in, not by the shell's current directory. Rojo watches file contents, so a branch switch is just an edit to each file.
- Rule: run the release with no `cd` before it (or `cd` to the session's start folder), then run `status` and confirm "All Studio locks are free" before telling a peer the place is free. Give parallel sessions different names. To revert a narrow sync, switch the served checkout to main while the server still runs, fingerprint the files in Studio, and only then stop it. Do not stop the server first, because then the place keeps the branch code.
- Evidence: Gameeee 2026-12-20: the first release (from C:/dev/gameee) left the lock held; the second (from C:/dev/roblox) printed "Released Studio 9e8dfcd7… held by 'lead'". After `git switch main`, Frontier, WorldLayout, LightingPresetConfig, Frontier server, Ambience.Palettes, WorldWaystones and WorldBarriers all matched d521ca1 by length and hash.
- Scope: env:windows
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-20

### L-100 · 2026-12-20 · A Rojo `$path` cannot point at an `init.luau`; map its folder instead
- Trigger: a narrow project file listed single systems as `"$path": "src/client/Systems/Objective/init.luau"` so only that system would sync. `rojo build` of the project failed, and the serve could not have started.
- Hypothesis: Rojo treats `init.luau` as the folder's own script, so a path straight at it is not a valid source.
- Rule: to sync one system, map its folder, `"Objective": {"$path": "src/client/Systems/Objective", "$ignoreUnknownInstances": true}`, which brings its private helpers too. Run `rojo build -o <scratch>.rbxlx <project>` before `rojo serve` on any new narrow project; it fails fast on a bad path.
- Evidence: Gameeee 2026-12-20: the `init.luau` paths failed `rojo build`; the folder form built, served, and the synced `Objective` and `Ambience` sources matched the branch by fingerprint with no duplicates (L-079).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-20

### L-101 · 2026-12-21 · A Rokit `rojo` runs only inside a folder with `rokit.toml`; copy it before serving a scratch tree
- Trigger: to put a dev place back to main after a narrow branch test, main's files were laid out in a scratchpad folder (`git archive origin/main <paths> | tar -x`) with the narrow project file, and `rojo serve` there exited at once: "Failed to find tool 'rojo' in any project manifest file".
- Hypothesis: the Rokit shim looks up `rokit.toml` from the current folder upward to pick the pinned version; a scratch folder outside the repo has none.
- Rule: when serving a tree outside the repo (a restore copy, an old commit), copy the repo's `rokit.toml` into its root first, then start the serve and reconnect (L-071), and fingerprint the synced scripts against the tree (L-079).
- Evidence: Gameeee 2026-12-21: the first serve failed with that line; after copying `rokit.toml` the serve started on 34890, the plugin connected, and all 11 synced scripts matched origin/main by fingerprint.
- Scope: env:windows-pc
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-21

### L-102 · 2026-12-21 · A key press in the Device Simulator switches PreferredInput back to KeyboardAndMouse; open touch screens with a tap
- Trigger: a phone layout check opened the journal with `user_keyboard_input` T while simulating a Galaxy A16. The screen came up in its desktop layout, and the Client DM read `PreferredInput` KeyboardAndMouse right after it had read Touch.
- Hypothesis: the simulator keeps the device's viewport, but the last real input device decides PreferredInput, and a sent key counts as a keyboard.
- Rule: under the simulator, drive every step with taps (`user_mouse_input`, with the per-device offset of L-013) and re-read `PreferredInput` right before the capture. Code that picks a phone layout should also switch on screen height alone (a short desktop window gets the same overflow).
- Evidence: Gameeee 2026-12-21: after T, the ribbons were 46x100 and rotated 90 (desktop) and Collections/Stats fell off a 338 px screen; after a tap on the Book button (sent at x+47, which landed on the button) `PreferredInput` stayed Touch and the tabs were a top row (capture Journal_Phone_3)
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-21

### L-103 · 2026-12-23 · A menu that writes the camera every frame blocks Play captures; point CurrentCamera at a new Camera
- Trigger: in Gameeee, a fresh Play opens the tome main menu, whose RenderStepped connection sets the captured camera's CFrame every frame, so `screen_capture` and a `BindToRenderStep` at Last+50 both still showed the menu's study room.
- Trigger 2 (2026-12-24): in a two-client Server & Clients test, the other player's vine rope read 0° while the swinger hung at 35°, and an empty vine did not sway. The second client was still in the tome menu, its camera about 10,000 studs away, and the rope code only turns ropes within `DRAW_RANGE` 300 studs of the camera.
- Hypothesis: the menu holds the Camera object it read at start and writes it after the bound render steps; it never reads `workspace.CurrentCamera` again.
- Rule: in the Client DM, make a `Camera` (Scriptable), parent it to workspace, set `workspace.CurrentCamera` to it, and pin its CFrame from `BindToRenderStep`. Disable the menu's ScreenGuis, then capture with no camera arguments. Code that reads `workspace.CurrentCamera` each frame (Gameeee's Ambience) follows the new camera; the menu keeps writing to the old one. Unbind and stop Play afterwards. Before calling a client-side visual broken (anything gated by distance from the camera: ropes, sway, plates, LOD), read `workspace.CurrentCamera.CFrame.Position` in that client; a fresh client, and every client of a multi-client test, starts in the menu, so pin its camera near the subject first.
- Evidence: Gameeee 2026-12-23, gameee PR #42 skyline check after the merge (place v734): the band pose and the east horizon captured from the spawn pad in Play. Gameeee 2026-12-24 (v757, gameee issue #114): with the second client's camera pinned 55 studs from the vine, the rope read 35.0°, matching the swinger, and the empty vine swayed about ±1.6°.
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-24

### L-104 · 2026-12-23 · An underground area turns blue under an `Atmosphere`; take it out and use classic fog there
- Trigger: a red cavern under the map rendered with a blue haze by day, whatever `Atmosphere.Color` was set to.
- Hypothesis: the Atmosphere scatters the daytime sky even below ground, and while one is in Lighting, `FogStart`, `FogEnd` and `FogColor` do nothing.
- Rule: on the client, parent the Atmosphere to nil while the player is underground, drive `FogColor`/`FogStart`/`FogEnd`, and parent it back on the way out. Read the surface values back after leaving.
- Evidence: Gameeee 2026-12-23, gameee #98: captures before and after, and Lighting values read after the exit.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-23

### L-105 · 2026-12-23 · A Ball part used as a danger mark is invisible from inside it
- Trigger: a boss bite was marked by a transparent sphere; bystanders saw it, the player it was aimed at saw nothing.
- Hypothesis: the faces of a part are drawn from outside only, and the target always stands inside.
- Rule: give a sphere mark a flat disc through its centre (or a ground ring), and capture the mark from inside as well as outside.
- Evidence: Gameeee 2026-12-23, gameee #97: captures from both sides.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-23

### L-106 · 2026-12-23 · Walk a playtest character with real key input; `Humanoid:Move` from `execute_luau` does nothing
- Trigger: `Humanoid:Move` called on the Client left the character standing.
- Hypothesis: the default control script calls Move every frame and overwrites it.
- Rule: send `user_keyboard_input` with keyDown W, a wait, keyUp W (700 ms is about 12 studs at walk speed), and read the position back. A ProximityPrompt also needs its part on screen and in range before `InputHoldBegin` works.
- Evidence: Gameeee 2026-12-23: walked stairs, a bridge and a door this way.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-23

### L-107 · 2026-12-23 · A two-client test can start with one client hung; add a player instead of restarting
- Trigger: `StudioTestService:ExecuteMultiplayerTestAsync(2, {})` started, but the second client never finished joining, so the server saw one player.
- Hypothesis: on a 16 GB Mac with several Studio windows open, one of the client processes stalls while it loads.
- Rule: start the test from the Edit DM inside `task.spawn` + `pcall` (the call yields until the test ends). If a client hangs, run `StudioTestService:AddPlayers(1)` in the Server DM. End with `StudioTestService:EndTest("done")` from the Server DM inside a `task.delay`, or the call that ends the test never returns.
- Rule 3 (2026-12-26, same PC): two clients of a small copy of the place (not the full map) fit beside two other Studio windows and ran eight checks in one go. Windows listed as `responsive: false` still answered calls by their id, so try a call before closing one. `EndTest` ends the server and both clients by itself; only the Edit window is left to close.
- Rule 2 (2026-12-24, Windows PC, 16 GB): the test adds three Studio processes of about 2 GB each and took over a minute to answer. Free commit fell to 0.5 GB and the other open Studio did not answer MCP for about a minute. Look at the free commit first, run it only while no other session is in Play, and leave the two-player check out (and say so) when there is less than about 6 GB.
- Evidence: Gameeee 2026-12-23, gameee PR #115: the added player joined, and the owner-only sack and the other player's lantern were checked with it.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-23

### L-108 · 2026-12-23 · `GuiObject.InputBegan` also fires when a finger slides onto the object
- Trigger: a touch drag from a Bag cell across other cells ran the `InputBegan` handlers of the cells it crossed.
- Hypothesis: for a touch that enters from outside, Roblox raises `InputBegan` with `UserInputState` `Change`, not `Begin`.
- Rule: in a press or drag handler, return unless `input.UserInputState == Enum.UserInputState.Begin`. Test with a slide across the control, not only a tap.
- Evidence: Gameeee 2026-12-23, `Bag/InventoryDrag` (gameee PR #115), Galaxy A06 in the Device Simulator.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-23

### L-109 · 2026-12-23 · Find out which Studio process holds which place from the log file it has open
- Trigger: several sessions had Studio windows open. `ps` shows only the file a window was started with, and `list_roblox_studios` gives no process id, so a window I had started looked free while another session had opened its own place in it.
- Hypothesis: the command line is fixed at launch, while the window's log goes on naming each place it opens.
- Rule: on macOS, `lsof -p <pid>` lists the open `~/Library/Logs/Roblox/*Studio*.log`; the last `.rbxl` name or place id in that log is the place open now. Check it before you open, close or reuse a window, even one you started yourself.
- Evidence: 2026-12-23: process 32642, started empty, had `gear2.rbxl` as the last place in its log, and `list_roblox_studios` showed that file open.
- Scope: env:mac
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-23

### L-110 · 2026-12-23 · Before you blame a light for an over-bright floor, list the Neon parts near the player
- Trigger: a flat yellow floor at night was reported as the lantern being too strong. It was the 22-stud Neon ring of the map beacon, dropped at the player's feet by an earlier key test.
- Hypothesis: a large flat Neon part looks like light on the ground in a capture, and the test itself had made it.
- Rule: run `workspace:GetPartBoundsInRadius` around the character and print Name, Material and Size, then remove what the test left behind and capture again before changing a light.
- Evidence: Gameeee 2026-12-23 (place v736): with the beacon gone, the same lantern lit the ground warm orange with its texture visible; no code change was needed.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-23

### L-111 · 2026-12-22 · Before a task that uploads, check that every approved upload folder still exists on disk
- Trigger: a mesh upload failed although `get_permissions` showed `asset:write` granted and one approved folder. The project had moved, so that folder was gone.
- Hypothesis: the grant belongs to the original folder, not to its path; making a folder at the old path again did not bring it back.
- Rule: before planning an upload, call `get_permissions` and check each upload folder with `ls`. If one is missing, ask the user at the start to share the current folder (Assistant Settings → MCP Permissions → Local file access). Do not copy files around to get past it.
- Evidence: 2026-12-22, a Gameeee mesh swap stopped at the upload step, after the rest of the work was done.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-22

### L-112 · 2026-12-22 · "Game Stopped" but the state stays Play: look for a Team Test client window
- Trigger: `start_stop_play(false)` answered "Game Stopped" twice while `get_studio_state` said Play for minutes, the Server DataModel was unreachable and Rojo could not connect.
- Hypothesis: the window had joined a Team Test, which the MCP stop does not end.
- Rule: look for a "Join Team Test Server" dialog, and end the session with the leave button in Studio's toolbar if it is your own. Confirm Edit with `get_studio_state`, and check the play-mode menu before the next start.
- Evidence: 2026-12-22 in Gameeee: the leave button ended it at once, and the menu then read "New Team Test".
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-22

### L-113 · 2026-12-22 · Before a playtest in a shared place, fingerprint the scripts your feature depends on, not only the ones you write
- Trigger: a vine test reported "no glide", "mixed arm pose" and "a fall kills". All three came from other people's unmerged Movement, animation and fall damage scripts in the shared place.
- Hypothesis: the sync rule covers the files you overwrite, so foreign versions of the systems around them go unseen.
- Rule: hash the systems the feature uses at run time against `origin/main` too, and name each foreign version in the test evidence. In Luau, write the FNV-1a step as `(bit32.lshift(h, 24) + h * 403) % 2^32`: `h * 16777619` passes 2^53 and loses digits, so every hash is wrong while the lengths match.
- Evidence: Gameeee 2026-12-22: found only by hashing Movement after the glide failed.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-22

### L-114 · 2026-12-22 · A place script that holds several open branches: rebuild it with `git merge-file`, prove it by hash, then merge your change on top
- Trigger: a data module in the shared place held two open PRs at once, and another script held code that was in no commit. Writing the whole file from one branch would have deleted the others' work.
- Hypothesis: "never overwrite" does not say how to add a change to such a file.
- Rule: hash the place copy line by line against the candidate branches to see where each line comes from. Rebuild it with `git merge-file` over the merge base until the hash is equal, then run `git merge-file <place copy> <main> <mine>` and sync that text. If any line is in no branch, leave the file alone and put your code in your own system's folder. In zsh write `"${B}:src/x"`; `"$B:src/x"` is read as a history modifier.
- Evidence: Gameeee 2026-12-22: the rebuilt module matched the place copy byte for byte, and the merged text kept both PRs' zones.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-22

### L-115 · 2026-12-23 · A promise to touch only your own folder also covers every pass you run: check its reach first
- Trigger: a finishing pass run for a few new props also restyled 141 parts that another live session had built, after the peers were told only one folder would change.
- Hypothesis: the pass covers every area the user owns, and it is safe to repeat, so its reach was not looked at.
- Rule: before running a shared builder or finishing pass, read which areas it walks. If it reaches past your folder, limit it to your area, or tell the other sessions and wait for their answer.
- Evidence: Gameeee 2026-12-23, `tools/world/visual_pass.luau`; nothing was lost.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-23

### L-116 · 2026-12-24 · Playtest a stack of branches in a local copy of the place, and crop its terrain for two clients
- Trigger: six unmerged systems had to be played while other sessions held the shared place. A two-client test of the full copy (77 million terrain cells) hung a 16 GB Mac.
- Hypothesis: every client process loads the whole terrain again.
- Rule: merge the branches in a local test branch, `rojo build` it, swap its code folders into a downloaded copy of the place, and open that file (macOS: `open -n -a /Applications/RobloxStudio.app <file>.rbxl`). For two clients, first cut the terrain down to the area under test. Loading then takes about 2.5 minutes, and a client listed as `responsive: false` may still answer. After a place closes and opens, read the new studio id from `list_roblox_studios`. Warnings about missing ground outside the cut come from the cut.
- Evidence: Gameeee 2026-12-24, gameee PRs #141 to #151.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-24

### L-117 · 2026-12-24 · On touch, `Tool.Activated` fires only for a short tap; a held tool needs `InputBegan` and `InputEnded`
- Trigger: a tool that is held down (mining, casting, reeling) worked by mouse and did nothing on the simulated phone.
- Hypothesis: a finger that stays down may be the start of a camera turn, so Roblox raises the tool press only for a tap.
- Rule: read `UserInputService.InputBegan` and `InputEnded` for `Touch` while the tool is equipped, ignore input the UI took, and drop the press when the finger slides. Test tap, hold and camera turn each.
- Evidence: Gameeee 2026-12-24, `src/client/ToolPress.luau` (gameee PR #141), iPhone 14 in the Device Simulator.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-24

### L-118 · 2026-12-24 · Simulated gamepad keys never reach an `InputAction`; report gamepad bindings as untested
- Trigger: `user_keyboard_input` with gamepad key codes raised no `InputAction`, though the same actions worked by keyboard and touch.
- Hypothesis: the tool sends keyboard events only, and an `InputBinding` for a pad waits for a pad.
- Rule: check the binding's key code by reading it, and list "needs a real controller" in the report. Also: a key already held when an `InputContext` turns on sends no press, so read the key's state at that moment.
- Evidence: Gameeee 2026-12-24, ride and skiff controls (gameee PRs #149 and #150).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-24

### L-119 · 2026-12-24 · Two test artefacts that look like sync bugs: an early sample and a late teleport
- Trigger: on the second client a mount seemed 9 to 14 studs away from its rider, and the first key press after a teleport did nothing.
- Hypothesis: the mount is placed in `PreRender`, so a sample taken earlier in the frame reads last frame's place. The server learns of a client-side teleport some time later and still checks the old position.
- Rule: sample a model after the step that places it (the real gap was 0.8 studs). After a client-side teleport, wait until the server reads the new position, then press.
- Evidence: Gameeee 2026-12-24, gameee PR #150.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-24

### L-120 · 2026-12-24 · `screen_capture` leaves out BillboardGuis with `AlwaysOnTop = true`
- Trigger: a breath bar over the character never showed in captures, though its instances and sizes were right.
- Hypothesis: the capture draws the 3D view and ScreenGuis, not the always-on-top billboard pass.
- Rule: before calling a billboard broken, capture the real Studio window (on a Mac `screencapture -x -o -l<window id> file.png`). To confirm, put up two test billboards, one with the flag and one without: only the second shows in `screen_capture`.
- Evidence: Gameeee 2026-12-24, gameee PR #155 playtest.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-24

### L-121 · 2026-12-24 · Two scripts that write `Motor6D.Transform` in `PreSimulation`: the later one wins
- Trigger: ride, carry, mining and swim poses played in a copy of the place, but not in the shared place, where a character animation script also writes the joints.
- Hypothesis: both run on the same event, and the order of the connections decides which pose stays.
- Rule: an overlay pose writes inside a `task.defer` from its own `PreSimulation` step. Playtest poses next to the scripts that live only in the shared place.
- Evidence: Gameeee 2026-12-24, `src/client/R6Pose.luau` (gameee PR #155).
- Update (2026-12-26): the same holds for a probe: an Animator rewrites its joints every frame, so a joint set by hand is gone on the next one (Gameeee full run).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-24

### L-122 · 2026-12-24 · Writing `Weld.C0` every frame on something worn makes a swimmer sink; a `Motor6D` does not
- Trigger: a floating character with a swaying lantern slowly went under and drowned.
- Hypothesis: each `Weld.C0` write rebuilds the assembly, and the Humanoid loses its buoyancy; not proven inside the engine, but swapping only the joint class fixed it.
- Rule: a worn prop that sways hangs on a `Motor6D`. Test worn props while floating for longer than the breath lasts.
- Evidence: Gameeee 2026-12-24, client `Lantern` (gameee PR #155): 75 s afloat at full health after the change.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-24

### L-123 · 2026-12-24 · The engine turns a Humanoid model's Torso `CanCollide` back on each time it is parented into the world
- Trigger: a carried figure, drawn on the client with `CanCollide` false, pushed its carrier across the map.
- Hypothesis: the Humanoid sets the collisions of its limbs again when the model enters the world.
- Rule: set `CanCollide = false` on every part after each parenting, not only when the figure is built. Check with a carrier who stands still: the drift must be 0.
- Evidence: Gameeee 2026-12-24, client `Civilians` (gameee PR #155).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-24

### L-124 · 2026-12-24 · A swimmer with no move input is turned upright within about 0.25 s, even during a push
- Trigger: a dash from standing still under water started level and ended standing.
- Hypothesis: in the Swimming state the engine rights the root part when `MoveDirection` is zero.
- Rule: hold the body with a rigid `AlignOrientation` for the length of the push, then remove it. Test dashes with and without a held key.
- Evidence: Gameeee 2026-12-24, client `OceanSwim` (gameee PR #155).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-24

### L-125 · 2026-12-24 · A narrow Rojo sync: three traps
- Trigger: syncing 62 files into the shared place, `rojo build` refused a `$path` that points at an `init.luau`, the diff showed one edit on the root, and a small diff went in with no confirm dialog.
- Hypothesis: Rojo reads `init` files only as part of their folder, takes the project's `name` for the root, and the plugin can skip the dialog for a small change.
- Rule: copy such files to a flat stage folder under the system's name, give the temporary project the place's own DataModel name, and check the staged files before pressing Connect. Read every script back afterwards.
- Evidence: Gameeee 2026-12-24, 410 of 410 scripts as wanted, place version 769.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-24

### L-126 · 2026-12-24 · Playtests in the shared place use the person's real save; a stray click can be an attack
- Trigger: a pixel click on a dialogue button that had just closed went into the world as a punch, and a test carry finished a real rescue: reputation and gold changed on the save.
- Hypothesis: with no GUI under the pointer the click goes to the empty-hand attack, and rewards are paid as in normal play.
- Rule: read gold and other saved values before and after. Click GUI by `instance_path`, never by pixel near people. Test crime, purchases and anything that costs the save in a local copy, and tell the person what changed.
- Rule 2: when an outdoor test is over, move the character back to the hub before anything slow. Left standing in the Wilds at night it died, and 8 Memory Shards spilled into `Workspace.InkStains` (walking onto the stain gives them back). Read `leaderstats` and the Bag counts before and after, not only gold.
- Evidence: Gameeee 2026-12-24, shared-place playtests for gameee PR #155. Rule 2: Gameeee 2026-12-25, playtest for gameee PR #166.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-24

### L-127 · 2026-12-24 · A minimized Studio window captures the 3D view as plain white
- Trigger: `screen_capture` in a playtest showed the GUI over a white void, which looked like a camera or lighting bug in the new stage.
- Hypothesis: a minimized window stops drawing the 3D view, while the GUI layer still comes through.
- Rule: when a capture is white behind the GUI, check the window first (`IsIconic`) and bring it back without taking the focus (Win32 `ShowWindow(hwnd, 4)`) before looking for a bug in the code.
- Evidence: Gameeee 2026-12-24, tome menu and character stage (gameee PR #160): the same view was right after the window was restored, with no code change.
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-25

### L-128 · 2026-12-24 · `Animator:LoadAnimation` on a rig that is not in the DataModel yet gives a track of length 0
- Trigger: a walk preview on a client-built R6 rig stood still; `track.Length` stayed 0 and no error was logged.
- Hypothesis: the clip is only fetched for an Animator inside the DataModel, and a track made earlier is not repaired by parenting the rig later.
- Rule: parent the rig first, then load the track. Check previews by reading `Length > 0` and a joint that moves, not by a still capture.
- Evidence: Gameeee 2026-12-24, tome menu and character stage (gameee PR #160).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-24

### L-129 · 2026-12-24 · Roblox's own body sounds (steps, jump, swim) are in no SoundGroup, so volume sliders miss them
- Trigger: with every volume slider at 0 the footsteps were still heard: `RbxCharacterSounds` puts plain Sounds in the HumanoidRootPart.
- Hypothesis: the default script creates them with no group, so a mixer built on SoundGroups never sees them.
- Rule: when a game has volume settings, put these sounds into a group as they appear, and test the slider at 0 while walking and jumping.
- Evidence: Gameeee 2026-12-24, tome menu and character stage (gameee PR #160), client `SettingsPanel`.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-24

### L-130 · 2026-12-24 · A local test place built from code needs the real place's look settings copied in
- Trigger: in a place file put together with `rojo build` and Lune, stone ruins rendered black and the light was wrong, although the same code looked right in the shared place.
- Hypothesis: the look is partly place data, not code: MaterialVariants and base overrides, `LightingStyle`, `GlobalShadows` and the environment scales.
- Rule: copy those from the shared place into the test file before judging any visual there, and repeat the visual check in the shared place.
- Evidence: Gameeee 2026-12-24, tome menu and character stage (gameee PR #160).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-24

### L-131 · 2026-12-24 · Under the Device Simulator, aim at `AbsolutePosition + AbsoluteSize / 2`; a held mouse is a swipe
- Trigger: L-013 measured offsets on some phone profiles. On `iphone_7`, `hd_1080` and with the simulator off, `user_mouse_input` at the plain centre hit every button.
- Hypothesis: the offset belongs to the device profile or the Studio version, not to the simulator as a whole.
- Rule: try the plain centre first and read back the effect; measure an offset (L-013) only when that misses. For a touch drag: moveTo, mouseButtonDown, several moveTo steps about 60 ms apart, mouseButtonUp.
- Evidence: Gameeee 2026-12-24, tome menu and character stage (gameee PR #160): orbit, slider and list scrolling all worked this way on the iPhone 7 profile.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-24

### L-132 · 2026-12-24 · Show a short animation as one contact sheet, not as single captures
- Trigger: page turns, a reveal burst and camera moves of 0.3 to 2 s could not be judged from `screen_capture`: each call lands at a random moment.
- Hypothesis: the capture call takes longer than the animation.
- Rule: record with `video_capture`, then tile the changed frames with ffmpeg (`select='gt(scene,0.01)',scale=480:-1,tile=4x5`) and read that one image. It also shows one-frame flashes.
- Evidence: Gameeee 2026-12-24, tome menu and character stage (gameee PR #160).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-24

### L-133 · 2026-12-25 · Equip a tool from the Client DM; one equipped from the Server DM may not be in the hand
- Trigger: `Humanoid:EquipTool(axe)` in the Server DM gave no error, then two swings at two trees did nothing. A read in the Client DM showed no tool in the character.
- Hypothesis: not checked further; the client looks after its own backpack and hotbar, so the server's equip did not last.
- Rule: call `EquipTool` in the Client DM (or press the hotbar key), read back which tool the character holds, then swing. Read the target's health on the server to prove that the blow landed.
- Evidence: Gameeee code in a local copy, 2026-12-24, gameee PR #166: "held before none, held after Axe", then 14 damage with a broken right arm and 20 with a whole one. The same call worked for the pickaxe in PR #167.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-134 · 2026-12-25 · Clicks that take a fresh Gameeee Play from the tome menu into the world
- Trigger: a player without a character starts every Play in the tome menu, and each playtest had to find the way through it again.
- Hypothesis: the pages turn with an animation, so a click sent too early lands on the old page.
- Rule: `user_mouse_input` in the Client DM by `instance_path` under `LocalPlayer.PlayerGui.Tome`: `Cover` (wait 4 s), `Book.ImageLabel.Content.New Journey` (wait 3 s). Then, before the four-step creator: `Book.ImageLabel.Content.Row.Begin` (wait 6 s). With it: `StagePanel.HeroPanel.Header.Step3`, `Sheet.Page3.Scroll.Row.Roll` (wait 8 s), `Header.Step4`, the random name, `Footer.Next`. The player attribute `IntroDone` is true in the Client DM once it is over. In the shared place this makes a character in the real save (L-126): do it in a local copy. With a character already in the save, the way is `Cover` (wait 4 s), `Book.ImageLabel.Content.Continue` (wait 7 s), and it makes nothing new.
- Evidence: local copies, 2026-12-24: the short way for gameee PR #163, the four-step way for PR #167; `Continue` in Gameeee, 2026-12-25.
- Scope: repo:gameee
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-135 · 2026-12-25 · Audit every window in one call: test helpers built into the local place
- Trigger: nine windows at four screen sizes meant dozens of single calls, and an audit that compared only buttons with buttons missed text under a button.
- Hypothesis: `execute_luau` code is thrown away after each call, so the same audit was sent again each time.
- Rule: when the local place is built with `rojo build`, add the helpers to that place (never to the repo) and `require` them. Server: a "tour" that fires the open remotes one after another. Client: an audit that lists clipped text, small buttons, and overlaps of button with button and of text with button. Compare across ScreenGuis too, panels included: text against buttons inside one ScreenGui missed the Return button standing on the health bar, two HUD screens apart. Set the device, run the tour, read one string. To open a window that hangs on a ProximityPrompt, tag a test part and call `InputHoldBegin()`, wait 0.1 s, `InputHoldEnd()` in the Client DM; only the prompt that is showing answers.
- Evidence: gameee PR #174, 2026-12-25: 8 windows at 1128x548, 1919x1079, iPhone 14 and iPhone 7; it found a shop button below the bottom of the iPhone 7 screen.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-136 · 2026-12-25 · The MCP cannot press a gamepad button; `ButtonA` arrives as a keyboard
- Trigger: a `keyPress` with `ButtonA` set `PreferredInput` to KeyboardAndMouse and did not press the selected button.
- Hypothesis: `user_keyboard_input` sends every key as a keyboard key, whatever its name.
- Rule: check gamepad paths by reading the code and `GuiService.SelectedObject`, and report them as not tested. In the phone simulator a left mouse button does arrive as a real Touch, and any key press turns `PreferredInput` back to KeyboardAndMouse until the next tap.
- Evidence: gameee PRs #168 and #174, iPhone 7 profile, 2026-12-25.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-137 · 2026-12-25 · SLIM saves draw calls, but every far composite costs about 1,000 triangles
- Trigger: hundreds of small far props were set to `LevelOfDetail = SLIM` to make a town lighter for phones, and the far view got heavier. Joining foliage cells 2x2 to cut their number made far trees vanish.
- Hypothesis: a baked composite has a floor of about 800 to 1,100 triangles and one draw call, whatever it replaces, so a small prop costs more baked than plain. A joined foliage cell is wide enough that its composite drops the trees.
- Rule: use SLIM only on static models of about 24 studs or more, and regroup a building's untagged parts into one child model first (L-038). After any regrouping, take the same far view with and without it and compare triangles, draw calls and the picture; keep it only if all three hold.
- Evidence: Gameeee 2026-12-24 (gameee PR #170): SLIM taken off 345 small props, 747 foliage cells put back, 55 building models regrouped; at quality level 4 the four hub views fell 47 to 65 % in triangles, together with the lighter phone meshes and the shorter streaming radius.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-138 · 2026-12-25 · A shorter StreamingTargetRadius also removes what the player should see from afar
- Trigger: going from 1200 to 600 studs cut the triangles, and also cut lit windows, lamps, far NPC dots on the zoomed minimap and server-made Atomic models past 600; a roaming boss popped in at about 600.
- Hypothesis: only SLIM models and Persistent models stay visible outside the streamed area.
- Rule: before lowering the radius, list every tall or landmark model with its `LevelOfDetail` and `ModelStreamingMode`, make landmarks SLIM or Persistent, and check client code that measures distances to streamed parts.
- Evidence: Gameeee 2026-12-24, place v785, views at quality levels 4, 8 and 21.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-139 · 2026-12-25 · Look for unanchored floors before the first Play in a built place
- Trigger: the 280-stud plaza floor of the hub was unanchored. Nothing showed it in Edit.
- Rule: list every BasePart under `Workspace.Map` with `Anchored == false` and any side over 20 studs before a playtest or a performance reading, and find out why each is loose.
- Evidence: Gameeee 2026-12-24, `SpawnHub.Streets.Plaza`, anchored and saved.

### L-140 · 2026-12-25 · The server sees a client's turn 0.2-0.4 s after a remote fired in the same frame
- Trigger: a server check "is the player facing the node" refused 4 of 4 swings that the client had turned toward the node in the same frame.
- Hypothesis: remotes and character physics travel separately; the remote arrives first and the new CFrame is interpolated in afterwards.
- Rule: never let a server check of facing decide on a remote sent in the same frame as the turn. Check distance only, or judge when the blow lands and still expect lag. Measure it with a client script that turns and fires, and a server log of `LookVector` per frame.
- Evidence: Gameeee Play 2026-12-25: the turn began to show on the server 0.16-0.24 s after the remote and was complete at 0.32-0.41 s; without the facing check 4 of 4 swings with the back to the tree hit. Moves can arrive 1.5 s late just after an `execute_luau` start, so wait about 4 s before a scripted walk-and-swing.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-141 · 2026-12-25 · `Tool:Activate()` from a script counts as a held button until `Deactivate()`
- Trigger: one scripted `Activate()` on a tool whose client code swings while the button is held gave a stream of swings.
- Hypothesis: `Activated` fires at once, but `Deactivated` only when the button goes up, which never happens for a scripted press.
- Rule: in tests call `tool:Activate() task.wait(0.05) tool:Deactivate()` for one swing.
- Evidence: Gameeee pickaxe and axe tests, 2026-12-25.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-142 · 2026-12-25 · Default health regeneration eats 1% of max health a second out of any damage over time
- Trigger: a poison written as 35% of max health over 15 s took only 21%.
- Hypothesis: Roblox's default `Health` script heals 1% of `MaxHealth` each second and runs during the poison.
- Rule: add 1% a second to a damage-over-time total, or stop the regeneration while it runs, and measure the real loss in a Play before writing the number into the spec.
- Evidence: Gameeee 2026-12-25: share 0.5 over 15 s took 120 to 77 health (36%).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-143 · 2026-12-25 · WalkSpeed set by a client script reads as the old value on the server
- Trigger: a slow effect looked broken in a Server read of `Humanoid.WalkSpeed`.
- Hypothesis: a property the client changes on its own character does not replicate to the server.
- Rule: in Gameeee read walking speed from the Client DataModel (client `Movement` owns it); on the Server read the attribute that drives it.
- Evidence: Gameeee 2026-12-25: Client read 16.8 -> 13.4 -> 16.8 while the Server read did not move.
- Scope: Gameeee
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-144 · 2026-12-25 · A Model without a PrimaryPart can have its pivot far from its parts
- Trigger: a script that measured trees from `model:GetPivot()` left out 699 grown trees; 1,068 pivots were up to tens of studs off the ground.
- Hypothesis: an older pass moved the parts one by one; a `WorldPivot` stays where it was.
- Rule: before using pivots of existing map models, compare `GetPivot()` with `GetBoundingBox()` over the whole set. Setting `model.WorldPivot` repairs it and moves no part. A stored radius can include roots too: measure the trunk with rays.
- Evidence: Gameeee `tools/world/tag_trees.luau`, gameee PR #164.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-145 · 2026-12-25 · A temp Rojo project that maps a system folder also carries files the branch never changed
- Trigger: a folder-form sync of `Systems/Surf` would have overwritten the place's own `Surf/Fx`, which is in no merged commit.
- Hypothesis: a `$path` cannot point at an `init.luau` (L-100), so the whole folder is mapped, neighbours included.
- Rule: build the stage as a copy that holds only the files of `git diff --name-only origin/main HEAD` plus the folder's `init.luau`, with `$ignoreUnknownInstances: true`; print every `init` that is staged but not changed, and compare the place's copy with main before Connect.
- Evidence: Gameeee syncs v788 to v792, gameee PR #164; found before the first sync that included Surf.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-146 · 2026-12-25 · Compare light pictures only with clock, weather and lantern fixed, and at three hours
- Trigger: a light at a cave mouth looked right at 01:19 and burned the ground orange at 05:17 and 12:33; another trial was judged with the lantern on without noticing.
- Hypothesis: brightness and exposure follow the clock, and a client light adds to the lantern, so two captures minutes apart are not the same scene.
- Rule: on the Server set `workspace` attributes `DebugClock` (hour) and `DebugWeather` ("Clear"), read `LocalPlayer:GetAttribute("IsLightOn")`, wait 12 s after a teleport, then capture at 01, 06 and 12. Setting `DebugClock` to the value it already has changes nothing while the clock runs on: use a slightly different one. Try light values and floor materials on the Client of the running Play first (`Terrain:ReplaceMaterial` there changes only that client) and rebuild once.
- Evidence: Gameeee caves 2026-12-25: brightness 1.2 failed, 0.5 passed at 06 and 12; warm light on `Ground` terrain is orange, on `Mud` it stays brown; `Pavement` shows a grid.
- Update (2026-12-26): the forced hour is a start value and the clock runs on: eight village pictures meant for golden hour read 17.7 to 18.8 instead of 16.5 (gameee PR #247). Set hour and weather in the same call that places the camera and write the hour read back into the file name. `DebugClock` and `DebugWeather` act only on a change: set nil, wait, set the value. Set clear weather before a routine check too, because residents stay indoors in a storm.
- Scope: Gameeee (the attributes); global (the method)
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-147 · 2026-12-25 · Run input-driven tests before the first Scriptable camera of a Play
- Trigger: V (sword surf) did nothing at a cave mouth although every start condition was true. The same helper bound to every frame made the Bag swallow the first tap, which looked like a UI bug.
- Hypothesis: the client refuses the input while `CameraType` is Scriptable, and after a picture helper had set it, Custom did not stick for the rest of that Play.
- Rule: in each Play do walking, riding and key tests first and room pictures last; for one more input test start a fresh Play.
- Update (2026-12-26): L-028 explains the hypothesis. `execute_luau` puts back the `CameraType` it saw when the call began, so a Custom set inside a call is undone when the call ends. Set it from `task.delay(0.5, ...)`, or do both changes within one call; a fresh Play is the last resort.
- Evidence: Gameeee `src/client/Systems/Surf/init.luau` returns when `BagOpen` or `CameraType == Scriptable`; read back as Scriptable seconds after it was set to Custom.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-148 · 2026-12-25 · Measure draw calls again, with a sanity place, before building a fix for them
- Trigger: a cave room measured 1,940 draws, a culler was planned, and the same room measured 206 on a later place version.
- Hypothesis: not proven; the hub fell too (2,116 to 1,269), so other changes to the place or the engine's own occlusion culling.
- Rule: before a performance fix, measure the room again and a known place (the hub) in the same Play; to find who costs the draws, hide one folder at a time on the Client. Don't add opaque occluder parts underground: terrain already occludes.
- Evidence: Gameeee v796 against v802, worst of 8 directions; occluder parts changed nothing (205 to 205).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-149 · 2026-12-25 · A measurement longer than about 110 s: `task.spawn` it into `_G` and read it in a second call
- Trigger: one `execute_luau` that measured six rooms timed out after 118 s and its results were lost.
- Hypothesis: the call has its own time limit; a spawned thread in the same data model lives on.
- Rule: `_G.out = {}; task.spawn(function() ... _G.out[#_G.out + 1] = line end)`, return at once, read `table.concat(_G.out, "\n")` later. A compare function kept in `_G` in Edit also saves sending its table twice.
- Evidence: six rooms measured this way in one Play, 2026-12-25.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-150 · 2026-12-25 · Prove a carved ramp by walking it, with detour points round props
- Trigger: single-point terrain normals on a ramp read 35-60 degrees although the route climbs 24; a straight `MoveTo` walk stopped at a prop in the middle of a room and looked like a blocked tunnel.
- Hypothesis: voxel bumps tilt single normals; `MoveTo` does not go round things.
- Rule: walk the route with `Humanoid:MoveTo` every 0.1 s and count reached points; when it stops, look for a prop on the straight line and add a detour point before calling it a bug. Run terrain rays in Edit: on the Client far terrain is streamed out and they hit nothing.
- Evidence: both caves walked 11 of 11 points after three detour points, health unchanged.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-151 · 2026-12-25 · Repainting terrain material in a box: print a material grid before and after
- Trigger: a `Terrain:ReplaceMaterial` box in front of a mine left a thin strip of the old material on one side and cut the patch on the ridge behind in two.
- Hypothesis: the patch is not box-shaped, and a picture from the ground hides both edges.
- Rule: raycast down on a 4-stud grid over a wider area, print one letter per top material, and fit the box to that map. Read the map again after the rebuild.
- Evidence: Gameeee mine landing, gameee PR #164 (0e8cdb5 wrong, 508ebe8 right).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-152 · 2026-12-25 · A label over a world object can be fully hidden behind a phone's HUD: read its state, then look
- Trigger: a `CRITICAL!` BillboardGui over an ore node worked in every state read and in desktop pictures, and nobody could see it on the Galaxy A06 profile.
- Hypothesis: on a phone the HUD covers the middle of the screen, which is where the camera holds the object being used; other ScreenGuis draw over a BillboardGui.
- Rule: for each world-space label or prompt, take one picture at phone size while the player stands where they use it. If it is covered, show the same text in a free strip of the screen on phones.
- Evidence: gameee PR #164, commit 214c431: the word moved to the top strip; seen for 0.98 s after a critical blow by touch.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-153 · 2026-12-25 · On a SurfaceGui only a button stops a click from reaching the tool in hand
- Trigger: with the held 3D map or book open, a click on bare paper swung the axe behind it. An `Active` frame under the paper did not stop it.
- Hypothesis: `Active` on a Frame sinks input on a ScreenGui, but on a SurfaceGui only a GuiButton does; `Tool.Activated` and the touch path still fire.
- Rule: put a transparent TextButton of full size and the lowest ZIndex under the content of a SurfaceGui that the player clicks. Test it with a tool in hand: count the tool's remote on the server while clicking the bare parts, the buttons and after closing.
- Rule 2: that button also takes the letting go. A tool button held while the sheet opens never fires `Tool.Deactivated` (the fishing cast meter stayed on), so release held tool state when the sheet opens. Test it: hold, open, let go over the sheet, close, then read the state.
- Evidence: gameee issue #181: with the button in place the server counted 0 swings from clicks on bare paper, tiles, pins and drags, and 1 from the first press after closing; desktop and Galaxy A06 profile, 2026-12-25. Rule 2: gameee PR #182, the meter was on after closing before the fix and off after it, 0 casts, and a normal cast still counted 1.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-154 · 2026-12-25 · Save a local place before close_place
- Trigger: `close_place` on a local copy that had been edited hung for 60 s and closed nothing. After `save_place` it returned `closed: true` at once.
- Hypothesis: Studio's "save changes?" dialog waits for a click that the tool cannot give.
- Rule: stop Play, `save_place`, `close_place`, then read the new `studio_id` from `list_roblox_studios` (see L-044) before `open_place`. Only for a local file of your own; never save the shared place to get rid of a dialog.
- Evidence: gameee issue #181, local test copies swapped several times on 2026-12-25.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-155 · 2026-12-25 · A local light can stay invisible for 10 to 20 s after a teleport or after it is built
- Trigger: night captures of a new campfire were almost black, and its light looked too weak. The code was about to get a stronger light.
- Hypothesis: the engine draws local lights late in an area that has just streamed in and for lights that have just been made.
- Rule: before judging a light at night, stand still for 20 s, capture again, and capture a light of the map from the same distance in the same state. If the map's light is black too, wait; do not change the numbers. This is longer than the 12 s of L-146.
- Evidence: Gameeee 2026-12-25, playtest for gameee PR #166: right after a teleport neither the campfire nor a map brazier lit the ground; about 18 s later, with the same camera and quality level, the unchanged campfire (brightness 1.6, range 22) lit it as well as the brazier.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-156 · 2026-12-25 · Start a timed hazard from the character's own movement, not from a fixed delay
- Trigger: a test had to step out of a 2 s warning. A key press sent after a fixed delay missed the window twice, because each tool call takes an unknown time to arrive.
- Hypothesis: the wait between two MCP calls varies by more than the window being tested.
- Rule: run a server loop in `task.spawn` that waits until the character has moved about 0.5 studs, then sets off the hazard and logs positions and state with `os.clock()` into a workspace attribute. Then hold the real key with `user_keyboard_input` and read the log.
- Evidence: Gameeee 2026-12-25, falling rocks of gameee PR #167: out of the ring 0.68 s after the warning, no injury.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-157 · 2026-12-25 · At phone size, open a panel, close it and open it again before you call it good
- Trigger: at phone size gameee's held map opens at one zoom the first time (scale bar 100 m) and at another every later time (200 m). A reviewer reading the code found that the later zoom was too far out for the new shop marks; a playtest that opened the map once would have passed.
- Hypothesis: the open handler read its canvas size before the first layout pass, so the first open used the built-in 800x500 default. Later opens used the real, smaller size and picked a zoom below the one that shows place names.
- Rule: when a panel computes scale, zoom or position from `AbsoluteSize` or `AbsoluteCanvasSize` while it opens, check the second open too, on the smallest phone preset. If the two opens differ, the first one is the one measured too early.
- Evidence: gameee PR #187, commit 142b0d0; iPhone 17 Pro preset (874x402), marks seen on the first and second open after the fix.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-158 · 2026-12-25 · Hang a model from a character with Weld and a set C0, not WeldConstraint
- Trigger: a mount drawn on the client hung from the rider's root by a Motor6D. Its body followed the rider, but parts joined to the body with WeldConstraints stayed near the map origin.
- Hypothesis: a WeldConstraint measures its offset when its parts enter the world. By then the motor had already moved the body, so the wrong gap was kept.
- Rule: join the parts with `Weld` and `C0 = body.CFrame:ToObjectSpace(part.CFrame)`, worked out before the model is parented. Check it with a read of the largest distance from any part to the root, not with a look from one side.
- Evidence: gameee PR #186, `src/client/Systems/Mount/Look.luau`, local test place 2026-12-25: parts at the origin before, all on the rider after.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-159 · 2026-12-25 · Test a server movement check with the honest extremes, and read that the state it guards is on
- Trigger: the first version of a mount speed check passed every tamper test, then put back an honest rider who galloped off a steep crest. In the retest, three crest runs in a row looked fine but were done on foot, because the `PivotTo` that set up each run had ended the ride. One tamper run left the test floor, and the fall killed the rider before the third strike.
- Trigger 2 (2026-12-25, Gameeee): three tamper runs with hops of more than 60 studs per step ended the ride at once and looked like a pass or a bug. They had only met the mount's own "a jump this long is a teleport" rule, not the speed check. In the same playtest a rider who landed after a 40-stud lift lost health, although `main` skips riders: the shared place runs a `FallDamage` script that is not on `main`.
- Hypothesis: tamper tests only show that cheating is caught, and "nothing was put back" is also what a run without the check looks like.
- Rule: (1) test the fastest honest cases too: full speed off the steepest slope allowed, long gallops, falls. (2) Record the guarded state (here the `Riding` attribute) in every sample and throw out a run where it is off; after a teleport, get on again. (3) Move a tampered client by `speed * dt` per frame, turning round inside the floor. (4) Run it once more with a strike still open from the run before. (5) Keep each step of a tamper run below the code's own teleport limit, and read which rule ended the state before calling it a pass. (6) Test a high landing in the shared place too: scripts that live only there can change the result.
- Evidence: gameee PR #186, `src/shared/MountGuard.luau`, local test place 2026-12-25: an honest flight to y 95 off a 55° crest with no put-back; +90 studs/s put back twice, and the mount taken at the next one after getting off and on. Gameeee v834, 2026-12-25: about 116 studs/s put back at 1.9 s and 3.4 s, ride ended at 4.7 s; a landing after a 40-stud lift cost 53 health.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-25

### L-160 · 2026-12-26 · Count the sounds playing at once before you layer a repeated sound
- Trigger: a galloping horse with a floor step and a bass layer under every hoof kept 14.8 sounds playing on average and 18 at most. The game's phone limit is 16, so on a phone the horse alone would have pushed other sounds out. Nothing sounded wrong on the PC, whose limit is 24.
- Hypothesis: a short sound repeated about ten times a second overlaps itself, and each layer doubles that.
- Rule: record it: add each `AudioPlayer` from `game.DescendantAdded` to a table and count the ones with `IsPlaying` in `PreRender`. Compare the mean and the maximum with the lowest device limit, and thin the quiet layer first. Leave out the seconds in which the character is in the air or gone, since they pull the mean down.
- Evidence: gameee PR #200, commit 64496fc, local test place: bass under every second hoof and only for the own mount gave a mean of 12.0 and a maximum of 16.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-161 · 2026-12-26 · Test distance culling with one client by moving only the camera, last in the frame
- Trigger: checking that a mount's legs, dust and model stop at 150 and 350 studs needs a far viewer. A `Scriptable` camera stopped the mount (L-147), and there was no memory for a second client.
- Hypothesis: the culling code measures from `CurrentCamera`, and the camera script writes its own CFrame earlier in the same frame.
- Rule: keep `CameraType` Custom, and set `CurrentCamera.CFrame` in `RunService:BindToRenderStep(name, Enum.RenderPriority.Last.Value, ...)`. Read bone transforms and emitters at distances just inside and outside each limit, then unbind and check that everything comes back. Also read the pose the far model was left in: a skinned model keeps its last bone pose, so a horse culled in mid-gallop stays in that pose unless the code sets a standing pose once.
- Evidence: gameee PR #200, local test place: legs and dust at 140 studs, neither at 160, not drawn at 360, all back at 14.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-162 · 2026-12-26 · Update a throw-away local place by setting Script.Source, and compare a hash
- Trigger: each fix needed a new playtest. Building the place again means a new `studio_id` (L-154) and setting up the test floor and stable again.
- Hypothesis: `execute_luau` in Edit may write `Script.Source`, and a local file place has no team and no Rojo to disagree with.
- Rule: only when `game.PlaceId == 0` (make it the script's first line): stop Play, set `Source` from the file on disk, read back the length and a hash and compare them with the file, then play. Never in a shared or published place, where Rojo and the team own the scripts.
- Evidence: gameee PR #200: the review fixes and the sound fix went into one local place this way, each with an equal length and hash.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-163 · 2026-12-26 · Uploads need a Studio window with a published place of the game open
- Trigger: `open_cloud_invoke` from the window with the local test file answered "Scope 'asset:read' has not been granted" (and the same for `universe:read`). Two minutes later the upload went through from a window with the game open.
- Hypothesis: the Studio MCP's Open Cloud permissions belong to an experience, and a local file has none.
- Rule: upload from a window that has a place of the game open. That place need not be changed or saved for it. Check the finished pictures before the upload, since an asset id is permanent.
- Evidence: gameee PR #200: asset calls refused from the local place at 11:03 and 11:05 UTC on 2026-12-25, the horse mesh and its four coats accepted from the game's window from 11:07.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-164 · 2026-12-26 · A skinned mesh made in a running game comes without its bones
- Trigger: `AssetService:CreateMeshPartAsync` returned the uploaded horse with its skin weights but no `Bone` instances, so nothing could move.
- Hypothesis: the bones are instances of the imported model, not part of the mesh asset.
- Rule: keep a data table of bone names, parents and positions written by the Blender script, and create the `Bone` instances in code with the import's own rest rotation (here -90, -180, 0 degrees; read it from one import in Studio). Then pose with `Bone.Transform`. Compare the script-made skeleton with the imported model once before writing any motion.
- Evidence: gameee PR #200, `src/client/Systems/Mount/Horse.luau` and `src/shared/HorseBones.luau`: 26 bones, four coats on one mesh.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-165 · 2026-12-26 · A fast mover's foam needs an emitter stretched along its path, with LightInfluence 1
- Trigger: the wake behind a mount at 78 studs/s showed as separate dots, and at night the white foam glowed.
- Hypothesis: an emitter on a point drops its particles where it stands each frame, so the gaps grow with the speed. A `ParticleEmitter` made in code has `LightInfluence` 0 and ignores the dark.
- Rule: put the emitter in an invisible anchored flat Part, stretch the Part from the last surface point to the present one at each scan (cap the length, so a teleport draws nothing), and set `LightInfluence = 1`. Look at it from the side at full speed, by day and at night.
- Evidence: gameee PR #253, `src/client/Systems/Seascape/Wake.luau`: an unbroken line at 78 studs/s and for a surfer, at about 23 FPS.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-166 · 2026-12-26 · Below about 15 FPS a movement measurement is about the PC, not the code
- Trigger: a leap built for 12 studs rose 4, then 6 studs. A held jump button lifted the mount far less than its hold time should, and a prompt took no key press. The window ran at 1 to 11 FPS.
- Trigger 2 (2026-12-26): a server cost per second was to be compared before and after a change, but the test server ran at 5 to 13 heartbeats a second. The saving per second there says nothing about a server at 60.
- Hypothesis: at low FPS the physics clock runs slower than the wall clock, a short arc falls between two frames, and input arrives late.
- Rule: count frames for 1.5 s right before the measurement and wait for 25 FPS or more. If it never comes, record height against summed `Heartbeat` dt, not `os.clock()`, and report the FPS with the number. Change no code on a reading from a stalled window.
- Rule 2: count the server's heartbeats next to every server time. Below 60, report the cost per wake (or per call) and the wakes per second, and name the figure for a full-speed server as computed, not measured.
- Evidence: gameee PR #253: the same leap, unchanged, rose 4 studs at 11 FPS and 11 studs when the wait had seen 31 FPS.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-167 · 2026-12-26 · A place file made outside the game can lack JumpAction: copy PlayerScriptsUseInputActionSystem
- Trigger: code that worked in Gameeee found no `JumpAction` under `StarterPlayer.PlayerModule` in a local test place.
- Hypothesis: `StarterPlayer.PlayerScriptsUseInputActionSystem` is `Default` in the local file and `Enabled` in the game, and only `Enabled` gives the PlayerModule its InputActions.
- Rule: set it to `Enabled` in the place file with the Lune script that builds the place (`execute_luau` may not write it). Before testing in a local place, compare the StarterPlayer settings with the real one.
- Evidence: gameee PR #253: the leap works from Space, pad A and the touch jump button once the setting matches.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-168 · 2026-12-26 · Log where a simulated tap lands before trusting it, and start a thumbstick drag on the stick picture
- Trigger: on `samsung_galaxy_a06` every tap landed 47 px left of the x that was sent, so buttons did nothing. A drag beside the thumbstick moved nobody.
- Hypothesis: the simulator's picture has an inset on that device that the input tool does not know. The dynamic thumbstick starts only from a touch on its picture.
- Rule: per device, send one tap, read the `InputBegan` position and add the difference to every x. Begin a drag on the stick's picture. This narrows L-131: its aim point is right only after the offset is known.
- Evidence: gameee PR #253: with +47 px all taps hit (call, ride, race, dive, look back, get off), and the stick reached 78 studs/s.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-169 · 2026-12-26 · A scripted test camera turns the movement keys with it
- Trigger: with a side camera set for a picture, `W` drove the mount out of the test sea and ended the ride, which looked like a bug.
- Hypothesis: `Humanoid.MoveDirection` follows the camera's look direction, whoever set the camera.
- Rule: after setting a camera, work out which key goes which way (looking east: `W` east, `A` north, `D` south) and keep each run shorter than the room left in the test area.
- Evidence: gameee PR #253: side pictures at full speed with `A` and `D`, no ride ended by the edge.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-170 · 2026-12-26 · Check flat ground props on real slopes, with the terrain grass on
- Trigger: footprint tracks passed every headless test and stood at the right spots. On the real map up to 12 of 16 pieces of a trail were in the ground (1.33 studs at worst), and the terrain's grass hid the rest.
- Hypothesis: the code put flat parts level at one height for the whole print. Spot tests on a flat map or in Lune know neither the slope nor `Terrain.Decoration`.
- Rule: lay a flat prop along `RaycastResult.Normal` and give each piece its own raycast. On the full map, count the pieces that are under the ground, then take one picture at player height with the grass on. Grass does not grow on Mud, so a small Mud patch under the prop keeps it visible.
- Evidence: gameee PR #277, `HuntSigns.luau` (commit `9879c760`): the two worst trails went from 12 of 16 buried pieces to 3 and 1.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-171 · 2026-12-26 · Photograph a sign from where players stand; its text can be right on the wrong side
- Trigger: two plaza boards were blank stones to players for ten days. Every state read was right, because the `SurfaceGui` had the right text on `Front` while the model's frame faced +Z (`Back`).
- Hypothesis: the board part was swapped for a model that is built the other way round, and nobody looked at it from the plaza again.
- Rule: after a sign gets a new model, or for a new `SurfaceGui`, take one capture from the side players come from. `Face` is `Front` = -Z of the part, whatever the model looks like.
- Evidence: gameee PR #280 (commit `1a31658d`): blank from the plaza with `Front`, readable with `Back`.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-172 · 2026-12-26 · Your own Studio account can be on the admin list; test player rewards with a local test client
- Trigger: story points stayed at 0 in a normal Play test. The account signed in to Studio was on the game's admin list, and admins earn none by design.
- Hypothesis: Play uses the signed-in account. The clients of a local server test have negative UserIds (Player1 is -1) and are on no list.
- Rule: for anything that treats admins, group members or saved players differently, run both. Play shows the admin's case; `StudioTestService:ExecuteMultiplayerTestAsync(1, {})` (see L-107 for how to start and end it) gives one ordinary player and fits on a PC that has no memory for two clients.
- Evidence: gameee PR #280: the admin account stayed at 0 after two bosses, Player1 got every value of the points table.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-173 · 2026-12-26 · Stand inside the event's area for a few seconds before a test helper deals damage
- Trigger: a boss killed by a test helper paid nobody, which looked like a bug in the pay-out. The player stood 215 studs away.
- Hypothesis: the event counts only players it has seen inside its area in the last few seconds, and it looks once a second. A helper that hits at once is faster than any real player.
- Rule: before calling lost credit a bug, read who the event counts (its range and how often it looks). Put the player inside, wait two seconds, then deal the damage.
- Evidence: gameee PR #277: no credit from outside, share 1 and full pay from inside the ring.
- Scope: repo:gameee
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-174 · 2026-12-26 · Look at a map builder's result without a Studio window
- Trigger: three village builders had to become finished places while no Studio window was free. The first tries were 270 to 320 parts over the grey version (the brief allowed about 250), with lamp posts on NPC walk lines, flat leaf crowns and wheat that read as hay bales. The checks for style and types saw none of it.
- Hypothesis: a builder that runs only in Studio gets its first look late, and part counts and blocked paths are guessed until then.
- Rule: run the real builder in Lune (`@lune/roblox`) on flat ground, print parts, lights and what stands on each NPC line, compare the solid parts with the old version, and draw the parts in headless Blender by day and night. Fix there first. Materials, light level, slopes and frame time still need Studio, so report these pictures as a test setup.
- Evidence: gameee PR #308: +248, +252 and +258 parts, no new part on an NPC line, solid parts identical in two of three villages.
- Scope: repo:gameee
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-175 · 2026-12-26 · Stage a scene on a small copy in three steps: air, fill, then wait for the client's ground
- Trigger: a staged fishing pond took four tries. Twice the player fell through ground that the server had just filled, and once every cast answered "dry", because water filled into solid ground had left the ground there.
- Hypothesis: a client has no collision for new terrain until it has streamed in, and `Terrain:FillBlock` with Water does not replace solid voxels.
- Rule: fill the box with Air first, then Water or ground. Keep the root anchored, or the player elsewhere, until a downward raycast in the Client DM hits the new ground. Objects that the game finds by tag can be staged at runtime with a tagged part. Write "staged ground" beside each result from such a scene.
- Evidence: gameee two-client run of 2026-12-26: three empty tries, then bites and landed fish on the fourth.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-176 · 2026-12-26 · A test helper that protects a player or shortens a fight changes what you measure
- Trigger: a boss ignored the test player, who wore a ForceField so as not to die. In another run a script cut the boss to 1 health after one punch, and nobody was paid. Both looked like bugs in the game.
- Hypothesis: the game skips shielded targets on purpose, and it pays by share of damage, so health taken by a script belongs to nobody.
- Rule: before you build a helper, read which states the target choice and the pay-out look at (in Gameeee: shield, anchored root, `Travelling`). Keep a player alive with a high `MaxHealth` instead of a shield, and end a fight with real damage from the player. When a run gives nothing, suspect the helper first. See L-173 for the player's place.
- Evidence: gameee 2026-12-26: share 0.5 % and no pay with the cut, +500 for the fighter and +0 for the watcher with real damage.
- Update (2026-12-26): when you stage a fight, also hit from inside the boss's 120-stud ring, make the floor bigger than its chase, and remember that its hits can push an idle test player over a leash. A boss staged at 1 health leaves the fighter a share under 2 %.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-177 · 2026-12-26 · Trace a "Failed to load" asset id in the Edit DataModel, with a known id as control
- Trigger: the console named two asset ids that are nowhere in the repo, and a first scan of the place stopped on an empty property list.
- Hypothesis: the ids sit in the place file, for example in an archived map under ServerStorage, which loads before the game's own scripts.
- Rule: scan all of `game:GetDescendants()` in the Edit DM, ServerStorage included, over every content property, and `AudioPlayer.Asset` besides `Sound.SoundId`. Search in the same pass for an id you know is there: only a scan that finds the control proves that the other id is absent.
- Evidence: gameee 2026-12-26: 74,841 instances. One id sat on an `AudioPlayer` in an archived map. With that id as control, the same scan did not find the other one, so its source is still unknown.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-178 · 2026-12-26 · Test where a boss stops on a real slope and on a ledge, with the player kept in place
- Trigger: a boss that swiped well on flat ground did not reach a player standing above it. On a flat test floor the fault cannot show.
- Hypothesis: the stopping distance was judged flat, so height between the two was never counted. A helper that raycasts to the ground also puts the player at the foot of a ledge, not on it.
- Rule: measure three places: a ledge inside the boss's reach, a ledge above it, and a steep hillside. Set the player by exact position and read it back. Do not leave the root anchored: Gameeee's bosses skip an anchored, travelling or shielded player. Then log swipes, the first swipe and the smallest flat distance.
- Evidence: gameee PR #283: 6 swipes in 15 s on ledges 13 and 15 studs up, 0 on ledges 29 and 31 up (out of reach), 8 in 20 s on a 2.5:1 hillside.
- Update (2026-12-26): the fix is one function, with a height limit, for "close enough to stop", "start a swing" and "hit". With it a player 23 studs up took 14 hits in 45 s, the first after 3.2 s (gameee PR #283).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-179 · 2026-12-26 · Several Studio windows share one graphics card: strip and minimise before you measure
- Trigger: a 2-client boss test ran at 1 to 3 FPS with five Studio processes on a 4 GB graphics card.
- Hypothesis: together they need more graphics memory than the card has.
- Rule: for a 2-client test use a cut-down copy of the place, minimise the windows you do not look at, and write the frame rate beside every number.
- Evidence: Gameeee 2026-12-26: with the hub removed from the throw-away copy and windows minimised, 6 to 21 FPS.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-180 · 2026-12-26 · Compare triangle reads only in the same streamed state
- Trigger: a before/after table showed a saving that came from fewer streamed-in chunks. A read of only a few thousand triangles was taken with a title screen over the view.
- Hypothesis: with streaming on, the count follows what has arrived, and a first visit is lighter than a second.
- Rule: compare only with the same spot, camera, quality tier and grass setting. Wait until the instance count stops rising and note it. To price one folder, wait about 1 s after each switch and report the noise too.
- Evidence: gameee PR #247: one spot read 663k on the low tier and 547k on the middle tier in the same run, which only arrival order explains so far.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-181 · 2026-12-26 · `Terrain.GrassLength` set by a script changes nothing in Play; `Terrain.Decoration` does
- Trigger: a quality tier that wrote `GrassLength` looked the same at every tier.
- Hypothesis: the length is read when the place loads.
- Rule: treat grass length as a place setting, and switch grass off per device with `Decoration`.
- Evidence: gameee PR #223 (the write removed), PR #264 (Decoration off on phones).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-182 · 2026-12-26 · A custom terrain material slot still answers a raycast with its base material
- Trigger: footsteps and sand surfing choose by `RaycastResult.Material`, and a new golden sandstone floor used custom material slots.
- Hypothesis: a slot is only a look on top of a base material.
- Rule: cast a ray at the new floor in the open place first, and only then decide whether the code needs a line for it.
- Evidence: gameee PR #243: the floor read Sand and Sandstone, so two commits written for the opposite guess were dropped.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-183 · 2026-12-26 · Keep one owner list for custom terrain material slot numbers
- Trigger: two branches each took slot 25 for different ground. Git merges that cleanly.
- Hypothesis: each author picks the next free number they can see, and the later `SetMaterialSlot` restyles the other one's ground.
- Rule: keep one list of slot owners next to the first use, and search every open branch for `SetMaterialSlot` before taking a number (2 to 63).
- Evidence: gameee PR #247 (arrival grass) and PR #243 (oasis bank), found by reading; #243 moved to 27.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-184 · 2026-12-26 · A character placed far away during the title screen can fall out of the world
- Trigger: a first arrival on a hill 985 studs from spawn fell for ever and never respawned.
- Hypothesis: the client simulates its own body and had not received the hill's ground yet.
- Rule: keep the root anchored until the title screen is over and the ground is there, then let go.
- Evidence: gameee commit `d983b6b7`: held until `IntroDone` plus one second, no fall afterwards in the same test.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-185 · 2026-12-26 · When you skip a per-frame step for far players, list everything that step does
- Trigger: skipping the whole step also froze trails, stowing and sounds.
- Hypothesis: one function had grown several jobs.
- Rule: skip only the costly maths and keep the bookkeeping.
- Evidence: gameee PR #260, the first version against the reworked one.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-186 · 2026-12-26 · A probe that logs before a function's own guard reports doubles that never happened
- Trigger: a wrapped function seemed to record the same first visit twice.
- Hypothesis: the second call was refused inside the function, after the probe had written its line.
- Rule: log the result (state, saved value, page), not the call.
- Evidence: Gameeee 2026-12-26: the page count was 1 while the probe showed 2 calls.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-187 · 2026-12-26 · A terrain way-down formula needs an end, or it cuts into the next hill
- Trigger: one butte lost 31 studs of its height and nobody had touched it.
- Hypothesis: the neighbour's ramp kept lowering the ground past its own foot.
- Rule: limit the formula to its own footprint and assert in a spec that every hill keeps its top.
- Evidence: gameee commit `b4c4b505`: 135 studs instead of 166 before the fix; the spec fails on the old code.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-188 · 2026-12-26 · `Sound.TimePosition` set before `Play()` is honoured
- Trigger: a sound had to start partway through, and it was unclear whether `Play()` would reset the position.
- Hypothesis: `Play()` starts from the current position.
- Rule: set `TimePosition` first, then call `Play()`; no wait or second write is needed.
- Evidence: Gameeee full run, 2026-12-26.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-189 · 2026-12-26 · Read `RenderFidelity` with Lune before you plan mesh LOD work
- Trigger: mesh LOD was planned as a saving, and every mesh was already `Automatic`.
- Hypothesis: the property cannot be judged from the picture or the triangle count.
- Rule: load the place file with Lune and count `RenderFidelity` values first; plan the work only for the meshes that are not `Automatic`.
- Evidence: Gameeee full run, 2026-12-26.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-190 · 2026-12-26 · A page held in front of the camera needs `AlwaysOnTop`
- Trigger: a held page, a `SurfaceGui` on a part near the camera, was covered by the world.
- Hypothesis: without the flag the gui is depth-tested like any surface, so walls and the character cut into it.
- Rule: set `AlwaysOnTop` on a `SurfaceGui` that acts as a held screen.
- Evidence: Gameeee full run, 2026-12-26.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-191 · 2026-12-26 · After lowering terrain or laying flat paving, look at what stood on the grass
- Trigger: lowered ground left foliage floating. A flat paving part just above grass terrain showed grass through it.
- Hypothesis: placed props do not move with the terrain, and decorative grass is taller than the gap.
- Rule: move or remove the foliage over every lowered area, and repaint the terrain under flat paving to a material without grass. See L-170 for flat props on slopes.
- Evidence: Gameeee full run, 2026-12-26.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-192 · 2026-12-26 · Build the map once, save it, and open that file in later windows
- Trigger: every new test window rebuilt the same map before any test could start.
- Hypothesis: the builder's output was never kept.
- Rule: save the built place under its own name and copy that file for each new window; rebuild only when the builder or its data changes.
- Evidence: Gameeee full run, 2026-12-26.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-193 · 2026-12-26 · Processes from a two-client test can outlive Stop and Close
- Trigger: three test processes were still running after the windows were stopped and closed.
- Hypothesis: the test server and clients are separate processes that the Edit window does not end.
- Rule: note the process ids when you start a two-client test; afterwards end only those that are yours and still running.
- Evidence: Gameeee full run, 2026-12-26.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-194 · 2026-12-26 · A distance cull by part size makes models of small parts vanish
- Trigger: models with no part over 20 studs, kept in a `FarCull` folder, disappeared on phones past 250 studs.
- Hypothesis: the cull decides by part size, so a large model built from small parts counts as small.
- Rule: before putting a model in that folder, check its largest part; keep landmarks built from small parts out of it.
- Evidence: Gameeee full run, 2026-12-26.
- Scope: repo:jackon-jn/gameee
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-195 · 2026-12-26 · Test "hidden" cutting geometry from where players walk
- Trigger: geometry that cuts into something counted as hidden after a look from the builder's viewpoint only.
- Hypothesis: what hides it from one side does not hide it from the path.
- Rule: also look from the walking routes, at head height, before calling it hidden.
- Evidence: Gameeee full run, 2026-12-26.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-196 · 2026-12-26 · `Terrain:FillCylinder` fills every voxel it touches to the brim, so water stands up to 4 studs too high
- Trigger: a village pond asked for its surface at y 42 and got it at 44. Two boats were under water and the bank made a raised lip. Every check outside Studio was green, because the replay used the numbers in the script.
- Hypothesis: `FillCylinder` writes occupancy 1 into each voxel it touches. `FillBlock` writes the true share. The drawn water surface is the voxel's floor plus 4 times its occupancy.
- Rule: end a bank at a multiple of 4, and after `FillCylinder` with water set the surface layer's occupancy to (surface - floor) / 4, or pour with `FillBlock`. Then raycast with `IgnoreWater = false` and compare the hit height with the number in the script. Do this before rocks go in: the legacy `WriteVoxels` drops water from cells that also hold solid (L-086).
- Evidence: gameee PR #325: raycasts gave 44.0 before the fix and 42.0 after it in the pond, both arms and the fall's pool.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-197 · 2026-12-26 · Before a day or night picture in a fresh Play, end the first arrival and the title screen
- Trigger: a picture set to 10:00 came out dark, and an earlier one stayed at 16:30 whatever the test clock said.
- Hypothesis: a new player's `FirstArrival` attribute holds the clock at the arrival hour, and `InTome` (title book still open, even when its GUI is hidden) keeps the dim indoor light.
- Rule: set `FirstArrival` to false on the server and `InTome` to false on the client, wait about 6 s, then read `Lighting.ClockTime` and `Lighting.Brightness` (about 2.6 by day, 0.6 with the book open) before the capture.
- Evidence: gameee PR #325: Brightness 0.6 with the book open, 2.6 six seconds after the change, same camera.
- Scope: repo:gameee
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-198 · 2026-12-26 · A small waterfall reads as water from streaks and foam, not from strips or see-through sheets
- Trigger: opaque strips looked like planks leaning on the rock, and thin transparent sheets looked like panes of glass.
- Hypothesis: any flat part shows its straight edges at walking height.
- Rule: use one invisible carrier part with an emitter (`VelocityParallel`, `Squash` -2, `LightInfluence` 1, `LightEmission` 0.1, rate 25) and foam discs where it lands. Judge it at walking height by day and at night. Cut a niche into the rock first, since Studio draws terrain rock up to a voxel fatter than the numbers.
- Evidence: gameee PR #325, day and night pictures from the path.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

<!-- Example (delete once you have a real entry):
### L-001 · 2026-10-10 · One-line lesson in plain words
- Trigger: what happened, with dates or counts
- Hypothesis: why
- Rule: the shortest instruction that prevents the trigger
- Evidence: C-20261010-1, T-20261010-1, confirmed 2026-10-10
- Scope: skill | repo:<slug> | env:<name> | global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-10-10
-->

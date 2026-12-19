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

### L-008 · 2026-10-11 · screen_capture is black or all white while Studio is minimised, and leaves SurfaceGuis out
- Trigger: every capture came back as a blank dark viewport after the user minimised Studio; restoring the window (without focus) fixed it. On 2026-12-18 the same minimised window gave all-white captures instead. A sign's SurfaceGui text was missing from every capture although `GetChildren` listed the guis and a plain screenshot of the Studio window showed the text.
- Hypothesis: the tool reads Studio's own viewport, which does not render while minimised and draws world GUIs in a pass the capture skips.
- Rule: if captures are blank (black or white), check whether the Studio window is minimised and restore it with `ShowWindow(hwnd, SW_SHOWNOACTIVATE)` (put it back with `SW_SHOWMINNOACTIVE` afterwards); to check SurfaceGui or BillboardGui content, set `workspace.CurrentCamera.CFrame` with execute_luau and screenshot the window instead.
- Evidence: live session 2026-10-11 (restore-without-focus and window-screenshot helpers); Gameeee 2026-12-18: white captures, `ShowWindow(hwnd, 4)` on the minimised Studio window, the next capture showed the scene
- Scope: global (Windows)
- Status: active · helpful 3 · harmful 0 · last_confirmed 2026-12-19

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
- Rule: in Edit mode read the AbsolutePosition of the widget's TextButton and TextBox with `execute_luau`, then click with `user_mouse_input` and `plugin_gui_id` `edit_user_RojoManagedPlugin.rbxm_Rojo <plugin version>`: the installed Studio plugin's version, not the CLI's (`Rojo 7.7.1` on 2026-12-10; `Rojo 7.8.0` after `rojo plugin install` with Rojo 7.8.0). Click Okay on an old error panel first. No Accept prompt appeared for a sync into a matching tree.
- Evidence: live session 2026-12-10 (Windows, Rojo 7.7.1); the plugin names its widget `"Rojo " .. Version.display(Config.version)` (rojo-rbx/rojo `plugin/src/App/init.lua`, v7.7.1 and v7.8.0)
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
- Rule: set the camera with `execute_luau` in the Client DM instead of passing `camera_position` in Play. Do not wait on a timed-out capture: move on, or retry once after stopping Play. Measure timings with `os.clock` on the server, not by feel. Before any frame-time read, focus Studio: on Windows `(New-Object -ComObject WScript.Shell).AppActivate(<studio pid>)` in PowerShell (2026-12-17: 15 fps unfocused, 42 fps focused in the same view).
- Evidence: live session 2026-12-10 (Windows)
- Scope: env:windows
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-17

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
- Rule: for a game GUI button, find its path with execute_luau (Client) and click with `user_mouse_input` `instance_path: "LocalPlayer.PlayerGui.<Gui>.<...>"`. Leave `Lighting.Technology` out of read scripts. `screen_capture` during Play shows the client view with its GUI, which works as UI evidence.
- Evidence: lead session 2026-12-10: an instance_path click on `CharacterCreator.Content.Footer.Confirm` closed the creator (capture UI_ColdJoin_HUD2)
- Scope: env:windows
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-10

### L-028 · 2026-12-15 · execute_luau puts the camera type back when its call ends, even when game code changed it
- Trigger: a Client call that waited for an intro to finish left the camera Scriptable after the intro had handed it back (Custom). The console said "The execute_luau changed camera type. Resetting from Enum.CameraType.Custom back to Enum.CameraType.Scriptable". The camera then stopped following the character, and a photo prompt 3.5 studs away never showed (off screen, see L-009).
- Hypothesis: the Assistant's execute_luau saves `CameraType` at the start of a call and restores it at the end, whoever changed it in between.
- Rule: never keep one execute_luau call open across a scripted camera change (intro, cutscene, travel); wait for it with short separate calls. To set the camera type yourself, do it in `task.delay(0.5, ...)` so it runs after the call. If a prompt or view check fails, read `CameraType` and the console for that line first.
- Evidence: Gameeee playtest 2026-12-15: after `task.delay` set Custom, PromptShown fired and E opened photo mode (caption "Day 1 · Clear skies · The Diver's Leap")
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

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
- Evidence: Gameeee 2026-12-17, AudioMix cue volumes set from the measured table (QuestChime 2.5, StoneCreak 0.12, Hit 0.35).
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-17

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
- Rule: ignore require errors from the hook on files outside the session repo; run that repo's own stylua, selene, `rojo sourcemap` and `luau-lsp analyze` from its folder before calling it clean.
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
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-12-19

### L-043 · 2026-12-18 · Teleport the player from the Client DM, not the Server DM
- Trigger: in a Gameeee playtest on 2026-12-18, setting `HumanoidRootPart.CFrame` from the Server DM returned the new position. The Client DM then read the character still at spawn, so the zone mood under test never applied. One later client teleport, made while the join flow was still running, was undone the same way.
- Hypothesis: the client owns its character's physics, so the client's replicated position overwrites a server-side CFrame. The join flow (intro, spawn) can also move the character again after an early teleport.
- Rule: in a playtest, move the local character in the Client DM, set `HumanoidRootPart.Anchored = true` to hold it, and read the position back after the wait. Stream the area in first from the Server DM with `player:RequestStreamAroundAsync(pos)`.
- Evidence: Gameeee 2026-12-18: after the server teleport, the client read the character at 60, 48, 60 and the zone stayed DawnMeadow. After a client teleport with anchoring, it read -2880, 130, 330 and the Noctis night values applied (Ambient #4B5082).
- Counter-evidence (2026-12-19, harmful): in Gameeee the client `PivotTo` was undone by the game's own server-side boundary guard (Frontier), which snaps the player back. A Server DM `player.Character:PivotTo(...)` held once the guard's bypass attribute (`FrontierBypass`) was set and `RequestStreamAroundAsync` had run: the server read 1700, 150.6, -1700, and the client's minimap and capture showed that area. So a game guard can undo either side's move. Look for one in the server code first, set its bypass, and always confirm the position in the Client DM.
- Scope: global
- Status: active · helpful 1 · harmful 1 · last_confirmed 2026-12-19

### L-045 · 2026-12-19 · Walk the test character with PathfindingService waypoints, not one MoveTo
- Trigger: in a Gameeee lift test, `Humanoid:MoveTo(platformCentre)` stopped at a railing beside the platform, so the ride started without the player. A single straight MoveTo from spawn to a far station also hit walls.
- Hypothesis: `MoveTo` walks a straight line and gives up after 8 s when it is blocked. It does not route around railings or through gaps.
- Rule: when a playtest checks that a player can walk somewhere, compute a path in the Client DM with `PathfindingService:CreatePath({AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4})`. MoveTo each waypoint in turn, with `MoveToFinished` and a timeout, and jump on the `Jump` waypoint action. Paths across thousands of studs fail with "path request is too long". For those, teleport near the target (see L-043), then pathfind the last stretch.
- Evidence: Gameeee 2026-12-19: the path from spawn to the Sky Lift station took 26 waypoints in 5.8 s. After pathfinding onto the platform, the player rode with it at a relative offset of (0.4, 3.7, 1.0). All three lifts passed this way.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-19

### L-044 · 2026-12-18 · A narrow Rojo sync can add a second script next to the one already in the place; check for duplicate names after each sync
- Trigger: a narrow sync project (`$ignoreUnknownInstances` at every level) gained a new `$path` for the client Waystones module. After Connect, the place held two `Waystones` ModuleScripts side by side: the old one (14,344 bytes) and the synced one (14,686).
- Hypothesis: Rojo adopts an existing instance only when it is already in its tree. With `$ignoreUnknownInstances`, a same-named script it did not create stays "unknown", so Rojo adds its own copy beside it. `require` then picks either one.
- Rule: after every narrow or partial sync, list children with the same Name and ClassName under each synced parent in `execute_luau`. Destroy the copy whose fingerprint does not match the branch (see L-041), then check again before playtesting.
- Evidence: Gameeee 2026-12-18: the old copy was destroyed. A rescan found no other duplicates, and all 8 synced fingerprints matched the branch.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-18

### L-046 · 2026-12-19 · A black shape filling part of a capture can be the camera inside a small part; raycast from the camera before blaming a mesh
- Trigger: every capture from one camera position near a waystone showed a black quad over the lower half of a distant tree. Hiding the suspect crown mesh, swapping its material and turning off the client code changed nothing. Four captures and a wrong theory ("the crown mesh renders black") were spent first.
- Hypothesis: `camera_position` was inside a thin rune part of the waystone obelisk. Its back faces cull, but the inner faces facing away from the camera draw as a dark quad.
- Rule: when part of a capture is solid black or one flat colour that no setting changes, raycast in `execute_luau` from the camera position toward the look-at point (and a few nearby directions). A hit at a distance near 0 means the camera is inside geometry: move it a few studs, away from small parts, and capture again before investigating the scene.
- Evidence: Gameeee 2026-12-19: the raycast from (1900, 150, 1940) hit `HRune` parts of the RuneObelisk at t ≈ 0; at (1886, 152, 1926) the quad was gone and the tree drew whole.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-19

### L-047 · 2026-12-19 · `Humanoid:Move` from the Client DM does nothing in a playtest; use `MoveTo`
- Trigger: in a Gameeee shaft test, six scripted walks called `Humanoid:Move(direction)` every frame for 4 s. Every character ended exactly where it started, so the first round looked like six passes.
- Hypothesis: the default PlayerModule ControlModule calls `Humanoid:Move` with the player's (empty) input every frame and overwrites the script's call. `MoveTo` sets a walk target, and the empty input does not overwrite it.
- Rule: walk the test character with `MoveTo`, or with pathfinding waypoints (see L-045), never with `Move`. Always log how far it actually moved: a walk that never moved must count as a failed test, not as "blocked".
- Evidence: Gameeee 2026-12-19: with `Move`, the end distances equalled the start distances (16.0, 17.7, 15.0, 25.0). With `MoveTo`, the same six runs walked up to the rails and stopped at 11.5-11.9 from the centre.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-19

### L-048 · 2026-12-19 · Blockcast and Shapecast stop at 1,024 studs; chunk longer casts
- Trigger: a hole scan called `workspace:Blockcast(cf, size, Vector3.new(0, -2000, 0), params)` and errored. The scan then had to be rerun.
- Hypothesis: the shape casts (`Blockcast`, `Spherecast`, `Shapecast`) refuse a direction longer than 1,024 studs.
- Rule: keep a shape-cast direction at most 1,000 studs long. For a deeper drop, cast again from the end of the last cast, or use `Raycast`, which still worked with the 1,500-stud downward rays in the same session.
- Evidence: Gameeee 2026-12-19: the cast at 2,000 errored. The same cast at 1,000 and at 300 ran.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-19

<!-- Example (delete once you have a real entry):
### L-001 · 2026-10-10 · One-line lesson in plain words
- Trigger: what happened, with dates or counts
- Hypothesis: why
- Rule: the shortest instruction that prevents the trigger
- Evidence: C-20261010-1, T-20261010-1, confirmed 2026-10-10
- Scope: skill | repo:<slug> | env:<name> | global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-10-10
-->

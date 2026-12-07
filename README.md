# Roblox game (name TBD)

A two-person Roblox project. The code lives in this repo. The world (map, lighting, UI built in Studio) lives in the shared Roblox place.

## Who owns what

| What | Lives in | How you change it |
|---|---|---|
| Scripts (`src/`) | this repo | edit the files, sync with Rojo; never edit them inside Studio |
| Map, lighting, terrain, UI built in Studio | the shared place (Team Create) | edit in Studio together |
| RemoteEvents | server code | created at startup, never placed by hand |

## One-time setup

1. Accept the GitHub invite, then `git clone https://github.com/jackon-jn/roblox.git`.
2. Install [Rokit](https://github.com/rojo-rbx/rokit), then run `rokit install` in the repo. It installs the pinned Rojo, StyLua, Selene, luau-lsp and Lune.
3. Install the Rojo plugin into Studio: `rojo plugin install`.
4. Download the Roblox type definitions (gitignored):
   `curl -sSfL https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau -o globalTypes.d.luau`
5. **Roblox access.** Both of you must complete Roblox's age check (ID or face estimate) before Team Create lets you work together. You must also be Roblox friends. The owner then opens the place in Studio, clicks **Collaborate**, searches for the friend, sets **Edit** and clicks **Save**. The friend opens it from the [Creator Dashboard](https://create.roblox.com/dashboard/creations) → the game tile → **Edit in Studio**.
6. **Your own dev place.** Rojo must never sync into the shared place, so each of you makes a dev place. Open the shared place, then **File → Publish to Roblox As…**, pick this game, choose **Add as a new place** and name it `<your name> dev`.
7. Editor: VS Code with the *Luau Language Server* and *StyLua* extensions, or Claude Code. Claude Code loads `CLAUDE.md`, the project skills and a check hook on its own. The hook needs `jq` installed.

## Daily loop

1. `git switch main && git pull`, then `git switch -c <your-name>/<topic>`.
2. If the shared map changed, refresh your dev place. Open the shared place, then **Publish to Roblox As…** and pick your dev place.
3. Open your dev place, run `rojo serve` and click **Connect** in the Rojo plugin.
4. Before you push, run `stylua src && selene src && lune run test`.
5. Push and open a pull request. CI runs the same checks. Merge when it's green, and keep branches to a day or two.
6. If your feature needs a change in the shared place (a part, a UI screen), say so in the PR.

## Rules that prevent lost work

- Never run Rojo against the shared place. Two Rojo sessions in one place overwrite each other's scripts.
- Only one person edits a script at a time. If you're both on one system, split it into separate files.
- Never push straight to `main` or force-push it. Use `git revert` for anything already pushed.
- Never commit API keys or `.ROBLOSECURITY` cookies. A leaked cookie lets someone take over the Roblox account.

## Commands

```sh
rojo serve                 # sync src/ into your dev place
rojo sourcemap -o sourcemap.json
lune run test              # headless specs
stylua src                 # format
selene src                 # lint
```

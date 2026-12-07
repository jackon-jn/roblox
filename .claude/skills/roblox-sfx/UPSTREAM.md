# Upstream

- Source: https://github.com/SyphoDev-yt/roblox-ai-skills, `skills/roblox-sfx`, commit `5aad881d1e6553cc3671ad549fdf01b8191bdc37` (reviewed and copied 2026-11-24; the installer was not run).
- Licence: SyphoDev free licence (LICENSE.txt in the repo): free use in our own games, commercial included; no resale; credit the SyphoDev YouTube channel if shared.
- Review: the scripts use only the Python standard library. The one network call is `find_sfx.py` -> `apis.roblox.com/toolbox-service` (unauthenticated search, no key, no cookie, sends only the search words). The generated Luau clears only its own `SoundService.SFXProbe` and `SoundService.SFX` folders.

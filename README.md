# Identity Spoof — Hardened + work.ink Key System

Roblox executor script (Luau) that spoofs player identity / appearance and includes a proper work.ink token keygate.

**Key link already set:** `https://work.ink/3fjA/over`

## How it works

1. Script opens → key gate appears with the link above.
2. User visits the link, generates a token, pastes it.
3. Script validates via public endpoint:
   `GET https://work.ink/_api/v2/token/isValid/{TOKEN}`
4. On success the main UI unlocks and the token is stored in `getgenv()` for the session.

## Optional

In `IdentitySpoof.lua`:

```lua
local ONE_TIME_KEY = false   -- set true to consume the token on first use
```

## Controls

- **RightControl** or **Insert** — toggle UI
- Apply by User ID or username
- Toggle individual assets
- Limiteds tab
- Premium / Verified hooks

Repo: https://github.com/overeatenn/identity-spoof-hardened

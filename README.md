# Identity Spoof — Hardened + work.ink Key System

Roblox executor script (Luau) that spoofs player identity / appearance and includes a proper work.ink token keygate.

## Setup

1. Go to [work.ink dashboard](https://dashboard.work.ink) and create a link with destination `https://work.ink/token`.
2. Copy the short link (e.g. `https://work.ink/123/example`).
3. Open `IdentitySpoof.lua` and replace:
   ```lua
   local KEY_LINK = "https://work.ink/YOUR_LINK_HERE"
   ```
   with your actual short link.
4. (Optional) Set `ONE_TIME_KEY = true` if you want tokens to be deleted after first successful validation.

## How the key system works

- User opens the script → key gate appears.
- They visit your `KEY_LINK`, complete the flow, receive a token (UUID).
- Paste the token → script calls the public endpoint:
  `GET https://work.ink/_api/v2/token/isValid/{TOKEN}`
- On `valid: true` the main UI unlocks and the token is stored in `getgenv()` for the session.

No API key is ever placed in the client script (as required by work.ink).

## Controls

- **RightControl** or **Insert** — toggle UI
- Apply identity by User ID or username
- Toggle individual assets on/off
- Limiteds tab for common limited items
- Premium / Verified badge hooks

## Notes

- Client-side only. Appearance and name spoofing is local.
- `hookmetamethod` for MembershipType / verified badge is also local.
- Original UI base by urluvwasenough, hardened and given real work.ink validation.

Repo: https://github.com/overeatenn/identity-spoof-hardened

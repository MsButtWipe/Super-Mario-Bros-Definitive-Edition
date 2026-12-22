# Butt Wipe Accounts

One account for every Definitive Edition game. Written 2026-12-22.

The player makes an account once, in any of the games, and logs in to it in the others. Each game keeps its own save, leaderboards and achievements in it. Nothing is mixed between games.

- Server: `https://msbuttwipe.pages.dev/v1`. The address is from when only Super Mario Bros used it. Players never see it.
- Its code is in `Source/Server` of Super Mario Bros Definitive Edition. There is only this one server. Don't make another one or copy its code into other games.
- Ready-made code for Windows C++ games: `ButtWipeAccounts.h` (its original is `Source/Server/clients/` there). It is tested as 32-bit and 64-bit.
- For Godot games in GDScript, copy from `AccountManager.gd` and `AccountMenu.gd` there. C# games can use `Rfc2898DeriveBytes.Pbkdf2` and `HttpClient`.

## In the game

- The menu entry is always **Account**, on the title screen (under Extras if the game has it). It never changes to the player's name.
- The screen it opens is titled **Butt Wipe Accounts**.
- Signed out: Log In, Create Account, Forgot Password, Back.
- Signed in: the player's name as the title, then Sync Now, Log Out, Delete Account, Back.
- After creating an account or using Forgot Password, show the recovery code with Copy Code and I Have Saved It. It is shown only once, and there is no email to fall back on.
- Delete Account asks for the password and a second press, and says that it deletes the account in **every** Definitive Edition game. Progress on the device stays.
- Everything works with mouse, keyboard and controller, so there is an on-screen keyboard too.
- The game must be fully playable signed out and offline. Never make the player wait for the server while playing.

## Names of the games

`smb` Super Mario Bros, `smb2` Super Mario Bros 2, `smb3` Super Mario Bros 3, `sml` Super Mario Land, `sml2` Super Mario Land 2, `jungle` Rayman Jungle Run, `fiesta` Rayman Fiesta Run, `rayman2` Rayman 2, `adventures` Rayman Adventures, `mini` Rayman Mini, `ctr` `ctre` `ctrtt` the three Cut the Rope games.

Another game has to be added to `GAMES` in `Server/src/index.js` first.

## Rules

- Names have 3 to 16 letters, digits, `-` or `_`. Capitals don't matter when logging in.
- Passwords need at least 8 characters. The game checks this, because the server never sees the password.
- The password is never sent or stored. The game sends a key made from it:
  PBKDF2, HMAC-SHA256, 100000 rounds, 32 bytes, as 64 small hex letters. The salt is the text `smbde:` followed by the name in small letters.
  **Every game must use exactly this**, `smbde:` included, or the account won't work in the other games.
- After signing in, keep only the name and `token` with the game's own saves. A token lasts 180 days. Never put it in a log.
- Send it as the header `Authorization: Bearer <token>`.

## Calls

Everything is JSON. Errors look like `{"error": "wrong_login"}`.

| Call | Send | Get |
|---|---|---|
| `POST /signup` | `username`, `key` | `username`, `token`, `recovery_code` |
| `POST /login` | `username`, `key` | `username`, `token` |
| `POST /recover` | `username`, `recovery_code`, `new_key` | `username`, `token`, a new `recovery_code`. Signs out every device |
| `POST /logout` | | nothing |
| `POST /delete-account` | `key` | nothing |
| `GET /account` | | `username`, `games` with `game` and `updated_at` |
| `GET /games/<game>/save` | | `revision`, `data`, `updated_at`. Revision 0 means nothing is saved yet |
| `PUT /games/<game>/save` | `base_revision`, `data` | the new `revision` |
| `POST /games/<game>/scores` | `board`, `score`, `time_ms` | `best`: whether it beat the player's own best |
| `GET /games/<game>/scores?board=<board>` | | `scores`: the ten best, each with `username`, `score`, `time_ms` |
| `POST /games/<game>/achievements` | `ids`, up to 100 numbers from 0 to 999 | `ids`: everything unlocked. Send an empty list to only ask |

Errors: `bad_username`, `username_taken`, `wrong_login`, `wrong_recovery`, `signed_out`, `newer_save`, `too_large`, `too_many_attempts` (with `retry_after` seconds), `bad_request`, `not_found`, `server_error`. A game adds `offline` when there is no answer.

## Saves

- `data` is one text of up to 1 MB per game. Pack the save files into one piece, compress it, and send it as base64. Only the game itself reads it.
- Keep the `revision` last seen on this device, and send it as `base_revision`. If another device saved in between, the answer is `newer_save` and nothing is changed.
- When both the device and the account have new progress, ask the player which one to keep. Never choose for them.
- Before replacing progress on the device, keep a backup of it. Only do it on the title screen, never during a level.
- Check names inside a downloaded save before writing files, so nothing can land outside the save folder.

## Leaderboards and achievements

- A higher `score` wins. With the same score, the shorter `time_ms` wins. For boards that only count time, always send score 0.
- `board` is up to 32 letters, digits, `-` or `_`, such as `1-4`. Use the same names in every version of a game.
- Everyone with an account can see the names on the boards.
- Only send runs and achievements made while signed in to that account.

## Online rooms

The same server runs rooms for playing online (`Server/src/room.js`). They need no account.

- `POST /v1/games/<game>/rooms` makes a room and returns `{"room": "BCDFG"}`.
- `GET /v1/games/<game>/rooms/<code>` says whether it can be joined (`no_room`, `room_full`). The same address as a WebSocket joins it.
- First send `{"t":"hello","name":"..."}`. Then `{"t":"p","d":{...}}` passes any small object about yourself to the others, and `{"t":"say","text":"..."}` is chat.
- You get `welcome`, `join`, `leave`, `p` and `say`, each with the player's `id`.
- Send the plain text `ping` every 10 seconds. Silent players are dropped after about 40 to 70 seconds.
- Up to 8 players, 1,000 characters a message and 40 messages a second. Send about 10 a second, and only when something changed: Cloudflare's free plan has a daily limit.
- An empty room is forgotten after about two to four minutes, so a lost connection can come back.
- Everything received comes from someone else's game, so check it before using it.

In this game: `Scripts/Classes/Singletons/OnlinePlay.gd`, `Scripts/Parts/OnlineStandIn.gd` and `Scripts/UI/OnlineMenu.gd`.

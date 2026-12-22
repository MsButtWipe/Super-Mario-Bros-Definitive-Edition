# Settings standard for the Definitive Edition games

Every Definitive Edition game offers the same settings, with the same names, in the same order, with the same choices.
Settings that only make sense in one game come on top of that.

Reference: Super Mario Bros Definitive Edition, where all of this is built. Written 2026-12-22.

## Rules

1. **Same options, separate values.** Each game saves its own settings in its own folder. Nothing is copied or synced between games.
2. Use the names, order, choices and defaults below exactly. Capitals are up to the game's font.
3. Leave out an option only if the game or device can't do it (see "When to leave something out"). Never show one that does nothing.
4. A game's own options go after the shared ones in the section where they fit, or under Gameplay and Difficulty.
5. Every option works with **mouse, keyboard and controller**, and by touch on phones.
6. A change shows at once, is saved when the menu closes, and is still there after a restart.
7. The same settings menu opens from the title screen and from the pause menu.

## Sections, in this order

Video, Audio, Visuals, Resource Packs, Gameplay, Difficulty, Keyboard, Controller, Mouse, Data.

Leave out a section that would be empty.

## Video

| Name | Choices | Default | Saved as |
|---|---|---|---|
| Language | every language the game has | English | `game/lang` |
| Mode | Windowed, Maximized, Borderless, Fullscreen | Windowed | `video/mode` 0-3 |
| Size | the picture shapes the game can show; the last is Unlocked (fills any window) | the original shape | `video/size` |
| Rendering | Pixelated, Smooth | Pixelated | `video/visuals` 0-1 |
| Scaling | Integer, Fractional | Integer | `video/scaling` 0-1 |
| VSync | Off, On | On | `video/vsync` 0-1 |
| Framerate Limit | Unlimited, 60fps, 120fps, 144fps, 240fps | Unlimited | `video/frame_limit` 0-4 |
| Visible FPS | Off, On | Off | `video/show_fps` 0-1 |

- Size in the 8-bit Mario games: NES (256x240), Special (320x240), 16:9 (426x240), Unlocked.
- The window's own size is remembered as `video/window_size`, without a row in the menu.
- On phones, Size starts as Unlocked and Scaling as Fractional.
- Rendering and Scaling are only for pixel art games.

## Audio

| Name | Choices | Default | Saved as |
|---|---|---|---|
| Master | 0 to 10 | 10 | `audio/master` |
| Music | 0 to 10 | 10 | `audio/music` |
| SFX | 0 to 10 | 10 | `audio/sfx` |
| Extra SFX (sounds when moving through menus) | Off, On | Off | `audio/extra_sfx` 0-1 |
| Menu BGM (music on the title screen) | Off, On | Off | `audio/menu_bgm` 0-1 |
| Audio when not focused | Off, On | On | `audio/when_not_focused` 0-1 |

- Volume moves in 11 steps, from silent to full.
- "Audio when not focused: Off" silences the game while another window is in front.

## Visuals

| Name | Choices | Default | Saved as |
|---|---|---|---|
| Text Shadows | Off, On | On | `visuals/text_shadows` 0-1 |

The rest of this section depends on the game.

## Resource Packs

For games with mods. In this order: Open Folder, Refresh List, then the list. Selecting a pack turns it on or off, and the number shows the loading order.
Saved as `visuals/resource_packs`, a list of folder names with the strongest first.

## Difficulty

| Name | Choices | Default | Saved as |
|---|---|---|---|
| Infinite Lives | Off, On | Off | `difficulty/inf_lives` 0-1 |

Only for games with lives. The rest depends on the game.

## Keyboard and Controller

- **Controller** starts with **Deadzone**, 0 to 10, default 5 (half way), saved as `controller/deadzone`. Even at 0, a resting stick must never count as held.
- Then one row per action. Each has **two** slots; left and right choose the slot, accept starts listening, and Escape clears it.
- For a platform game, in this order: Jump, Run, Action, Left, Right, Up, Down, Accept, Back, Pause. Other games list their own actions and end with Accept, Back, Pause.
- The last row is **Reset bindings**. It only resets the section it is in. F5 does the same.
- Show button names for the connected controller: Xbox, Nintendo or PlayStation.

| Action | Keyboard | Controller |
|---|---|---|
| Jump | Z | A, B |
| Run | X | X, Y |
| Action | X | X, Y |
| Left, Right, Up, Down | arrow keys | left stick |
| Accept | Z | A |
| Back | X | B |
| Pause | Escape | Start |

## Mouse

Not shown on phones and tablets.

| Name | Choices | Default | Saved as |
|---|---|---|---|
| Use in menus | Off, On | On | `mouse/menus` 0-1 |
| Point to select | Off, On | On | `mouse/hover` 0-1 |
| Right click | Nothing, Back | Back | `mouse/right_click` 0-1 |
| Wheel | Off, Normal, Reversed | Normal | `mouse/wheel` 0-2 |
| Play levels | Off, On | On | `mouse/play` 0-1 |
| Jump | Left button, Right button | Left button | `mouse/play_buttons` 0-1 |
| Run | Other button, Point far | Other button | `mouse/play_run` 0-1 |
| Stop from cursor | Near, Normal, Far | Normal | `mouse/play_distance` 0-2 |
| Cursor | System, Arrow, Glove | System | `mouse/cursor_style` 0-2 |
| Cursor size | 1, 2, 3, 4 | 2 | `mouse/cursor_size` 0-3 |
| Cursor colour | White, Red, Green, Yellow, Blue | White | `mouse/cursor_colour` 0-4 |
| Hide when still | Never, 2 seconds, 5 seconds | Never | `mouse/hide_idle` 0-2 |
| Hide in levels | Off, On | On | `mouse/hide_play` 0-1 |
| Keep in window | Never, Full screen, Always | Never | `mouse/confine` 0-2 |

How it behaves:

- **Use in menus** Off ignores the mouse in menus. Touching a screen still works.
- **Right click** never quits the game, not even from the first menu.
- **Play levels** in a platform game: the first click in a level takes over. The character walks toward the cursor and stops near it. One button jumps, the other runs. The wheel turned up means Up, for doors and vines. The middle button means Down. Pressing a key or controller button that controls the character gives control back.
- **Stop from cursor** is 6, 14 or 30 pixels in the 8-bit games. Scale it to the game.
- **Cursor size** and **Cursor colour** only affect Arrow and Glove.
- **Hide in levels** hides the cursor while playing without the mouse. It returns as soon as the mouse moves.
- Games already played with the mouse, such as Cut the Rope, leave out Play levels, Jump, Run and Stop from cursor.
- Games with other actions keep the same idea and rename Jump and Run to their own two main actions.

## Data

In this order, after any rows for deleting progress:

| Name | What it does |
|---|---|
| Reverify ROM | Only for games that use a ROM: checks it again |
| Back up saves | Copies all saves to `backups/saves-<date>-<time>` in the game's data folder, then says "Saves backed up" or "Backup failed" |
| Reset settings | Asks "Reset settings: sure?" and needs a second press, then says "Settings reset" |
| Open data folder | Opens the folder with saves and settings. Not on phones |

Reset settings never touches saves, the chosen save slot, the language, or which resource packs are on.

## Shortcuts

F11 or Alt+Enter: Fullscreen. F5 in Keyboard or Controller: Reset bindings.

## When to leave something out

- **Phones and tablets:** Mode, Audio when not focused, the Mouse section and Open data folder.
- **No pixel art:** Rendering and Scaling.
- **No lives, no mods, one language, no ROM:** the option or section for it.
- **A patched original game that can't do something safely:** leave it out and write down why in that project.

## How values are saved

New games: a `settings.cfg` or `.ini` in the game's own data folder, with the section and key from the "Saved as" columns. `video/mode` means key `mode` in section `[video]`. Choices are saved as numbers, counting from 0 in the order listed.

Games that already have a settings file may keep their own keys, so that nobody loses their settings. Only the names, order, choices and behaviour in the menu have to match.

A missing or damaged value falls back to its default, and an unknown one is ignored. An update must never reset a player's settings.

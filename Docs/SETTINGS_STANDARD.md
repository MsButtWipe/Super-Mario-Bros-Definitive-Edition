# Settings standard for the Definitive Edition games

This note also covers the file structure, further down.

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

Video, Audio, Visuals, Resource Packs, Gameplay, Moveset, Difficulty, Keyboard, Controller, Mouse, Touch, Data.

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
| Hide phone bars (the notification and navigation bars) | Off, On | On | `video/hide_bars` 0-1 |
| Visible FPS | Off, On | Off | `video/show_fps` 0-1 |

- Size in the 8-bit Mario games: NES (256x240), Special (320x240), 16:9 (426x240), Unlocked.
- The window's own size is remembered as `video/window_size`, without a row in the menu.
- On phones, Size starts as Unlocked and Scaling as Fractional.
- Hide phone bars is only on Android, in place of Mode.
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
| Definitive Edition Sub-Title | Off, On | On | `visuals/subtitle` 0-1 |
| Text Shadows | Off, On | On | `visuals/text_shadows` 0-1 |

- **Definitive Edition Sub-Title** is at the very top. Off hides the "Definitive" sign below the logo of the title screen, and the logo moves to the middle of the free space.

The rest of this section depends on the game.

## Resource Packs

For games with mods. In this order: Open Folder, Refresh List, then the list. Selecting a pack turns it on or off, and the number shows the loading order.
Saved as `visuals/resource_packs`, a list of folder names with the strongest first.

## Difficulty

| Name | Choices | Default | Saved as |
|---|---|---|---|
| Infinite Lives | Off, On | Off | `difficulty/inf_lives` 0-1 |

Only for games with lives.

| Name | Choices | Default | Saved as |
|---|---|---|---|
| Skip cutscenes | Off, On | Off | `gameplay/skip_cutscenes` 0-1 |
| Join in a level | Off, On | Off | `gameplay/join_in_level` 0-1 |

- **Skip cutscenes** leaves out scenes between and after levels, but never the credits, and never in a timed mode, where it would change the times.
- **Computer** (Easy, Normal, Hard, default Normal, saved as `game/battle_level` 0-2) is only in the menu of Super Mario Bros. 35 and says how well the computer players do. **Levels** (Super Mario Bros., Lost Levels, Special, All games, Random, default Super Mario Bros., saved as `game/battle_levels` 0-4) says which game they come from, and online one of the first four is drawn for every round. **Previews** (Off, One player, Everyone, default One player, saved as `game/battle_previews` 0-2) is there as well.
- The menu of a race has its own choices: **Level** (Host picks, Vote between 4, Everyone picks, default Host picks, saved as `game/race_choice` 0-2), the level itself (`game/race_level`), **Computer players** (0-7, default 7, `game/race_bots`) and **Computer** (Easy, Normal, Hard, default Normal, `game/race_strength` 0-2).
- **Join in a level** is for games with several players on one device: pressing Jump on a controller or keyboard side that nobody uses adds that player next to the others, as co-op.
- **Add/Remove Players** in the pause menu does the same without the setting, for up to 8 players, and also lets everyone but the first player leave. It is not there online, while taking turns, or in modes with their own rules.

The rest depends on the game.

## Moveset

Moves and helpers that the original game doesn't have. Every game shows the ones it can offer, and all moves start switched off, so that the game plays like the original.

| Setting | Values | Default | Saved as |
|---|---|---|---|
| Wall Jump | Off, On | Off | `gameplay/wall_jump` 0-1 |
| Ground Pound | Off, On | Off | `gameplay/ground_pound` 0-1 |
| Spin Jump | Off, On | Off | `gameplay/spin_jump` 0-1 |
| Air Twirl | Off, Jump, Spin Jump | Off | `gameplay/air_twirl` 0-2, which button it is on |
| Dive | Off, On | Off | `gameplay/dive` 0-1 |
| Portal gun | Off, On | Off | `gameplay/portal_gun` 0-1 |
| Jump Buffer | Off, Normal, On | Normal | `gameplay/jump_buffer` 0-2 |
| Coyote Time | Off, On | Off | `gameplay/coyote_time` 0-1 |

- They are saved with the Gameplay settings, because some of them were there before this page. Spin Jump and Air Twirl used to be one move, saved as `spin_jump`. Whoever had it on gets both, with the twirl on Jump.
- **Wall Jump**: holding towards a wall while falling slides down it slowly, and Jump kicks off. The edges of the screen are not walls.
- **Spin Jump**: as in Super Mario World, but it breaks no blocks. It is a bit lower than a jump, bounces off spiky enemies, and turns the others and shells into smoke, with only a small bounce unless a jump button is held. With a Fire Flower it throws to both sides.
- **Air Twirl**: Jump once more in the air holds the player up for a moment. Right above the ground, Jump still counts for the next jump. It can also be on the Spin Jump button instead.
- **Ground Pound**: it shows one picture from the start to the landing.
- **Dive**: a leap ahead that beats enemies a stomp would beat, and slides on along the ground. Once until the next landing. Jump ends the slide.
- **Jump Buffer**: Normal is what the chosen physics style has. On remembers a jump for at least 10 steps (60 are a second) before landing, and Off for none.
- **Coyote Time**: a jump still counts for 6 steps after walking off an edge.
- None of them count in races, challenges and marathons, where everyone has the same moves.
- Every character has pictures for each move, in a `<power-up>Moves.png` next to the usual ones. A character from a mod without them uses the closest pictures it has.

| Action | Keyboard | Controller | Mouse | Touch |
|---|---|---|---|---|
| Spin Jump | C | RB | wheel down, or the first side button | its own button |
| Dive | D | LB | wheel up in the air, or the second side button | its own button |

With the controls of the portal game, Spin Jump is C or the right trigger, and Dive is F or the left trigger.

## Keyboard and Controller

- **Controller** starts with **Deadzone**, 0 to 10, default 5 (half way), saved as `controller/deadzone`. Even at 0, a resting stick must never count as held.
- Then one row per action. Each has **two** slots; left and right choose the slot, accept starts listening, and Escape clears it.
- For a platform game, in this order: Jump, Run, Action, Left, Right, Up, Down, Accept, Back, Pause. Other games list their own actions and end with Accept, Back, Pause.
- The first row is **Game**, for a mode that comes from another game with other controls, such as mari0. It starts with the controls of the current game, and switching it changes which ones the page shows. Choosing a game switches to its controls by itself. They are saved as `keyboard_mari0` and `controller_mari0`, and the deadzone is the same for all.
- The last row is **Reset bindings**. It only resets the section and the profile it is in. F5 does the same.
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

mari0 starts with what the original has:

| Action | Keyboard | Controller |
|---|---|---|
| Jump | Space | A |
| Run and Action | Shift | X |
| Left, Right, Up, Down | A, D, W, S | directional pad, left stick |
| Blue and orange portal | left and right mouse button | LB, RB |
| Close portals | R | Y |
| Take cube | E | B |
| Accept | Space, Z | A |
| Back | X | B |
| Pause | Escape | Start |

A game where something is aimed, such as the portal gun of mari0, can always be aimed in three ways, and the last one used counts: with the mouse while the keyboard moves the player, with the right stick, and with a second stick on the touch screen. Its buttons can be changed like all others. There the left and right mouse buttons shoot, even if **Play levels** is off.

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

## Touch

Only on phones and tablets, in place of Mouse.

| Name | Choices | Default | Saved as |
|---|---|---|---|
| Buttons | Off, Without controller, Always | Without controller | `touch/show` 0-2 |
| Show in menus | Off, On | On | `touch/menus` 0-1 |
| Menu layout | Centre, Buttons right, Buttons left | Buttons right | `touch/menu_side` 0-2 |
| Movement | D-pad, Stick, Floating stick | D-pad | `touch/movement` 0-2 |
| Movement size | Tiny, Small, Normal, Large, Huge | Normal | `touch/move_size` 0-4 |
| Button size | Tiny, Small, Normal, Large, Huge | Normal | `touch/button_size` 0-4 |
| Layout | Right-handed, Left-handed | Right-handed | `touch/side` 0-1 |
| Swap A and B | Off, On | Off | `touch/swap` 0-1 |
| Run | Hold, Tap on or off, Always | Hold | `touch/run` 0-2 |
| Run/walk button | Off, On | Off | `touch/run_button` 0-1 |
| Ground pound button | Off, On | On | `touch/pound_button` 0-1. Only there while Ground Pound is on. It also crouches on the ground. With it, Down on the screen doesn't ground pound |
| Jump by tapping | The button, Half the screen | The button | `touch/jump_area` 0-1 |
| Slide A to B | Off, On | On | `touch/slide` 0-1 |
| Diagonals | Off, Normal, Easy | Normal | `touch/diagonals` 0-2 |
| Dead zone | Small, Normal, Large | Normal | `touch/dead_zone` 0-2 |
| Touch area | Small, Normal, Large | Normal | `touch/reach` 0-2 |
| Visibility | 20%, 40%, 60%, 80%, 100% | 60% | `touch/visibility` 0-4 |
| Colour | White, Red, Green, Yellow, Blue | White | `touch/colour` 0-4 |
| Style | Glass, Solid, Outline | Glass | `touch/look` 0-2 |
| Labels | A and B, Jump and Run, None | A and B | `touch/labels` 0-2 |
| Fade when unused | Never, 2 seconds, 5 seconds | Never | `touch/fade` 0-2 |
| Vibration | Off, Light, Strong | Off | `touch/vibration` 0-2 |
| Pause button | Off, On | On | `touch/pause_button` 0-1 |
| Back gesture | Nothing, Pause, back | Pause, back | `touch/back_button` 0-1 |
| Move buttons | opens a screen where every button can be dragged, with Done and Reset | | `touch/moved` |

How it behaves:

- The buttons show every change right away while this section is open, even with Show in menus off.
- **Menu layout** puts the title screen's logo on one side and its entries on the other, as buttons at least 30 pixels high in the 8-bit games. The pause menu gets big buttons too. Centre is the original look.
- **Floating stick** appears under the thumb anywhere on its half of the screen, and follows a thumb that goes too far. In menus it stays in its place.
- **Run: Always** and **Tap on or off** only run. B still does its other action, such as throwing.
- **Run/walk button** adds a button of its own that switches between running and walking, for games where one button both runs and does something else.
- **Every menu has a Back button** in the top corner, on every touch device, even with Show buttons or Show in menus off. Only the first menu has none, because there is nothing to go back to. It goes away when a controller is connected.
- iPhones and iPads have no Back button or gesture, so the pause button always stays on the screen in levels there, even with Show buttons off.
- Buttons and menus stay clear of a notch or camera on both iOS and Android.
- **Pause button** and **Back gesture** are only on Android. The pause button stays when Back does nothing.
- Dragged places are kept as a distance from the normal place, so they survive another screen size.
- Tapping menus works whatever is chosen here. A finger scrolls long lists, and only a finger that didn't move counts as a tap.
- Games with other actions rename Jump and Run to their own, and leave out what doesn't fit them.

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
- **Browsers:** Open data folder and updates. Back up saves becomes a download, folders for packs and levels become a file to choose, and copying the import over Wi-Fi/LAN is left out, because a page can't look for other devices. Wi-Fi/LAN play finds the others through a list on the internet instead (`WifiList.gd`).
- **No pixel art:** Rendering and Scaling.
- **No lives, no mods, one language, no ROM:** the option or section for it.
- **A patched original game that can't do something safely:** leave it out and write down why in that project.

## How values are saved

New games: a `settings.cfg` or `.ini` in the game's own data folder, with the section and key from the "Saved as" columns. `video/mode` means key `mode` in section `[video]`. Choices are saved as numbers, counting from 0 in the order listed.

Games that already have a settings file may keep their own keys, so that nobody loses their settings. Only the names, order, choices and behaviour in the menu have to match.

A missing or damaged value falls back to its default, and an unknown one is ignored. An update must never reset a player's settings.

## File structure

Every game uses the same folder structure where possible, or a similar one where the game doesn't allow it.

The project folder:

```
<Game> Definitive Edition/
  SETTINGS_STANDARD.md      this note
  Original/                 the untouched original game or source, never edited
  Source/                   everything that gets edited, and the git repository
    Docs/                   notes, plans and findings
    Tests/                  automatic tests
    Server/                 online parts, if the game has any
  Tools/                    build, test and packing scripts, and their logs
  Exports/                  finished builds only, safe to share
    Windows/  Installer/  macOS/  Linux/  Android/  iOS/
    Personal (with ROM)/    the same platform folders, never shared
  Backups/                  old copies, if any, with the date in the name
```

- Inside `Source`, keep the layout the engine or decompiled project needs. In a Godot game that is `Assets`, `Scenes`, `Scripts` and `Resources`.
- Only make the platform folders the game really has.
- Name finished files after the game: `<Game> Definitive Edition.exe`, `.apk`, `.zip`, and `<Game> Definitive Edition Setup.exe`.
- ROMs and original game files never go into git or into the shareable folders. For a game without a ROM, use `Personal (with game files)`.
- Keep loose files out of the top folder: logs and test pictures go in `Tools`, notes in `Source/Docs`.

The player's data folder, for games that can choose where they save:

```
settings.cfg                the settings (or settings.ini)
saves/slot_1/  slot_2/  slot_3/
saves/account.json          the sign-in, one for all the slots
profiles.json  profiles/2/  more player profiles, see below
backups/                    made by "Back up saves"
resource_packs/             and other mod folders beside it
screenshots/
logs/
```

### Player profiles

- Each profile has its own saves (every slot), settings, mods and account. The import, screenshots and updates are shared.
- The first profile is the data folder itself, so existing players keep everything where it is. Others are in `profiles/<number>/` with the same folders inside, and `profiles.json` holds their names and which one is in use.
- The last entry of the main menu shows whose profile it is, and opens the list: choose, New Profile, Change Name, Delete Profile. Up to six.
- A new profile starts with the settings of the one in use, and without saves, mods or an account. Without a name of its own, it is called like its account.
- The first profile and the one in use can't be deleted. Deleting asks twice, and uses the recycle bin where there is one.
- When mods with code are different in the other profile, the game has to start again.

Changing an existing project: move folders only when nobody is working in it, in a commit or with a backup first, then fix the paths in its scripts and check that it still builds. Players' existing saves and settings must still be found afterwards. If moving something would break the game or its tools, leave it and write down why.

# Jubako (Godot)

Needs Godot 4.8. Open this folder in the editor and press F5, or run:

    godot --path godot                                   # play
    godot --headless --path godot --import               # once, before the checks
    godot --headless --path godot -s tests/run.gd        # checks, all games
    godot --headless --path godot -s tests/run.gd -- stack sinkhole   # some games

On a PC, drag or use the arrow keys instead of tilting.

| Tool in `tests/` | What it tells you |
|---|---|
| `run.gd` | Do the rules work, can every level be solved, does it fit every screen |
| `shot.gd` | Pictures of a bot playing |
| `ages.gd` | How long simulated players of 10, 20, 24 and 50 last |
| `fun.gd` | Common reasons a game is dull: dead time, no rewards, skill that does not pay |
| `ui.gd` | Are buttons big enough and named, and do focus and Back behave |
| `make_icons.gd` | Draws all app icons from `assets/mark.svg` |
| `speed.gd` | What each frame costs |
| `listen.gd` | Loudness, clicks, tuning, and what a phone speaker can play |

- `games/registry.gd` lists the games. A game is a folder `games/<id>/`.
- `shared/` holds what games have in common: controls, sounds, pop-ups, scores.
- `menu.gd` is the home screen; `main.gd` opens and closes games.

To add a game, read `../docs/making-games.md`.

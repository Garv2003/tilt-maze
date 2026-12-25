# Monobox (Godot)

One app with six small games, 2D and 3D, opened from one menu.

Needs Godot 4.8. Open this folder in the editor and press F5, or run:

    godot --path godot                                   # play
    godot --headless --path godot --import               # once, before the checks
    godot --headless --path godot -s tests/run.gd        # checks

On a PC, drag or use the arrow keys instead of tilting.

- `main.gd` lists the games. A game is a script with an `exit_requested` signal.
- `shared/` holds tilt input, saved scores and the black and white controls.
- `games/<name>/` holds everything that belongs to one game.

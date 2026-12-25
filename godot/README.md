# Monobox (Godot)

One app with several small games, 2D and 3D. This is the first proof: Tilt Maze
(one maze at a time, all 100 levels) and Block Drop, opened from one menu.

Needs Godot 4.8. Open this folder in the editor and press F5, or run:

    godot --path godot                                   # play
    godot --headless --path godot --import               # once, before the checks
    godot --headless --path godot -s tests/run.gd        # checks

On a PC, drag or use the arrow keys instead of tilting.

- `main.gd` lists the games. A game is a script with an `exit_requested` signal.
- `shared/` holds tilt input and the black and white controls.
- `games/<name>/` holds everything that belongs to one game.

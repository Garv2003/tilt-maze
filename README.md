# Monobox

One offline app with many small games, 2D and 3D, for one person, two people or
a whole table. Built with Godot 4.8 for Android, iOS, Windows, macOS and Linux.
Early in development: it runs on Windows, and has not been tried on a phone yet.

Games sit in coloured trays by what you do in them: steer, tap, aim, think,
numbers, versus, cards, remember and together. The full list, with who can play
each game, is [godot/games/registry.gd](godot/games/registry.gd).

No ads, no accounts, no internet. Best scores stay on the device.

## What is in this repo

- `godot/`: Monobox itself. See [godot/README.md](godot/README.md) to run and check it.
- `docs/making-games.md`: how a game is built and what it must live up to.
- `docs/game-designs.md` and `docs/game-designs-2.md`: designs for 200 games.
- Everything else: the original Tilt Maze app in React Native, which Monobox
  replaces once it is proven on phones. See
  [docs/tilt-maze-react-native.md](docs/tilt-maze-react-native.md).

The original app keeps its name, app ID and release tags (`tiltmaze`), because
installed copies need them to receive updates and keep their progress.

## License

Code is MIT. Artwork, sounds and names are not; see [LICENSE](LICENSE).

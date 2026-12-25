# Monobox

One offline app with a few small, polished games, 2D and 3D, in black and white.
Built with Godot 4.8 for Android and iOS. Early in development.

| Game | Kind | State |
|---|---|---|
| Tilt Maze | 2D, tilt | All 100 levels playable; level map, saves, ghost and settings still to move over |
| Block Drop | 3D, one tap | Rough version |

## What is in this repo

- `godot/`: Monobox itself. See [godot/README.md](godot/README.md) to run and check it.
- Everything else: the original Tilt Maze app in React Native, which Monobox
  replaces once it is proven on phones. See
  [docs/tilt-maze-react-native.md](docs/tilt-maze-react-native.md).

The original app keeps its name, app ID and release tags (`tiltmaze`), because
installed copies need them to receive updates and keep their progress.

## License

Code is MIT. Artwork, sounds and names are not; see [LICENSE](LICENSE).

# Monobox

One offline app with a few small, polished games, 2D and 3D, in black and white.
Built with Godot 4.8 for Android and iOS. Early in development.

| Game | Kind | Goal |
|---|---|---|
| Tilt Maze | 2D, tilt puzzle | Roll to the ring without falling in a pit. 100 levels |
| Block Drop | 3D, stacking | Tap to drop each block squarely on the tower |
| Sinkhole | 2D, tilt arcade | Collect rings while the tiles you leave drop away |
| Downdraft | 3D, steering | Fall down a shaft and steer through the gaps |
| Overunder | 2D, one tap | Swap between the floor and the tops |
| All White | 2D, logic | Flip tiles until the whole board is white |

All six are early versions. Best scores are saved on the phone. Tilt Maze's level
map, ghost and settings still have to move over from the original app.

## What is in this repo

- `godot/`: Monobox itself. See [godot/README.md](godot/README.md) to run and check it.
- Everything else: the original Tilt Maze app in React Native, which Monobox
  replaces once it is proven on phones. See
  [docs/tilt-maze-react-native.md](docs/tilt-maze-react-native.md).

The original app keeps its name, app ID and release tags (`tiltmaze`), because
installed copies need them to receive updates and keep their progress.

## License

Code is MIT. Artwork, sounds and names are not; see [LICENSE](LICENSE).

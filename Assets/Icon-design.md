# Jam Rig app icon

The icon pairs a cyan guitar pick with three navy chart lines. The Mac icon uses
a smaller pick inside the same navy tile.

- `Assets/AppIcon.png` is the macOS master with transparent corners.
- `Assets/AppIcon-iPad.png` is the opaque, full-bleed master for iPad and iPhone.
  The system applies the corner mask.
- `Assets/Shared.xcassets/LooperArtwork.imageset` contains the shared welcome artwork.

`./scripts/build-icon.sh` generates the Xcode asset catalogs and macOS `.icns`.
The catalog generator checks that the mobile master is opaque.

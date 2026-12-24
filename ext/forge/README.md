# Forge native extension

`libforge` (GDExtension, loaded through `game/addons/forge/forge.gdextension`) gives GDScript two classes:

* `ForgeSolid`: closed triangle-mesh solids on Manifold: primitives, extrude, revolve, booleans, hull, Minkowski sum/difference,
  mass properties, face patches and edge chains, ray casts, convex decomposition (V-HACD), STL, packed meshes, and a per-thread
  time budget that cancels slow work.
* `ForgeSolver`: our own 2D sketch constraint solver (Levenberg-Marquardt, rank analysis, conflict and redundancy reports).

Build for Windows and Linux x86_64 (needs bash, git, curl, unzip/tar, python with pip; downloads a checksum-verified Zig and
pinned sources into `.tools/toolchain`, nothing system-wide):

    ext/forge/build.sh            # both
    ext/forge/build.sh windows    # or linux

Pinned: Zig 0.15.2, godot-cpp godot-4.5-stable, Manifold v3.5.5 (fetches Clipper2 itself), V-HACD v4.1.0. Licences in `licenses/`.
Tests: `bash game/tests/m_all.sh`.

# The Forge: in-game modeler (build-ready)

Players model solid objects live in the world, alone or together, and turn them into physics props. Working name "Forge". New owner **M** (`forge/`, `ext/forge/` for native code, `tests/m_*`, message ids 260-279, ports 262xx). "Guess" marks estimates; "unconfirmed" marks facts I could not check at the source.

One earlier position changes here. `VISION.md` said not to add model upload. Modelling inside the game is a different thing and is fine. **File import** is what brings copied characters and takedown trouble, so import is off by default and is a host decision (section 9).

## 1. What can really be used

| Option | What it gives | Licence | Runtime on server, desktop, mobile | Cost |
|---|---|---|---|---|
| Godot CSG nodes | Boolean trees of primitives and polygons; built in, implemented with Manifold ([docs](https://docs.godotengine.org/en/4.8/tutorials/3d/csg_tools.html)) | MIT (engine) | Everywhere, no download | Free, but the docs call them a prototyping tool; no fillets, no sketch, no direct access to the kernel, whole tree rebuilds |
| **Manifold** directly | Guaranteed-manifold mesh booleans, extrude and revolve of 2D sections, 2D offsets, hull, smoothing, level sets from distance functions ([repo](https://github.com/elalish/manifold)) | Apache-2.0 (confirmed) | Plain C++, no GPU; builds for all targets (guess) | Small GDExtension, about 2 MB per platform (guess) |
| OpenCASCADE (OCCT) | True B-rep: exact fillet, chamfer, shell, loft, sweep, STEP | LGPL 2.1 with exception ([licence](https://dev.opencascade.org/doc/overview/html/occt_public_license.html)) | Desktop and server yes; Android possible; iOS is awkward because LGPL expects re-linkable libraries (not verified) | Tens of MB (guess), slow builds, fillets fail on hard cases, can crash on bad input |
| OpenSubdiv | Subdivision surfaces with creases | Modified Apache 2.0 ([licence](https://graphics.pixar.com/opensubdiv/license.html)) | Everywhere | Large for what we need; Catmull-Clark with creases is a few hundred lines of our own |
| libfive | Distance-function kernel and mesher | MPL 2.0 (unconfirmed) | Everywhere | Overlaps Manifold's level sets |
| truck | B-rep in Rust | Apache-2.0 (confirmed) | Everywhere Rust builds | Young; fillet support unconfirmed |
| CGAL | Many exact algorithms | GPL and LGPL parts | Heavy | Not needed |
| planegcs | 2D sketch constraint solver from FreeCAD | LGPL (unconfirmed) | Plain C++ | Small |
| SolveSpace solver | 2D/3D constraint solver | GPL 3 (confirmed) | Plain C++ | GPL would oblige the whole game binary; avoid unless the owner wants the game GPL |
| V-HACD | Convex decomposition | BSD-3 | Plain C++ | Small; Godot may already expose it at runtime (unverified) |

Prior art: an MIT-licensed Godot add-on, Holo Forge, combines OCCT, planegcs and OpenSubdiv, but its kernel is editor-only and Windows-only today ([asset page](https://godotengine.org/asset-library/asset/5613)). It shows the combination works in Godot and is worth reading before M7.

## 2. Decision

**One recipe format, two kernels.**

- **First strong version: a mesh-solid kernel.** Our own GDExtension `forge` wraps Manifold, adds our subdivision code, a sketch solver (planegcs) and V-HACD. It needs no GPU, runs identically on the dedicated server and every client, and is small enough for phones.
- **Growth: an exact kernel worker.** OCCT in a **separate helper process** on desktop and server, used only for features marked exact (true fillets, shell, loft, sweep, STEP). A crash kills the helper, not the game. Clients without it (phones) receive the baked result from the server.

Why not OCCT first: size, build effort, mobile, and crash risk on a server that 16 people are standing in. Why not CSG nodes: no kernel access and no path to sketches or rounds. Manifold-first delivers most of what players will make (brackets, wheels, hulls, furniture, signs, weapons-shaped objects) at a fraction of the risk.

### What matches real CAD, and what will not

| Matches | Close | Will not match (first kernel) |
|---|---|---|
| Parametric history, edit any step | Rounds and bevels: tessellated, uniform radius per operation | Exact fillet surfaces with variable radius |
| Constrained sketches with dimensions | Shell by offset: fine on simple bodies, fails on thin detail | NURBS trimming and continuity control (G2) |
| Extrude, revolve, mirror, pattern, holes, booleans | Loft and sweep by section interpolation | STEP exchange (needs the exact kernel) |
| Mass properties | Subdivision surfacing with creases | Assemblies with mates, drawings, tolerances |

Everything is a triangle mesh at the end. Accuracy is 0.1 mm in a 16 m workspace (guess, to measure).

## 3. The recipe

A model is an ordered list of features. Each has an id, a type, parameters, references to earlier features, and a `suppressed` flag.

```
{id, type, params{}, refs[], suppressed}
```

| Group | Feature types |
|---|---|
| Primitives | box, cylinder, sphere, cone, torus, wedge |
| Sketch | sketch (plane or planar face; entities line, arc, circle, rect, polygon, spline; constraints coincident, horizontal, vertical, parallel, perpendicular, tangent, equal, distance, angle, radius, symmetric) |
| Solid from sketch | extrude (add, cut, both sides, taper), revolve, sweep (profile along path), loft (2 to 6 sections), hole (simple, counterbore, countersink) |
| Combine | union, subtract, intersect |
| Modify | round (convex edges, radius), bevel (selected sharp edges, width), shell (thickness, open faces), offset, mirror, linear pattern, circular pattern, move/rotate/scale |
| Direct | push_pull (planar face, distance), move_face |
| Surface | sub_cage (control mesh, crease weights), thicken, patch (fill a closed edge loop), sub_to_solid |
| Look | material, paint (per face colour from a 16-colour palette plus 8 materials) |
| Imported | mesh_import (section 9) |

**References** to faces and edges use a stable name: the feature that created them plus a geometric signature (plane or axis, rounded). When a reference no longer resolves, the feature is flagged and the last good shape stays.

**How the hard ones are done in the first kernel**
- *Round:* 2D corners are rounded exactly in the sketch. 3D rounds use a level-set offset (shrink then grow for convex edges, the reverse for concave), limited to radius 0.5 m, grid 96 cells on the longest side (guess).
- *Bevel:* our own edge bevel on sharp feature edges of the mesh.
- *Shell:* inward offset by level set, subtracted, with chosen faces removed first.
- *Loft and sweep:* resample sections to equal point counts and stitch; result must pass Manifold's validity check.
- *Thicken:* offset the subdivided surface along normals and stitch the rim.

## 4. Editing

- **Selection:** bodies, faces, edges, vertices, sketch entities; filter keys 1 to 5; box select; hover highlight.
- **Snapping:** grid (1 cm, 5 cm, 25 cm), end, mid, centre, intersection, tangent; angle steps of 15 degrees; hold Alt to disable.
- **Dimensions:** type a number while dragging; units are metres with cm entry; named variables (`width = 0.4`) usable in any field with + - * /.
- **Push/pull:** drag a planar face; it is stored as a feature, so history stays valid.
- **Undo:** per player, per model, unlimited within the session; undo edits the recipe, never the mesh.
- **Workspace:** a **Forge bench** prop in the world. The model floats above it at real scale, up to 8 m per side (16 m with host permission).

## 5. Two interfaces

**Clay mode (one minute to learn).** Six primitive buttons, drag to place, drag arrows to resize. "Add" and "Cut" stamp one shape into another. A Round slider. A paint bucket. A big **Make it real** button. No history panel is shown; history is still recorded.

**Workshop mode.** Left: feature tree with drag reorder, suppress, rename. Bottom: timeline scrubber. Right: parameters of the selected feature. Top: tools grouped Sketch, Solid, Modify, Surface, Inspect (measure, section view, mass, triangle count, hull preview). A player can switch modes at any time on the same model.

**Touch (later):** every action has a button and a drag handle of at least 9 mm; nothing depends on hover or right-click; two-finger orbit and pinch zoom; numeric pad for dimensions.

## 6. Live co-editing

- Clients send **operations**, never meshes: `add_feature`, `set_param`, `reorder`, `delete`, `suppress`, `paint`. Each carries the model id and the last sequence number seen.
- The server validates (limits, permissions, parameter ranges), applies, assigns a sequence number and broadcasts. Conflicts: a feature being dragged is locked to that player for up to 5 s; otherwise last writer wins.
- Clients rebuild locally for instant feedback; the server's rebuild is the truth. Spectators get the recipe too and rebuild at up to 5 Hz, so they watch the part grow.
- Permissions per model: owner, helpers (invited), watchers (everyone else). Mode rules can forbid benches (`rule_can_forge`).
- Cursors and selections of other editors are shown in their team colour.

## 7. From model to physics prop

**Make it real** bakes on the server:
1. Rebuild the recipe; fail if the result is not one closed solid.
2. Simplify the visual mesh to at most **20,000 triangles** (host setting, 2,000 to 50,000).
3. Convex decomposition (V-HACD): at most **8 hulls of 32 vertices**; objects under 0.3 m get one hull.
4. Mass = volume x density (foam 60, wood 600, plastic 950, stone 2,400, metal 7,800 kg/m3), clamped to 0.2 to 5,000 kg. Centre of mass and inertia from the solid.
5. Store as a **custom prop definition**: recipe (at most 64 KB), baked mesh (at most 256 KB compressed), hulls, mass, author id, content hash.

Limits (server.cfg): 20 custom definitions per player, 200 per server, 8 m bounding box. Custom props count against the normal prop caps and behave like catalogue props for physgun, welds, wires, undo and snapshots.

**Travel:** late joiners get the definition list with hashes, then download bakes they do not have at 32 KB/s per client, behind the chunk sync; until a bake arrives the prop shows as its hulls. **Saves** store definitions once and reference them by hash. **Blueprint strings** include the recipe, not the bake; the receiving server re-bakes under its own limits. Catalogue hash checks are unaffected because custom definitions live in the world, not in the catalogue.

## 8. Robustness and budgets

- All kernel work runs on worker threads; the server uses at most 2 threads for Forge and one rebuild per player at a time.
- Budgets: 150 ms per feature and 2 s per full rebuild on the server (guess; tune). Over budget: the rebuild is cancelled, the feature is flagged "too heavy", the last good shape stays.
- Level-set grids and pattern counts are capped (pattern at most 64 instances).
- Kernel exceptions are caught at the extension boundary and reported as feature errors. The exact-kernel helper has a 5 s watchdog and is restarted on crash.
- Rebuilds are incremental: features after the edited one are recomputed, earlier results are cached by hash.
- No GPU is used anywhere on the server path.
- **Weak PCs:** spectators can set "bench detail" low (rebuild at 1 Hz, half-resolution rounds); baked props use two levels of detail generated at bake time; a client may choose to skip local rebuilds and show the server's last bake.

## 9. Import, export and moderation

- **Export (client side, always allowed for your own models):** STL and GLB; 3MF later. Files are written to the user's folder only.
- **Import:** `allow_model_import = false` by default. When enabled: STL or GLB, at most 5 MB and 50,000 triangles, parsed on the client into plain triangles, checked and repaired to a closed solid, decimated to the triangle limit, then uploaded as a `mesh_import` feature. No textures, no materials, no scripts, no file paths. STEP import and export arrive with the exact kernel.
- **Host tools:** a list of custom definitions with author and date; hide, delete, or block a player from the Forge; `/forge off`. Every player has "show custom shapes as plain blocks" for themselves.
- There is no central library. Shapes travel by save, blueprint or exported file, so responsibility stays with each host.

## 10. Milestones

Each one is useful alone and ends with tests that exit 0 or 1.

| # | Milestone | Delivers | Tests |
|---|---|---|---|
| M0 | Spike (1 week) | `forge` extension building on Windows and Linux; boolean of two primitives on a headless server; timings recorded | `m_kernel`: 1,000 random booleans, all valid; time per op |
| M1 | Clay | Bench prop, primitives, move/scale, add/cut, push/pull, paint, Make it real with hulls and mass | `m_bake`: volume within 1%, hull count and triangle limits hold; `m_prop`: baked prop welds, saves and reloads |
| M2 | Sketch and history | Sketcher with constraints and dimensions, extrude, revolve, hole, mirror, patterns, feature tree, variables | `m_sketch`: solver cases; `m_history`: edit step 2 of 10, later features follow or flag |
| M3 | Together | Operation replication, locks, spectators, late join, saves, blueprints, limits, host tools | `m_net`: two bots edit one model, hashes equal on server and both clients; `m_limits` |
| M4 | Rounds and shells | Round, bevel, shell, offset, sweep, loft | `m_round`: results closed and within budget on 50 seeded bodies |
| M5 | Surfacing | Subdivision cage with creases, patch, thicken, convert to solid | `m_sub`: closed result, volume stable across detail levels within 2% |
| M6 | Files | STL/GLB export, guarded import | `m_import`: oversized, open and malformed files rejected |
| M7 | Exact kernel | OCCT helper for exact fillet, chamfer, shell, STEP; baked fallback for clients without it | `m_exact`: helper crash does not affect the server tick |
| M8 | Touch | Touch layout for both modes | `m_shot` on a 2,400 x 1,080 viewport |

M1 to M3 are the "strong first version": a parametric, shared modeler whose output is real physics. M0 decides whether the estimates in this document hold.

## 11. Risks, in order

1. **Rounds and shells without a B-rep** will disappoint people who know CAD. Mitigation: be exact in 2D, label 3D rounds honestly, bring the exact kernel in M7.
2. **Stable references** after history edits (the classic topological naming problem). Mitigation: signature-based names, visible flags, never a silent wrong pick.
3. **Server load** from several people rebuilding. Mitigation: budgets, two threads, caching.
4. **Collision quality** of decomposed shapes (wheels that do not roll). Mitigation: hull preview before baking; a "treat as cylinder/sphere/box" override.
5. **Content** on public servers. Mitigation: import off by default, host tools, per-player hide.
6. **Cross-platform builds** of native code for five targets. Mitigation: M0 on two, add one platform per milestone.

## 12. What was built (owner M) and where it differs from the plan above

Everything below runs today; tests are in `game/tests/m_*` (see "Tests").

**Kernel.** `ext/forge` is a GDExtension (`ForgeSolid`, `ForgeSolver`) over Manifold 3.5.5, V-HACD 4.1 and godot-cpp 4.5, built with the portable Zig 0.15.2 toolchain by `ext/forge/build.sh` for Windows and Linux x86_64 (2.1 and 2.5 MB). Manifold's execution context gives real cancellation, so every feature runs under a time budget (250 ms per feature, 2 s per rebuild on a server; both configurable).

**Changes to the plan, and why**
- *Sketch solver is our own* (damped Gauss-Newton with a numeric Jacobian, rank analysis for degrees of freedom, redundant and conflicting constraints). planegcs is LGPL and would have pulled in Eigen; the solver is 250 lines, handles the constraint set of section 3 plus tangent, midpoint, symmetric and angles, and solves 60 random constraint soups in 0.2 s.
- *Rounds without B-rep.* Round and bevel on chosen edges build a cutter from the 2D corner profile (arc or chamfer line) and extrude it along a straight edge or revolve it around a circular rim; the removed volume matches the closed formula to 0.01%. "Round all" uses the same cutters on every sharp straight edge or rim in one boolean. The sphere-based Minkowski opening stays as mode `ball` (slow on dense shapes, so it is a choice, not the default). Offset and shell use Minkowski with a sphere; open faces are cut with a prism over the face outline. Curved edges that are not circles are refused with a message.
- *Subdivision* is our own Catmull-Clark with semi-sharp creases (GDScript, 30,000 quad cap); a closed cage becomes a solid, an open cage or a patch becomes a surface that Thicken turns into a solid.
- *References* to faces use normal + position, accepted within 35% of the model size, so they follow parameter changes and are flagged when a face is gone. Edge references use end points.
- *Face groups* ("patches") join triangles whose normals differ by less than 12 degrees, so a cylinder wall is one face and a box has six; picking, painting, push/pull and shell use them.
- *Imports* are baked straight into a prop (no `mesh_import` feature in the history); the 5 MB / 50,000 triangle limits and the closed-solid check apply on the client and again on the server.
- The server rebuilds on at most 2 worker threads, coalesces edits (400 edits caused 10 rebuilds in the test), and the exact-kernel helper (M7) and touch layout (M8) are not built.

**Server settings** (all optional, in `server.cfg [server]`): `forge_enabled`, `forge_max_features` (80), `forge_models_per_player` (3), `forge_max_models` (24), `forge_defs_per_player` (20), `forge_defs_total` (200), `forge_max_tris` (20000), `forge_max_size` (8 m), `forge_feature_ms`, `forge_rebuild_ms`, `forge_hull_ms`, `forge_threads` (2), `forge_bench_reach` (9 m), `allow_model_import` (false).

**Hooks a game mode may add:** `can_forge(p: PlayerInfo) -> bool`.

## 13. Wearables from the Forge (owner J1)

The Forge and the wardrobe (`docs/WARDROBE.md`) are connected: any model can be worn. Everything below runs and is covered by `game/tests/j1_*`.

**The baker.** `ItemBaker.install()` (called by `WardrobeHub` at start-up) puts `ForgeWear.bake` into `Wardrobe.set_baker`. A recipe made in the Forge carries `fg: 1`; it is rebuilt by `ForgeEval` (so all of section 3 works: sketches, booleans as the `op` of a solid, extrude, revolve, sweep, loft, holes, mirror, patterns, round, bevel, shell, offset, push/pull, paint, subdivision cages, thicken, patches, variables and expressions), then turned into plain `WGeo` data for the character builder. Recipes without `fg` are the old primitive items: they keep the built-in baker (`WardrobeBake`), so their ids, shapes and triangle counts did not change (`j1_items` compares ids with the ones main produced). `mesh_import` does not exist in the item schema and is refused by name.

**Item rules, unchanged:** 2,000 triangles, the size box of the point (checked on the placed mesh), 16 KB, 64 features, no imported meshes. A Forge recipe is normalised by `ForgeSchema.sanitize_recipe` before it is hashed (unknown keys and labels dropped, defaults filled, numbers rounded to the 4 decimals of the canonical form), and expressions are limited to the Forge's own alphabet and 160 characters. `WardrobeItem.sanitize` is a fixed point on it, so an item's id is the id of exactly what is baked. Two optional item fields were added: `noremix` (the maker does not allow remixes) and `credit` (the maker of the item this one was remixed from; only valid together with `based_on`). Absent they change nothing, so old ids stay.

**Colours.** Each distinct palette colour in the finished shape (the base colour and every `paint`) becomes a region, in ascending colour order, at most three (more share the last one). The item's `roles` say what each region is, so the Wear panel lists one swatch per painted colour with a role next to it.

**Placement.** The wear panel appends a final `move` feature. The baker applies a trailing `move` to the finished mesh, after paint has been resolved on the shape as modelled.

**Too many triangles: automatic simplifying.** Manifold's own simplify is run with a growing tolerance (up to 3% of the longest side), then up to three rebuilds with fewer segments (x0.6 each, one cage level less). The Wear panel shows "Simplified automatically from N to M triangles" and two wire-frame pictures, before and after, of the shape. A limit that cannot be met is refused with its reason.

**Strict checks of foreign recipes, on server and client.** Structure first (cheap, main thread), then the shape on a worker thread: at most two builds at a time, results cached (320 entries, refusals too, so a hostile recipe is built once), a cost estimate that refuses recipes that would build more than 300,000 triangles along the way before anything is built (memory), 150 ms per feature and 2 s per item on a server (1.5 and 8 s on a client, because a client that fails where the server succeeded just takes the server's mesh), 60,000 triangles per feature result, and a hard 25 s after which a build is abandoned. The cache key is the SHA-256 of the canonical recipe and the limit; an item id commits to its recipe, so equal ids share an entry (`ItemBaker.cached_for_id`). On a dedicated server the cache keeps the compact mesh, not the geometry.

**Equal results on every machine.** Decision: both. Every machine bakes from the recipe, and the server's bake is the truth. The bake hash is the SHA-256 of triangle count, region count, bounds to the millimetre, volume to ten cubic centimetres and, per colour region, its surface area (half a square centimetre) and the middle of that area (a centimetre), so painting that lands on another face on one machine is noticed too. After a client has built an item it fetched from the server it sends its hash (message 396). The server answers (397) whether it matches; when it does not, or when the client could not build the item at all (time budget), the server sends its own mesh (398: 16-bit positions inside the bounds, 8-bit normals, region, 16-bit indices, zstd, at most 36 KB, paced at 32 KB/s like items) and the client replaces its cache entry with it after the same size, box and triangle checks, drops the catalogue entry it had made from its own bake (what is drawn comes from the catalogue, not the cache) and draws the looks again. A server with six meshes already queued for one peer answers "busy" instead of promising a seventh, and the client asks again every 1.5 s. The server hands out its mesh only for an item the peer may have (not blocked or hidden, not for a restricted player, and pinned, worn or offered), the same rule as for the item itself. The compact mesh is only ever sent server to client. Tested with `--bake-skew=N` (builds with fewer segments, so the hash differs) and `--bake-ms=0` (a machine whose time budget is spent at once): in `j1_e2e.sh` Ada and Cy match the server, Ben and Dee take the server's mesh, and all four draw the same hat. I could only run Windows here; whether Linux and Windows builds of the kernel give the same bits is not verified, which is why the fallback exists.

**In the modeler.**
- **Wear this** sits next to **Make it real**. It opens a window with your own character; a dot sits on every point an item can be worn on (tap one), buttons move, turn and scale the shape inside the size box, **Fit to the box** shrinks and centres it, the painted colours are listed with a role each, the name, sway, and a switch that forbids remixes; live checks run on a worker thread. **Save**, **Wear this**, **Copy code** and **Save file** are at the bottom.
- **Guide** (top bar): your own character around the chosen point, cut off below it, with the size box drawn in amber. Model space has the point at its origin and the front towards +z, so what you model sits on the character as it will be worn. Camera and box follow the point.
- **Edit again / Remix with credit** (Store card): puts the recipe on your bench (Undo brings back what was there) with the point's guide on. An item you made becomes a new version (`based_on` set, items never change); somebody else's becomes a remix with `credit` set to its maker's name ("Unsigned" for unsigned ones), unless its maker set `noremix`. The Wear window says "Remix of X by Y".

**Time budgets.** The server allows 150 ms a feature and 2 s in all, a client 1.5 s and 8 s. The Wear window checks with the server's budget; a shape only the patient budget builds is allowed but flagged "Slow to build", as is one whose slowest step takes more than half the server's 150 ms. A refusal for lack of time (its text always says "ran out of time") is not about the recipe: it is remembered for 20 s under the budget it was made with and never served for another, it is not kept for good, and it costs the sharer no strike. The server tries once more 1.5 s later and then says plainly that it was too busy. Callbacks of closed windows are skipped (`Callable.is_valid`).

**Tests.** `j1_fixes` (the server's mesh reaches the catalogue, time refusals, freed owners, region hash, who may fetch a mesh, the full queue), `j1_bake` (every feature type, variables, placement, colours, simplifying, budgets, hostile recipes, threads, cache, compact mesh, shape signatures, legacy items), `j1_items` (old ids, remix and credit, fixed point, hostile and random recipes), `j1_load` (every script compiles), `j1_shot` (listen server pictures), `j1_e2e.sh` (a dedicated server and four clients: Ada models a hat with a sketch, a revolve and a round and wears it, Ben keeps it and remixes it with credit, Cy imports her `.wear` file, Dee builds it too slowly and takes the server's mesh; pictures of every step go to `deliver/j1/`), `j1_suites.sh` (the m_, x0_, x2_, x3_ and x4_ suites on ports 32200-32249).

**Known limits.** Hair sway (`wobble`) is stored but not drawn yet. The guide shows the player's current look, so a classic body shows its large head. The shape signature for block lists is a 16x16x16 grid of the baked mesh, filled by casting rays along z; it does not follow rotation, like the primitive one.

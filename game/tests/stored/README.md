# Stored builds

Files made once by the game of their day, kept so that every later version proves it can still open them
(docs/POLISH_PLAN.md section 5.2). `manifest.json` says, for each file, what it is, what it held when it was made (counts), a content hash
and what spawning it produced.

- Check: `game/tests/stored_builds.sh` (about 20 seconds; `--selftest` also proves that a damaged copy fails). Exit 0 = every file loads as before.
- A FAIL means: a newer version no longer reads an old file, or reads it as something else. Fix the loader or write a migration. Do not edit
  the manifest to make the test pass.
- Make again, only on purpose (a new format or a new kind of build): `game/tests/stored_make.sh`. It builds everything from what the game
  ships (machine zoo, house robots, starter items, example chips and cartridges, vehicles) and records what it finds. The files already in
  the folder are not touched by the check.
- Contents: 17 blueprints (zoo machines including carts and a tank, house robots, a hut with blocks; as gzip `.byb`, plain JSON and a `BYB1:`
  text code), 4 chips (`.bl`), 6 outfits (binary and base64 text), 5 made items (`.wear` and a `W1:` code), 5 Forge recipes, 4 worlds (blocks
  `.blocks` + props `.props`: byte-id chunks, a world renumbered by a reversed block table, a palette-chunk world, a garage of vehicles),
  2 cartridges (`.byc` and plain JSON), 1 replay. Under 100 KB in all.
- Older forms the loader still reads and that are in here: block chunks of format 1 (byte ids with a block-name table; the game still
  writes format 1 when no chunk needs a palette) next to format 2 (palette chunks), ids that must be remapped by name, plain JSON and text
  codes of blueprints, plain JSON cartridges. The game has only one version of each of the other formats today (blueprint 1, outfit 1,
  item 1, replay 1, Forge recipe 1); when one of them gets a second version, keep these files and add new ones.
- The `.props` files carry no `.sig`: they count as worlds made elsewhere, so their chips wait for approval (the check expects that).
- The replay is put together from the format's own fields (the recorder needs a running match), not recorded.

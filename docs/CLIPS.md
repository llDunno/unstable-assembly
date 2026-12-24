# Replay and clips: how it is built (owner H)

Spec: `LOOP_AND_CLIPS.md` B and C. Code: `game/replay/` (recorder, stage, server scoring), `game/clips/` (store, render, editor, share). Tests: `game/tests/h_*`.

- **Recorder** (`replay/recorder.gd`) samples the local copy of the world at 30 Hz (players, props that moved, vehicles, camera), logs block, prop,
  constraint and player changes, and taps the client message handlers (`Net._client_h`) for effects and sounds. Keyframes every 15 s hold the chunk
  arrays by reference (copy on write), 4 kept. Works for remote clients and listen hosts.
- **Stage** (`replay/replay_stage.gd`) rebuilds a replay with the game's own Prop, Avatar, ChunkMesher and Fx; used by the end-screen highlight
  (`end_view.gd`), the editor preview and the renderer (`clips/render_job.gd`, a second instance: `--no-window --write-movie`, size through
  `user://ovr.cfg` = project setting `application/config/project_settings_override`).
- **Server** (`replay/replay_server.gd`, attached by `RoundMode._ready`) scores B4 moments and answers `allow_recording` (server.cfg / `--allow_recording=false`).
- Messages 160-162 (`ReplayMsg`). Other modules can call `ReplayServer.report(world, "tall_stack", pos, [peer], text)`.
- Files: `user://clips/<id>.byr` (zstd var data), `<id>.json` (edit decisions), `<id>*.mp4`. Webhook address only in `user://share.cfg`.

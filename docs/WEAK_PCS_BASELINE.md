# Weak PCs: baseline numbers (step 0 of `plans/WEAK_PCS.md`)

These are the numbers of the development PC after steps A1 to A4 and B1 of `plans/WEAK_PCS.md`. They are **not** numbers for a weak PC and decide nothing about one:
the real old laptop (section 5 of the plan) has not been measured. Use this file to compare two versions on the same PC and for counts (draw calls, triangles, memory), not for frame rates.

## Machine and noise

- Development PC: NVIDIA GeForce RTX 4070, 16 logical processors, Windows 11, Godot 4.8 Forward+, 1280 x 720, vsync off, hidden desktop (`./gd shot`).
- Other Godot processes of other teams were running during every measurement. Frame times of 2 to 7 ms (150 to 500 fps) are therefore noisy: the two `base` runs of one
  setting (first and last variant) differ by up to 2.5 ms, GPU time by up to 1.5 ms. A difference smaller than that is not a result. Only differences that repeat on most maps count.
- The second `base` run shows less video memory than the first on Medium (361 against 399 MB): the engine frees unused buffers after the MSAA switch. Read video memory from the first run.
- One run per map and level (not three). Medians of three runs are still to do on a quiet PC.

## Command

```
./gd shot 300 --rule-scale=0.2 -- --host --port=35045 --no-save --no-vsync --map=<map> --mode=sandbox --test=res://tests/wp_perf.gd --q=<0|1|2> --limit=280 --variants=base,sky_time,ssao_off,msaa_off,shadows_off,res75,res50,base
```

`wp_perf.gd` measures each variant over 300 frames (`--frames=`) while the camera turns exactly one full circle, so each variant sees the same views at any frame rate
(before this change the turn depended on the frame rate: the same setting gave GPU times of 2.8 to 4.1 ms on a capped machine). Draw calls, triangles and objects are averages over the window.
Level is set through the settings path (`--q`). Results of the run below: `scratch/perf_all.log` of the worktree (not committed; the tables are here).

## Frame time and counts per map and level (variant `base`)

| map | level | frame avg ms (two base runs) | p95 | GPU ms | CPU render ms | draws | triangles | video MB | texture MB |
|---|---|---|---|---|---|---|---|---|---|
| meadow | Low | 6.1 / 2.6 | 4.8 | 0.8 | 1.4 | 303 | 148k | 266 | 178 |
| meadow | Medium | 4.3 / 4.6 | 5.7 | 1.8 | 1.3 | 455 | 222k | 380 | 288 |
| meadow | High | 4.0 / 2.8 | 3.9 | 1.9 | 1.2 | 470 | 265k | 759 | 634 |
| town | Low | 3.1 / 3.3 | 4.1 | 0.6 | 1.0 | 333 | 162k | 255 | 169 |
| town | Medium | 4.3 / 3.7 | 6.4 | 1.3 | 1.3 | 517 | 242k | 377 | 292 |
| town | High | 7.1 / 4.3 | 6.3 | 3.5 | 1.6 | 527 | 261k | 756 | 638 |
| tidewater | Low | 2.6 / 2.1 | 2.8 | 0.6 | 0.8 | 306 | 214k | 259 | 165 |
| tidewater | Medium | 4.3 / 3.1 | 5.3 | 1.9 | 1.0 | 452 | 307k | 381 | 288 |
| tidewater | High | 5.6 / 5.3 | 6.0 | 3.8 | 1.5 | 469 | 324k | 760 | 634 |
| bunker | Low | 4.3 / 2.9 | 4.6 | 1.1 | 1.1 | 238 | 159k | 258 | 162 |
| bunker | Medium | 5.6 / 5.5 | 10.9 | 1.9 | 1.6 | 340 | 245k | 381 | 284 |
| bunker | High | 5.8 / 3.9 | 5.6 | 3.2 | 1.4 | 353 | 255k | 760 | 631 |
| neonrow | Low | 4.1 / 3.4 | 4.5 | 0.8 | 1.2 | 428 | 247k | 272 | 169 |
| neonrow | Medium | 5.2 / 4.8 | 7.0 | 1.6 | 1.6 | 648 | 383k | 394 | 292 |
| neonrow | High | 5.5 / 6.6 | 8.3 | 4.3 | 1.7 | 686 | 406k | 773 | 638 |

Effect of one switch on the GPU ms (variant minus the mean of the two base runs of the same run; positive = the variant is slower):

| map | level | sky_time (old A1) | ssao_off | msaa_off | shadows_off | res75 | res50 |
|---|---|---|---|---|---|---|---|
| meadow | Low | +1.6 | +0.1 | -0.2 | -0.2 | -0.4 | -0.5 |
| meadow | Medium | +3.2 | +0.5 | +0.2 | -0.3 | -0.0 | -0.1 |
| meadow | High | +0.8 | -0.0 | -0.1 | -0.6 | -0.4 | -0.6 |
| town | Low | +0.5 | +0.0 | +0.4 | -0.1 | +0.1 | -0.2 |
| town | Medium | +1.8 | +0.5 | +0.5 | +0.0 | +0.0 | -0.7 |
| town | High | +4.7 | +0.6 | +0.9 | -0.2 | -0.2 | -0.8 |
| tidewater | Low | +1.2 | +0.3 | +0.6 | +0.7 | -0.0 | -0.3 |
| tidewater | Medium | +3.4 | +0.2 | +0.3 | -0.3 | -0.4 | -0.7 |
| tidewater | High | +3.0 | +0.6 | +0.5 | -1.6 | -1.0 | -1.1 |
| bunker | Low | +1.5 | +0.1 | +0.1 | -0.3 | -0.6 | -0.8 |
| bunker | Medium | +3.3 | +0.2 | +0.2 | -0.0 | -0.4 | -0.9 |
| bunker | High | +2.4 | +2.2 | +1.8 | +0.5 | +0.1 | -1.9 |
| neonrow | Low | +1.9 | +0.2 | +0.1 | -0.3 | +0.1 | -0.5 |
| neonrow | Medium | +1.7 | -0.1 | -0.6 | -0.8 | -0.5 | -0.6 |
| neonrow | High | +0.6 | -1.8 | -0.7 | -0.1 | -0.7 | -1.5 |
`sky_time` is the sky shader reading TIME again, as before A1. It was slower on all 15 map and level pairs, by 0.5 to 4.7 ms of GPU time, mostly 1.5 to 3.5 ms: this is the saving of A1 on this PC.
The other switches are within the noise on this PC (a 4070 hides them); res50 is the only one that is below base on most rows, as expected when the GPU is not the limit.
`shadows_off` removes about half of the draw calls and triangles (for example meadow High 470 to 178 draws), which is the processor-side prize on a laptop.

## Deadlands (sky written every frame, A1)

`./gd shot 200 --rule-scale=0.2 -- --host --port=35046 --no-save --no-vsync --map=meadow --mode=deadlands --test=res://tests/wp_perf.gd --q=2 --variants=base,sky_time,base,sky_time,base,sky_time`

| `YDayNight.set_time` | base GPU ms (3 runs) | sky_time GPU ms (3 runs) |
|---|---|---|
| written every frame (before) | 4.4, 4.7, 2.8 | 4.5, 3.7, 4.9: no gain from A1 |
| written every 0.5 design second (now) | 1.9, 2.0, 2.0 | 2.7, 2.8, 2.8: the same 0.7 ms gain as in the other modes |

## Joining a client (B1)

`tests/wp_join.gd`, a headless server and a headless client with 4 worker threads (`max_threads=4` in `ovr.cfg`), 16 processors on the PC. Time from the loading screen coming up until the world is fully meshed:

| map | B1 on (now) | B1 off (all jobs low priority) |
|---|---|---|
| town | 1.5, 1.6, 1.6 s | 1.5, 1.5, 1.6 s |
| frontier | 1.44, 1.51 s | 2.05, 1.87 s (300 to 350 ms of meshing after the loading screen has gone) |

B1 saves about 0.4 s on the large map and nothing measurable on town. Far terrain stays low priority on purpose: it is one task, it does not hold the loading screen
(passing `Game.loading_up` there gave 1.44 to 1.70 s on town, no change), and at high priority it would take a thread from the chunk jobs the screen is waiting for.

## Not done here (belongs to step 2 or later)

- The laptop. Everything above must be repeated on it; round 1 rows 2 to 10 of the plan (other renderers, effects, worst frames, people, chunks, server) were not run.
- Switches in `wp_perf.gd` for block relief, clouds and water: they do not exist yet, so they cannot be measured. They are added with the steps that change those things (A5 and later).
- Process memory: `wp_perf.gd` prints the engine's static memory (`mem`, about 480 to 500 MB on every map) and video and texture memory; the working set of the process is not read.
- The cloud clock (A1) is a wall-free clock now; its cost is below what this tool can see.

# Sound table

Every sound file of the game, measured by `game/tools_dev/snd_table.py` (peak and RMS in dBFS, spectral centroid, share of the energy in four bands). RMS is taken over the part of the sound above 1 % of its own peak, so a short sound is not diluted by silence. The trim column is what `audio/sfx.gd` (`TRIM`) adds to the name when it plays; the master bus has a hard limiter at -1.5 dBFS. Sizes: see the end.

Targets after trim, peak / RMS in dBFS: interface -8 / -16, tools -8 / -18, body and blocks -9 / -22, breaks and impacts -6 / -20, hits -9 / -20, kill -10.5 / -22 (a small chime, no louder on average than the guns), damage -6 / -17, explosion -3 / -15, vehicle one-shots -8 / -18, stingers -6 / -17; gun near layers peak -2.5 to -8.5 by size of the gun. Loops are quiet beds: RMS about -18 (engines) and -26 (machines).

The material sounds in `mat/` are levelled in code by `MatSound` (steps -15 dB, hits -9, breaks -3, scrapes -14, fire -12), so their raw peaks below are not what the player hears; footsteps add +6 dB to that, walking about -17 dBFS at the foot, sprinting about -11, an enemy 2.5 dB more.

## By group (after trim)

| Group | Files | Peak min..max dBFS | RMS min..max dBFS |
|---|---|---|---|
| Interface | 10 | -15.4 .. -8.0 | -20.9 .. -16.0 |
| Stingers | 3 | -6.0 .. -6.0 | -20.4 .. -19.0 |
| Tools | 17 | -19.1 .. -8.0 | -31.8 .. -18.0 |
| Body and blocks | 9 | -18.3 .. -9.0 | -33.4 .. -23.1 |
| Breaks and impacts | 5 | -6.1 .. -6.0 | -23.0 .. -22.1 |
| Hits | 1 | -9.0 .. -9.0 | -22.1 .. -22.1 |
| Kill | 3 | -10.5 .. -10.5 | -22.4 .. -22.1 |
| Damage | 2 | -6.3 .. -6.0 | -19.7 .. -17.0 |
| Explosion | 1 | -3.0 .. -3.0 | -17.3 .. -17.3 |
| Vehicle one-shots | 10 | -13.8 .. -8.0 | -23.2 .. -18.0 |
| Loops | 16 | -15.0 .. -6.0 | -29.5 .. -15.4 |
| Gun, reload and swing voices (near) | 45 | -10.0 .. -2.5 | -27.5 .. -18.7 |
| Gun far layers | 21 | -27.6 .. -15.5 | -45.7 .. -30.4 |
| Material sounds (mat/) | 105 | -7.7 .. -1.6 | -23.8 .. -13.5 |

## Pistol, submachine gun and rifle told apart (no one can listen here, so these are measured)

Near layer, mean of the three takes. `time to -40 dB` is how long the sound stays audible after the crack; `centroid` is the centre of the spectrum; the bands are the share of the energy below 250 Hz, 250 Hz to 1 kHz, 1 to 4 kHz and above 4 kHz in the first 250 ms. The centroid is the centre of the power spectrum of the first 250 ms (Hann window, Hz): `snd_lib.centroid_power`, and the same computation runs in the engine on the imported samples (`tests/snd_wave3.gd`), so the doc and the test agree. The picture next to this file (`docs/polish/snd_guns_spectra.png`) shows the third-octave spectra of the crack and the decay curves.

| Weapon | Voice | Takes | Peak dBFS | RMS dBFS | Time to -40 dB | Centroid Hz | Low / lowmid / mid / high % | Far layer peak | Far length |
|---|---|---|---|---|---|---|---|---|---|
| Blaster (pistol) | `blaster` | 3 | -5.5 | -22.4 | 0.17 s | 1097 | 1 / 52 / 47 / 1 | -22.5 | 0.8 s |
| Repeater (carbine) | `repeater` | 3 | -6.0 | -23.8 | 0.22 s | 672 | 8 / 75 / 16 / 0 | -23.0 | 0.7 s |
| Bee SMG | `smg` | 3 | -8.6 | -22.7 | 0.08 s | 2766 | 0 / 8 / 73 / 19 | -27.5 | 0.5 s |
| Field Rifle | `rifle` | 3 | -3.6 | -21.6 | 0.32 s | 481 | 25 / 70 / 5 / 0 | -17.5 | 1.3 s |
| Longshot (bolt rifle) | `sniper` | 3 | -2.5 | -21.9 | 0.80 s | 319 | 44 / 55 / 1 / 0 | -15.5 | 2.0 s |
| Scattergun (shotgun) | `shotgun` | 3 | -2.5 | -20.7 | 0.55 s | 244 | 61 / 39 / 0 / 0 | -15.5 | 1.4 s |
| Thumper (launcher) | `launcher` | 3 | -3.0 | -19.3 | 0.78 s | 79 | 97 / 3 / 1 / 0 | -17.0 | 1.3 s |
| Grenade throw | `throw` | 3 | -8.0 | -22.3 | 0.34 s | 2026 | 0 / 10 / 87 / 3 | - | - |
| Knife swing | `swing_knife` | 3 | -10.0 | -23.2 | 0.20 s | 4859 | 0 / 0 / 39 / 61 | - | - |
| Bat swing | `swing_bat` | 3 | -8.5 | -23.8 | 0.30 s | 2229 | 0 / 7 / 87 / 6 | - | - |
| Axe swing | `swing_axe` | 3 | -7.0 | -21.2 | 0.42 s | 1244 | 1 / 37 / 62 / 0 | - | - |

How they differ: the pistol is a sharp crack with a short body (about 0.17 s, centroid near 1.1 kHz, almost nothing below 150 Hz); the SMG is a thin, high snap that is gone in 0.08 s (centroid 2.8 kHz, nothing below 600 Hz), so thirteen shots a second stay separate; the rifle has a low thump under the crack (a quarter of its energy below 250 Hz, centroid 0.5 kHz) and stays audible for 0.3 s. The bolt rifle and the shotgun are lower and longer still; the launcher is a thump with no crack at all (97 % below 250 Hz). The three weapons the player fires most are 1097, 2766 and 481 Hz in centroid (first 250 ms, power spectrum), 0.17, 0.08 and 0.32 s long, and 5.5, 8.6 and 3.6 dB under full scale: apart in pitch, in length and in level.

## Every file

Seam = the jump from the last sample to the first in units of the usual step inside the sound (1 = as smooth as anywhere; above about 6, or bigger than 99.5 % of the ordinary steps, a loop clicks: tests/snd_wave3.gd checks both on the imported samples; the roughest is `physgun_strain`, a noisy whine, at 4.1). Only loops matter.

| File | Name | Dur s | Peak | RMS | Trim | Peak after trim | Centroid Hz (first 250 ms) | Bands % (<250, <1k, <4k, >4k) | Seam |
|---|---|---|---|---|---|---|---|---|---|
| `ambience.ogg` |  | 63.04 | -3.1 | -19.2 |  | -3.1 | 390 | 77 / 7 / 12 / 3 |  |
| `chat.wav` | `chat` | 0.12 | -6.9 | -17.2 | -1.1 | -8.0 | 1513 | 0 / 0 / 100 / 0 |  |
| `click.wav` | `click` | 0.05 | -4.4 | -15.1 | -3.6 | -8.0 | 1550 | 0 / 0 / 100 / 0 |  |
| `coin.ogg` | `coin` | 0.28 | -8.5 | -20.2 |  | -8.5 | 1384 | 0 / 12 / 88 / 0 |  |
| `countdown.wav` | `countdown` | 0.20 | -3.1 | -14.1 | -4.9 | -8.0 | 921 | 0 / 95 / 5 / 0 |  |
| `death.wav` | `death` | 0.70 | -1.4 | -15.1 | -4.6 | -6.0 | 868 | 35 / 51 / 11 / 3 |  |
| `deny_1.wav` | `deny` | 0.30 | -9.5 | -19.6 |  | -9.5 | 264 | 61 / 39 / 0 / 0 |  |
| `deny_2.wav` | `deny` | 0.30 | -9.5 | -20.9 |  | -9.5 | 279 | 2 / 97 / 0 / 0 |  |
| `door_open_1.wav` | `veh_enter` | 0.50 | -7.5 | -22.1 | -0.5 | -8.0 | 62 | 97 / 2 / 1 / 0 |  |
| `door_open_2.wav` | `veh_enter` | 0.50 | -7.5 | -22.7 | -0.5 | -8.0 | 62 | 96 / 3 / 1 / 0 |  |
| `door_shut_1.wav` | `veh_exit` | 0.28 | -7.5 | -20.8 | -0.5 | -8.0 | 61 | 100 / 0 / 0 / 0 |  |
| `door_shut_2.wav` | `veh_exit` | 0.28 | -7.5 | -20.1 | -0.5 | -8.0 | 62 | 99 / 1 / 0 / 0 |  |
| `engine.ogg` | `engine` | 8.00 | 2.2 | -10.1 | -10.2 | -8.0 | 277 | 67 / 27 / 6 / 1 |  |
| `engine_bike_hi.wav` | `engine_bike_hi` | 2.00 | -10.0 | -17.9 |  | -10.0 | 465 | 51 / 36 / 12 / 0 | 1.1 |
| `engine_bike_lo.wav` | `engine_bike_lo` | 2.00 | -10.0 | -21.8 |  | -10.0 | 128 | 89 / 10 / 1 / 0 | 1.5 |
| `engine_hi.wav` | `engine_hi` | 2.00 | -10.0 | -17.2 |  | -10.0 | 226 | 78 / 18 / 4 / 0 | 0.6 |
| `engine_lo.wav` | `engine_lo` | 2.00 | -10.0 | -18.2 |  | -10.0 | 70 | 96 / 4 / 0 / 0 | 0.1 |
| `engine_start.wav` | `engine_start` | 1.30 | -8.0 | -16.0 | -2.0 | -10.0 | 81 | 89 / 11 / 0 / 0 |  |
| `engine_stop.wav` | `engine_stop` | 0.80 | -9.0 | -21.8 |  | -9.0 | 82 | 98 / 2 / 0 / 0 |  |
| `engine_whine.wav` | `engine_whine` | 2.00 | -9.0 | -15.9 |  | -9.0 | 521 | 2 / 94 / 3 / 0 | 2.2 |
| `error.wav` | `error` | 0.31 | -5.2 | -5.8 | -10.2 | -15.4 | 425 | 81 / 12 / 5 / 2 |  |
| `explode.wav` | `explode` | 1.40 | -0.4 | -14.7 | -2.6 | -3.0 | 224 | 82 / 7 / 7 / 3 |  |
| `freeze.wav` | `freeze` | 0.40 | -4.4 | -16.5 | -3.6 | -8.0 | 2373 | 0 / 0 / 100 / 0 |  |
| `hit.wav` | `hit` | 0.12 | -1.9 | -15.0 | -7.1 | -9.0 | 568 | 92 / 1 / 4 / 3 |  |
| `horn_1.wav` | `horn` | 1.00 | -9.0 | -13.2 | -4.8 | -13.8 | 610 | 0 / 88 / 12 / 0 |  |
| `horn_2.wav` | `horn` | 1.00 | -9.0 | -14.0 | -4.8 | -13.8 | 381 | 43 / 52 / 5 / 0 |  |
| `horn_loop.wav` | `horn_loop` | 1.00 | -9.0 | -19.2 | -4.8 | -13.8 | 610 | 0 / 88 / 12 / 0 | 0.7 |
| `hover.wav` | `hover` | 0.04 | -9.1 | -18.8 |  | -9.1 | 900 | 0 / 100 / 0 / 0 |  |
| `hurt.wav` | `hurt` | 0.22 | -1.9 | -12.6 | -4.4 | -6.3 | 802 | 42 / 44 / 11 / 3 |  |
| `impact.ogg` | `impact` | 0.65 | 1.8 | -15.2 | -7.8 | -6.0 | 97 | 96 / 4 / 0 / 0 |  |
| `jump_a.ogg` | `jump` | 0.43 | -7.5 | -23.6 | -1.5 | -9.0 | 688 | 18 / 71 / 10 / 1 |  |
| `jump_b.ogg` | `jump` | 0.40 | -9.7 | -25.5 | -1.5 | -11.2 | 789 | 21 / 71 / 7 / 1 |  |
| `jump_c.ogg` | `jump` | 0.30 | -8.1 | -23.4 | -1.5 | -9.6 | 547 | 14 / 81 / 5 / 0 |  |
| `kill_1.wav` | `kill` | 0.42 | -5.5 | -17.4 | -5.0 | -10.5 | 1291 | 0 / 9 / 90 / 0 |  |
| `kill_2.wav` | `kill` | 0.42 | -5.5 | -17.4 | -5.0 | -10.5 | 1450 | 0 / 9 / 90 / 0 |  |
| `kill_3.wav` | `kill` | 0.42 | -5.5 | -17.1 | -5.0 | -10.5 | 1153 | 0 / 9 / 90 / 0 |  |
| `land.ogg` | `land` | 0.05 | -18.3 | -32.1 |  | -18.3 | 327 | 84 / 5 / 10 / 1 |  |
| `mach_belt.wav` | `mach_belt` | 2.00 | -14.0 | -26.5 |  | -14.0 | 136 | 90 / 8 / 2 / 0 | 1.7 |
| `mach_drill.wav` | `mach_drill` | 1.50 | -13.0 | -26.0 |  | -13.0 | 813 | 68 / 6 / 25 / 1 | 0.9 |
| `mach_gen.wav` | `mach_gen` | 1.00 | -13.0 | -20.2 |  | -13.0 | 109 | 91 / 9 / 0 / 0 | 0.4 |
| `mach_press.wav` | `mach_press` | 4.00 | -12.0 | -29.5 |  | -12.0 | 107 | 76 / 23 / 0 / 1 | 0.0 |
| `mach_steam.wav` | `mach_steam` | 2.40 | -15.0 | -29.5 |  | -15.0 | 5361 | 24 / 6 / 12 / 58 | 1.5 |
| `mach_water.wav` | `mach_water` | 3.00 | -14.0 | -26.7 |  | -14.0 | 2290 | 1 / 24 / 60 / 15 | 2.7 |
| `mat/cook_1.wav` |  | 0.90 | -3.3 | -19.8 |  | -3.3 | 3958 | 0 / 0 / 36 / 64 |  |
| `mat/crackle_1.wav` |  | 0.35 | -3.3 | -21.7 |  | -3.3 | 3465 | 1 / 1 / 51 / 47 |  |
| `mat/crackle_2.wav` |  | 0.35 | -3.3 | -19.8 |  | -3.3 | 3946 | 2 / 5 / 64 / 30 |  |
| `mat/crackle_3.wav` |  | 0.35 | -3.3 | -20.0 |  | -3.3 | 4514 | 1 / 6 / 62 / 31 |  |
| `mat/crackle_4.wav` |  | 0.35 | -3.3 | -20.6 |  | -3.3 | 4235 | 0 / 1 / 48 / 51 |  |
| `mat/dirt_break_1.wav` |  | 0.95 | -1.6 | -17.7 |  | -1.6 | 1342 | 2 / 12 / 69 / 17 |  |
| `mat/dirt_break_2.wav` |  | 0.95 | -1.6 | -17.7 |  | -1.6 | 1134 | 2 / 11 / 71 / 17 |  |
| `mat/dirt_break_3.wav` |  | 0.95 | -1.6 | -17.7 |  | -1.6 | 1052 | 3 / 12 / 69 / 16 |  |
| `mat/dirt_hit_1.wav` |  | 0.30 | -2.1 | -15.4 |  | -2.1 | 268 | 88 / 3 / 8 / 1 |  |
| `mat/dirt_hit_2.wav` |  | 0.30 | -2.1 | -14.6 |  | -2.1 | 228 | 89 / 3 / 7 / 1 |  |
| `mat/dirt_hit_3.wav` |  | 0.30 | -2.1 | -14.2 |  | -2.1 | 311 | 87 / 3 / 9 / 1 |  |
| `mat/dirt_hit_4.wav` |  | 0.30 | -2.1 | -14.6 |  | -2.1 | 351 | 89 / 3 / 8 / 1 |  |
| `mat/dirt_scrape_1.wav` |  | 1.25 | -6.2 | -18.2 |  | -6.2 | 3192 | 0 / 5 / 67 / 28 |  |
| `mat/dirt_step_1.wav` |  | 0.28 | -7.7 | -19.0 |  | -7.7 | 662 | 66 / 7 / 25 / 2 |  |
| `mat/dirt_step_2.wav` |  | 0.28 | -7.7 | -19.1 |  | -7.7 | 552 | 70 / 5 / 24 / 1 |  |
| `mat/dirt_step_3.wav` |  | 0.28 | -7.7 | -19.2 |  | -7.7 | 649 | 66 / 7 / 25 / 2 |  |
| `mat/douse_1.wav` |  | 1.10 | -3.3 | -17.6 |  | -3.3 | 4951 | 0 / 6 / 38 / 56 |  |
| `mat/douse_2.wav` |  | 1.10 | -3.3 | -17.9 |  | -3.3 | 4693 | 0 / 1 / 35 / 64 |  |
| `mat/fire_loop.wav` |  | 3.15 | -6.2 | -23.2 |  | -6.2 | 2790 | 38 / 32 / 15 / 15 |  |
| `mat/glass_break_1.wav` |  | 1.10 | -1.6 | -16.6 |  | -1.6 | 3998 | 0 / 0 / 44 / 56 |  |
| `mat/glass_break_2.wav` |  | 1.10 | -1.6 | -19.7 |  | -1.6 | 4172 | 0 / 0 / 41 / 59 |  |
| `mat/glass_break_3.wav` |  | 1.10 | -1.6 | -19.5 |  | -1.6 | 4227 | 0 / 0 / 62 / 38 |  |
| `mat/glass_hit_1.wav` |  | 0.70 | -2.1 | -17.1 |  | -2.1 | 1494 | 0 / 0 / 99 / 1 |  |
| `mat/glass_hit_2.wav` |  | 0.70 | -2.1 | -16.5 |  | -2.1 | 2654 | 0 / 0 / 91 / 9 |  |
| `mat/glass_hit_3.wav` |  | 0.70 | -2.1 | -16.8 |  | -2.1 | 3715 | 0 / 0 / 92 / 8 |  |
| `mat/glass_hit_4.wav` |  | 0.70 | -2.1 | -17.5 |  | -2.1 | 3291 | 0 / 0 / 91 / 9 |  |
| `mat/glass_scrape_1.wav` |  | 1.25 | -6.2 | -19.6 |  | -6.2 | 3725 | 0 / 0 / 64 / 36 |  |
| `mat/glass_step_1.wav` |  | 0.25 | -7.7 | -22.0 |  | -7.7 | 2596 | 0 / 25 / 70 / 5 |  |
| `mat/glass_step_2.wav` |  | 0.25 | -7.7 | -20.5 |  | -7.7 | 2645 | 0 / 25 / 70 / 5 |  |
| `mat/glass_step_3.wav` |  | 0.25 | -7.7 | -21.1 |  | -7.7 | 2249 | 0 / 25 / 69 / 6 |  |
| `mat/ignite_1.wav` |  | 0.75 | -3.3 | -19.0 |  | -3.3 | 1646 | 6 / 33 / 55 / 7 |  |
| `mat/ignite_2.wav` |  | 0.75 | -3.3 | -18.1 |  | -3.3 | 1637 | 6 / 29 / 58 / 7 |  |
| `mat/liquid_break_1.wav` |  | 0.90 | -1.6 | -16.1 |  | -1.6 | 2711 | 0 / 21 / 78 / 1 |  |
| `mat/liquid_break_2.wav` |  | 0.90 | -1.6 | -16.3 |  | -1.6 | 2468 | 0 / 11 / 88 / 1 |  |
| `mat/liquid_break_3.wav` |  | 0.90 | -1.6 | -17.7 |  | -1.6 | 2771 | 0 / 21 / 77 / 1 |  |
| `mat/liquid_hit_1.wav` |  | 0.35 | -2.1 | -13.6 |  | -2.1 | 706 | 0 / 87 / 13 / 0 |  |
| `mat/liquid_hit_2.wav` |  | 0.35 | -2.1 | -13.5 |  | -2.1 | 1144 | 0 / 67 / 32 / 0 |  |
| `mat/liquid_hit_3.wav` |  | 0.35 | -2.1 | -13.7 |  | -2.1 | 1775 | 0 / 2 / 98 / 0 |  |
| `mat/liquid_hit_4.wav` |  | 0.35 | -2.1 | -13.5 |  | -2.1 | 2223 | 0 / 0 / 96 / 4 |  |
| `mat/liquid_scrape_1.wav` |  | 1.25 | -6.2 | -20.3 |  | -6.2 | 919 | 5 / 62 / 33 / 0 |  |
| `mat/liquid_step_1.wav` |  | 0.30 | -7.7 | -20.6 |  | -7.7 | 568 | 1 / 96 / 4 / 0 |  |
| `mat/liquid_step_2.wav` |  | 0.30 | -7.7 | -20.2 |  | -7.7 | 748 | 1 / 96 / 3 / 0 |  |
| `mat/liquid_step_3.wav` |  | 0.30 | -7.7 | -19.1 |  | -7.7 | 705 | 1 / 95 / 4 / 0 |  |
| `mat/metal_break_1.wav` |  | 1.00 | -1.6 | -15.8 |  | -1.6 | 1178 | 2 / 67 / 29 / 1 |  |
| `mat/metal_break_2.wav` |  | 1.00 | -1.6 | -16.7 |  | -1.6 | 1125 | 1 / 76 / 23 / 1 |  |
| `mat/metal_break_3.wav` |  | 1.00 | -1.6 | -17.8 |  | -1.6 | 1164 | 0 / 75 / 24 / 1 |  |
| `mat/metal_hit_1.wav` |  | 0.90 | -2.1 | -17.7 |  | -2.1 | 550 | 0 / 98 / 2 / 0 |  |
| `mat/metal_hit_2.wav` |  | 0.90 | -2.1 | -17.9 |  | -2.1 | 561 | 0 / 98 / 2 / 0 |  |
| `mat/metal_hit_3.wav` |  | 0.90 | -2.1 | -17.9 |  | -2.1 | 773 | 0 / 85 / 15 / 0 |  |
| `mat/metal_hit_4.wav` |  | 0.90 | -2.1 | -19.1 |  | -2.1 | 1605 | 0 / 85 / 13 / 1 |  |
| `mat/metal_scrape_1.wav` |  | 1.25 | -6.2 | -19.3 |  | -6.2 | 3083 | 0 / 3 / 74 / 23 |  |
| `mat/metal_step_1.wav` |  | 0.30 | -7.7 | -23.1 |  | -7.7 | 826 | 0 / 86 / 14 / 0 |  |
| `mat/metal_step_2.wav` |  | 0.30 | -7.7 | -23.8 |  | -7.7 | 818 | 0 / 86 / 14 / 0 |  |
| `mat/metal_step_3.wav` |  | 0.30 | -7.7 | -22.8 |  | -7.7 | 637 | 2 / 84 / 14 / 0 |  |
| `mat/plastic_break_1.wav` |  | 0.80 | -1.6 | -18.6 |  | -1.6 | 701 | 8 / 82 / 10 / 1 |  |
| `mat/plastic_break_2.wav` |  | 0.80 | -1.6 | -18.3 |  | -1.6 | 593 | 10 / 74 / 15 / 1 |  |
| `mat/plastic_break_3.wav` |  | 0.80 | -1.6 | -19.7 |  | -1.6 | 626 | 13 / 81 / 5 / 1 |  |
| `mat/plastic_hit_1.wav` |  | 0.30 | -2.1 | -16.4 |  | -2.1 | 235 | 97 / 3 / 0 / 0 |  |
| `mat/plastic_hit_2.wav` |  | 0.30 | -2.1 | -16.5 |  | -2.1 | 487 | 2 / 95 / 3 / 0 |  |
| `mat/plastic_hit_3.wav` |  | 0.30 | -2.1 | -16.9 |  | -2.1 | 386 | 2 / 98 / 0 / 0 |  |
| `mat/plastic_hit_4.wav` |  | 0.30 | -2.1 | -16.0 |  | -2.1 | 912 | 0 / 97 / 3 / 0 |  |
| `mat/plastic_scrape_1.wav` |  | 1.25 | -6.2 | -17.7 |  | -6.2 | 2668 | 0 / 7 / 79 / 14 |  |
| `mat/plastic_step_1.wav` |  | 0.20 | -7.7 | -21.0 |  | -7.7 | 376 | 3 / 97 / 0 / 0 |  |
| `mat/plastic_step_2.wav` |  | 0.20 | -7.7 | -20.7 |  | -7.7 | 342 | 3 / 97 / 0 / 0 |  |
| `mat/plastic_step_3.wav` |  | 0.20 | -7.7 | -22.8 |  | -7.7 | 408 | 3 / 97 / 0 / 0 |  |
| `mat/ricochet_1.wav` |  | 0.50 | -3.3 | -16.0 |  | -3.3 | 3156 | 0 / 0 / 99 / 1 |  |
| `mat/ricochet_2.wav` |  | 0.50 | -3.3 | -16.4 |  | -3.3 | 3585 | 0 / 0 / 99 / 1 |  |
| `mat/ricochet_3.wav` |  | 0.50 | -3.3 | -17.2 |  | -3.3 | 3791 | 0 / 0 / 96 / 4 |  |
| `mat/soft_break_1.wav` |  | 0.80 | -1.6 | -15.4 |  | -1.6 | 593 | 63 / 2 / 24 / 11 |  |
| `mat/soft_break_2.wav` |  | 0.80 | -1.6 | -15.9 |  | -1.6 | 567 | 60 / 3 / 26 / 11 |  |
| `mat/soft_break_3.wav` |  | 0.80 | -1.6 | -15.7 |  | -1.6 | 777 | 69 / 3 / 19 / 9 |  |
| `mat/soft_hit_1.wav` |  | 0.30 | -2.1 | -14.9 |  | -2.1 | 80 | 99 / 1 / 0 / 0 |  |
| `mat/soft_hit_2.wav` |  | 0.30 | -2.1 | -15.2 |  | -2.1 | 94 | 99 / 1 / 0 / 0 |  |
| `mat/soft_hit_3.wav` |  | 0.30 | -2.1 | -14.6 |  | -2.1 | 105 | 99 / 1 / 0 / 0 |  |
| `mat/soft_hit_4.wav` |  | 0.30 | -2.1 | -15.3 |  | -2.1 | 131 | 99 / 1 / 0 / 0 |  |
| `mat/soft_scrape_1.wav` |  | 1.25 | -6.2 | -19.0 |  | -6.2 | 3717 | 0 / 1 / 61 / 38 |  |
| `mat/soft_step_1.wav` |  | 0.25 | -7.7 | -18.4 |  | -7.7 | 1076 | 65 / 3 / 25 / 7 |  |
| `mat/soft_step_2.wav` |  | 0.25 | -7.7 | -17.9 |  | -7.7 | 1039 | 67 / 2 / 24 / 8 |  |
| `mat/soft_step_3.wav` |  | 0.25 | -7.7 | -18.5 |  | -7.7 | 1032 | 66 / 3 / 24 / 7 |  |
| `mat/splash_1.wav` |  | 0.35 | -3.3 | -16.0 |  | -3.3 | 2786 | 0 / 59 / 36 / 5 |  |
| `mat/splash_2.wav` |  | 0.65 | -3.3 | -17.4 |  | -3.3 | 1062 | 20 / 32 / 46 / 2 |  |
| `mat/splash_3.wav` |  | 0.95 | -3.3 | -16.0 |  | -3.3 | 881 | 32 / 3 / 62 / 4 |  |
| `mat/splash_4.wav` |  | 1.25 | -3.3 | -16.8 |  | -3.3 | 625 | 25 / 18 / 53 / 3 |  |
| `mat/stone_break_1.wav` |  | 1.00 | -1.6 | -21.0 |  | -1.6 | 373 | 48 / 43 / 8 / 2 |  |
| `mat/stone_break_2.wav` |  | 1.00 | -1.6 | -19.8 |  | -1.6 | 384 | 50 / 40 / 8 / 2 |  |
| `mat/stone_break_3.wav` |  | 1.00 | -1.6 | -20.4 |  | -1.6 | 398 | 52 / 39 / 7 / 2 |  |
| `mat/stone_hit_1.wav` |  | 0.35 | -2.1 | -16.6 |  | -2.1 | 135 | 92 / 8 / 0 / 0 |  |
| `mat/stone_hit_2.wav` |  | 0.35 | -2.1 | -17.2 |  | -2.1 | 165 | 92 / 8 / 0 / 0 |  |
| `mat/stone_hit_3.wav` |  | 0.35 | -2.1 | -18.5 |  | -2.1 | 261 | 90 / 10 / 0 / 0 |  |
| `mat/stone_hit_4.wav` |  | 0.35 | -2.1 | -18.6 |  | -2.1 | 346 | 90 / 2 / 8 / 0 |  |
| `mat/stone_scrape_1.wav` |  | 1.25 | -6.2 | -18.2 |  | -6.2 | 1354 | 3 / 45 / 49 / 3 |  |
| `mat/stone_step_1.wav` |  | 0.22 | -7.7 | -20.0 |  | -7.7 | 144 | 99 / 0 / 1 / 0 |  |
| `mat/stone_step_2.wav` |  | 0.22 | -7.7 | -19.7 |  | -7.7 | 128 | 99 / 0 / 1 / 0 |  |
| `mat/stone_step_3.wav` |  | 0.22 | -7.7 | -19.8 |  | -7.7 | 156 | 98 / 0 / 1 / 1 |  |
| `mat/wood_break_1.wav` |  | 0.85 | -1.6 | -17.6 |  | -1.6 | 493 | 13 / 83 / 4 / 0 |  |
| `mat/wood_break_2.wav` |  | 0.85 | -1.6 | -19.9 |  | -1.6 | 967 | 11 / 84 / 5 / 0 |  |
| `mat/wood_break_3.wav` |  | 0.85 | -1.6 | -18.0 |  | -1.6 | 401 | 44 / 52 / 3 / 0 |  |
| `mat/wood_hit_1.wav` |  | 0.30 | -2.1 | -15.9 |  | -2.1 | 213 | 95 / 5 / 0 / 0 |  |
| `mat/wood_hit_2.wav` |  | 0.30 | -2.1 | -16.4 |  | -2.1 | 259 | 40 / 60 / 0 / 0 |  |
| `mat/wood_hit_3.wav` |  | 0.30 | -2.1 | -15.9 |  | -2.1 | 311 | 8 / 92 / 0 / 0 |  |
| `mat/wood_hit_4.wav` |  | 0.30 | -2.1 | -16.2 |  | -2.1 | 377 | 8 / 92 / 0 / 0 |  |
| `mat/wood_scrape_1.wav` |  | 1.25 | -6.2 | -21.5 |  | -6.2 | 1779 | 3 / 24 / 68 / 5 |  |
| `mat/wood_step_1.wav` |  | 0.22 | -7.7 | -20.1 |  | -7.7 | 141 | 98 / 1 / 0 / 0 |  |
| `mat/wood_step_2.wav` |  | 0.22 | -7.7 | -19.8 |  | -7.7 | 175 | 98 / 1 / 0 / 0 |  |
| `mat/wood_step_3.wav` |  | 0.22 | -7.7 | -20.5 |  | -7.7 | 138 | 98 / 1 / 0 / 0 |  |
| `music_loop.wav` | `music` | 20.00 | -6.0 | -19.0 |  | -6.0 | 213 | 85 / 14 / 2 / 0 | 3.1 |
| `n_equip.wav` |  | 0.08 | -6.9 | -19.6 |  | -6.9 | 3785 | 2 / 43 / 25 / 30 |  |
| `n_melee_hit.wav` |  | 0.14 | -0.9 | -14.7 |  | -0.9 | 346 | 95 / 1 / 3 / 2 |  |
| `n_swing.wav` |  | 0.22 | -3.7 | -16.6 |  | -3.7 | 5876 | 0 / 10 / 41 / 49 |  |
| `n_use.wav` |  | 0.40 | -6.9 | -15.8 |  | -6.9 | 722 | 4 / 86 / 7 / 3 |  |
| `n_zattack.wav` |  | 0.35 | -1.9 | -13.0 |  | -1.9 | 306 | 74 / 23 / 2 / 0 |  |
| `n_zdeath.wav` |  | 0.90 | -1.4 | -13.3 |  | -1.4 | 228 | 83 / 16 / 1 / 0 |  |
| `n_zgroan_a.wav` |  | 1.10 | -3.1 | -14.5 |  | -3.1 | 173 | 86 / 13 / 1 / 0 |  |
| `n_zgroan_b.wav` |  | 0.90 | -3.1 | -16.3 |  | -3.1 | 223 | 85 / 14 / 1 / 0 |  |
| `n_zwindup.wav` |  | 0.50 | -5.2 | -16.2 |  | -5.2 | 220 | 72 / 27 / 1 / 0 |  |
| `physgun_grab.wav` | `physgun_grab` | 0.16 | -3.1 | -10.4 | -7.6 | -10.7 | 436 | 0 / 100 / 0 / 0 |  |
| `physgun_hum.wav` | `physgun_hum` | 2.00 | -9.0 | -15.4 |  | -9.0 | 120 | 96 / 4 / 0 / 0 | 1.3 |
| `physgun_release.wav` | `physgun_release` | 0.16 | -3.1 | -10.8 | -7.2 | -10.3 | 442 | 0 / 100 / 0 / 0 |  |
| `physgun_strain.wav` | `physgun_strain` | 2.00 | -12.0 | -21.1 |  | -12.0 | 388 | 63 / 29 / 8 / 0 | 4.1 |
| `pickup.wav` | `pickup` | 0.39 | -3.1 | -14.1 | -4.9 | -8.0 | 1395 | 0 / 0 / 100 / 0 |  |
| `placement-a.ogg` | `place` | 0.10 | 1.9 | -13.6 | -11.1 | -9.2 | 703 | 21 / 61 / 18 / 0 |  |
| `placement-b.ogg` | `place` | 0.10 | 2.1 | -12.7 | -11.1 | -9.0 | 391 | 67 / 16 / 16 / 0 |  |
| `placement-c.ogg` | `place` | 0.10 | 1.8 | -13.7 | -11.1 | -9.3 | 509 | 17 / 79 / 4 / 0 |  |
| `placement-d.ogg` | `place` | 0.12 | 2.0 | -12.0 | -11.1 | -9.1 | 226 | 75 / 17 / 8 / 0 |  |
| `punt.wav` | `punt` | 0.20 | -0.9 | -13.6 | -7.1 | -8.0 | 236 | 97 / 1 / 1 / 1 |  |
| `removal-a.ogg` | `break` | 0.44 | 2.0 | -14.8 | -8.1 | -6.1 | 144 | 99 / 1 / 0 / 0 |  |
| `removal-b.ogg` | `break` | 0.38 | 2.0 | -14.0 | -8.1 | -6.1 | 420 | 74 / 15 / 10 / 0 |  |
| `removal-c.ogg` | `break` | 0.41 | 2.1 | -14.7 | -8.1 | -6.0 | 211 | 96 / 3 / 1 / 0 |  |
| `removal-d.ogg` | `break` | 0.41 | 2.0 | -14.3 | -8.1 | -6.1 | 170 | 96 / 3 / 1 / 0 |  |
| `remove.wav` | `remove` | 0.18 | -3.1 | -17.3 | -4.9 | -8.0 | 1371 | 4 / 79 / 8 / 9 |  |
| `rope.wav` | `rope` | 0.16 | -4.4 | -13.3 | -4.7 | -9.1 | 414 | 0 / 100 / 0 / 0 |  |
| `rotate.ogg` | `rotate` | 0.03 | -1.0 | -7.9 | -10.1 | -11.1 | 246 | 78 / 22 / 0 / 0 |  |
| `rotate_b.wav` | `rotate` | 0.09 | -9.0 | -21.1 | -10.1 | -19.1 | 290 | 0 / 100 / 0 / 0 |  |
| `rotate_c.wav` | `rotate` | 0.09 | -9.0 | -21.7 | -10.1 | -19.1 | 334 | 0 / 100 / 0 / 0 |  |
| `round_lose.wav` | `round_lose` | 1.40 | -2.5 | -16.9 | -3.5 | -6.0 | 458 | 19 / 81 / 0 / 0 |  |
| `round_start.wav` | `round_start` | 1.18 | -1.9 | -14.9 | -4.1 | -6.0 | 524 | 0 / 83 / 17 / 0 |  |
| `round_win.wav` | `round_win` | 1.42 | -1.9 | -15.2 | -4.1 | -6.0 | 693 | 0 / 32 / 68 / 0 |  |
| `skid.ogg` | `skid` | 3.51 | -7.6 | -22.2 | -0.4 | -8.0 | 1871 | 0 / 2 / 84 / 14 |  |
| `snap_1.wav` | `snap` | 0.07 | -11.0 | -26.4 |  | -11.0 | 1723 | 0 / 0 / 100 / 0 |  |
| `snap_2.wav` | `snap` | 0.07 | -11.0 | -25.2 |  | -11.0 | 2026 | 0 / 0 / 99 / 1 |  |
| `snap_3.wav` | `snap` | 0.07 | -11.0 | -25.9 |  | -11.0 | 2380 | 0 / 0 / 99 / 1 |  |
| `spawn.wav` | `spawn` | 0.22 | -3.1 | -12.6 | -5.4 | -8.5 | 1059 | 0 / 64 / 36 / 0 |  |
| `toggle.ogg` | `toggle` | 0.01 | -1.1 | -8.7 | -7.3 | -8.4 | 2541 | 0 / 0 / 90 / 10 |  |
| `tyre_roll.wav` | `tyre_roll` | 2.00 | -12.0 | -24.1 |  | -12.0 | 968 | 4 / 65 / 28 / 3 | 1.3 |
| `undo.wav` | `undo` | 0.22 | -4.4 | -14.4 | -3.6 | -8.0 | 458 | 0 / 100 / 0 / 0 |  |
| `unfreeze.wav` | `unfreeze` | 0.36 | -4.4 | -14.7 | -3.6 | -8.0 | 1284 | 0 / 0 / 100 / 0 |  |
| `voice/blaster/blaster_1.wav` |  | 0.26 | -5.5 | -23.2 |  | -5.5 | 1038 | 1 / 54 / 45 / 0 |  |
| `voice/blaster/blaster_2.wav` |  | 0.26 | -5.5 | -21.3 |  | -5.5 | 1128 | 1 / 52 / 46 / 1 |  |
| `voice/blaster/blaster_3.wav` |  | 0.26 | -5.5 | -22.7 |  | -5.5 | 1127 | 1 / 50 / 48 / 1 |  |
| `voice/blaster/blaster_far_1.wav` |  | 0.80 | -22.5 | -37.1 |  | -22.5 | 726 | 0 / 79 / 21 / 0 |  |
| `voice/blaster/blaster_far_2.wav` |  | 0.80 | -22.5 | -43.4 |  | -22.5 | 766 | 0 / 85 / 15 / 0 |  |
| `voice/blaster/blaster_far_3.wav` |  | 0.80 | -22.5 | -44.6 |  | -22.5 | 819 | 0 / 81 / 19 / 0 |  |
| `voice/empty/empty_1.wav` |  | 0.12 | -9.0 | -22.5 |  | -9.0 | 313 | 0 / 100 / 0 / 0 |  |
| `voice/empty/empty_2.wav` |  | 0.12 | -9.0 | -23.1 |  | -9.0 | 282 | 0 / 100 / 0 / 0 |  |
| `voice/empty/empty_3.wav` |  | 0.12 | -9.0 | -24.8 |  | -9.0 | 341 | 0 / 100 / 0 / 0 |  |
| `voice/launcher/launcher_1.wav` |  | 0.90 | -3.0 | -19.8 |  | -3.0 | 79 | 94 / 4 / 2 / 0 |  |
| `voice/launcher/launcher_2.wav` |  | 0.90 | -3.0 | -18.7 |  | -3.0 | 80 | 94 / 4 / 2 / 0 |  |
| `voice/launcher/launcher_3.wav` |  | 0.90 | -3.0 | -19.3 |  | -3.0 | 76 | 94 / 4 / 2 / 0 |  |
| `voice/launcher/launcher_far_1.wav` |  | 1.30 | -17.0 | -30.4 |  | -17.0 | 124 | 95 / 5 / 0 / 0 |  |
| `voice/launcher/launcher_far_2.wav` |  | 1.30 | -17.0 | -30.7 |  | -17.0 | 102 | 96 / 4 / 0 / 0 |  |
| `voice/launcher/launcher_far_3.wav` |  | 1.30 | -17.0 | -32.2 |  | -17.0 | 118 | 95 / 5 / 0 / 0 |  |
| `voice/reload/reload_1.wav` |  | 1.51 | -8.0 | -23.6 |  | -8.0 | 2570 | 0 / 4 / 75 / 21 |  |
| `voice/reload/reload_2.wav` |  | 1.58 | -8.0 | -23.0 |  | -8.0 | 2278 | 2 / 7 / 77 / 15 |  |
| `voice/reload/reload_3.wav` |  | 1.45 | -8.0 | -22.9 |  | -8.0 | 2552 | 0 / 4 / 78 / 18 |  |
| `voice/reload_rifle/reload_rifle_1.wav` |  | 1.47 | -8.0 | -27.5 |  | -8.0 | 2374 | 0 / 14 / 74 / 12 |  |
| `voice/reload_rifle/reload_rifle_2.wav` |  | 1.53 | -8.0 | -27.0 |  | -8.0 | 2206 | 0 / 25 / 68 / 8 |  |
| `voice/reload_rifle/reload_rifle_3.wav` |  | 1.41 | -8.0 | -27.1 |  | -8.0 | 2264 | 0 / 7 / 82 / 10 |  |
| `voice/reload_shotgun/reload_shotgun_1.wav` |  | 0.44 | -8.0 | -20.9 |  | -8.0 | 2814 | 1 / 15 / 56 / 27 |  |
| `voice/reload_shotgun/reload_shotgun_2.wav` |  | 0.46 | -8.0 | -21.5 |  | -8.0 | 2229 | 4 / 21 / 56 / 19 |  |
| `voice/reload_shotgun/reload_shotgun_3.wav` |  | 0.42 | -8.0 | -21.4 |  | -8.0 | 2621 | 0 / 9 / 68 / 23 |  |
| `voice/repeater/repeater_1.wav` |  | 0.22 | -6.0 | -23.8 |  | -6.0 | 687 | 10 / 71 / 19 / 0 |  |
| `voice/repeater/repeater_2.wav` |  | 0.22 | -6.0 | -23.0 |  | -6.0 | 645 | 8 / 78 / 14 / 0 |  |
| `voice/repeater/repeater_3.wav` |  | 0.22 | -6.1 | -24.6 |  | -6.1 | 685 | 8 / 76 / 16 / 0 |  |
| `voice/repeater/repeater_far_1.wav` |  | 0.70 | -23.0 | -42.2 |  | -23.0 | 656 | 0 / 82 / 17 / 0 |  |
| `voice/repeater/repeater_far_2.wav` |  | 0.70 | -23.0 | -43.9 |  | -23.0 | 686 | 0 / 92 / 7 / 0 |  |
| `voice/repeater/repeater_far_3.wav` |  | 0.70 | -23.1 | -40.2 |  | -23.1 | 624 | 1 / 85 / 15 / 0 |  |
| `voice/rifle/rifle_1.wav` |  | 0.32 | -3.5 | -21.0 |  | -3.5 | 496 | 24 / 70 / 6 / 0 |  |
| `voice/rifle/rifle_2.wav` |  | 0.32 | -3.7 | -21.6 |  | -3.7 | 454 | 27 / 69 / 4 / 0 |  |
| `voice/rifle/rifle_3.wav` |  | 0.32 | -3.5 | -22.3 |  | -3.5 | 494 | 24 / 71 / 5 / 0 |  |
| `voice/rifle/rifle_far_1.wav` |  | 1.30 | -17.5 | -38.7 |  | -17.5 | 671 | 1 / 90 / 9 / 0 |  |
| `voice/rifle/rifle_far_2.wav` |  | 1.30 | -17.5 | -37.9 |  | -17.5 | 647 | 0 / 92 / 7 / 0 |  |
| `voice/rifle/rifle_far_3.wav` |  | 1.30 | -17.5 | -38.0 |  | -17.5 | 645 | 2 / 88 / 10 / 0 |  |
| `voice/shotgun/shotgun_1.wav` |  | 0.55 | -2.5 | -20.9 |  | -2.5 | 249 | 60 / 40 / 0 / 0 |  |
| `voice/shotgun/shotgun_2.wav` |  | 0.55 | -2.5 | -22.3 |  | -2.5 | 233 | 64 / 36 / 0 / 0 |  |
| `voice/shotgun/shotgun_3.wav` |  | 0.55 | -2.6 | -18.8 |  | -2.6 | 251 | 63 / 37 / 0 / 0 |  |
| `voice/shotgun/shotgun_far_1.wav` |  | 1.40 | -15.5 | -37.6 |  | -15.5 | 640 | 1 / 96 / 3 / 0 |  |
| `voice/shotgun/shotgun_far_2.wav` |  | 1.40 | -15.5 | -36.4 |  | -15.5 | 589 | 0 / 98 / 2 / 0 |  |
| `voice/shotgun/shotgun_far_3.wav` |  | 1.40 | -15.5 | -35.3 |  | -15.5 | 595 | 0 / 98 / 2 / 0 |  |
| `voice/smg/smg_1.wav` |  | 0.14 | -8.7 | -23.2 |  | -8.7 | 2719 | 0 / 6 / 77 / 17 |  |
| `voice/smg/smg_2.wav` |  | 0.14 | -8.5 | -22.3 |  | -8.5 | 2950 | 0 / 5 / 72 / 22 |  |
| `voice/smg/smg_3.wav` |  | 0.14 | -8.6 | -22.7 |  | -8.6 | 2629 | 0 / 12 / 71 / 18 |  |
| `voice/smg/smg_far_1.wav` |  | 0.45 | -27.5 | -45.7 |  | -27.5 | 844 | 0 / 63 / 37 / 0 |  |
| `voice/smg/smg_far_2.wav` |  | 0.45 | -27.6 | -45.6 |  | -27.6 | 757 | 6 / 75 / 19 / 0 |  |
| `voice/smg/smg_far_3.wav` |  | 0.45 | -27.5 | -45.7 |  | -27.5 | 740 | 6 / 73 / 21 / 0 |  |
| `voice/sniper/sniper_1.wav` |  | 0.80 | -2.5 | -21.4 |  | -2.5 | 332 | 39 / 60 / 0 / 0 |  |
| `voice/sniper/sniper_2.wav` |  | 0.80 | -2.5 | -21.3 |  | -2.5 | 301 | 44 / 56 / 0 / 0 |  |
| `voice/sniper/sniper_3.wav` |  | 0.80 | -2.6 | -22.8 |  | -2.6 | 324 | 44 / 56 / 0 / 0 |  |
| `voice/sniper/sniper_far_1.wav` |  | 2.00 | -15.6 | -35.1 |  | -15.6 | 565 | 2 / 92 / 6 / 0 |  |
| `voice/sniper/sniper_far_2.wav` |  | 2.00 | -15.5 | -37.0 |  | -15.5 | 653 | 1 / 94 / 5 / 0 |  |
| `voice/sniper/sniper_far_3.wav` |  | 2.00 | -15.5 | -33.1 |  | -15.5 | 586 | 1 / 92 / 7 / 0 |  |
| `voice/swing_axe/swing_axe_1.wav` |  | 0.42 | -7.0 | -21.4 |  | -7.0 | 1259 | 1 / 39 / 60 / 0 |  |
| `voice/swing_axe/swing_axe_2.wav` |  | 0.42 | -7.0 | -21.2 |  | -7.0 | 1258 | 1 / 40 / 58 / 0 |  |
| `voice/swing_axe/swing_axe_3.wav` |  | 0.42 | -7.0 | -21.0 |  | -7.0 | 1214 | 1 / 39 / 60 / 0 |  |
| `voice/swing_bat/swing_bat_1.wav` |  | 0.30 | -8.5 | -24.2 |  | -8.5 | 2270 | 0 / 6 / 89 / 6 |  |
| `voice/swing_bat/swing_bat_2.wav` |  | 0.30 | -8.5 | -22.2 |  | -8.5 | 2200 | 0 / 8 / 86 / 6 |  |
| `voice/swing_bat/swing_bat_3.wav` |  | 0.30 | -8.5 | -25.1 |  | -8.5 | 2218 | 0 / 8 / 87 / 6 |  |
| `voice/swing_knife/swing_knife_1.wav` |  | 0.20 | -10.0 | -22.0 |  | -10.0 | 4845 | 0 / 0 / 38 / 62 |  |
| `voice/swing_knife/swing_knife_2.wav` |  | 0.20 | -10.0 | -24.0 |  | -10.0 | 4809 | 0 / 0 / 40 / 60 |  |
| `voice/swing_knife/swing_knife_3.wav` |  | 0.20 | -10.0 | -23.5 |  | -10.0 | 4924 | 0 / 0 / 40 / 59 |  |
| `voice/throw/throw_1.wav` |  | 0.34 | -8.0 | -23.8 |  | -8.0 | 1972 | 0 / 14 / 83 / 3 |  |
| `voice/throw/throw_2.wav` |  | 0.34 | -8.0 | -22.5 |  | -8.0 | 2044 | 0 / 8 / 88 / 4 |  |
| `voice/throw/throw_3.wav` |  | 0.34 | -8.0 | -20.7 |  | -8.0 | 2061 | 0 / 8 / 88 / 3 |  |
| `walking.ogg` | `step` | 0.90 | -16.1 | -33.4 |  | -16.1 | 1100 | 67 / 10 / 14 / 8 |  |
| `weapon_change.ogg` | `tool` | 0.41 | 1.7 | -21.0 | -9.7 | -8.0 | 5039 | 0 / 1 / 35 / 64 |  |
| `weld.wav` | `weld` | 0.18 | -2.5 | -16.1 | -5.5 | -8.0 | 1653 | 9 / 1 / 87 / 4 |  |

Sound files: 258, 12.0 MB in `assets/sounds`. Wave 3 added about 4.0 MB of new files and removed 0.5 MB of unused ones (net +3.5 MB).

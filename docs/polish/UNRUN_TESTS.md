# Tests that nothing runs

Written by team gate, 2026-12-23. "Nothing runs it" means: the file name appears in no shell script (`game/tests/*.sh`, `tools/*.sh`, `packaging/`), no document under `docs/`, and no other script under `game/`. Found by a search of the names (a runner that builds a name from pieces would be missed; none was found). `game/tests/` has 502 test scripts: 234 are named by a runner script, 145 only by documents (somebody runs them by hand, from the command in the file's header), 17 only by other scripts, and **106 by nothing**.

## The 106, by kind

**Check (38):** `b_hold_unit`, `d_audio_len`, `d_join_code`, `d_load_all`, `f0_classify`, `f2_cursor`, `f2_refuse`, `f_compile`, `f_lang`, `g_mats`, `h_load`, `h_webhook`, `int_input`, `l1_options`, `l5_lessons`, `l5_maps`, `l5_yard`, `n0_host_fit`, `n0_rev_host`, `p2_race_foot`, `p2_relay_leave`, `p_load`, `pl1d_load`, `q3_probe`, `q_play`, `r_weapon_ids`, `snd_wave3_world`, `v2_scale`, `v5_vote`, `x1_classic`, `x1_outfit`, `x_aabb`, `x_net_unit`, `x_third`, `z_barricade_rules`, `z_barricade_sim`, `z_laststand`, `z_load`

**Performance or soak run (8):** `c2_perf`, `f_perf`, `g_perf`, `h_overhead`, `m_bench`, `x0_perf`, `y_soak`, `z_soak`

**Picture or clip maker (needs a window; writes pictures) (48):** `a_shots`, `b_hold_shot`, `b_shot`, `c1_shot`, `c2_mode_shot`, `c2_shot`, `c_shot`, `d_shot`, `e_vehicle_shots`, `f0_sheet`, `f2_shots`, `g_shots`, `gaps_wheel_shot`, `gaps_zombies_shot`, `h0_shot`, `h4_shot`, `h_examples`, `h_shot`, `h_town_clip`, `l2_shot_menu`, `l3_shot`, `l5_shots`, `l5_ui_shot`, `n0_shot_game`, `n0_shot_host`, `n0_wheel_shot`, `n0_yard_shot`, `n_shot`, `p2_thumb`, `pl1d_catalog`, `pl1d_look`, `q_board_shot`, `q_ui_shots`, `q_yard_shots`, `r_ml_shot`, `r_shots`, `t_spawn_shots`, `v1_shot_boot`, `v1_thumb_boot`, `x0_shot`, `x1_shot`, `x_end_shot`, `x_ui_shot`, `x_wshot`, `x_wshot3`, `y_hudshot`, `y_shots`, `z_shot_ls`

**Helper or debugging aid (not a test) (12):** `c1_probe`, `e_inspect`, `f_fakes`, `h0_montage`, `h4_probe`, `h_scene`, `j1_util`, `s_trace`, `z_bots`, `z_probe`, `z_probe2`, `z_probe_ls`

The picture and clip makers belong to the people who made the pictures; they were not run (they write PNGs and clips next to `game/`, and need a window). The helpers are libraries or prints for development.

## Run once (`game/tests/gate/gate_unrun.sh`, one process at a time, own data folder in `scratch/`, 75 s limit)

The checks and the performance runs that work headless, with the command of the file's own header (ports changed). The last column is the last line the run printed that says how it went; the run of `f_perf` is the one before its one-line fix (see below).

| Test | Result | Seconds | Last line |
|---|---|---|---|
| `b_hold_unit` | ran (exit 0) | 36 | [b] b_hold_unit RESULT PASS (29 checks, 0 failed) |
| `d_audio_len` | ran (exit 0) | 23 | [test] PASS audio names |
| `d_join_code` | ran (exit 0) | 15 | [test] PASS join codes |
| `d_load_all` | ran (exit 0) | 15 | [test] PASS scripts load |
| `f0_classify` | ran (exit 0) | 15 | [b] f0_classify RESULT PASS (22 checks, 0 failed) |
| `f_compile` | ran (exit 0) | 14 | [f_compile] ok |
| `f_lang` | ran (exit 0) | 21 | [f_lang] 352 passed, 0 failed |
| `f_perf` | FAIL | 20 | [f_perf] FAIL |
| `g_mats` | ran (exit 0) | 27 | (it prints, no summary line) |
| `h_load` | ran (exit 0) | 17 | [test] PASS scripts load |
| `h_overhead` | ran (exit 0) | 41 | [test] PASS overhead |
| `l1_options` | ran (exit 0) | 24 | [l1] PASS l1_options |
| `l5_lessons` | ran (exit 0) | 35 | [l5] PASS |
| `l5_maps` | some checks FAIL | 28 | [l5maps] FAIL (1) |
| `l5_yard` | ran (exit 0) | 19 | [l5y] PASS |
| `n0_host_fit` | ran (exit 0) | 22 | [b] n0_host_fit RESULT PASS (6 checks, 0 failed) |
| `p2_race_foot` | ran (exit 0) | 24 | [b] p2_race_foot RESULT PASS (6 checks, 0 failed) |
| `p2_relay_leave` | ran (exit 0) | 40 | [b] p2_relay_leave RESULT PASS (8 checks, 0 failed) |
| `p_load` | ran (exit 0) | 28 | [test] PASS load |
| `pl1d_load` | TIMEOUT (90 s) | 90 | (it prints, no summary line) |
| `q3_probe` | ran (exit 0) | 47 | [q3] done; watchdog log: [] |
| `r_weapon_ids` | ran (exit 0) | 19 | [r] PASS |
| `snd_wave3_world` | ran (exit 0) | 49 | [b] snd_wave3_world RESULT PASS (22 checks, 0 failed) |
| `v2_scale` | ran (exit 0) | 28 | [b] v2_scale RESULT PASS (24 checks, 0 failed) |
| `v5_vote` | some checks FAIL | 19 | [b] v5_vote RESULT FAIL (4 checks, 1 failed) |
| `x1_classic` | ran (exit 0) | 17 | [test] PASS |
| `x1_outfit` | ran (exit 0) | 14 | [test] PASS |
| `x_aabb` | ran (exit 0) | 15 | (it prints, no summary line) |
| `x_net_unit` | ran (exit 0) | 14 | [xnet] unit done, failures=0 |
| `y_soak` | ran (exit 0) | 41 | [y_soak] PASS |
| `z_load` | ran (exit 0) | 17 | [test] PASS z_load |

Checks and performance runs **not** run (15): `f2_cursor`, `f2_refuse`, `h_webhook`, `int_input`, `n0_rev_host`, `q_play`, `x_third`, `z_barricade_rules`, `z_barricade_sim`, `z_laststand`, `c2_perf`, `g_perf`, `m_bench`, `x0_perf`, `z_soak`. Reasons, from their headers: they need a window (`f2_cursor`, `int_input`, `c2_perf`, `g_perf`, `x0_perf`), a second process (`f2_refuse`), a local socket (`h_webhook`: a fake web server on this PC, no network services), arguments that name a map or a clip (`m_bench`, `h_town_clip`), or have no run command in the header and belong to a script that is not in the repository (`z_barricade_rules`, `z_laststand`, `z_soak`).

## Named only by documents or by other scripts (162): not run here

They are run by hand from a document or a header, or are called by another test. Listed so that nothing is lost; the integrator can run them with the command in their header.

Documents only (145): `a_voxel_unit`, `b_feel`, `c3_shot`, `f_logic`, `f_shot`, `g1_shot_lie`, `g1_shots`, `g2_shot_emotes`, `g2_shots`, `g3_shots`, `gaps_shots`, `h0_slide`, `h_clip`, `h_highlight`, `h_replay`, `int_clientload`, `int_depth_shot`, `int_first`, `int_fly`, `int_keys`, `int_logic`, `int_prof`, `j1_load`, `j1_shot`, `l0_wiring`, `l1_shots`, `l2_make_carts`, `l2_shot`, `l3_relay_nat`, `l3_relay_proto`, `l3_relay_security`, `l4_mcp`, `l4_shot`, `l5_barricade`, `m_shot`, `n0_modes`, `n0_stock`, `n0_watchdog`, `n0_waterwheel`, `p1_genmodels`, `p1_shot`, `p1_taps_shot`, `p1_thumbs`, `p2_flood`, `p2_flood_shot`, `p2_map_shot`, `p2_race`, `p2_race_shot`, `p3_arcade`, `p3_bot_drive`, `p3_games`, `p3_league`, `p3_shot`, `p3_shot_arena`, `p3_shot_league`, `p3_skill`, `p3_watchdog`, `p4_basic`, `p4_big`, `p4_hit`, `p4_limits`, `p4_modes`, `p4_probe`, `p4_shot`, `p4_stream`, `p_mode_round`, `pl1_shot_climb`, `pl1_shot_drive`, `pl1_shot_outfits`, `pl1b_body`, `pl1b_mirror_unit`, `pl1b_shots`, `pl1l_light`, `pl1l_unit`, `pl_comfort`, `pl_comfort_shots`, `pl_wires`, `q3_bench`, `q3_watchdog`, `r_belt`, `r_farm`, `r_first15`, `r_flow`, `r_forms`, `r_logistics`, `r_machine`, `r_mill`, `r_power_p1`, `r_shot`, `r_shot2`, `r_tool`, `s_lab_shot`, `s_shot`, `s_simshot`, `t_shots`, `tick_prof`, `u_shot_pose`, `u_shot_seats`, `u_shot_ui`, `u_shot_vehicles`, `u_shot_water`, `v0_options`, `v0_save`, `v0_zoo_blocks`, `v0_zoo_shot`, `v1_exhibit`, `v1_explain`, `v1_forge_parts`, `v1_shot`, `v1_wheels`, `v1_zoo_world`, `v2_blocks`, `v2_impact`, `v2_overnight`, `v2_plans`, `v2_shots`, `v2_stream`, `v2_twist`, `v3_shots`, `v4_shots`, `v5_heist`, `v5_rooms`, `v5_shots`, `v5_tele`, `v6_gate_shot`, `v6_holo_shot`, `v6_kin_shot`, `v6_kin_tune`, `v6_kinetic`, `v_shot`, `w5_labels`, `w5_looks`, `w5_prompt`, `w5_raft`, `w5_shots`, `w5_wheels`, `w_gen`, `w_shots`, `x1_items`, `x1_lod`, `x1_rig`, `x2_perf`, `x2_shot`, `x3_shot`, `z_barricade_round`

Other scripts only (17): `b_util`, `e_fakes`, `f_genmodels`, `f_thumbs`, `g1_dig_mode`, `h0_seat`, `l3_nat`, `l4_client`, `n_mode`, `p2_relay`, `pl1d_dress`, `stored_util`, `u_util`, `x0_util`, `x2_util`, `x3_util`, `z_shot`


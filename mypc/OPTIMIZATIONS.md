# Tuning this port for your PC

`mypc\run_mypc.ps1` detects your hardware and picks the `VICTORY_*` settings for it.
This guide explains what it does, what every knob means, and how to test changes safely.

Everything here follows the project's own discipline (see `FPS_WAVE_LOG.md`):
**change one thing at a time, A/B it, write down what happened.**

---

## 1. Build & prerequisites (Windows)

```powershell
cargo build --release            # needs the Rust toolchain from rust-toolchain.toml + MSVC build tools
dotnet build rx580\modmenu -c Release   # optional: the in-game mod menu (.NET 8 SDK)
```

- `D3D12Core.dll` (Agility SDK) must be in a `D3D12` folder next to `victory.exe`.
- **.NET 8 Desktop Runtime** is only needed for the mod menu (`-NoMenu` skips it).
- **Do not run as administrator**: an elevated session gets its own driver shader
  cache, so every prepared shader cache is wasted.
- Your own copy of the Xbox Series game files (`game_scarlett_master.exe`).
  No game files belong in this repo.

## 2. What the auto profile does

Detection: GPU name + VRAM (nvidia-smi, registry `HardwareInformation.qwMemorySize`,
or `AdapterRAM`), CPU cores/threads + hybrid (P/E) detection, total RAM, page file.

| Tier | Rule | Output | Render scale | L0 overflow cap |
|---|---|---|---|---|
| `high` | dGPU, VRAM ≥ 10 GB | 1920x1080 | 1.0 (native) | 2048–6144 MB (½ VRAM, clamped) |
| `mid` | dGPU, 6–10 GB (the stock RX 580 case) | 1920x1080 | title's 2/3 | 4096 MB |
| `low` | dGPU, < 6 GB | 1280x720 | title's 2/3 | 1024–3072 MB |
| `igpu` | no dedicated GPU | 1280x720 | title's 2/3 | 1024 MB, expect heavy sharing |

Other rules:

| Detected | Setting chosen |
|---|---|
| RAM ≤ 32 GB | `RESIDENCY_LIMITED=1` (budgets of a smaller PC), watchdog `MaxGB=27` |
| RAM 33–48 GB | watchdog `MaxGB=34` |
| RAM > 48 GB | watchdog `MaxGB=40` |
| logical cores ≤ 8 | `THIN_THREADS=logical-2` (min 2), `LAND_THREADS=2`, `MAP_THREADS=1` |
| logical cores ≥ 12 | `VICTORY_CPU_PROFILE=1` — the runtime scales thin/land/map/wide/under/view/dstorage worker counts to your thread count by itself (`-NoCpuProfile` opts out) |
| Intel 12th gen+ / Core Ultra (hybrid) | `PLACE_APART=1` (victory-list helpers to E-cores); `-NoHybridPinning` to disable |
| always | `TITLE_HIGHEST=-1` (fixes the priority-inversion stalls), `THIN=1`, `PIPELINE_BOOK=1`, `RELAY=1`, `CARD_STEPS=2`, `FILL_TITLE=1`, `MESH_SLOT_MB=32`, audio off, sun shadows off, quality cuts on |

**Mesh shaders need no profile change**: the runtime detects `MeshShaderTier`
itself (`crates/victory-gpu/src/host.rs`) and only emulates mesh shaders with
compute on GPUs that lack them (RX 580/Polaris, GTX 10xx/16xx/20xx). On
RX 6000+/RTX 30+ the native path is used automatically; `MESH_SLOT_MB=32`
still matters (a 32 MB slot holds 202–780 groups of the sizes the title uses;
past it, groups are dropped and models vanish).

## 3. The knobs, grouped

### Resolution & upscaling (`crates/victory-loader/src/resolution.rs`)
| Env | Meaning |
|---|---|
| `VICTORY_OUTPUT=<w>x<h>` | the title's 5 display modes: 1280x720, 1664x936, 1920x1080, 2560x1440, 3840x2160 — **plus 854x480**, this fork's experimental addition (not in the title's own mode list; the patch writes the size straight into the live settings and jumps the back-buffer pool check for any non-4K size, but the title's video-settings validation is untested with it — if the game resets the size or shows a wrong picture, fall back to 720p + render scale) |
| `VICTORY_RENDER_SCALE=0.5..1.0` | replaces the title's own upscaler scale (2/3 default). Below 2/3 the largest render size stays 2/3. Tested at 1.0 |
| `VICTORY_UPSCALER=6` | 6 = the title's own, 7 = AMD FidelityFX (needs `VICTORY_FIDELITYFX_DIR`). **FFX scale 0.5 crashed** (run res-6) — don't combine upscaler 7 with `VICTORY_FFX_SCALE=0.5` |

#### Two resolution layers — and how to go below 720p

`VICTORY_OUTPUT` sets the **window/back buffer**; `VICTORY_RENDER_SCALE` sets what the
game actually **renders** before the title's upscaler enlarges it. The auto profile's
720p tier with the title's 2/3 scale already *renders* at ~854x480 internally. To go
lower than that:

| Goal | Command | What happens |
|---|---|---|
| True 480p window | `-Output 854x480` | everything (render, upscale, back buffers, present) shrinks to 480p class; with the default 2/3 scale the internal render is ~570x320. Experimental — see above |
| 480p window, sharper internal | `-Output 854x480 -RenderScale 1.0` | renders at 854x480, no upscaling — the sharpest true-480p picture, more GPU work |
| 720p window, sub-480p internal | `-Output 1280x720 -RenderScale 0.5` | renders 640x360, title's upscaler enlarges to the 720p window |
| Max fps on a weak card | `-Output 854x480` (+ default skips) | smallest pixel count end to end; the RX 570 4 GB recipe in §7 |

### Memory / VRAM (`residency.rs`, `resource.rs`, `host.rs`, `pool.rs`)
| Env | Meaning |
|---|---|
| `VICTORY_RESIDENCY=1` | host-memory admission: samples RAM/commit 1x/s, limits texture prefetch and frees idle blocks under pressure |
| `VICTORY_RESIDENCY_LIMITED=1` | budgets of a smaller PC (RAM ≤ 32 GB) |
| `VICTORY_TEXTURE_POOL=1`, `POOL_BLOCK_MB`, `POOL_SPARE_BLOCKS`, `POOL_STAGING_BLOCKS`, `RIPE_BLOCKS` | the queued texture-block pool (`=0` makes every allocation its own — more stutter) |
| `VICTORY_TEXTURE_KEEP` | VRAM eviction: how long freed texture memory is kept (`=0` is the older 5 s rule) |
| `VICTORY_TEXTURE_OVERFLOW_L0=1`, `VICTORY_L0_MAX_MB` | let static textures spill into shared system memory when dedicated VRAM nears capacity; L0 cap also bounded at 82% of shared memory |
| `VICTORY_CARD_ROOM_FOR_TARGETS_MB`, `CARD_ROOM_FOR_BUFFERS`, `CARD_BUFFERS_MIN_MB` | how much VRAM headroom is kept for render targets / buffers |
| `VICTORY_BAKE_TEXTURES_MS`, `TEXTURE_NO_WAIT` | bake-time budget for texture uploads |

### Submission / GPU side (`host.rs`, `card_steps.rs`, `send.rs`)
| Env | Meaning |
|---|---|
| `VICTORY_RELAY=1` | relay stage 1 for submissions (stage 2 is default; 1 fixed drawn walls of the first room) |
| `VICTORY_CARD_STEPS=2`, `CARD_AWAKE=0` | constant fills on the card per frame; `CARD_AWAKE=1` keeps clocks up between submissions |
| `VICTORY_FILL_TITLE=1` | cuts the ~3,300 constant fills/frame the title does down to 0–220 |
| `WIDE_BACK`, `CARD_REHASH_RUNS`, `JOIN_COPIES`, `INDIRECT_WINDOW`, `RELAY_COPY`, `PLACED_ORDER`, `INDIRECT_BATCH`, `JOIN_PARTS` | batching knobs from the tested rx580 set |
| `VICTORY_MESH_BATCH=8`, `VICTORY_MESH_SLOT_MB=32` | emulated-mesh batching; slot size is the vanish fix above |
| `VICTORY_MESH_CLAMP_BATCH=0` | turns the batched indirect clamp off (hang-avoidance experiment) |
| `VICTORY_COPY_DEST_FIX`, `CARD_STEPS_SRV`, `MESH_BATCH_SYNC` | barrier/flag fixes meant against GPU hangs |

### CPU (`list/thin.rs`, `xmem.rs`, `land.rs`, `cores.rs`, `kernel.rs`)
| Env | Meaning |
|---|---|
| `VICTORY_THIN=1`, `THIN_THREADS=n` | list calls are only written down and handed to n translating threads (shard-pooled to avoid lock contention) |
| `VICTORY_LAND_THREADS=n` | how many threads land resources |
| `VICTORY_MAP_THREADS=n` | page-mapping parallelism; unset = adaptive ("by how much there is to map") |
| `VICTORY_TITLE_HIGHEST=-1` | stops the title's "highest"-priority job threads from starving the submitting threads (stalls 22/32 → 0/300 measured) |
| `VICTORY_PIPELINE_BOOK=1` | pipeline bookkeeping thread |
| `VICTORY_PLACE_APART=1`, `VICTORY_PLACE_LANE=1`, `VICTORY_TITLE_AFFINITY=0` | hybrid-CPU pinning: helpers to E-cores, lane to P-cores, lifts the Xbox 6-core affinity mask. Note: moving *all* helpers to E-cores measured **+5 ms** (regression) — `PLACE_APART` is the gentler ported variant |
| `VICTORY_TITLE_AFFINITY=0` | makes the HLE `SetThreadGroupAffinity` a no-op: the **title's threads are released from the console's 8-core affinity mask** and float over all logical cores (`-UnlockTitleThreads`). For many-core PCs; A/B it |
| `VICTORY_CPU_PROFILE=1` | derives worker thread counts from `available_parallelism()` (table below, `cores.rs`). Any explicit `VICTORY_*_THREADS` / `VICTORY_DSTORAGE_WORKERS` still overrides its field |
| `VICTORY_WIDE_THREADS`, `VICTORY_UNDER_THREADS`, `VICTORY_DSTORAGE_WORKERS`, `VICTORY_ASIDE_THREADS` | wide-refresh, under-landing, DirectStorage-emulation and background aside-job worker counts (all default adaptive/low) |

### CPU-count profile table (`VICTORY_CPU_PROFILE=1`)

| Logical CPUs | thin | land | map | wide | under | view_rec | view_make | dstorage |
|---|---|---|---|---|---|---|---|---|
| ≤ 4 | 2 | 1 | 2 | 1 | 2 | 2 | 2 | 2 |
| 5–6 | 4 | 2 | 4 | 2 | 3 | 3 | 2 | 3 |
| 7–8 | 4 | 2 | 4 | 2 | 4 | 4 | 3 | 4 |
| 9–12 | 6 | 3 | 6 | 3 | 4 | 4 | 3 | 6 |
| 13–16 | 8 | 3 | 8 | 4 | 6 | 6 | 4 | 8 |
| 17+ | 8 | 4 | 8 | 6 | 6 | 6 | 4 | 8 |

### Quality / effects (patches + skip lists + `ambient.rs`)
| Env / file | Meaning |
|---|---|
| `VICTORY_PATCH=addr=new:expected,...` | in-memory byte patches (LOD scale 0.05, volumetrics, tree/water/reflection cuts, sun-shadow cut). Only applied where the expected bytes match — safe across minor builds, **re-verify after game updates** |
| `VICTORY_SKIP_FILE=<file>` | render passes left out: `%0` lines = off, `%2`/`%4` = every 2nd/4th frame. Stock first-run set: `bvhskin, sptrace, sprays, spfilter, spinject, killfx` at 0%. Lists in `rx580\skip\`. `TemporalResolve` of the screen probes must keep running or daylight goes black |
| `VICTORY_SKIP_PIPELINES=<hash,..>` | skip by shader hash, live |
| live switches in skip.txt | `@ambient=`, `@texmax=` (largest texture size), `@audio=`, `@fg=` |
| `VICTORY_AMBIENT=1`, `AMBIENT_FLOOR=0.15` | cheap ambient light substitute (no RT probes) |
| `VICTORY_AUDIO=off`, `SKIP_MOVIES=1` | audio decoding off (on-demand with `-Sound`), intro movies skipped |

### Diagnostics
| Env | Meaning |
|---|---|
| `VICTORY_PANEL=1` | on-screen run numbers (fps, draws, card busy) |
| `VICTORY_DRAW_MAP=<file>` | one-frame draw breakdown to a file |
| `run.log` | tracing output; `VICTORY_PREP_PARTS=1` adds a per-second prep/waits breakdown (see `FPS_WAVE_LOG.md` Task 10) |

## 4. OS-level checklist (matters more than any env var)

`mypc\setup.ps1` automates most of it: run it once (checks only), then again with
`-Apply` as administrator to set the page file and add the crash-reporter firewall
block.

1. **Page file on, on an SSD.** The game commits ~32 GB: RAM + page file ≥ 40 GB.
   System managed, or a fixed 24 GB+ with 16–24 GB RAM. Too small = OOM closes.
2. **~2 GB free on C:** (shader cache + saves). Cache location: `VICTORY_CACHE_DIR` / `VICTORY_DATA_DIR`.
3. **Keep the GPU driver current** (the runtime translates shaders per driver).
4. **First run is slow** — pipelines build for 10–20 minutes and stay better afterwards.
5. Reported by the community around this port family: the game's crash reporter has been
   seen uploading a memory dump on every crash. **Block `game_scarlett_master.exe` in
   Windows Defender Firewall (outbound)** if you don't want that. Also: only build from
   this source — fake "optimized GTA 6 port" builds with malware are circulating.

## 5. How to A/B a change (the project's own method)

1. Run with the panel on (`PANEL=1` is already set) and play the same ~2 minutes
   (same route, same time of day) each time.
2. Flip **one** env var (or one skip line), run again, compare median frame time
   and card-busy % — not the minimum fps.
3. Keep what wins, note it (a row in your own `MY_LOG.md` like `FPS_WAVE_LOG.md`),
   move to the next knob.
4. The mod menu (Numpad 0 / F8) toggles passes live without restarting: object and
   vehicle detail, ambient light, largest texture size, sound, frame generation.
   "Risky page" groups can leave ghosts/black areas when off (a pass that makes
   something is off while the one that shows it still runs).

Known dead ends (`FPS_WAVE_LOG.md`, do not repeat): shared depth-normal tile,
packed instance count as ExecuteIndirect count, keeping the pending mesh wave open,
same-list staged constant snapshots, all helpers on E-cores, `VICTORY_SEND_BAR=1`.

## 6. Stability notes

- The GPU can hang (driver reset) — seen 5–39 minutes in on the reference PC.
  `killfx` off (default) removed hangs in the sessions tested, but **save often**.
- Missing/blurry textures and load stutters are expected; they shrink across runs
  (shader cache).
- Frame generation (`-Fg 2|3`, needs a second GPU/iGPU) is experimental and tears
  at low fps.
- If the game closes instantly, check the watchdog numbers (`-MaxGB`, `-MinFreeGB`)
  and the page file before blaming the runtime.

## 7. Example profile: RX 570 4 GB + Xeon E5-2680 v4 (14c/28t) + 12 GB RAM

What the auto profile picks for this machine (`-DryRun` shows it):

| Area | Chosen | Why |
|---|---|---|
| Tier | `low` (VRAM < 6 GB) | output **1280x720**, L0 overflow cap **2048 MB** (~½ VRAM into shared memory) |
| GPU path | compute mesh emulation | Polaris has no mesh shaders; the runtime detects this itself. `MESH_SLOT_MB=32` stays (vanish fix) |
| CPU threads | `VICTORY_CPU_PROFILE=1` (28 threads → 17+ row: thin 8, land 4, map 8, wide 6, under 6, dstorage 8) | helps **shader translation ("Prepare"), world streaming and load hitches** — the parts that actually scale with cores |
| Title threads | still on the console mask by default | test `-UnlockTitleThreads` (`VICTORY_TITLE_AFFINITY=0`): the title's pool is sized for the console's 8 cores, and Broadwell per-core speed is roughly half the reference i5-9600K's, so expect a **small** win at best — A/B it, same route twice |
| RAM | 12 GB is **below the 16 GB floor** | fixed page file **32–48 GB on an SSD** (System managed also works); watchdog `MaxGB=27`, `MinFreeGB=0.75` auto so it doesn't kill the game the moment RAM fills |
| Effects | stock skip set at 0% (`bvhskin sptrace sprays spfilter spinject killfx`), ambient substitute on, audio off, sun shadows off | 4 GB VRAM overflows constantly; every skipped pass helps more here than on the 8 GB reference |
| Going below 720p | the 720p tier already *renders* at ~480p internally (title's 2/3 scale) | for the full effect, `-Output 854x480` (true 480p window, experimental — see the resolution section) or `-RenderScale 0.5` (640x360 internal) |

Honest expectations: the reference RX 580 **8 GB** machine ran 10–18 fps at 1080p
2/3 scale; a 4 GB RX 570 has half the VRAM (more overflow stutter) and the Xeon has
lower clocks — plan on single-digit to low-teens fps at 720p, a few more with a true
480p window. The 28 threads shorten
loading and Prepare time; they cannot fix VRAM or RAM. **The single biggest upgrade
is RAM** (used DDR4 server memory for LGA2011-3 is cheap — 32 GB removes the OOM
watchdog and page-file thrashing entirely), then a bigger-VRAM Polaris-class card or
newer GPU for the mesh-shader path.

## 8. The mypc toolbox

| Tool | What it does |
|---|---|
| `setup.ps1 -GameDir <dir>` | one-time checks (game files, build, Agility SDK, .NET 8, RAM, page file, disk). `-Apply` (as admin) sets the page file to system managed (or `-PageFileGB <n>` fixed on C:) and adds an **outbound firewall block for `game_scarlett_master.exe`** — the crash reporter has been reported to upload a memory dump on every crash. `-UnblockNetwork` reverts |
| `run_mypc.ps1 -Profile <json>` | merges knob overrides (keys = `VICTORY_*` names without the prefix) on top of the auto-picked settings. Ships with `profiles\rx570-4gb.json` (480p output for this repo's target machine) |
| `run_mypc.ps1 -SkipPreset <preset>` | rewrites the render-pass skip file: `conservative` = the stock first-run set, `balanced` = + RT groups (`rt probes probegather hzb hzbcpu`) every 2nd frame, `aggressive` = RT groups off + visible-effect groups (`farshadow shadow ao dof fog fogvol refl cullprev water cloudbake ptfxhit bloodcut blooddecal`) every 4th frame. Presets are starting points, not tested sets — the menu's "Risky page" warning applies: cutting a pass that *makes* something while a pass that *shows* it still runs ghosts or blacks out. `-ResetSkips` restores the stock set |
| `run_mypc.ps1 -FpsLog` | runtime telemetry: `VICTORY_FPS_LOG` makes the panel append ~4 JSON lines/s (fps, frame_ms, gpu_ms, submit_ms, 1% low, max, draws, dropped, VRAM used/shared, RAM, CPU%) to `%LOCALAPPDATA%\victory-rx580\fps-<ts>.jsonl`. It follows the HUD: **F3** hides the HUD and pauses the log. `summarize.ps1` turns logs into medians/p95 and diffs two runs |
| `run_mypc.ps1 -Npcs off` | hides **pedestrian rendering** via the hashes in `mypc\skip\skip_npcs.txt`. The file ships empty on purpose: the hashes identify the title's compiled shaders and can only be captured from your own run with `VICTORY_DRAW_MAP` (F9 on a busy street + a diff capture) — step-by-step instructions are in that file. Peds keep being *simulated* (traffic, audio, physics); their shadows/reflections may remain. `-Npcs on`/omitted = nothing added |
| `summarize.ps1 <A> [B] [-SkipSec n]` | per-run stats (median/p95 frame_ms, median fps, 1% low, draws, VRAM, RAM) and a B-vs-A comparison with better/worse verdicts; `-SkipSec` drops warm-up samples |
| `save_guard.ps1` | snapshots the save folder (`%LOCALAPPDATA%\victory\data` by default, `-From` to override) every `-Minutes` while you play, keeping the newest `-Keep` snapshots — cheap insurance against the GPU-hang freezes |

### A/B workflow with telemetry

1. Baseline: `.\mypc\run_mypc.ps1 -GameDir <dir> -FpsLog` — play the same ~2-minute route
   (keep the HUD visible; F3 pauses the log when hidden).
2. Change **one** thing (one env var, one `@key` in skip.txt, one preset).
3. Run again with `-FpsLog`, same route, similar length.
4. `.\mypc\summarize.ps1 <runA.jsonl> <runB.jsonl> -SkipSec 60`
5. Keep the winner, note the row (your own `FPS_WAVE_LOG.md`), move to the next knob.

## 9. The fps-wave live switches (47 `@keys`)

This fork merged the v0.2.8 **fps-wave pack**: `switch.rs` knows 47 boolean switches
that are ON/OFF at startup (env) and **toggle live** from `@<key>=0|1` lines in the
skip file (`VICTORY_SKIP_FILE`), re-read when the menu rewrites it.

- **ON by default** (the pack, guarded by `VICTORY_FPS_WAVE=0` / `@fps_wave=0`):
  - CPU group (28): `page_map_aside, take_unlocked, port_guard, wide_wake, place_apart,
    place_lane, refresh_batch, watch_words, guard_batch, heap_pass_lite, lazy_lists,
    prelude_offline_batch, simd_copy_back, state_cache, submit_coalesce, reset_reuse,
    keep_dedup, shadow_mru, emu_arena, desc_copy_batch, parallel_gather, lockfree_pools,
    shadow_fast_locks, views_fast_key, pso_fast_wait, drop_noop_refresh, depth_twin_uav,
    cbv_dedup`
  - GPU group (5): `precise_barriers, indirect_batch8, placed_mirror, pool_tight, placed_title`
  - Groups separately: `VICTORY_FPS_WAVE_CPU`, `VICTORY_FPS_WAVE_GPU`
- **OFF by default** (experimental, ported per-task from other forks — what each one
  measured is in `FPS_WAVE_LOG.md`): `mesh_packed, helper_priority, clamp_pool,
  port_all_heaps, port_journal, ask_noreset, ask_spread, targets_fast, thin_lock_batch,
  table_fast_hash, mesh_multi_ei, frame_view_cache, table_content_dedup, exact_fence_wait`
- Also live: `@late_wait_lists=<N>` (default 256) and the quality knobs
  `@ambient=`, `@texmax=`, `@audio=`, `@fg=`.

Since the pack is already ON, **A/B the pack itself first** (`VICTORY_FPS_WAVE=0` once,
same route): if your machine is *slower* without it, individual switches are the next
dial. Try the OFF-by-default ones one at a time with `@<key>=1` appended to skip.txt
while the game runs.

## 10. Roadmap: things Old Wolf doesn't have

Ordered by value for a weak card, with feasibility from reading the code:

1. ~~**Telemetry + auto A/B reports**~~ — **BUILT**: `VICTORY_FPS_LOG=<file>` appends the
   panel snapshot (`host/panel.rs`) as JSONL ~4×/s; `mypc\summarize.ps1` prints medians/p95
   and diffs two runs; `run_mypc.ps1 -FpsLog` wires it up.
2. **Dynamic resolution** — `VICTORY_TARGET_MS=<ms>`: the biggest fps lever on a weak GPU.
   The title's own upscaler scale lives at upscaler-object `+0x90` (the `OWN_SCALE` patch
   writes it as a code immediate, `resolution.rs`); a runtime writer that updates it during
   play and nudges the render-size recompute would let the game hold a frame-time target by
   scaling 480p↔720p automatically. *Medium-hard; needs iteration on real hardware.*
3. **`victory bench`** — capture a fixed scene with `VICTORY_RECORD`, then replay it with
   the existing `victory replay --timing lists --compare` plus panel sampling; print a
   per-knob comparison table. *Wraps existing infrastructure; medium.*
4. **VRAM governor** — auto-lower `@texmax` (largest texture size, already live-switchable)
   while L0 overflow pressure persists, using `residency.rs`'s pressure signals. *Small–medium.*
5. **Freeze detection** — `save_guard.ps1` snapshots on a timer; a deeper version watches
   `run.log`/the fps log for stalled frames and snapshots the moment the game hard-freezes. *Small.*
6. **True NPC removal** — `-Npcs off` hides ped *rendering* (shader skips). Removing peds
   for real means freezing/despawning them in memory: `victory-hle`'s `mousehook.rs` already
   locates ped entities (`ENTITY_TYPE_PED`, ped-storage stride) for aiming, so a runtime
   entity hook is the logical next step — it needs game-side testing (a wrong write crashes
   the title), hence roadmap and not launcher switch.
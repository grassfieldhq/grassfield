# Grassfield 1.0 release-quality audit: 06, hardware compatibility

Stage 4 of the release-quality audit. What hardware Grassfield has run on, with what evidence, and what has never been tried.
Nothing here was run on new hardware: the stage had the owner's laptop with its display off and the records of the install VM.
Findings: GF-RQ-204 and GF-RQ-207 in `07-FINDINGS-REGISTER.md`.

- **Tree.** Branch `docs/release-quality-perf` over `main` `79600358b` (1.0.0-rc14). Date 2026-12-14.
- **Words.** **Tested** (a recorded run on that hardware, with its version), **partially tested** (some paths ran, or only a proxy),
  **untested** (no record).

---

## 1. Tested

### 1.1 The owner's laptop (the only real hardware)

| Item | Value |
|---|---|
| Machine | Dell laptop (`lspci`: "Dell Device 09c3"), Intel i5-10400H, 4 cores / 8 threads, 30 GiB |
| GPU | Intel UHD Graphics, CometLake-H GT2, kernel driver `i915`, Mesa 26.3.1; Hyprland reports explicit sync supported |
| Panel | eDP-1, 1920 × 1080 at 60.056 Hz, scale 1.25 |
| Power | no battery exposed to the OS (`/sys/class/power_supply`: AC and two USB-C sources) |
| Stack | kernel 7.3.6-15-omarchy, Omarchy 4.6.0-1 (greetd), Hyprland 0.57.2-12, Qt 6.12.1, Quickshell 0.3.2.r7-15 |
| Grassfield on it | **1.0.0rc11-1** (rc14 not installed) |

What is established on it (each with its version):
- Daily real use of the session, rc7 to rc11 (owner; STATE). 24 h of rc11 with a flat shell memory (295-306 MB RSS) and no QML
  runtime error in the journal (`05-PERFORMANCE-AUDIT.md` § 4.3).
- P2 on one output: PASS, rc7 (2026-11-09, 562 MB) and rc11 (this stage, 513 MB, idle, dpms off).
- P5 on four logins, rc11: FAIL, 11.65 to 16.70 s (GF-RQ-200).
- Suspend and resume, lid, touchpad gestures, the panel at 1.25: used daily by the owner; **no recorded gate run** (the lock gates
  L1, L2 and L4 on hardware are still owner steps, `docs/release/1.0.0-rc10-notes.md:20-23`).
- Not established on it: P1, P3, P3s, R1, C1 (`05` § 2). The display was off during this stage.

### 1.2 The install VM (`.claude/integrator/vm`)

| Item | Value |
|---|---|
| Hypervisor | QEMU q35 with KVM on the owner's laptop, `-cpu host`, 4 vCPU, 6 GiB (`scripts/gates/vm-drill.sh:46-47, 149-154`) |
| Graphics | `virtio-vga` without virgl: the guest renders with Mesa's software path (llvmpipe) |
| Stack | Omarchy 4.5.0-3 from the official ISO, Hyprland 0.56.2-4, Qt 6.12.0-3, Quickshell 0.3.2.r7-1, Mesa 26.2.5 (`records/after/packages.txt`) |
| Grassfield | 1.0.0-rc7, run 7 of 2026-11-11 |
| Result | install, first-login check, uninstall and compare: exit 0 each (`logs/run7/r-summary.log`); session up, "usable" 7 s after "started" on the first boot (`logs/run7/r-check.log`) |

It proves the install and uninstall path on a stock Omarchy 4.5 machine and a session that starts on a software renderer. It does
not prove fluidity (software rendering), and it is stale: rc7, Omarchy 4.5, Hyprland 0.56.2. The update-migration test is not
run in this VM since 2026-11-12 (`logs/update-migrate.log`); `tests/integration/update_migrate.sh` must only run there
(it ended owner sessions when run on the host).

## 2. Partially tested

| Area | What ran | What did not |
|---|---|---|
| Several outputs | nested headless outputs (hotplug, two outputs, main display: `tests/visual/desktop-hotplug.sh`, `tests/shell/display_unplug_nested.sh`, `tests/shell/overview_two_outputs.sh`); the P2 proxy on headless sway with 1 and 3 outputs (2026-12-01: 412 MB and 790-824 MB, growing 17 MB over three plug cycles) | **no real external monitor** recorded; P2 with more than one output over budget on the proxy (GF-RQ-204) |
| Mixed scales | two headless outputs at different scales in the nested plan (`00-INVENTORY.md` § 7.3 step 5), logical only | real mixed-DPI monitors |
| Scales 1.5 and 1.75 | `tst_pixelgrid` offscreen (stage 2, 9/9 each) | on screen (GF-RQ-001) |
| Resolutions | 1920 × 1080 real; others only as headless modes (blocked in stage 2) | 1366 × 768, 2560 × 1600, 4K on a real panel |
| Software rendering | the VM (llvmpipe), rc7 | a current build; Qt Quick's software adaptation hides symbols (GF-RQ-006) |
| Third-party toolkits | offline and Xvfb checks (`tests/integration/gtk_themes.sh`) | under Hyprland at 1.25 (stage 3's subject) |
| No battery | the laptop exposes none; the Energy pane without a battery has a nested scenario (`tests/visual/energy-pane.sh`) | on battery: the video pause on battery, power profiles, wake-ups on battery life |

## 3. Untested

| Hardware | Why it matters for Grassfield | What would test it |
|---|---|---|
| **AMD GPUs** (amdgpu, RADV/radeonsi) | the plugin's custom passes (shadows, rim, transforms, `CCustomPassElement` without bounding box, `HyprCompat.hpp:838-875`), the blur at 36 × 3, the grain and symbol shaders; explicit sync paths | an install, `just gate-frames --real all`, the visual matrix, 1 h soak |
| **NVIDIA GPUs** (proprietary 5xx and nouveau/NVK) | the same, plus Hyprland's own NVIDIA constraints; Qt Quick on the NVIDIA EGL stack; the basic render loop with one context | the same, and `QSG_RENDER_LOOP` behaviour |
| **Low memory** (4 and 8 GiB) | the session's Grassfield processes take about 625 MB RSS idle on one output (`05` § 4.2), 840 MB with Settings open; the security unit's guard is `MemoryHigh=1536M`, `MemoryMax=3G` (`docs/testing/gates.md:44-47`); systemd-oomd behaviour under pressure | a VM at 4 GiB with a browser and Files, `grassfield-report` memory section, journal for OOM |
| **High refresh** (120, 144, 165, 240 Hz) | P3's bound scales with the period (8.3 ms at 144 Hz); the basic render loop draws every output on one thread; the judge is tested offline only at 60/120/144/240 (`tests/shell/frame_pacing_probe.sh`, fixtures) | `just gate-frames --real all` on such a panel |
| **Real multi-monitor** | per-output windows (wallpaper, icons, Dock, menu bar) all render on the GUI thread; memory per output (about 50 MB for the icons window alone on the proxy, `docs/testing/gates.md:68-70`); hotplug growth | an external monitor on this laptop (owner), P2 and P3 with two outputs, plug cycles |
| **HiDPI and 4K panels** | blur and grain cost scale with pixels; the grain's < 1 ms budget at 2560 × 1600 (`docs/design-system.md` § 4.4) never measured | a 4K panel at scale 2 |
| **Touchscreen, pen tablet** | gestures and hit targets are pointer- and touchpad-driven | none planned |
| **HDR, wide gamut, ICC** | colour tokens are sRGB; Hyprland's colour management with the Mist | none planned |
| **External display brightness (DDC)** | `shell/services/Brightness.qml` paths | an external monitor with DDC/CI |
| **Other Intel generations** (Xe, Arc; older Gen9) | the `xe` driver path differs from `i915` | an install on such a laptop |
| **Hybrid graphics** (Intel + NVIDIA/AMD laptops) | which GPU Hyprland renders on; the plugin's buffers | an install on such a laptop |
| **Virtual machines with virgl or GPU passthrough** | a common way users try a desktop | the drill VM with `-device virtio-vga-gl` |

## 4. Reading

Grassfield 1.0 has run on exactly one physical machine and one software-rendered VM, both Intel or virtual, both single-output,
at 60 Hz. Every fluidity and memory statement in the release notes therefore holds, at best, for an Intel UHD 630 laptop at
1920 × 1080 and 1.25. GF-RQ-207 records the gap; its recommendation is the smallest set that covers the main risks: one AMD
machine, one NVIDIA machine, one external monitor on this laptop, one high-refresh panel, and the drill VM at 4 GiB.

# Grassfield task runner (master-prompt Appendix A "Commands").
# Graphical recipes only ever target the nested instance recorded in .dev/.

set shell := ["bash", "-euo", "pipefail", "-c"]

qtbin := "/usr/lib/qt6/bin"

default:
    @just --list

# All offline checks (L0).
check: check-config check-schema check-cmake check-shell check-shaders check-i18n check-scripts check-containers check-inventory check-contracts check-contrast check-literals check-upstream check-version check-licenses check-sounds check-brand check-tidy check-secrets

# Every offline check except clang-tidy, for a tree that leaves compositor/ unchanged (`just check` runs them all). One
# recipe on purpose: `just check-schema check-shell` would pass check-shell to check-schema as a file argument.
check-quick: check-config check-schema check-cmake check-shell check-shaders check-i18n check-scripts check-containers check-inventory check-contracts check-contrast check-literals check-upstream check-version check-licenses check-sounds check-brand check-migrate check-secrets

# ADR-0056: the whole shell tree migrates to file: imports (scripts/dev/migrate-qs-imports.py), the migrated copy equals the source apart from its import lines, and it passes qmllint.
check-migrate:
    scripts/dev/check-migrate.sh

# clang-tidy over the compositor with the project's config (gate Q1); a passing full run is stamped, an unchanged tree is "up to date" (--force: scripts/dev/tidy.sh --force).
check-tidy:
    scripts/dev/tidy.sh

# One version source: every consumer agrees with the VERSION file (D-11).
check-version:
    scripts/dev/check-version.sh

# Licence notices: Omarchy's LICENSE verbatim, license= arrays, shipped notices (GF-014).
check-licenses:
    scripts/dev/check-licenses.sh

# The sound set's provenance (ADR-0047 B-1, A-1): every committed WAV is what branding/sounds/generate.py computes, and nothing else is there.
check-sounds:
    python3 -I branding/sounds/generate.py --check

# The Grassfield mark (ADR-0040): the logo files and the brand kit's SVGs equal what their one geometry writes.
check-brand:
    python3 -I branding/brandkit-proposal/build-horizon.py --check

# Validate the Grassfield Hyprland Lua config with the installed Hyprland. Verify mode inherits this environment, a
# running Hyprland's signature included: it runs with a scratch runtime directory and a signature of the installed
# Hyprland's commit that no instance has, and fails if the session's loader wrote a runtime note there (it must not in
# verify mode, config/hypr/grassfield/compositor.lua verifying()). session.lua is checked a second time without Omarchy
# (OMARCHY_PATH=/nonexistent): when the Omarchy include fails, Grassfield's defaults must still load (ADR-0001).
check-config:
    rt=$(mktemp -d); trap 'rm -rf "$rt"' EXIT; \
    [[ -r /usr/include/hyprland/src/version.h ]] || { echo "check-config: no Hyprland headers (/usr/include/hyprland/src/version.h): install hyprland" >&2; exit 1; }; \
    commit=$(sed -n 's/^#define[[:space:]]*GIT_COMMIT_HASH[[:space:]]*"\([0-9a-f]*\)".*/\1/p' /usr/include/hyprland/src/version.h); \
    for run in dev session session:/nonexistent; do \
      cfg=${run%%:*}; omarchy=; [[ $run == *:* ]] && omarchy=${run#*:}; \
      out=$(env ${omarchy:+OMARCHY_PATH=$omarchy} XDG_RUNTIME_DIR=$rt HYPRLAND_INSTANCE_SIGNATURE=${commit:-0000000}_0_verify \
        GRASSFIELD_CONFIG_DIR={{justfile_directory()}}/config/hypr Hyprland --verify-config --config config/hypr/$cfg.lua 2>&1 \
        | sed -n '/Config parsing result/,$p' || true); \
      printf '%s\n' "$out"; \
      printf '%s\n' "$out" | grep -qx 'config ok' || { echo "check-config: $cfg.lua${omarchy:+ with OMARCHY_PATH=$omarchy}: no 'config ok'" >&2; exit 1; }; \
    done; \
    if compgen -G "$rt/grassfield-compositor-*" >/dev/null; then \
      echo "check-config: verify mode wrote a compositor runtime note" >&2; exit 1; \
    fi

# Validate the default grassfield.json (and any given files) against the versioned schema.
check-schema *files:
    python3 -I scripts/dev/check-schema.py {{files}}

# The apps' CMake definitions configure as the PKGBUILD configures them (scripts/dev/check-cmake.sh; --build builds them).
check-cmake:
    scripts/dev/check-cmake.sh

# The same, and every target is built (minutes; run it before a release or after changing a CMakeLists.txt or a Qt module request).
check-cmake-build:
    scripts/dev/check-cmake.sh --build

# Lint QML (0 warnings required in changed files, gate Q1).
check-shell:
    scripts/dev/qmllint.sh
    python3 -I tests/ci/qmldir_types.py --selftest
    python3 -I tests/ci/qmldir_types.py
    python3 -I tests/ci/ui_names.py --selftest
    python3 -I tests/ci/ui_names.py
    python3 -I tests/ci/hover_rule.py --selftest
    python3 -I tests/ci/hover_rule.py
    python3 -I tests/ci/token_use.py --selftest
    python3 -I tests/ci/token_use.py
    python3 -I tests/ci/typographic_apostrophes.py --selftest
    python3 -I tests/ci/typographic_apostrophes.py
    python3 -I tests/ci/desktop_names.py --selftest
    python3 -I tests/ci/desktop_names.py
    python3 -I tests/ci/import_graph.py --selftest
    python3 -I tests/ci/import_graph.py
    python3 -I tests/ci/import_order.py --selftest
    python3 -I tests/ci/import_order.py
    python3 -I tests/ci/run_mode.py --selftest
    python3 -I tests/ci/run_mode.py
    python3 -I tests/ci/socket_errors.py --selftest
    python3 -I tests/ci/socket_errors.py

# The committed .qsb shaders are current with their .frag sources (rebuild: scripts/dev/build-shaders.sh).
check-shaders:
    scripts/dev/build-shaders.sh --check
    python3 -I ui/tools/gen-mist-grain.py --check

# Gate I1: every visible string is in qsTr(); the fr catalog is current and complete.
check-i18n:
    python3 -I scripts/dev/check-i18n.py --typography-selftest
    python3 -I scripts/dev/check-i18n.py --contexts-selftest
    python3 -I scripts/dev/check-i18n.py

# Regenerate translations/grassfield_fr.ts after adding or changing qsTr() strings.
i18n-update:
    scripts/dev/i18n-update.sh

# Every test is registered in tests/inventory.json with exactly one layer (static, cheap; docs/testing/README.md).
check-inventory:
    python3 -I tests/ci/inventory.py

# The gfc/1 table in ADR-0007 = the compositor code = what the shell reads; every qmldir change of Grassfield.Ui has a changelog line;
# every file, token, setting and shortcut a specification names exists; what holds the packages back names what it must; and Connect, the
# passkeys and the synchronisation of Passwords start nothing while they are off.
check-contracts:
    python3 -I tests/ci/doc_refs.py
    python3 -I tests/ci/gfc_parity.py --selftest
    python3 -I tests/ci/gfc_parity.py
    python3 -I tests/ci/ui_api.py --selftest
    python3 -I tests/ci/ui_api.py
    python3 -I tests/ci/hold_parity.py
    python3 -I tests/ci/connect_off.py
    python3 -I tests/ci/passkeys_off.py
    python3 -I tests/ci/passwords_sync_off.py

# A new secondary, danger, derived or faded text colour without a role in tests/visual/contrast-roles.json fails here, not
# only in scripts/dev/test.sh (ADR-0039 step 0b).
# Gate A2 from the tokens: every contrast role meets its threshold and the role table matches the QML. Gate D1a: every
# chromatic colour token away from the macOS and HIG colours, and no new token source citing macOS (ADR-0068).
check-contrast:
    python3 -I tests/visual/test_contrast_tokens.py
    python3 -I tests/visual/test_token_provenance.py
    python3 -I scripts/dev/d1a-scan

# Rule 6 of ADR-0039 (steps 2 to 5): a radius, font size, opacity, scale, geometry value, animation duration or colour written
# as a literal in the QML fails, also as a ternary's branch, an offset to a token, a literal alpha or a named colour (Timer
# intervals are logic; reviewed exceptions: the allowlist in the script or `// literal-ok <kind>: <reason>`).
# Tokens only: no literal design value in the QML of ui/Grassfield, shell (security included) and apps. A component token
# that copies a scale's step refers to it (R-5.1.3, token_primitives.py); the rings are the shared components (rings.py) and
# every drop target wears the drop ring (drop_rings.py); an interrupted motion goes on from where it is (retarget.py, ADR-0059);
# every hairline and snap goes through PixelGrid with the window's ratio (pixel_grid.py, ADR-0073); the popover's tail and the
# text fields are the shared components (components.py, UI audit of 2026-12-12, K5 and K6); a button is Button or ToolButton,
# never drawn by hand (buttons.py, K3); what the arrows reach is said by a screen reader (spoken_selection.py, R-8.2), and what the
# keyboard reaches is in view (focus_in_view.py, VQ-074).
check-literals:
    python3 -I tests/ci/qml_literals.py --selftest
    python3 -I tests/ci/qml_literals.py
    python3 -I tests/ci/motion_curves.py --selftest
    python3 -I tests/ci/motion_curves.py
    python3 -I tests/ci/retarget.py --selftest
    python3 -I tests/ci/retarget.py
    python3 -I tests/ci/token_primitives.py --selftest
    python3 -I tests/ci/token_primitives.py
    python3 -I tests/ci/rings.py --selftest
    python3 -I tests/ci/rings.py
    python3 -I tests/ci/drop_rings.py --selftest
    python3 -I tests/ci/drop_rings.py
    python3 -I tests/ci/tap_handlers.py --selftest
    python3 -I tests/ci/tap_handlers.py
    python3 -I tests/ci/pixel_grid.py --selftest
    python3 -I tests/ci/pixel_grid.py
    python3 -I tests/ci/components.py --selftest
    python3 -I tests/ci/components.py
    python3 -I tests/ci/buttons.py --selftest
    python3 -I tests/ci/buttons.py
    python3 -I tests/ci/spoken_selection.py --selftest
    python3 -I tests/ci/spoken_selection.py
    python3 -I tests/ci/focus_in_view.py --selftest
    python3 -I tests/ci/focus_in_view.py
    python3 -I tests/ci/line_heights.py --selftest
    python3 -I tests/ci/line_heights.py
    python3 -I tests/ci/type_roles.py --selftest
    python3 -I tests/ci/type_roles.py

# The upstream Omarchy files the security forks derive from are unchanged (docs/upstream/omarchy.lock, GF-031); after a
# review of an upstream change: scripts/dev/upstream-drift.sh --update.
check-upstream:
    scripts/dev/upstream-drift.sh

# Secret scan of the checked-out commit's whole history (gate S1). Only that history: the checkout of CI holds every branch, and
# without --log-opts gitleaks reads them all, so a finding on one branch failed every other pull request and main. Each pull
# request scans its own; `just release-check` still reads every branch.
check-secrets:
    gitleaks detect --source . --no-banner --redact --log-opts="--full-history HEAD"

# Syntax-check shell scripts.
check-scripts:
    for f in scripts/dev/*.sh scripts/gates/*.sh tests/*/*.sh tests/visual/scenarios/*.sh packaging/install/*.sh.in packaging/greetd/grassfield-greetd-start packaging/greetd/greeter packaging/greetd/login-session; do bash -n "$f"; done

# No test or script hands the host to a container: no --privileged, --device, host /dev or /run/systemd mount (the 2026-11-11 session losses).
check-containers:
    python3 -I tests/ci/no_privileged_containers.py --selftest
    python3 -I tests/ci/no_privileged_containers.py

# Render the public installation script and its checksum into DIR (ADR-0043). Refuses while repository.conf holds the
# placeholder host or an empty fingerprint (O8, O11): nothing is published by this recipe.
render-install dir="build/install":
    python3 -I packaging/install/render.py --conf packaging/pacman/repository.conf --template packaging/install/grassfield-install.sh.in --out {{dir}}

# Run any gate command and keep a dated report (commit, build id, exit code, log path) in .dev/gate-runs/ (GF-036), e.g.
# `just gate check just check`, `just gate nested-overview tests/compositor/overview.sh`. Exits with the command's code.
gate name *cmd:
    scripts/dev/gate-run.sh {{name}} -- {{cmd}}

# Copy the gate reports of .dev/gate-runs/ into docs/testing/runs/ (the repository keeps them); review, then commit.
gate-archive:
    scripts/dev/gate-run.sh --archive

# Omarchy private paths, commands and units Grassfield relies on (docs/compat.md); --require fails without Omarchy.
check-omarchy *args:
    scripts/dev/omarchy-compat.sh {{args}}

# Offscreen unit tests (QML TestCase) and compositor unit tests when built.
test *args:
    scripts/dev/test.sh {{args}}

# Security gates L1 (+ DT-21 graceful exit) and L4 (+ DT-05 screen share, D-4 lid and display off), each on a fresh
# nested session (ask). Bare, outside the sandbox only: inside it the scripts refuse (PID namespace). Every nested session
# it opens ends locked and is stopped. L2 (tests/security/l2_wrong_password.sh) and L5 stay owner steps.
test-security-nested:
    #!/usr/bin/env bash
    set -uo pipefail
    rc=0
    scripts/dev/nested-up.sh || exit 2
    tests/security/reload_locked.sh || rc=1
    scripts/dev/nested-down.sh
    scripts/dev/nested-up.sh || exit 2
    tests/security/lock_privacy.sh || rc=1
    scripts/dev/nested-down.sh
    exit $rc

# Gate A2 for the icon modes on a GPU scene graph, as a client of the nested session (ask).
test-icons:
    tests/visual/icon-a2.sh

# Nested dev session (ask).
nested-up:
    scripts/dev/nested-up.sh

nested-down:
    scripts/dev/nested-down.sh

# Restart grassfield-shell inside the nested instance (ask).
shell-run:
    scripts/dev/shell-run.sh

# Screenshot of the nested output → .dev/shots/<name>.png (ask).
shot name:
    scripts/dev/shot.sh {{name}}

# Visual regression on GF-REF vs tests/visual/baselines (reference machine, nested session; ask). Flags: --update --determinism --only a,b --lang en|fr|both
visual *args:
    tests/visual/run.sh {{args}}

# Gate A2 contrast table on 5 worst-case wallpapers x light/dark x transparency 0.25/0.6 (nested session; ask).
contrast *args:
    tests/visual/contrast.sh {{args}}

# Every scenario of the nested (or visual) layer, one line each: passed, failed, not checked, not run (hours; a graphical session that is not being used; ask). Flags: --layer nested|visual|all --limit S --slow F REGEX...
scenarios *args:
    scripts/dev/scenarios.sh {{args}}

# Nested smoke set (about 20 s) on the running nested session of this tree; skips without one.
smoke-nested:
    tests/shell/smoke_nested.sh

# Scripted nested scenario → tests/visual/scenarios/<name>.sh (ask).
scenario name:
    tests/visual/scenarios/{{name}}.sh

# Scripted pointer in the nested instance, e.g. `just pointer output GF-REF abs 960 1050 click` (ask).
pointer *args:
    scripts/dev/pointer.sh {{args}}

# Compose the grassfield-icons theme (pinned MacTahoe + Pebble, GitHub) into .dev/share/icons (dev sessions only).
icons *args:
    scripts/dev/icons.sh {{args}}

# Build the Grassfield cursor theme into .dev/share/icons/grassfield-cursors (hyprcursor + XCursor).
cursors *args:
    branding/cursors/build.sh {{args}}

# Build the compositor plugin against the installed Hyprland headers.
plugin-build:
    cmake -S compositor -B compositor/build -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo
    cmake --build compositor/build

# The local CI equivalent (D-6): a clean build of a `git archive` of HEAD with `just check` (incl. tidy), `just test`, coverage, gitleaks and the plugin build. Bare command. Flags: --rc-headers ROOT --rc --keep --only steps
release-check *args:
    scripts/gates/release-check.sh {{args}}

# Gate Q3: gcov line coverage of the compositor core and the menu bridge logic (>= 70 %).
coverage *args:
    scripts/gates/coverage.sh {{args}}

# Gate P1: idle CPU of grassfield-shell, grassfield-security and the menu bridge from /proc, e.g. `just gate-idle --nested` or `just gate-idle --real` (read only; bare command).
gate-idle *args:
    scripts/gates/idle-cpu.sh {{args}}

# Gate P2: resident memory against the omarchy-shell baseline, e.g. `just gate-rss --real --baseline-mb 458` (bare command).
gate-rss *args:
    scripts/gates/rss.sh {{args}}

# Gate P3: frames on time (>= 95 % within 1.2 refresh periods of the output's own rate, ADR-0006) while the pointer sweeps the Dock, the Overview and Apps open and close (>= 99 % for the Overview, a desktop switch, Sprout and a window resize, Q-57: `overview`, `desktop-switch`, `sprout`, `resize`), from the presentation-time probe tests/tools/presentprobe: `just gate-frames --real` on the owner's session (the only PASS), `--nested` (default), `--proxy` (render-thread fallback); bare command.
gate-frames *args:
    scripts/gates/frame-pacing.sh {{args}}

# Gate P4: the files of a search on the screen within 300 ms of the key on 100,000 files, the applications within 50 ms: `just gate-search --nested` (this tree's nested session on a folder made for it) or `just gate-search --real` (the owner's session, from the user journal, read only); bare command.
gate-search *args:
    scripts/gates/p4-search-latency.sh {{args}}

# Gate A1, the names: opens the shell's surfaces, the panes of Settings and the applications in the nested session and lists the controls a screen reader would announce without a name (`shell`, `settings`, `app`: a part of them); bare command, about four minutes.
gate-a11y *args:
    tests/visual/a11y-inventory.sh {{args}}

# Gate P5: from the shell's launch to "grassfield-shell: usable", and the total from the login, from the user journal (read only; bare command).
gate-startup *args:
    scripts/gates/session-start.sh {{args}}

# The ten-minute check of a published candidate: the start, Apps and Search opened ten times, the shell's limits, the busiest programs, and two versions side by side (docs/testing/gates.md; bare command, in the session, about a minute without touching the computer).
gate-ten-minutes *args:
    python3 -I scripts/gates/ten-minutes.py {{args}}

# GF-013: About, pacman, the plugin (`hyprctl grassfield`) and the menu bridge report the VERSION file's version: `just gate-version --nested` or `--installed` (bare command).
gate-version *args:
    scripts/gates/version-agreement.sh {{args}}

# The CI job's steps (.github/workflows/ci.yml, scripts/gates/ci.sh): `just ci check [BASE]` and `just ci test` replay its checks and tests here; `just ci deps` and `just ci pins` list what it installs; setup and toolkit refuse outside the CI container.
ci *args:
    scripts/gates/ci.sh {{args}}

# The rc-channel gate (ADR-0041 step 2c; T-5, T-10, C3): the tree's QML lint, offscreen suites and plugin build on Omarchy's rc toolkit in a throwaway container (bare; docker). Flags: --only lint,test,plugin --channel rc|stable --logs DIR
gate-rc *args:
    scripts/gates/rc-toolkit.sh {{args}}

# The graphical bench (docs/testing/vm-bench.md): an Omarchy machine with this tree's Grassfield in a QEMU virtual machine, to crash, freeze and fill a real session. build [--photos placeholder] | up [--fresh] | wait | shot NAME | key QCODE... | type TEXT | click X Y | session COMMAND | ssh COMMAND | down
[positional-arguments]
vm-bench *args:
    scripts/gates/vm-bench.sh "$@"

# Off-machine copy: a verified git bundle of the whole repository into DIR (an external disk; GF-034).
backup dir:
    scripts/dev/backup.sh {{dir}}

# Load/unload the plugin in the NESTED instance via scripts/nestctl (ask).
plugin-load:
    scripts/nestctl plugin load {{justfile_directory()}}/compositor/build/grassfield-compositor.so

plugin-unload:
    scripts/nestctl plugin unload {{justfile_directory()}}/compositor/build/grassfield-compositor.so

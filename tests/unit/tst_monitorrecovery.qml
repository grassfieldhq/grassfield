import QtQuick
import QtTest
import "../../shell/lib/MonitorRecovery.js" as MonitorRecovery

// Audit 2.1 to 2.3: one display brought back without a configuration reload (shell/lib/MonitorRecovery.js). The names that may
// reach a request, the requests' shape (looked up by exact name before anything, the plugin's re-apply or a DPMS cycle of that
// monitor alone, the `guarded` form that never lights a display the security process switched off), and which monitors of a
// `monitors` answer did not come back. What the Lua does is run by a real Lua interpreter in tests/shell/displays_modeless.sh
// (guarded) and tests/security/display_check.sh (the security process's form).
TestCase {
    name: "MonitorRecovery"

    function test_validName() {
        for (const n of ["DP-1", "HDMI-A-1", "eDP-1", "DP-1-1", "HEADLESS-2", "GF-REF", "Virtual-1", "WL_1.2"])
            verify(MonitorRecovery.validName(n), n);
        for (const n of ["", "DP 1", "DP-1\"", "DP-1\\", "DP-1\"); os.exit(1) --", "desc:Dell", "a".repeat(33), null, undefined, 3, {}])
            verify(!MonitorRecovery.validName(n), String(n));
    }

    function test_noRequestForABadName() {
        compare(MonitorRecovery.reapplyRequest("DP-1\" end; hl.dispatch(hl.dsp.dpms({action = \"disable\"})) --", true), "");
        compare(MonitorRecovery.reapplyRequest("", false), "");
        compare(MonitorRecovery.enableRequest("DP 1", true), "");
        compare(MonitorRecovery.enableRequest(undefined, false), "");
    }

    // The security process's form (not guarded): looked up by exact name, then the plugin or the DPMS disable of that monitor.
    function test_reapplyRequest() {
        compare(MonitorRecovery.reapplyRequest("DP-2", false),
            "function() local n = \"DP-2\"; local m = hl.get_monitor(n); if not m or m.name ~= n then return end; "
            + "local p = hl.plugin and hl.plugin.grassfield; if p and p.monitors_reapply then p.monitors_reapply(n) "
            + "else hl.dispatch(hl.dsp.dpms({ action = \"disable\", monitor = n })) end end");
    }

    // The shell's form: only a monitor that Hyprland has on.
    function test_reapplyRequestGuarded() {
        const r = MonitorRecovery.reapplyRequest("DP-1", true);
        verify(r.indexOf("if not m or m.name ~= n or not m.dpms_status then return end; ") > 0, r);
        verify(r.indexOf("p.monitors_reapply(n)") > 0, r);
    }

    function test_enableRequest() {
        compare(MonitorRecovery.enableRequest("DP-2", false),
            "function() local n = \"DP-2\"; local m = hl.get_monitor(n); if not m or m.name ~= n or m.dpms_status then return end; "
            + "hl.dispatch(hl.dsp.dpms({ action = \"enable\", monitor = n })) end");
        const g = MonitorRecovery.enableRequest("DP-1", true);
        verify(g.indexOf("for _, o in ipairs(hl.get_monitors()) do if o.name ~= n and not o.dpms_status then return end end; ") > 0, g);
        verify(g.indexOf("action = \"enable\", monitor = n") > 0, g);
    }

    // Every dpms request names its monitor, and only after the lookup returned: never one that could reach every monitor.
    function test_everyDpmsRequestNamesItsMonitor() {
        for (const guarded of [false, true]) {
            for (const r of [MonitorRecovery.reapplyRequest("DP-3", guarded), MonitorRecovery.enableRequest("DP-3", guarded)]) {
                const dpms = r.split("hl.dsp.dpms(").slice(1);
                verify(dpms.length === 1, r);
                verify(dpms[0].indexOf("monitor = n })") > 0, r);
                verify(r.indexOf("then return end") < r.indexOf("hl.dsp.dpms("), r);
            }
        }
    }

    function test_cycleLongerThanTheDpmsFade() {
        // Hyprland's fadeDpms follows Grassfield's global animation speed 3 (0.3 s): the disable is committed before the enable.
        verify(MonitorRecovery.DPMS_CYCLE_MS >= 1000);
        verify(MonitorRecovery.LOOK_AGAIN_MS > 0);
    }

    function mon(name, extra) {
        return Object.assign({name: name, width: 1920, height: 1080, dpmsStatus: true, disabled: false}, extra || {});
    }

    function test_failing() {
        compare(MonitorRecovery.failing([mon("eDP-1"), mon("DP-1")]), []);
        compare(MonitorRecovery.failing([mon("eDP-1"), mon("DP-1", {dpmsStatus: false})]), [{name: "DP-1", why: "off"}]);
        compare(MonitorRecovery.failing([mon("DP-1", {width: 0, height: 0}), mon("DP-2", {height: 0})]),
            [{name: "DP-1", why: "no mode"}, {name: "DP-2", why: "no mode"}]);
        // A disabled monitor is not wanted on; an answer in flight (no DPMS state, no sizes, no name) says nothing.
        compare(MonitorRecovery.failing([mon("eDP-1", {disabled: true, dpmsStatus: false})]), []);
        compare(MonitorRecovery.failing([{name: "DP-1"}, mon("", {dpmsStatus: false}), null, 3, mon("DP-2", {dpmsStatus: "false"})]), []);
        compare(MonitorRecovery.failing([mon("DP-1", {width: undefined})]), []);
        // A name that could not reach a request is not reported.
        compare(MonitorRecovery.failing([mon("DP\"1", {dpmsStatus: false})]), []);
        compare(MonitorRecovery.failing(undefined), []);
    }

    function test_describe() {
        compare(MonitorRecovery.describe([{name: "DP-1", why: "off"}, {name: "DP-2", why: "no mode"}]), "DP-1 (off), DP-2 (no mode)");
        compare(MonitorRecovery.describe(null), "");
    }
}

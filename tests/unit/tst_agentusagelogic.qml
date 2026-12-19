import QtQuick
import QtTest
import "../../shell/services/AgentUsageLogic.js" as Logic

// The Agent Usage item's data decisions (docs/specs/menubar.md, "Agent Usage"): Omarchy's agent-usage record format read
// tolerantly, account rows, order, limits and resets, balances and spend, and the summary line. Pure; headless.
TestCase {
    name: "AgentUsageLogic"

    function test_paths() {
        compare(Logic.omarchyPath("/opt/omarchy/"), "/opt/omarchy");
        compare(Logic.omarchyPath("relative"), "/usr/share/omarchy");
        compare(Logic.omarchyPath(undefined), "/usr/share/omarchy");
        compare(Logic.usageDir({HOME: "/home/alice"}), "/home/alice/.local/state/omarchy/agents/usage");
        compare(Logic.usageDir({HOME: "/home/alice", XDG_STATE_HOME: "/state"}), "/state/omarchy/agents/usage");
        compare(Logic.agentsDir({HOME: "/home/alice", XDG_STATE_HOME: "/state"}), "/state/omarchy/agents");
    }

    function test_parsing() {
        compare(Logic.parseRecord("{}"), null);
        compare(Logic.parseRecord("{"), null);
        compare(Logic.parseRecord("[]"), null);
        compare(Logic.parseRecord(JSON.stringify({id: "claude", name: "Claude"})).id, "claude");
        compare(Logic.fileIds("claude.json\nnotes.txt\n.broken.json\nclaude.json\nagy.json\n"), [".broken", "agy", "claude"]);
    }

    function test_normalizeAndVisibility() {
        const p = Logic.normalize({
            id: "claude",
            name: "Claude",
            ready: true,
            tierLabel: "Max 5x",
            limits: [{label: "Weekly", percent: 0.4, resetsAt: "2026-12-17T12:00:00Z"}, {title: "Broken", percent: null}],
            balance: {remaining: 12.5, currency: "USD"},
            spend: {amount: 3, cap: 10, currency: "USD"},
            todayPrompts: 4,
            todaySessions: 2,
            todayTotalTokens: 1000,
            recentDays: [{date: "2026-12-16", messageCount: 500}],
            modelUsage: {"claude-opus-4-8": {inputTokens: 10, outputTokens: 5}},
            updatedAt: "2026-12-17T00:00:00Z"
        });
        compare(p.providerId, "claude");
        compare(p.tierLabel, "Max 5x");
        compare(p.limits.length, 1);
        compare(p.limits[0].label, "Weekly");
        compare(p.balance.remaining, 12.5);
        compare(p.spend.cap, 10);
        verify(Logic.hasData(p));
        verify(Logic.hasSubscription(p));
        verify(p.updatedAtMs > 0);
        // A record with local history alone contributes to the summary but gets no row.
        const historyOnly = Logic.normalize({id: "local", name: "Local models", ready: true, totalPrompts: 3, todayTotalTokens: 100});
        verify(Logic.hasData(historyOnly));
        verify(!Logic.hasSubscription(historyOnly));
        // Nothing recorded yet is not shown.
        verify(!Logic.hasData(Logic.normalize({id: "x", name: "X"})));
    }

    function test_accountLinesAndOrder() {
        const split = Logic.normalize({
            id: "claude",
            name: "Claude",
            tierLabel: "Pro",
            accounts: [
                {id: 1, email: "one@example.com", plan: "Max", limits: [{label: "Weekly", percent: 0.2}]},
                {id: 2, email: "two@example.com", plan: "Pro", limits: [{label: "Weekly", percent: 0.8}]}
            ]
        });
        const lines = Logic.accountLines([split]);
        compare(lines.length, 2);
        compare(lines[0].lineId, "claude/one@example.com");
        compare(lines[0].accountName, "one@example.com");
        compare(lines[0].tierLabel, "Max");
        compare(lines[0].limits.length, 1);
        const ordered = Logic.orderLines(lines, ["claude/two@example.com"]);
        compare(ordered[0].lineId, "claude/two@example.com");
        const single = Logic.normalize({id: "codex", name: "Codex", tierLabel: "Plus", accounts: [{id: 1, email: "one@example.com"}]});
        compare(Logic.accountLines([single]).length, 1);
    }

    function test_limitsAndResets() {
        const now = Date.parse("2026-12-17T12:00:00Z");
        const limit = {label: "Weekly", percent: 0.87, resetsAt: "2026-12-18T04:00:00+00:00"};
        const v = Logic.limitValue(limit, now);
        compare(v.percent, 0.87);
        compare(v.resetMs, 16 * 3600 * 1000);
        verify(v.resetMs > 0);
        // A lapsed window starts again from nothing.
        const passed = Logic.limitValue({label: "Session", percent: 0.9, resetsAt: "2026-12-17T11:00:00Z"}, now);
        compare(passed.percent, 0);
        compare(passed.resetMs, 0);
        compare(Logic.resetText({label: "Session", percent: 0.9, resetsAt: "2026-12-17T11:00:00Z"}, now), "Reset");
        // No reset time: just the percent.
        const none = Logic.limitValue({label: "Monthly", percent: 0.5}, now);
        compare(none.resetMs, null);
        compare(Logic.resetText({label: "Monthly", percent: 0.5}, now), "");
        // Percent is clamped into the meter's 0..1.
        compare(Logic.limitValue({label: "X", percent: 1.4}, now).percent, 1);
        // Window names the collectors write in English are shown in the current language.
        compare(Logic.limitValue({label: "Weekly (7-day)", percent: 0.5}, now).label, "Weekly");
        compare(Logic.limitValue({label: "Session (5-hour)", percent: 0.5}, now).label, "Session");
        compare(Logic.limitValue({label: "Fable Weekly", title: "Fable Weekly", percent: 0.5}, now).label, "Fable weekly");
        compare(Logic.statusDisplayText("Waiting for auth"), "Waiting for auth");
        compare(Logic.statusDisplayText("Codex limits unavailable"), "Codex limits unavailable");
        compare(Logic.statusDisplayText("Sign-in expired"), "Sign-in expired");
        compare(Logic.helpDisplayText("codex not found in PATH"), "codex not found in PATH");
        compare(Logic.providerNote({usageStatusText: "Limits paused", authHelpText: "", limitsStale: false}), "Limits paused");
        compare(Logic.providerNote({usageStatusText: "", authHelpText: "", limitsStale: true}), "Limits may be out of date");
    }

    function test_moneyAndText() {
        compare(Logic.balanceText({remaining: 12.5, currency: "USD", estimated: false}), "$12.50 left");
        compare(Logic.balanceText({remaining: 3, currency: "EUR", estimated: true}), "about 3.00 EUR left");
        compare(Logic.spendText({amount: 3, cap: 10, currency: "USD"}), "$3.00 of $10.00 this month");
        compare(Logic.spendText({amount: 3, cap: 0, currency: "USD"}), "$3.00 in 30 days");
        compare(Logic.friendlyModelName("claude-opus-4-8"), "Opus 4.8");
        compare(Logic.friendlyModelName("gpt-5.6-sol"), "GPT 5.6 Sol");
        compare(Logic.friendlyModelName(""), "Unknown model");
        compare(Logic.updatedText(0, 1000), "Not updated yet");
        compare(Logic.updatedText(900000, 900000), "Updated just now");
        compare(Logic.updatedText(900000, 900000 + 5 * 60000), "Updated 5 min ago");
    }

    function test_summary() {
        const providers = [
            Logic.normalize({
                id: "claude", name: "Claude", todayTotalTokens: 200, todayPrompts: 2, todaySessions: 1,
                recentDays: [{date: "2026-12-16", messageCount: 100}, {date: "2026-12-17", messageCount: 50}],
                modelUsage: {"claude-opus-4-8": {inputTokens: 10, outputTokens: 5, cacheReadInputTokens: 5}}
            }),
            Logic.normalize({
                id: "local", name: "Local models", todayTotalTokens: 100, todayPrompts: 1, todaySessions: 1, hasPromptStats: true,
                recentDays: [{date: "2026-12-17", messageCount: 25}],
                modelUsage: {"claude-opus-4-8": {inputTokens: 15}, "gpt-5-6": {inputTokens: 1}}
            })
        ];
        const s = Logic.summary(providers);
        compare(s.weekTokens, 175);
        compare(s.todayTokens, 300);
        compare(s.todayPrompts, 3);
        compare(s.todaySessions, 2);
        compare(s.topModel, "Opus 4.8");
        compare(s.busiestDate, "2026-12-16");
        compare(s.busiestTokens, 100);
        verify(Logic.summaryPhrases(s).length > 0);
    }

    function test_refreshArguments() {
        compare(Logic.updateArgs("normal", []), []);
        compare(Logic.updateArgs("force", []), ["--force"]);
        compare(Logic.updateArgs("limits", ["agy"]), ["--limits-only", "agy"]);
        compare(Logic.updateArgs("normal", [], ["claude", "codex"]), ["--except", "claude", "--except", "codex"]);
        compare(Logic.updateArgs("normal", ["-n", "agy"]), ["agy"], "an id that could be an option is skipped");
        compare(Logic.retryAgentIds([{id: "a", retryAdvised: true}, {id: "b"}, {id: "", retryAdvised: true}]), ["a"]);
        compare(Logic.retryAgentIds([{id: "a", retryAdvised: true}, {id: "b", retryAdvised: true}], ["b"]), ["a"]);
        compare(Logic.latestUpdatedAt([{updatedAt: "2026-12-17T00:00:00Z"}, {updatedAt: "bad"}]), Date.parse("2026-12-17T00:00:00Z"));
        const now = 1000000;
        verify(Logic.stale(0, now, 180000));
        verify(Logic.stale(now - 180000, now, 180000));
        verify(!Logic.stale(now - 179999, now, 180000));
    }

    function test_omarchyAgentSwitches() {
        const shell = JSON.stringify({bar: {layout: {right: [{id: "omarchy.clock"}, {id: "omarchy.agents", providers: {agy: {enabled: true}, claude: {enabled: false}}}]}}});
        compare(Logic.disabledProviders(shell), ["claude"]);
        compare(Logic.disabledProviders("not json"), []);
        verify(Logic.providerEnabled("agy", ["claude"]));
        verify(!Logic.providerEnabled("claude", ["claude"]));
        verify(!Logic.safeAgentId("-n"));
        verify(Logic.safeAgentId("claude"));
    }

    function test_nearLimitRefresh() {
        const provider = Logic.normalize({id: "claude", name: "Claude", limits: [{label: "Weekly", percent: 0.82}], accounts: [{id: 1}, {id: 2}]});
        verify(Logic.nearLimit([provider]));
        const far = Logic.normalize({id: "claude", name: "Claude", limits: [{label: "Weekly", percent: 0.5}], accounts: [{id: 1}, {id: 2}]});
        verify(!Logic.nearLimit([far]));
        const single = Logic.normalize({id: "claude", name: "Claude", limits: [{label: "Weekly", percent: 0.99}], accounts: [{id: 1}]});
        verify(!Logic.nearLimit([single]));
    }

    // A model-scoped window rides its window's row (Omarchy's displayWindows); one with no such row keeps its own.
    function test_scopedWindows() {
        const now = Date.parse("2026-12-18T12:00:00Z");
        const w = Logic.displayWindows([
            {label: "Session (5-hour)", percent: 0.59, resetsAt: "2026-12-18T14:00:00Z"},
            {label: "Weekly (7-day)", percent: 0.82},
            {label: "Fable Weekly", title: "Fable Weekly", percent: 0.26},
            {label: "Opus Monthly", title: "Opus Monthly", percent: 0.4}
        ], now);
        compare(w.map(x => x.title), ["Session", "Weekly", "Opus Monthly"]);
        compare(w[1].scoped, [{model: "Fable", percent: 0.26}]);
        compare(w[0].scoped, []);
        compare(Logic.scopedText(w[1].scoped[0], "Weekly"), "Fable: 26% of its weekly allowance");
        compare(Logic.displayWindows({length: 1, 0: {label: "Weekly", percent: 0.5}}, now).length, 1, "an array-like list from a QML property");
        const expired = Logic.displayWindows([{label: "Session", percent: 0.95, resetsAt: "2026-12-18T11:00:00Z"}], now);
        compare(expired[0].percent, 0, "an elapsed window reads zero");
        compare(expired[0].resetsAt, "");
    }

    function test_alarming() {
        const now = Date.parse("2026-12-18T12:00:00Z");
        const line = (extra) => Object.assign({providerId: "claude", limits: [], balance: null, spend: null}, extra);
        verify(!Logic.alarming([line({limits: [{label: "Weekly", percent: 0.89}]})], now));
        verify(Logic.alarming([line({limits: [{label: "Weekly", percent: 0.9}]})], now), "90% of a window");
        verify(!Logic.alarming([line({limits: [{label: "Weekly", percent: 0.2}, {title: "Fable Weekly", label: "Fable Weekly", percent: 0.99}]})], now),
               "a scoped allowance only stops its model");
        verify(!Logic.alarming([line({limits: [{label: "Weekly", percent: 0.95}], account: {id: 2, active: false}})], now),
               "an account not in use limits nothing");
        verify(Logic.alarming([line({balance: {remaining: 1, funded: 10}})], now), "the last 10% of a balance");
        verify(!Logic.alarming([line({balance: {remaining: 2, funded: 10}})], now));
        verify(Logic.alarming([line({spend: {amount: 90, cap: 100}})], now), "spend at 90% of its cap");
        verify(!Logic.alarming([line({spend: {amount: 90, cap: 0}})], now), "no cap, no alarm");
        verify(!Logic.alarming([line({limits: [{label: "Session", percent: 0.95, resetsAt: "2026-12-18T11:00:00Z"}]})], now), "an elapsed window");
    }

    function test_launch() {
        const bin = "/opt/omarchy/bin";
        compare(Logic.launchArgv({providerId: "claude"}, bin), [bin + "/omarchy-agent", "--agent", "claude"]);
        compare(Logic.launchArgv({providerId: "cursor"}, bin), [bin + "/omarchy-agent", "--agent", "cursor-agent"]);
        compare(Logic.launchArgv({providerId: "openrouter"}, bin), [bin + "/omarchy-agent", "--provider", "openrouter"]);
        compare(Logic.launchArgv({providerId: "deepseek"}, bin), [bin + "/omarchy-agent", "--provider", "deepseek"], "a key provider opens in OpenCode");
        compare(Logic.launchArgv({providerId: "ollama"}, bin), [], "no harness, no button");
        compare(Logic.launchArgv({providerId: "-x"}, bin), []);
        compare(Logic.launchArgv({providerId: "claude", account: {id: 7, active: true}}, bin), [bin + "/omarchy-agent", "--agent", "claude"]);
        const switching = Logic.launchArgv({providerId: "claude", account: {id: 7, active: false}}, bin);
        compare(switching.slice(0, 2), ["bash", "-c"]);
        compare(switching.slice(3), ["run-line", bin + "/omarchy-agent-account-use", "claude", "7", bin + "/omarchy-agent", "--agent", "claude"],
                "the account is switched first, its ids as arguments");
    }

    function test_staleText() {
        const now = Date.parse("2026-12-18T12:00:00Z");
        compare(Logic.staleText({limitsStale: false, limitsFetchedAt: now - 7200000}, now), "");
        compare(Logic.staleText({limitsStale: true, limitsFetchedAt: 0}, now), "Last updated time unavailable");
        compare(Logic.staleText({limitsStale: true, limitsFetchedAt: now - 30000}, now), "Last updated less than a minute ago");
        compare(Logic.staleText({limitsStale: true, limitsFetchedAt: now - 7500000}, now), "Last updated 2h 5m ago");
    }
}

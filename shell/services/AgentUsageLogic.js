.pragma library

// Agent usage (docs/specs/menubar.md, "Agent Usage"): the records Omarchy's agent-usage collectors write under
// $XDG_STATE_HOME/omarchy/agents/usage, normalized for the menu bar's status item and its popover. The record format is
// Omarchy's (omarchy-agent-usage-update, shell/plugins/agents/README.md): the panel is a display, so this file reads
// fields tolerantly and ignores what it does not know. Pure and unit-tested (tests/unit/tst_agentusagelogic.qml).

// Omarchy's install root: OMARCHY_PATH when it is an absolute path, else its default.
function omarchyPath(value) {
    const p = String(value || "");
    return p.startsWith("/") && p.indexOf("\n") < 0 ? p.replace(/\/+$/, "") || "/" : "/usr/share/omarchy";
}

// Omarchy's agents state folder (usage/, order.json).
function agentsDir(env) {
    const e = env || {};
    const home = String(e.HOME || "");
    const state = String(e.XDG_STATE_HOME || "") || (home !== "" ? home + "/.local/state" : "");
    return state + "/omarchy/agents";
}

// The directory the collectors write their records into.
function usageDir(env) {
    return agentsDir(env) + "/usage";
}

function numberValue(value) {
    const n = Number(value);
    return isFinite(n) && n >= 0 ? n : 0;
}

function parseTime(value) {
    if (typeof value !== "string" || value === "")
        return 0;
    const ms = Date.parse(value);
    return isFinite(ms) ? ms : 0;
}

// One usage record, or null when the text is not a JSON object with an id.
function parseRecord(text) {
    let parsed = null;
    try {
        parsed = JSON.parse(String(text || ""));
    } catch (e) {
        return null;
    }
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed) || typeof parsed.id !== "string" || parsed.id === "")
        return null;
    return parsed;
}

// The limit windows a record carries, each {label, percent, resetsAt}; a limit without a finite percent is skipped.
function limitsOf(record) {
    const raw = Array.isArray(record && record.limits) ? record.limits : [];
    const out = [];
    for (let i = 0; i < raw.length; i++) {
        const l = raw[i];
        if (!l || typeof l !== "object")
            continue;
        if (l.percent === null || l.percent === undefined || l.percent === "")
            continue;
        const p = Number(l.percent);
        if (!isFinite(p) || p < 0)
            continue;
        out.push({
            label: String(l.label || l.title || ""),
            title: typeof l.title === "string" ? l.title : "",
            percent: p,
            resetsAt: typeof l.resetsAt === "string" ? l.resetsAt : ""
        });
    }
    return out;
}

function balanceOf(raw) {
    if (!raw || typeof raw !== "object")
        return null;
    const remaining = Number(raw.remaining);
    if (!isFinite(remaining) || remaining < 0)
        return null;
    const funded = Number(raw.funded);
    return {
        remaining: remaining,
        funded: isFinite(funded) && funded > 0 ? funded : 0,
        spent: Math.max(0, Number(raw.spent) || 0),
        currency: String(raw.currency || "USD"),
        estimated: raw.estimated === true
    };
}

function spendOf(raw) {
    if (!raw || typeof raw !== "object")
        return null;
    const amount = Number(raw.amount);
    if (!isFinite(amount) || amount < 0)
        return null;
    const cap = Number(raw.cap);
    return {
        amount: amount,
        cap: isFinite(cap) && cap > 0 ? cap : 0,
        currency: String(raw.currency || "USD"),
        days: Array.isArray(raw.days) ? raw.days.map(d => Math.max(0, Number(d) || 0)) : [],
        through: String(raw.through || ""),
        utc: raw.utc === true,
        estimated: raw.estimated === true
    };
}

// The fields the menu bar and its popover read, with Omarchy's defaults for what a record leaves out.
function normalize(record) {
    if (!record || typeof record !== "object" || typeof record.id !== "string" || record.id === "")
        return null;
    const id = record.id;
    return {
        providerId: id,
        providerName: String(record.name || id),
        ready: record.ready === true,
        usageStatusText: String(record.usageStatusText || ""),
        authHelpText: String(record.authHelpText || ""),
        limits: limitsOf(record),
        limitsStale: record.limitsStale === true,
        limitsFetchedAt: numberValue(record.limitsFetchedAt),
        accountSwitchThreshold: numberValue(record.accountSwitch && record.accountSwitch.threshold) || 95,
        tierLabel: String(record.tierLabel || ""),
        accountName: String(record.accountName || ""),
        accounts: Array.isArray(record.accounts) ? record.accounts : [],
        balance: balanceOf(record.balance),
        spend: spendOf(record.spend),
        todayPrompts: numberValue(record.todayPrompts),
        todaySessions: numberValue(record.todaySessions),
        todayTotalTokens: numberValue(record.todayTotalTokens),
        recentDays: Array.isArray(record.recentDays) ? record.recentDays : [],
        totalPrompts: numberValue(record.totalPrompts),
        totalSessions: numberValue(record.totalSessions),
        activeDays: numberValue(record.activeDays),
        modelUsage: record.modelUsage && typeof record.modelUsage === "object" ? record.modelUsage : {},
        hasLocalStats: record.hasLocalStats !== false,
        hasPromptStats: record.hasPromptStats !== false,
        updatedAtMs: parseTime(record.updatedAt)
    };
}

// An agent earns a place in the panel when it has produced numbers, limits, a balance, spend or a plan.
function hasData(p) {
    return !!p && (numberValue(p.totalPrompts) > 0 || numberValue(p.totalSessions) > 0
        || numberValue(p.activeDays) > 0 || numberValue(p.todayPrompts) > 0
        || numberValue(p.todaySessions) > 0 || (p.limits && p.limits.length > 0)
        || (p.accounts && p.accounts.length > 0) || !!p.balance || !!p.spend
        || (p.ready === true && p.tierLabel !== ""));
}

// The panel gives a row only to an agent with something to show; local history alone feeds the summary.
function hasSubscription(p) {
    return !!p && ((p.limits && p.limits.length > 0) || (p.accounts && p.accounts.length > 0)
        || !!p.balance || !!p.spend || p.tierLabel !== "");
}

function lineId(p) {
    return p && (p.lineId || p.providerId) || "";
}

// An agent with several accounts is split into one row per account (Omarchy's accountLines).
function accountLines(list) {
    const out = [];
    for (let i = 0; i < list.length; i++) {
        const p = list[i];
        const accounts = p.accounts || [];
        if (accounts.length < 2) {
            out.push(p);
            continue;
        }
        for (let j = 0; j < accounts.length; j++) {
            const a = accounts[j] || {};
            out.push(Object.assign({}, p, {
                lineId: p.providerId + "/" + String(a.email || a.id || j),
                account: a,
                accounts: [],
                accountName: String(a.email || a.label || ""),
                limits: limitsOf(a),
                limitsStale: a.stale === true,
                limitsFetchedAt: numberValue(a.fetchedAt),
                tierLabel: String(a.plan || ""),
                usageStatusText: String(a.usageStatusText || ""),
                authHelpText: String(a.authHelpText || "")
            }));
        }
    }
    return out;
}

// Rows in the order Omarchy's order.json keeps, unmatched ones after them in the order they arrive.
function orderLines(list, order) {
    const ids = Array.isArray(order) ? order.map(String) : [];
    const rank = p => {
        let i = ids.indexOf(lineId(p));
        if (i < 0)
            i = ids.indexOf(p.providerId);
        return i < 0 ? ids.length : i;
    };
    return list.map((p, at) => ({p: p, at: at})).sort((a, b) => rank(a.p) - rank(b.p) || a.at - b.at).map(x => x.p);
}

function visibleLines(providers, order) {
    return orderLines(accountLines((providers || []).filter(hasSubscription)), order);
}

function retryAgentIds(records, disabled) {
    const out = [];
    for (let i = 0; i < (records || []).length; i++) {
        const r = records[i];
        if (r && r.retryAdvised === true && safeAgentId(r.id) && providerEnabled(r.id, disabled))
            out.push(r.id);
    }
    return out;
}

// A provider id is an argv word: letters, digits, dots, dashes and underscores only, never an option.
function safeAgentId(id) {
    return typeof id === "string" && /^[A-Za-z0-9][A-Za-z0-9._-]*$/.test(id);
}

// Omarchy's agents plugin entry in shell.json ({id: "omarchy.agents", providers: {id: {enabled: false}}}).
function findAgentsEntry(node) {
    if (!node || typeof node !== "object")
        return null;
    if (!Array.isArray(node) && node.id === "omarchy.agents" && node.providers && typeof node.providers === "object")
        return node;
    const values = Array.isArray(node) ? node : Object.keys(node).map(k => node[k]);
    for (let i = 0; i < values.length; i++) {
        const found = findAgentsEntry(values[i]);
        if (found)
            return found;
    }
    return null;
}

function disabledProviders(text) {
    let parsed = null;
    try {
        parsed = JSON.parse(String(text || ""));
    } catch (e) {
        return [];
    }
    const entry = findAgentsEntry(parsed);
    if (!entry)
        return [];
    const out = [];
    const providers = entry.providers || {};
    for (const id in providers)
        if (providers[id] && providers[id].enabled === false && safeAgentId(id))
            out.push(id);
    return out;
}

function providerEnabled(id, disabled) {
    return !(disabled || []).some(x => x === id);
}

// Omarchy checks every three minutes while a multi-account provider's active limit is within 15 points of its switch
// threshold (95 by default, the floor 80): close to switching to another account.
function nearLimit(providers) {
    const list = Array.isArray(providers) ? providers : [];
    for (let i = 0; i < list.length; i++) {
        const p = list[i];
        if (!p || !Array.isArray(p.accounts) || p.accounts.length < 2)
            continue;
        const threshold = numberValue(p.accountSwitchThreshold) || 95;
        const from = Math.min(0.8, (threshold - 15) / 100);
        const limits = Array.isArray(p.limits) ? p.limits : [];
        for (let j = 0; j < limits.length; j++)
            if (Number(limits[j] && limits[j].percent) >= from)
                return true;
    }
    return false;
}

function latestUpdatedAt(records) {
    let max = 0;
    for (let i = 0; i < (records || []).length; i++) {
        const ms = parseTime(records[i] && records[i].updatedAt);
        if (ms > max)
            max = ms;
    }
    return max;
}

function stale(updatedAtMs, nowMs, thresholdMs) {
    return !(updatedAtMs > 0) || nowMs - updatedAtMs >= thresholdMs;
}

// Arguments for omarchy-agent-usage-update: kind "force" | "limits" | "normal", the switch-off agents, then agent ids.
function updateArgs(kind, ids, disabled) {
    const args = [];
    if (kind === "force")
        args.push("--force");
    else if (kind === "limits")
        args.push("--limits-only");
    const off = Array.isArray(disabled) ? disabled : [];
    for (let i = 0; i < off.length; i++)
        if (safeAgentId(off[i]))
            args.push("--except", off[i]);
    for (let i = 0; i < (ids || []).length; i++)
        if (safeAgentId(ids[i]))
            args.push(ids[i]);
    return args;
}

// The agent ids from `find ... -name '*.json' -printf '%f\n'` output.
function fileIds(output) {
    const ids = [];
    const lines = String(output || "").split("\n");
    for (let i = 0; i < lines.length; i++) {
        const name = lines[i].trim();
        if (name.slice(-5) === ".json") {
            const id = name.slice(0, -5);
            if (id !== "" && ids.indexOf(id) < 0)
                ids.push(id);
        }
    }
    ids.sort();
    return ids;
}

// The window a limit belongs to, from its label ("Session (5-hour)", "Weekly (7-day)", "5h window") or explicit title.
function windowIsLong(text) {
    return text.indexOf("week") >= 0 || text.indexOf("7-day") >= 0 || text.indexOf("seven") >= 0
        || text.indexOf("month") >= 0 || text.indexOf("30-day") >= 0;
}

function windowTitle(label) {
    const text = String(label || "").toLowerCase();
    if (text.indexOf("month") >= 0)
        return "Monthly";
    if (windowIsLong(text))
        return "Weekly";
    const hours = text.match(/(\d+)\s*-?\s*h(?:our)?\b/);
    const minutes = text.match(/(\d+)\s*-?\s*m(?:in(?:ute)?s?)?\b/);
    if (text.indexOf("session") >= 0 || hours || minutes)
        return "Session";
    const plain = String(label || "").replace(/\s*\(.*\)\s*/, "").trim();
    return plain === "" ? "Limit" : plain;
}

// A window title as the screen shows it: "Session", "Weekly", "Monthly", "Limit" and model-scoped windows translated.
function windowDisplayTitle(title) {
    const value = String(title || "");
    if (value === "Session")
        return qsTr("Session");
    if (value === "Weekly")
        return qsTr("Weekly");
    if (value === "Monthly")
        return qsTr("Monthly");
    if (value === "Spend limit")
        return qsTr("Spend limit");
    if (value === "Limit")
        return qsTr("Limit");
    const part = value.match(/^(.+) (Session|Weekly|Monthly)$/);
    if (part) {
        if (part[2] === "Session")
            return qsTr("%1 session").arg(part[1]);
        if (part[2] === "Weekly")
            return qsTr("%1 weekly").arg(part[1]);
        return qsTr("%1 monthly").arg(part[1]);
    }
    return value;
}

function limitDisplayLabel(label, title) {
    return windowDisplayTitle(title !== "" ? title : windowTitle(label));
}

// The fixed English statuses the collectors write, shown in the current language; raw errors pass through.
function statusDisplayText(status) {
    const value = String(status || "");
    if (value === "Balance unavailable")
        return qsTr("Balance unavailable");
    if (value === "Out of credits")
        return qsTr("Out of credits");
    const limits = value.match(/^(.+) limits unavailable$/);
    if (limits)
        return qsTr("%1 limits unavailable").arg(limits[1]);
    const provider = value.match(/^(.+) unavailable$/);
    if (provider)
        return qsTr("%1 unavailable").arg(provider[1]);
    if (value === "Sign-in expired")
        return qsTr("Sign-in expired");
    if (value === "Waiting for auth")
        return qsTr("Waiting for auth");
    if (value === "Limits paused")
        return qsTr("Limits paused");
    return value;
}

// The fixed help lines the collectors cache in English; commands stay verbatim as arguments.
function helpDisplayText(text) {
    const value = String(text || "");
    switch (value) {
    case "Run `claude auth login` to restore authoritative usage.":
        return qsTr("Run %1 to restore authoritative usage.").arg("`claude auth login`");
    case "Run `codex login` to authenticate.":
        return qsTr("Run %1 to authenticate.").arg("`codex login`");
    case "Start Grok, or run `grok login`, to sign in.":
        return qsTr("Start %1, or run %2, to sign in.").arg("Grok").arg("`grok login`");
    case "Start Grok to see its limits; signing in again is not needed.":
        return qsTr("Start %1 to see its limits; signing in again is not needed.").arg("Grok");
    case "Grok's saved sign-in expired. Start Grok to refresh it.":
        return qsTr("%1's saved sign-in expired. Start %1 to refresh it.").arg("Grok");
    case "Set FIREWORKS_API_KEY, run `firectl set-api-key`, or sign in to Fireworks in pi or opencode.":
        return qsTr("Set %1, run %2, or sign in to Fireworks in pi or opencode.").arg("FIREWORKS_API_KEY").arg("`firectl set-api-key`");
    case "codex not found in PATH":
        return qsTr("%1 not found in PATH").arg("codex");
    case "Fireworks usage scan failed":
        return qsTr("%1 usage scan failed").arg("Fireworks");
    }
    return value;
}

function providerNote(p) {
    if (!p)
        return "";
    const status = statusDisplayText(p.usageStatusText);
    if (status !== "")
        return status;
    const help = helpDisplayText(p.authHelpText);
    if (help !== "")
        return help;
    if (p.limitsStale)
        return qsTr("Limits may be out of date");
    return "";
}

// A model-scoped window ("Fable Weekly") is its own allowance on the clock of the window it is named for, so it rides that
// window's row instead of taking one (Omarchy's displayWindows); one with nothing to ride gets its own row.
function scopedPart(title) {
    const match = String(title || "").match(/^(.+) (Session|Weekly|Monthly)$/);
    return match ? {model: match[1], window: match[2]} : null;
}

// The rows of a line's limits at `nowMs`: {title, percent, resetsAt, scoped: [{model, percent}]}, an elapsed window at zero.
// The title is the collector's when it gives one, else read from the label.
function displayWindows(limits, nowMs) {
    const windows = [];
    // A list read back from a QML property is array-like (a sequence wrapper), not always an Array.
    const list = limits && typeof limits === "object" && typeof limits.length === "number" ? Array.prototype.slice.call(limits) : [];
    for (let i = 0; i < list.length; i++) {
        const l = list[i];
        const p = Number(l && l.percent);
        if (!isFinite(p) || p < 0)
            continue;
        const at = parseTime(l.resetsAt);
        const expired = at > 0 && at <= nowMs;
        windows.push({
            title: String(l.title || "") !== "" ? String(l.title) : windowTitle(l.label),
            percent: expired ? 0 : Math.min(1, p),
            resetsAt: expired ? "" : String(l.resetsAt || ""),
            scoped: []
        });
    }
    const out = [];
    const byTitle = {};
    for (let i = 0; i < windows.length; i++) {
        if (scopedPart(windows[i].title))
            continue;
        out.push(windows[i]);
        byTitle[windows[i].title] = windows[i];
    }
    for (let i = 0; i < windows.length; i++) {
        const part = scopedPart(windows[i].title);
        if (!part)
            continue;
        const base = byTitle[part.window];
        if (base)
            base.scoped.push({model: part.model, percent: windows[i].percent});
        else
            out.push(windows[i]);
    }
    return out;
}

// A scoped allowance in words under the row it rides: "Fable: 26% of its weekly allowance".
function scopedText(scoped, windowTitle) {
    const percent = Math.round(numberValue(scoped && scoped.percent) * 100);
    const model = String(scoped && scoped.model || "");
    if (windowTitle === "Session")
        return qsTr("%1: %2% of its session allowance").arg(model).arg(percent);
    if (windowTitle === "Weekly")
        return qsTr("%1: %2% of its weekly allowance").arg(model).arg(percent);
    if (windowTitle === "Monthly")
        return qsTr("%1: %2% of its monthly allowance").arg(model).arg(percent);
    return qsTr("%1: %2% of its %3 allowance").arg(model).arg(percent).arg(windowDisplayTitle(windowTitle));
}

// Omarchy's alarm: a window at 90% or more stops the next prompt; a prepaid balance at its last 10%; spend at 90% of its cap.
const ALARM_FILL = 0.9;
const ALARM_BALANCE = 0.1;

function balanceAlarming(b) {
    return !!b && b.funded > 0 && b.remaining / b.funded <= ALARM_BALANCE;
}

function spendAlarming(s) {
    return !!s && s.cap > 0 && s.amount / s.cap >= ALARM_FILL;
}

function windowAlarming(w) {
    return !!w && w.percent >= ALARM_FILL;
}

// The menu bar item warns when a line new sessions use is nearly out: its fullest window (scoped allowances only stop
// their model, so they do not count), its balance or its spend. An account not in use limits nothing until switched to.
function alarming(lines, nowMs) {
    const list = Array.isArray(lines) ? lines : [];
    for (let i = 0; i < list.length; i++) {
        const p = list[i];
        if (!p || (p.account && p.account.active !== true))
            continue;
        if (displayWindows(p.limits, nowMs).some(windowAlarming) || balanceAlarming(p.balance) || spendAlarming(p.spend))
            return true;
    }
    return false;
}

// The coding agent made for each subscription, by usage provider id (Omarchy's harnesses); one with none gets no button.
const HARNESSES = {agy: "agy", claude: "claude", codex: "codex", copilot: "copilot", cursor: "cursor-agent", deepseek: "dsh",
    devin: "devin", grok: "grok", hermes: "hermes", kimi: "kimi", muse: "muse", opencode: "opencode", qwen: "qwen"};
// The providers whose key or plan Omarchy keeps in OpenCode open there (omarchy-agent --provider).
const KEY_PROVIDERS = ["fireworks", "openrouter", "deepseek", "minimax", "synthetic", "zai"];

// omarchy-agent's arguments to open a line's agent, [] when it has none. A line of an account not in use switches to it
// first (omarchy-agent-account-use), as Omarchy's panel does: then the argv runs through bash with the ids as arguments.
function launchArgv(line, binDir) {
    const id = line && line.providerId;
    if (!safeAgentId(id))
        return [];
    const agent = binDir + "/omarchy-agent";
    let argv;
    if (KEY_PROVIDERS.indexOf(id) >= 0)
        argv = [agent, "--provider", id];
    else if (HARNESSES[id])
        argv = [agent, "--agent", HARNESSES[id]];
    else
        return [];
    const account = line.account;
    if (argv[1] === "--agent" && account && account.active !== true && account.id !== undefined && account.id !== null) {
        return ["bash", "-c", '"$1" "$2" "$3" >/dev/null && exec "${@:4}"', "run-line", binDir + "/omarchy-agent-account-use", id,
            String(account.id)].concat(argv);
    }
    return argv;
}

// How old a line's kept limits are, said only when the last check failed and the numbers were kept (limitsStale).
function staleText(p, nowMs) {
    if (!p || p.limitsStale !== true)
        return "";
    const at = numberValue(p.limitsFetchedAt);
    if (!(at > 0))
        return qsTr("Last updated time unavailable");
    if (nowMs - at <= 60000)
        return qsTr("Last updated less than a minute ago");
    return qsTr("Last updated %1 ago").arg(spanText(nowMs - at));
}

// A limit's percent and time left at `nowMs`: an elapsed window reads zero, a missing reset has none.
function limitValue(limit, nowMs) {
    if (!limit || typeof limit !== "object")
        return null;
    const p = Number(limit.percent);
    if (!isFinite(p) || p < 0)
        return null;
    const percent = Math.max(0, Math.min(1, p));
    const label = limitDisplayLabel(String(limit.label || ""), String(limit.title || ""));
    const at = parseTime(limit.resetsAt);
    if (at > 0) {
        const left = at - nowMs;
        if (left <= 0)
            return {label: label, percent: 0, resetMs: 0, expired: true};
        return {label: label, percent: percent, resetMs: left, expired: false};
    }
    return {label: label, percent: percent, resetMs: null, expired: false};
}

// The compact duration used for a limit's reset ("45m", "3h 20m", "2d 4h"), rounded up to the minute.
function spanText(ms) {
    const minutes = Math.max(0, Math.ceil(Number(ms) / 60000));
    if (minutes < 60)
        return qsTr("%1m", "duration in minutes").arg(minutes);
    if (minutes < 1440)
        return qsTr("%1h %2m", "duration in hours and minutes").arg(Math.floor(minutes / 60)).arg(minutes % 60);
    return qsTr("%1d %2h", "duration in days and hours").arg(Math.floor(minutes / 1440)).arg(Math.floor((minutes % 1440) / 60));
}

function resetText(limit, nowMs) {
    const v = limitValue(limit, nowMs);
    if (v === null || v.resetMs === null)
        return "";
    if (v.resetMs <= 0)
        return qsTr("Reset");
    return qsTr("Resets in %1").arg(spanText(v.resetMs));
}

function updatedText(updatedAtMs, nowMs) {
    if (!(updatedAtMs > 0))
        return qsTr("Not updated yet");
    const ms = Math.max(0, nowMs - updatedAtMs);
    if (ms < 60000)
        return qsTr("Updated just now");
    if (ms < 3600000)
        return qsTr("Updated %1 min ago").arg(Math.floor(ms / 60000));
    return qsTr("Updated %1 ago").arg(spanText(ms));
}

function money(value, currency) {
    const n = Number(value);
    const amount = (isFinite(n) ? n : 0).toFixed(2);
    return currency === "USD" ? "$" + amount : amount + " " + currency;
}

function balanceText(balance) {
    if (!balance)
        return "";
    const amount = money(balance.remaining, balance.currency);
    const left = qsTr("%1 left").arg(amount);
    return balance.estimated ? qsTr("about %1").arg(left) : left;
}

function spendText(spend) {
    if (!spend)
        return "";
    if (spend.cap > 0)
        return qsTr("%1 of %2 this month").arg(money(spend.amount, spend.currency)).arg(money(spend.cap, spend.currency));
    return qsTr("%1 in 30 days").arg(money(spend.amount, spend.currency));
}

function modelWordCase(word) {
    if (word === "gpt")
        return "GPT";
    if (word === "deepseek")
        return "DeepSeek";
    if (word === "openai")
        return "OpenAI";
    return word.charAt(0).toUpperCase() + word.slice(1);
}

// Model ids arrive hyphenated with the version split across segments ("claude-opus-4-8": "Claude Opus 4.8").
function friendlyModelName(id) {
    if (!id)
        return qsTr("Unknown model");
    const name = String(id).replace(/^claude-/, "").replace(/-\d{8}$/, "");
    const parts = name.split("-");
    const words = [];
    let version = [];
    for (let i = 0; i < parts.length; i++) {
        const part = parts[i];
        if (part === "")
            continue;
        if (/^\d/.test(part)) {
            version.push(part);
            continue;
        }
        if (version.length > 0) {
            words.push(version.join("."));
            version = [];
        }
        words.push(modelWordCase(part));
    }
    if (version.length > 0)
        words.push(version.join("."));
    return words.length > 0 ? words.join(" ") : qsTr("Unknown model");
}

function formatTokens(n) {
    const value = numberValue(n);
    if (value >= 1000000000)
        return Qt.locale().toString(value / 1000000000, "f", 1) + "B";
    if (value >= 1000000)
        return Qt.locale().toString(value / 1000000, "f", 1) + "M";
    if (value >= 1000)
        return Qt.locale().toString(value / 1000, "f", 1) + "K";
    return Qt.locale().toString(value, "f", 0);
}

// The hero's rotating summary over every agent with data: this week's and today's tokens, the most used model, the
// busiest day, today's prompts and sessions.
function summary(providers) {
    let week = 0;
    let today = 0;
    let prompts = 0;
    let sessions = 0;
    const byDay = {};
    const byModel = {};
    const list = Array.isArray(providers) ? providers : [];
    for (let i = 0; i < list.length; i++) {
        const p = list[i];
        const days = Array.isArray(p.recentDays) ? p.recentDays : [];
        for (let d = 0; d < days.length; d++) {
            const tokens = numberValue(days[d] && days[d].messageCount);
            week += tokens;
            const date = String(days[d] && days[d].date || "");
            if (date !== "")
                byDay[date] = (byDay[date] || 0) + tokens;
        }
        today += numberValue(p.todayTotalTokens);
        if (p.hasPromptStats !== false) {
            prompts += numberValue(p.todayPrompts);
            sessions += numberValue(p.todaySessions);
        }
        const models = p.modelUsage && typeof p.modelUsage === "object" ? p.modelUsage : {};
        for (const id in models) {
            const bucket = models[id] || {};
            const total = numberValue(bucket.inputTokens) + numberValue(bucket.outputTokens)
                + numberValue(bucket.cacheReadInputTokens) + numberValue(bucket.cacheCreationInputTokens);
            const name = friendlyModelName(id);
            byModel[name] = (byModel[name] || 0) + total;
        }
    }
    let topModel = "";
    for (const model in byModel)
        if (topModel === "" || byModel[model] > byModel[topModel])
            topModel = model;
    let busiestDate = "";
    for (const date in byDay)
        if (busiestDate === "" || byDay[date] > byDay[busiestDate])
            busiestDate = date;
    return {
        weekTokens: week,
        todayTokens: today,
        todayPrompts: prompts,
        todaySessions: sessions,
        topModel: topModel !== "" && byModel[topModel] > 0 ? topModel : "",
        busiestDate: busiestDate !== "" && byDay[busiestDate] > 0 ? busiestDate : "",
        busiestTokens: busiestDate !== "" ? byDay[busiestDate] : 0
    };
}

function dayName(date) {
    const parsed = new Date(String(date || "") + "T00:00:00");
    if (isNaN(parsed.getTime()))
        return String(date || "");
    return Qt.locale().dayName(parsed.getDay());
}

// The rotating hero phrases from summary(); an empty list when there is nothing to say.
function summaryPhrases(s) {
    const out = [];
    if (!s)
        return out;
    if (s.weekTokens > 0)
        out.push(qsTr("%1 tokens this week").arg(formatTokens(s.weekTokens)));
    if (s.todayTokens > 0)
        out.push(qsTr("%1 tokens today").arg(formatTokens(s.todayTokens)));
    if (s.topModel !== "")
        out.push(qsTr("Mostly %1").arg(s.topModel));
    if (s.busiestDate !== "")
        out.push(qsTr("Busiest day: %1").arg(dayName(s.busiestDate)));
    if (s.todayPrompts > 0)
        out.push(qsTr("%1 prompts today").arg(s.todayPrompts));
    if (s.todaySessions > 0)
        out.push(qsTr("%1 sessions today").arg(s.todaySessions));
    return out;
}

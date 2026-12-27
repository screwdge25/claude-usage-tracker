// Shared by dashboard.html and wrapped.html.
// Reads data/config.js (your settings) and data/state.js (written by collect.ps1).
(function () {
  const CFG = Object.assign({ resetMode: 'auto', resetDay: 1, resetHour: 0, resetMinute: 0, cycleDay: 1, renewals: [], planPrice: 20 }, window.CONFIG || {});
  window.CFG = CFG;

  // Weekly reset: detected from the "resets ..." text of the latest reading, unless set by hand.
  let day = +CFG.resetDay, hour = +CFG.resetHour, min = +CFG.resetMinute, source = 'default';
  if (CFG.resetMode === 'manual') source = 'manual';
  else {
    const t = window.STATE && window.STATE.weekReset ? new Date(window.STATE.weekReset) : null;
    if (t && !isNaN(t)) { day = t.getDay(); hour = t.getHours(); min = t.getMinutes(); source = 'auto'; }
  }
  const WDN = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  window.RESET = {
    day, hour, min, source,
    label: WDN[day] + ' ' + String(hour).padStart(2, '0') + ':' + String(min).padStart(2, '0') + (source === 'default' ? ' (not detected yet)' : '')
  };

  // Billing periods ("plan months"): between your renewal dates, projected monthly beyond them.
  // With no renewal dates: monthly on cycleDay (1 = calendar months).
  function monthly(dayOfMonth, from, to) {
    const out = []; let y = from.getFullYear(), m = from.getMonth();
    for (;;) {
      const d = new Date(y, m, Math.min(dayOfMonth, new Date(y, m + 1, 0).getDate()));
      if (d > to) break;
      if (d >= from) out.push(d);
      if (++m > 11) { m = 0; y++; }
    }
    return out;
  }
  let ST = [];
  window.initPeriods = function (from, to) {
    const R = (CFG.renewals || []).map(s => new Date(s + 'T00:00')).filter(d => !isNaN(d)).sort((a, b) => a - b);
    if (!R.length) { ST = monthly(Math.max(1, Math.min(31, +CFG.cycleDay || 1)), from, to); return; }
    const first = R[0], last = R[R.length - 1];
    ST = [...monthly(first.getDate(), from, new Date(first - 1)), ...R,
          ...monthly(last.getDate(), new Date(last.getTime() + 864e5), to)];
  };
  window.periodStart = function (d) {
    let r = null; for (const s of ST) { if (s <= d) r = s; else break; }
    return r || new Date(d.getFullYear(), d.getMonth(), 1);
  };
  window.nextStart = function (s) {
    for (const x of ST) if (x > s) return new Date(x);
    return new Date(s.getFullYear(), s.getMonth() + 1, s.getDate());
  };

  // ---- Activity (data/activity.js) and Claude Code's /stats numbers (data/cc-stats.js)
  const pad2 = n => String(n).padStart(2, '0');
  const dkey = d => d.getFullYear() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate());
  if (location.search.includes('demo')) {
    let r = 11; const rnd = () => (r = (r * 48271) % 2147483647) / 2147483647;
    const P = ['website-redesign', 'mobile-app', 'usage-tracker', 'photo-gallery'], W = [.45, .25, .2, .1];
    const act = [], ses = [], daily = [];
    for (let i = 160; i >= 0; i--) {
      const d = new Date(); d.setDate(d.getDate() - i); const k = dkey(d);
      const wk = d.getDay() % 6 ? 1 : .25;
      if (rnd() > .8 * wk + .1) continue;
      let msgs = 0, tools = 0, sc = 0;
      for (let h = 0; h < 2 + Math.floor(rnd() * 4); h++) {
        const x = rnd(); let pi = 0, acc = 0; for (let j = 0; j < 4; j++) { acc += W[j]; if (x <= acc) { pi = j; break; } }
        const pr = 2 + Math.floor(rnd() * 8), ca = pr * (3 + Math.floor(rnd() * 5)), ed = Math.floor(ca * .3);
        if (i <= 100) act.push([k, 10 + Math.floor(rnd() * 11), P[pi], rnd() > .3 ? 'cli' : 'claude-vscode', pr, ca, ed, Math.floor(ca * .2), Math.floor(ca * .3), Math.floor(ca * .1), Math.floor(rnd() * 4), Math.floor(rnd() * 3), ed * 14, ed * 6, Math.floor((200 + rnd() * 900) * 1000), Math.floor((3 + rnd() * 20) * 1e6)]);
        msgs += pr * 2; tools += ca;
      }
      for (let s = 0; s < 1 + Math.floor(rnd() * 2); s++) { sc++; if (i <= 100) ses.push([Math.random().toString(16).slice(2, 10), k, k + 'T10:00', k + 'T12:00', Math.round((15 + rnd() * 190) * 10) / 10, 4 + Math.floor(rnd() * 25), 20 + Math.floor(rnd() * 150), P[Math.floor(rnd() * 4)], 'cli']); }
      daily.push({ date: k, messageCount: msgs, sessionCount: sc, toolCallCount: tools });
    }
    window.ACTIVITY = act; window.SESSIONS = ses;
    window.CCSTATS = { totalSessions: daily.reduce((a, d) => a + d.sessionCount, 0), totalMessages: daily.reduce((a, d) => a + d.messageCount, 0), firstSessionDate: daily[0].date, dailyActivity: daily, longestSession: { duration: 11.4 * 36e5, messageCount: 212, timestamp: new Date().toISOString() }, hourCounts: { 10: 40, 14: 90, 15: 120, 21: 60 }, lastComputedDate: dkey(new Date()) };

    // Demo: made-up claude.ai export numbers.
    const cd = [];
    for (let i = 300; i >= 0; i--) {
      const d = new Date(); d.setDate(d.getDate() - i);
      if (rnd() > (d.getDay() % 6 ? .7 : .3)) continue;
      const c = 1 + Math.floor(rnd() * 4), h = c * (2 + Math.floor(rnd() * 8));
      cd.push([dkey(d), c, h, h]);
    }
    window.CHATS = { imported: new Date().toISOString(), days: cd };
  }
  const A = window.ACTIVITY || [], S = window.SESSIONS || [], CC = window.CCSTATS || null;
  window.hasActivity = A.length > 0;

  // ---- Claude Code vs everything else.
  // Claude's usage meter covers all your Claude use. A rise of the session meter counts as "Claude Code"
  // when Claude Code was active in one of the hours it could have happened in; otherwise as chats and other use.
  // It is an estimate (a rise in an hour with both counts as Code).
  const CH = new Set();
  for (const a of A) if (a[4] > 0 || a[5] > 0 || a[14] > 0) CH.add(a[0] + '|' + a[1]);
  window.firstActDate = A.length ? A.reduce((m, a) => a[0] < m ? a[0] : m, A[0][0]) : null;
  window.hasSplit = CH.size > 0;
  window.isCodeRise = function (prevAt, at) {
    const gap = at - prevAt;
    let t = new Date(gap <= 3 * 36e5 ? +prevAt : +at - 36e5); t.setMinutes(0, 0, 0);
    for (; t <= at; t = new Date(+t + 36e5)) if (CH.has(dkey(t) + '|' + t.getHours())) return true;
    return false;
  };

  // ---- Chats from your claude.ai data export (data/chats.js): counts per day only
  const CD = (window.CHATS && window.CHATS.days) || [];
  window.hasChats = CD.length > 0;
  window.chatSummary = function (from, to) {
    const r = { convs: 0, prompts: 0, replies: 0, days: 0, top: null };
    for (const d of CD) {
      if (d[0] < from || d[0] > to) continue;
      r.convs += d[1]; r.prompts += d[2]; r.replies += d[3];
      if (d[2] + d[1] > 0) r.days++;
      if (!r.top || d[2] > r.top[2]) r.top = d;
    }
    return r;
  };
  // Totals between two date keys (YYYY-MM-DD, inclusive) from our own log scan.
  window.actSummary = function (from, to) {
    const r = { rows: 0, prompts: 0, calls: 0, edits: 0, cmds: 0, reads: 0, searches: 0, web: 0, agents: 0, added: 0, removed: 0, fresh: 0, cache: 0, projects: {}, sessions: 0, activeMin: 0, longest: null };
    for (const a of A) {
      if (a[0] < from || a[0] > to) continue;
      r.rows++; r.prompts += a[4]; r.calls += a[5]; r.edits += a[6]; r.cmds += a[7]; r.reads += a[8]; r.searches += a[9]; r.web += a[10]; r.agents += a[11]; r.added += a[12]; r.removed += a[13]; r.fresh += a[14]; r.cache += a[15];
      const p = r.projects[a[2]] || (r.projects[a[2]] = { prompts: 0, calls: 0, edits: 0, fresh: 0, added: 0, removed: 0 });
      p.prompts += a[4]; p.calls += a[5]; p.edits += a[6]; p.fresh += a[14]; p.added += a[12]; p.removed += a[13];
    }
    for (const s of S) { if (s[1] < from || s[1] > to) continue; r.sessions++; r.activeMin += s[4]; if (!r.longest || s[4] > r.longest[4]) r.longest = s; }
    return r;
  };
  window.topProject = function (r) {
    const e = Object.entries(r.projects); if (!e.length) return '';
    const byTok = e.some(x => x[1].fresh > 0);
    return e.sort((a, b) => byTok ? b[1].fresh - a[1].fresh : b[1].prompts - a[1].prompts)[0][0];
  };
  // Totals from Claude Code's own stats cache (what /stats shows).
  window.ccSummary = function (from, to) {
    const r = { days: 0, messages: 0, sessions: 0, tools: 0, tokens: 0 };
    if (!CC) return r;
    for (const d of CC.dailyActivity || []) if (d.date >= from && d.date <= to) { r.days++; r.messages += d.messageCount || 0; r.sessions += d.sessionCount || 0; r.tools += d.toolCallCount || 0; }
    for (const d of CC.dailyModelTokens || []) if (d.date >= from && d.date <= to) r.tokens += Object.values(d.tokensByModel || {}).reduce((a, b) => a + b, 0);
    return r;
  };
  window.ccDates = () => CC ? (CC.dailyActivity || []).map(d => d.date) : [];
  window.fmtDur = m => m >= 60 ? Math.floor(m / 60) + 'h ' + Math.round(m % 60) + 'm' : Math.round(m) + ' min';
  window.humanNum = n => n >= 1e9 ? (n / 1e9).toFixed(2) + 'B' : n >= 1e6 ? (n / 1e6).toFixed(1) + 'M' : n >= 1e3 ? Math.round(n / 1e3) + 'K' : String(Math.round(n));
  // ---- "Would have cost": the same tokens priced at Anthropic's published API list prices.
  // USD per million tokens: [input, cache write (5 min), cache read, output]. Source: platform.claude.com/docs/en/about-claude/pricing
  // (checked Dec 2026). If prices change, edit this table. Your plan is a flat price: this only shows what the usage is worth.
  const PR = {
    'fable 5.2': [8, 10, .2, 40], 'fable 5.1': [10, 12.5, .25, 50], 'fable 5': [10, 12.5, 1, 50],
    'mythos 5.2': [8, 10, .2, 40], 'mythos 5.1': [10, 12.5, .25, 50], 'mythos 5': [10, 12.5, 1, 50],
    'opus 5.6': [4, 5, .2, 20], 'opus 5.5': [4, 5, .2, 20], 'opus 5': [5, 6.25, .5, 25], 'opus 4.8': [5, 6.25, .5, 25], 'opus 4.7': [5, 6.25, .5, 25],
    'opus 4.6': [5, 6.25, .5, 25], 'opus 4.5': [5, 6.25, .5, 25], 'opus 4.1': [15, 18.75, 1.5, 75], 'opus 4': [15, 18.75, 1.5, 75], 'opus 3': [15, 18.75, 1.5, 75],
    'sonnet 5.6': [2, 2.5, .1, 10], 'sonnet 5.5': [2, 2.5, .1, 10], 'sonnet 5': [2, 2.5, .2, 10],
    'sonnet 4.6': [3, 3.75, .3, 15], 'sonnet 4.5': [3, 3.75, .3, 15], 'sonnet 4': [3, 3.75, .3, 15], 'sonnet 3.7': [3, 3.75, .3, 15], 'sonnet 3.5': [3, 3.75, .3, 15],
    'haiku 5.5': [.1, .125, .01, .5], 'haiku 4.5': [1, 1.25, .1, 5], 'haiku 3.5': [.8, 1, .08, 4], 'haiku 3': [.25, .3, .03, 1.25]
  };
  const LATEST = { fable: '5.2', mythos: '5.2', opus: '5.6', sonnet: '5.6', haiku: '5.5' };
  window.modelFamily = model => {
    const m = /(opus|sonnet|haiku|fable|mythos)/i.exec(model || '');
    return m ? m[1][0].toUpperCase() + m[1].slice(1).toLowerCase() : 'Other';
  };
  function priceOf(model) {
    const s = String(model || '');
    let m = /(opus|sonnet|haiku|fable|mythos)[-_ ](\d{1,2})(?:[-.](\d{1,2}))?(?!\d)/i.exec(s), fam, ver;
    if (m) { fam = m[1].toLowerCase(); ver = m[2] + (m[3] ? '.' + m[3] : ''); }
    else if ((m = /claude-(\d)(?:-(\d))?-(opus|sonnet|haiku)/i.exec(s))) { fam = m[3].toLowerCase(); ver = m[1] + (m[2] ? '.' + m[2] : ''); }
    else return null;
    if (PR[fam + ' ' + ver]) return { p: PR[fam + ' ' + ver], exact: true };
    if (PR[fam + ' ' + ver.split('.')[0]]) return { p: PR[fam + ' ' + ver.split('.')[0]], exact: false };
    return { p: PR[fam + ' ' + LATEST[fam]], exact: false };
  }
  // One token row -> dollars. Unknown model names count as 0 and are reported via .known = false.
  window.apiCost = (model, i, o, cw, cr) => {
    const x = priceOf(model);
    if (!x) return { usd: 0, known: false, exact: false };
    const p = x.p;
    return { usd: ((+i || 0) * p[0] + (+cw || 0) * p[1] + (+cr || 0) * p[2] + (+o || 0) * p[3]) / 1e6, known: true, exact: x.exact };
  };
  // Rows are [date, hour, model, input, output, cache_write, cache_read] as in data/tokens.js.
  window.apiCostRows = rows => {
    const r = { usd: 0, byFamily: {}, days: new Set(), approx: false, unknown: 0 };
    for (const [d, , model, i, o, cw, cr] of rows) {
      const c = window.apiCost(model, i, o, cw, cr);
      if (!c.known) { r.unknown++; continue; }
      r.usd += c.usd; r.days.add(d); if (!c.exact) r.approx = true;
      const f = window.modelFamily(model); r.byFamily[f] = (r.byFamily[f] || 0) + c.usd;
    }
    return r;
  };
  window.fmtUsd = n => n >= 1000 ? '$' + Math.round(n).toLocaleString('en-US') : n >= 100 ? '$' + Math.round(n) : '$' + n.toFixed(2);
  window.planPrice = () => { const v = +CFG.planPrice; return v > 0 ? v : 20; };

  // Demo data for the dashboard (made-up tokens so the cost box has something to show).
  if (location.search.includes('demo') && !(window.TOKENS || []).length) {
    let r = 5; const rnd = () => (r = (r * 48271) % 2147483647) / 2147483647;
    window.TOKENS = [];
    for (const a of window.ACTIVITY || []) if (rnd() < .55) {
      const m = rnd() < .7 ? 'claude-opus-4-6' : rnd() < .8 ? 'claude-sonnet-4-6' : 'claude-haiku-4-5-20251001';
      window.TOKENS.push([a[0], a[1], m, Math.round(rnd() * 4000), Math.round(rnd() * 30000), Math.round(rnd() * 90000), Math.round(rnd() * 2.5e6)]);
    }
  }
})();

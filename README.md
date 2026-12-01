# F&O Scanner V3 — sir's October changes

V3 is V2 plus six rules (39–44) and two fixes. **Rules 1–38 are untouched**:
the audit's fingerprints over 1–22 (`207010299865da6a`) and 1–38
(`5ce96a94f256dd05`) are the same values V2 carries.

| | What | Where |
|---|---|---|
| Fix | Alerts panel kept popping up by itself (worst on the Windows machine, which keeps the page open all day). Every scan result re-applied the `#alerts` URL hash, and closing the panel never removed it — so it re-opened, and marked every alert seen, after every sweep. | `frontend/app.js: applyResults(), closeDock()` |
| Fix | **Clear** on History and Trades as well as Alerts. Clear *hides*, it never deletes — "show all" brings it back. Trades' Clear removes closed trades only. | dock |
| 39 | **200 EMA status on the 15-minute** — "EMA ✅ / EMA 🔻" under the MACD on each CE, PE and straddle cell, and the underlying's own status under the name (futures month for MCX). One timeframe only, as sir asked. | `indicators.ema_status()` |
| 40 | **EMA + MACD highlight** — a leg whose premium is above its 200 EMA *and* whose MACD is above zero is ringed; the **EMA + MACD** chip filters the board to them. A highlighter, never a strategy. | `engine._combo()` |
| 41 | **Research log** — every fresh crossing on CE/PE/straddle, any timeframe, stored with the whole board row, 120 candles before it and up to 60 after (MACD + 200 EMA on them), plus what the premium did. Click a History row to **replay** it as a chart; **Lab** (History tab or ⋯ menu) compares MACD only / + 200 EMA / + ZigZag / + Straddle / every permutation. No extra broker calls. | `core/research.py` |
| 42 | **MCX commodities** — GOLD, SILVER, CRUDEOIL, COPPER, full-size only. Strike picked **like an F&O stock** from the previous series' expiry price (sir, 15 Oct); GOLD and SILVER on the nearest round **5,000** strikes. Scanned through the full MCX session (to 23:30, 23:55 in the northern winter): after 15:30 the autopilot sweeps the commodities alone. Needs the MCX segment on the broker account. | `universe.py`, `locking._lock_first_scan()`, `providers/` |
| 43 | **Alerts per leg × timeframe** — Settings → Alerts & Automation. Telegram defaults to **CE/PE on 60m, straddle on 15/30/60m — 5m for NIFTY only** (sir, 9 Oct); the panel defaults to every crossing. `/api/telegram/preview` shows what the current settings would have sent. | `app.matrix_wants()` |
| — | **NIFTY 50 page** — each of the five rungs is now a full board row (same cells, setup, EMA, highlight; click for the drawer). The old summary table is folded underneath. | `core/nifty.py` |

| 44 | **Data vault + Backtest lab** — every closed candle the scanner touches is kept in `data/vault.db`; a nightly harvest (15:50) saves full histories of the locked pairs, neighbours, next month and the underlyings before anything expires (brokers serve live contracts only). ⋯ → **Backtest lab** replays the scanner over the vault with no lookahead: strategy tester, optimiser, report, data. A learned **score model** is in Settings → Scoring & Ranking, **gated** — it ranks the board only after beating chance and sir's score on a walk-forward holdout. | `core/vault.py`, `core/btlab.py`, `tools/backtest_lab.py` |

Rebuilding the backtest needs numpy (`.venv/bin/pip install numpy`); the scanner
itself does not. Run by hand: `.venv/bin/python tools/harvest.py` then
`.venv/bin/python tools/backtest_lab.py all`. The first study's findings are in
the lab's Report tab.

Also fixed on the way: the Dhan provider could not resolve any option
contract (it assigned an attribute `OptionRef` does not allow).

Your V2 Telegram settings carry over automatically (`settings.migrate()`).

```sh
./run.sh                                   # http://127.0.0.1:8778
SCANNER=http://127.0.0.1:8778 .venv/bin/python tools/test_v3.py --ui
```

`test_v3.py` writes to the scanner it tests (and puts everything back) —
point it at a copy running the simulator, not a session you trade from.

---

# F&O Scanner V2 — with the straddle

V2 is V1 plus the straddle (rules 23–38). **Rules 1–22 are byte-identical to
V1** — the audit keeps a separate fingerprint over those 22 alone and it is
still `207010299865da6a`, the same value V1 carries.

## If most symbols say "contract not found"

**Press "Re-derive cycle" once, with the broker connected, then Scan now.**
⋯ menu → Locked strikes → Re-derive cycle.

Any machine that has run the simulator holds locks derived from *simulated*
spot prices — FEDERALBNK at strike 1850 when it trades near ₹200. Rules 4–6
make a lock permanent for the expiry cycle, so connecting a real broker does
not fix it: the CE/PE contracts at those strikes simply do not exist, and the
symbol is skipped. Measured on this build: **32 of 220 before the rebuild,
219 of 220 after.** `/api/diagnose` now says so when it sees the pattern.

This is almost certainly what was wrong with the Windows machine.

## Running it

```sh
./run.sh                 # http://127.0.0.1:8778
./audit.sh               # 41 checks, including the rule tripwire
./rules.sh               # regenerate RULES.md from backend/rules.py
python3 tools/build_straddle_pdf.py     # rebuild the rulebook PDF
```

**V1 and V2 cannot run at the same time.** They share port 8778, and more
importantly Kite allows one active access token per API key — whichever logs in
second kills the other's session. Kite also registers exactly one redirect URL,
which is why V2 keeps 8778 rather than moving.

## What the straddle does

The locked ATM call and put are added together bar by bar into one line with its
own MACD. It answers whether there is **speed** in a name — the case sir put as
*"call is doing the needful, put is doing the needful, but what if these guys
are not ready to do that? Money won't be made."*

It never gives direction. Rules 11–14 still decide the side.

Cost, measured on a 251-name mock sweep: **+5.3 ms per symbol, +1.3 s per full
sweep (+8.4%), and zero extra broker calls.** Both legs are already fetched for
rules 8 and 9, so the straddle is arithmetic on data already in memory.

Exports carry it too — 14 straddle columns on the board sheet, and the
by-timeframe sheet treats the straddle as a third leg beside CE and PE (760 rows
each on the mock universe).

## Sir's answers

Settled (5 Sep and 6 Sep):

| Q | Answer | Where it lives |
|---|---|---|
| Q1 | Recalculate on the forming candle — yes | `straddle_live` |
| Q2 | **UP / DOWN** | `straddle_words` |
| Q3 | Exit on the **leg you hold** (its own 15m), not the straddle — reversed 14 Sep | rule 31 |
| Q4 | Charts built, **off** by default | `straddle_charts` |
| Q5 | Nifty ladder as a setting, **off** | rule 38 |
| Q6 | **"Whole history"** — nothing ages out | `straddle_stale_days = 0` |
| Q9 | Nothing overrides rules 1–22 | — |
| Q10 | **ATM straddle total sets the gaps**, measured from the expiry reference **spot**, not the strike | `straddle_ladder_mode = derived` |

Cadence, sir 6 Sep: *"we update every 5 or 15 minutes; one minute would create
too much noise at times for straddle MACD."* The straddle has its own interval
(`straddle_live_sec`, default **300s**, selectable 1/3/5/15 min). The CE and PE
legs stay on their **60s** pass, which sir asked for separately on 31 Aug — a
single global setting would have silently reversed that.

Still open: **Q7** (what counts as a negligible leg) and **Q8** (scoring).

`straddle_score_mode` is set to **display** while Q8 is open: the straddle is
shown and ranks nothing. See the backtest below for why.

## Expiry archive — so old cycles stay testable

Brokers list **live contracts only**. The moment a monthly expiry passes, its
CE and PE stop being listed, their tokens cannot be resolved, and that cycle
can never be replayed. That is exactly why the straddle backtest below could
only use one cycle.

So on **expiry day at 15:20 IST** — before the close, once a month — the
scanner freezes the cycle:

```
data/archive/2026-09-29/
    manifest.json          locks, tokens, bar counts, what failed
    master.json.gz         the contract list, so tokens resolve later
    ABB/CE_15m.json.gz     every locked leg, 5m / 15m / 30m / 60m
    ABB/PE_60m.json.gz
    ...
```

~1,300 rate-limited calls, about nine minutes, **~6 MB gzipped per cycle**.
Twelve cycles kept by default — under 80 MB for a year.

```sh
curl -X POST http://127.0.0.1:8778/api/archive/run    # don't wait for expiry
curl http://127.0.0.1:8778/api/archive                # what is on disk
python3 tools/straddle_backtest.py 2026-08-25         # replay an archived cycle
```

Verified by sabotaging the provider so every broker call raises, then
replaying **1,216 observations straight off disk**. The manifest is written
*last* and is what marks a cycle archived, so a run killed half-way re-runs
rather than leaving a partial archive that looks complete.

Settings: `archive_on_expiry`, `archive_at`, `archive_keep`.

## What the backtest found

60,771 observations, 208 symbols, one expiry cycle, no lookahead.

**Rule 27 holds as a speed gauge.** Straddle above zero on 15/30/60 → the
better leg peaks **31.4%** over 4h with a ≥20% move **55%** of the time,
against **23.8%** and **45%** when below zero on all three.

**But its wording is too strong.** Below zero is not "range bound": 45% of
those cases still produced a ≥20% move, and that state is 40,797 of the 60,771
observations. Worth putting back to sir.

**Rule 37 is not supported.** On the leg the scanner actually names, the 60m
straddle sign helps BULLISH rows (−0.52% vs −3.75% over a day) and hurts
BEARISH ones (−1.51% vs +1.63%). The effect flips sign with direction, so a
blanket +15/+8/−20 cannot be justified from it.

Limits: one cycle, ~12 trading days, one regime; consecutive 15m bars overlap
so the effective sample is far below 60,771; and a fixed 4h/1d hold is not
sir's method, which enters on a zigzag reversal and exits on the 15m. The peak
column suggests a well-timed exit does get more when the straddle is up.

Reproduce: `tools/straddle_backtest.py` then `tools/straddle_report.py`.
Candles are cached, so re-runs cost no API calls.

## Correction to rule 24

The rule first said that adding the two legs' MACD values gives a different line
that "crosses zero on different bars". **That was wrong.** MACD is a linear
operator, so `MACD(CE+PE) == MACD(CE) + MACD(PE)` to floating point on identical
bars — the audit measures the gap at 7.1e-14.

The instruction (align first, one MACD on the total) is unchanged, because the
real reasons are procedural: the legs do not always share a bar set, a leg under
35 bars yields no MACD at all, and the straddle needs the full reading that two
summed scalars cannot give. `tools/audit.py` now asserts the linearity so the
note cannot go stale. Sir has been told.

## Colour

The colour-blind-safe palette is **on by default** in V2 (it existed in V1 but
shipped off). BUY/SELL are blue/orange rather than green/red. The straddle cells
do not depend on hue at all — speed present is filled and dark, speed absent is
hollow with a dashed rule — so the board stays readable in full greyscale, which
is the one test that covers every kind of colour vision at once.

## Docs

| Path | What |
|---|---|
| `docs/Straddle-Rules-V2.pdf` | The rulebook sent to sir |
| `docs/Email-to-Sir.txt` | Plain-text version |
| `docs/straddle-rules.html` | Source for the PDF |
| `RULES.md` | Generated from `backend/rules.py` — all 38 rules |

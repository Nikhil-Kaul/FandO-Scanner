# Scanner rules

What the scanner is actually doing, and where each rule lives in the code.

> Generated from `backend/rules.py` on 2026-10-17. Do not edit by hand —
> edit that file and run `./rules.sh`. The on/off column is read from
> the live settings, so this page cannot drift from the scanner.

**44 rules** · 11 amended · **0 open questions**

## The rules

### Expiry setup

**1. Get all stock-option underlying stocks.**

`core/universe.py`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Scan stock options | `on` | same | Universe |
| Scan index options | `on` | same | Universe |
| Watchlist only | `off` | same | Universe |
| Sector filter | `none` | same | Universe |

**2. At the monthly expiry / reference point, obtain the underlying stock price.**

> Sir described step 1 as 'yesterday's close' on 26 Aug. Yesterday WAS the 25 Aug expiry, so both phrases named the same print and rule 2 is unchanged. Confirmed empirically: the 15:25 and 15:30 prints on 25 Aug produce identical ATM strikes across the universe. 'Previous day's close' remains selectable, but the expiry close is the standing rule and is what the roll uses.

`core/locking.py: reference_datetime()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Lock reference point | `expiry_close` | same | Expiry & ATM Lock |
| Reference time | `15:25` | same | Expiry & ATM Lock |

**3. Determine the appropriate round ATM strike.**

> Sir: prefer strikes where liquidity is ample and history is available. The scanner starts at the true ATM and only steps to a neighbour when that contract cannot support the analysis -- too little candle history for a MACD, or open interest below the floor -- then locks whatever it chose for the whole cycle. Rounded, then snapped onto the nearest available strike. After a bonus or split NSE keeps the old contracts at adjusted prices alongside a fresh round series, so the instrument master holds two interleaved ladders (300, 300.75, 320, 320.75 ...). The adjusted series is thinly traded and is not a round strike, so it is filtered out before snapping. A genuine fractional ladder such as TATASTEEL's 2.5 steps is left alone.  PROVENANCE, recorded 8 Sep. Sir's instruction is QUALITATIVE -- prefer strikes where liquidity is ample and history is available. He gave no numbers. The thresholds implementing it are OURS: a 120-candle history floor (strike_min_bars), a two-strike search span (strike_search), and an open-interest floor that ships at 0 so it gates nothing until someone sets it. The user confirmed on 8 Sep that the preference stays. The 120 is not arbitrary in effect -- MACD(12,26,9) yields nothing at all under 35 bars, and 120 on the base interval is what reliably produces a readable 60-minute series -- but it is a number we chose rather than one he gave, which is why it is a setting.

`core/expiry.py: round_atm(), locking.pick_tradeable_strike()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| ATM rounding | `nearest` | same | Expiry & ATM Lock |
| Prefer liquid strikes | `on` | same | Expiry & ATM Lock |
| Search range (strikes each side) | `2` | same | Expiry & ATM Lock |
| Min open interest | `0` | same | Expiry & ATM Lock |
| Min candles of history | `120` | same | Expiry & ATM Lock |

**4. LOCK this CE and PE until the last date of the series.**

> Sir: once step 1 is done, that particular CE and PE stays the same till the last date of this series, unless deliberately changed. Override any strike by hand from the Strikes button.

`core/locking.py: ensure_lock()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Lock ATM for the whole expiry | `on` | same | Expiry & ATM Lock |

**5. For every stock monitor fixed ATM CE and fixed ATM PE.**

> Each scan re-reads the stored lock; it never recomputes the strike.

`core/engine.py: _analyze()`

**6. Do NOT keep changing ATM during the month.**

> Verified: strikes do not move across rescans.

`core/store.py: locks table`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Lock ATM for the whole expiry | `on` | same | Expiry & ATM Lock |

### Live scanning

**7. Fetch CE + PE option data through API.**

> Kite and Dhan adapters, plus a simulator for offline use. History comes from the REST endpoint, which is rate limited to roughly three calls a second; live prices and candle closes come from the WebSocket tick feed, which is not, so all 404 locked contracts are watched at once.

`providers/`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Data provider | `kite` | `mock` | Data & Refresh |
| Board re-read (sec) | `60` | same | Data & Refresh |
| Parallel requests | `4` | same | Data & Refresh |
| Live tick feed | `on` | same | Data & Refresh |
| Instant crossing alerts | `on` | same | Data & Refresh |
| Align scans to candle closes | `on` | same | Data & Refresh |

**8. Build 15-minute, 30-minute and 60-minute option candles.**

> Taken from the broker's own candle series for each timeframe, so they match what a chart shows. Rebuilding an hourly locally from 5-minute bars is NOT equivalent: the NSE session is 375 minutes, so the final hour is a 15-minute stub, and a locally built series can place a zero-line cross a full bar away from the chart.  Sir, 31 Aug: as well as the closed series above, the 15m/30m/60m MACD is recomputed every minute on the candle still forming, so a crossing is seen when it happens rather than when its bar closes. The closed series is unchanged and still defines the rule; the live reading is carried alongside it and marked LIVE.

`core/candles.py: resample(), core/livewatch.py: live_scan()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Candle anchor | `market_open` | same | Timeframes |
| Candle source | `5minute` | same | Data & Refresh |
| Include forming candle | `off` | same | Timeframes |
| Live MACD on the forming candle | `on` | same | Data & Refresh |
| Live MACD interval (sec) | `60` | same | Data & Refresh |

**9. Calculate MACD separately on CE 15m/30m/60m and PE 15m/30m/60m.**

> Six independent calculations per symbol. MACD LINE only -- the signal line and histogram are shown for reference but never gate.

`core/indicators.py: macd()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Fast EMA | `12` | same | MACD Engine |
| Slow EMA | `26` | same | MACD Engine |
| Signal EMA | `9` | same | MACD Engine |
| Price source | `close` | same | MACD Engine |

**10. Monitor MACD > 0, MACD < 0, crossing ABOVE zero and crossing BELOW zero.**

> Two halves, and both stand. STATE: MACD above zero reads BUY, below zero reads SELL -- this is what the six table cells show, and every leg always has one. EVENT: the zero-line crossing, which says WHEN that state began, carried with its exact timestamp. A name is never dropped for lacking a recent crossing; that would throw its state away. The crossover-only narrowing exists as an optional filter and is off.  The EVENT now arrives in two tiers. LIVE: the cross is showing on the candle still forming -- early, and able to un-cross. CONFIRMED: the candle closed on it. Rule 10 means CONFIRMED and only CONFIRMED; the live tier is an earlier look at the same arithmetic, labelled so the two are never confused. A LIVE cross that does not hold is marked FADED and kept in history.

`core/indicators.py: cross_events(), engine._read_grid(), core/livewatch.py: live_scan()/on_bar_close()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Hide names with no recent crossing | `off` | same | MACD Engine |
| Cross ABOVE zero | `on` | same | MACD Engine |
| Cross BELOW zero | `on` | same | MACD Engine |
| Live MACD on the forming candle | `on` | same | Data & Refresh |
| Telegram: live (intrabar) crossings | `on` | same | Alerts & Automation |
| Telegram: confirm / faded follow-up | `on` | same | Alerts & Automation |

### Direction

**11. CE positive + PE negative  ->  BULLISH behaviour.**

`core/engine.py: tf_direction()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| CE + / PE -  → BULLISH | `on` | same | Direction Rules |

**12. PE positive + CE negative  ->  BEARISH behaviour.**

`core/engine.py: tf_direction()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| PE + / CE -  → BEARISH | `on` | same | Direction Rules |

**13. CE negative + PE negative  ->  BOTH SIDES SELL.** **· amended**

> Both legs below zero, so there is no BUY candidate on either side for directional option buying. Possibly decay / non-directional, but that is NOT treated as a confirmed rule -- the start of sir's explanation was not recorded. The stock stays visible, its data is kept, and no directional trade is manufactured from it.

`core/engine.py: tf_direction()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| CE - / PE -  → BOTH SIDES SELL | `on` | same | Direction Rules |

**14. CE positive + PE positive  ->  IV SPIKE. Avoid.** **· amended**

> Was 'not yet defined by sir'. Now defined: both legs lifted together is an implied-volatility spike, not a direction. It is detected on EVERY timeframe and both cells of that timeframe are marked, because sir never restricted it to the hourly. The 60m is given particular prominence per rule 15: a spike there marks the whole row avoid, while a spike on 15m or 30m alone is flagged without overriding the hourly read.

`core/engine.py: tf_direction(), _read_grid() spike marking`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| CE + / PE +  → IV SPIKE (avoid) | `on` | same | Direction Rules |

### Timeframes

**15. Give particular importance to 60-minute MACD.**

> Default weights 60m 50 / 30m 30 / 15m 20. The hourly is also the timeframe the IV-spike gate reads.

`core/engine.py: _aggregate()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| 60m weight | `50` | same | Scoring & Ranking |
| 30m weight | `30` | same | Scoring & Ranking |
| 15m weight | `20` | same | Scoring & Ranking |
| 60-minute | `on` | same | Timeframes |

**16. Also monitor 30m and 15m.**

`core/candles.py: enabled_timeframes()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| 30-minute | `on` | same | Timeframes |
| 15-minute | `on` | same | Timeframes |

**17. Stock options: generally 15 minutes and above.**

`core/candles.py: enabled_timeframes()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| 5m for indices only | `on` | same | Timeframes |

**18. Nifty: 5-minute can also be used.**

> 5m is available and restricted to indices by default. It appears as a fourth column in the table whenever it is switched on, so an index reads 5m / 15m / 30m / 60m on each side. It is deliberately NOT counted toward full alignment, which stays the three timeframes sir named.

`core/candles.py: enabled_timeframes()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| 5-minute for stocks | `off` | same | Timeframes |
| 5m for indices only | `on` | same | Timeframes |

### Additional

**19. Look for fresh zero-line crosses / U-turns.**

> U-turn is measured on the MACD LINE (not the histogram). A cross inside the signal window but older than the fresh threshold is marked CARRY-FORWARD rather than dropped.

`core/indicators.py: uturn(), cross_events()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Fresh window (bars) | `3` | same | Fresh Cross & U-Turn |
| Detect U-turns | `on` | same | Fresh Cross & U-Turn |
| U-turn confirmation bars | `2` | same | Fresh Cross & U-Turn |
| Signal window (trading days) | `2` | same | Fresh Cross & U-Turn |
| Show carry-forward signals | `on` | same | Fresh Cross & U-Turn |
| Fresh signals only | `off` | same | Fresh Cross & U-Turn |

**20. 52 EMA can be optional.**

> Off by default, exactly as worded.

`core/engine.py: leg_passes_filters()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| 52 EMA on option | `off` | same | Trend Filters |
| EMA length | `52` | same | Trend Filters |

**21. Existing chart structures still matter: Cup & Handle, Double Top, Double Bottom, Head & Shoulders, Inverted H&S.**

> All five built. Off by default because detection is heavier.

`core/patterns.py`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Enable pattern detection | `off` | same | Chart Patterns |
| Cup & Handle | `on` | same | Chart Patterns |
| Double Top | `on` | same | Chart Patterns |
| Double Bottom | `on` | same | Chart Patterns |
| Head & Shoulders | `on` | same | Chart Patterns |
| Inverted H&S | `on` | same | Chart Patterns |
| Require a pattern | `off` | same | Chart Patterns |

**22. At next monthly expiry: determine new ATM strike, lock new CE + PE, repeat.**

> Rolls automatically once the reference time passes on expiry day.

`core/locking.py: active_cycle()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Auto-roll at expiry | `on` | same | Expiry & ATM Lock |
| Option series | `monthly` | same | Expiry & ATM Lock |

### Straddle

**23. The straddle is the locked ATM CE close plus the locked ATM PE close, added bar by bar into one line chart of its own.**

> Sir: '1600 call plus 1600 put is a straddle' / 'straddle is an individual line chart of its own'. Costs no broker call -- both legs are already fetched for rules 8 and 9, so this is arithmetic on data already in memory.

`core/straddle.py: build()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Build the straddle | `on` | same | Straddle |

**24. Align the two legs first, then take ONE MACD on the total. Never add together two MACD values computed on their own leg.** **· amended**

> A bar missing on one leg is DROPPED, never carried forward: inventing the total would put a step in the line that the MACD would read as a move.  CORRECTED 5 Sep 2026. The rule first said the two routes give different lines that 'cross zero on different bars'. That was wrong, and building it proved so: MACD is a LINEAR operator, so MACD(CE+PE) == MACD(CE)+MACD(PE) to floating point on identical bars, and stays within 0.0003 with a leg missing twenty prints. The instruction stands for procedural reasons instead -- the legs do not always share a bar set, a leg under 35 bars yields no MACD at all, and the straddle needs the full reading (cross timestamps, bars_since, sparkline) that two summed scalars cannot give. The audit asserts the linearity so this cannot rot.

`core/straddle.py: build(), source_series()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Price source | `close` | same | MACD Engine |

**25. The straddle uses the strike already locked by rules 2-6 and rolls with rule 22. There is no separate straddle strike.**

> Asked directly in class whether to keep the original strike or move to whatever is ATM once the move has started: 'we will prefer to do this one... fresh signals won't be far away.'

`core/engine.py: _analyze()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Lock ATM for the whole expiry | `on` | same | Expiry & ATM Lock |

**26. Same indicator and same timeframes as the legs: MACD(12,26,9), MACD LINE only, against the zero line, on 15m / 30m / 60m.**

> Indices additionally carry 5m under rule 18. No RSI -- 'in this model RSI doesn't work, sensitivity is too much'. No 200 EMA -- 'don't look at 200 EMA, ignore it for timing'.  PROVENANCE, recorded 8 Sep. 12/26/9 are the STANDARD MACD defaults that every chart package ships with. Sir never stated them in any class, and the rule text must not be read as though he did -- they are here because they are the convention his own charts would also be drawing. The user confirmed on 8 Sep that the default is right. All three are settings (macd_fast, macd_slow, macd_signal), so a different set can be tried without touching code. What IS sir's, explicitly, is the MACD LINE only and the zero line as the test; neither is configurable away.

`core/engine.py: leg_analysis() on the straddle series`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Fast EMA | `12` | same | MACD Engine |
| Slow EMA | `26` | same | MACD Engine |
| Signal EMA | `9` | same | MACD Engine |

**27. Straddle MACD above zero means EXPANSION. Below zero means COOLING.** **· amended**

> Sir: 'that is a clear-cut signal... some direction has been pitched... without direction we can't make money', and the other side: 'if this is not going up that means you are range bound, I can't be a buyer of either a call or a put or a future.' Both the state and the crossing count, exactly as rule 10 already defines them for the legs.  AMENDED 7 Sep, wording only -- the code is unchanged and returns exactly what it did before. The rule used to end 'below zero means range bound, and directional buying is unlikely to pay'. Two things put that too strongly. Sir described the two states in the 7 Sep class as EXPANSION and COOLING, which is a reading rather than a permission and a prohibition. And the backtest disagrees with the strong version: of 60,771 observations, 40,797 sat below zero on all three timeframes and 45% of THOSE still produced a >=20% move on the better leg. Calling that state range bound would write off two thirds of the board on a claim the data does not support. What actually changed is rule 30's minimum, not this.

`core/straddle.py: speed()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Build the straddle | `on` | same | Straddle |

**28. The straddle never gives direction. Direction stays with rules 11-14.**

> 'Straddle cannot go up -- understand the concept, it is a total of a call and a put... do your best to find out whether it is the call or the put.' The straddle is a permission layer on top of the existing read, never a replacement for it.

`core/straddle.py: rank_bucket()`

**29. An IV spike still wins. Both legs BUY is rule 14 (AVOID) and the straddle must not promote it.**

> A trap that only appears once the straddle exists: both legs lifting together guarantees a rising total, so without this rule every IV spike would climb the board on the strength of its straddle. Rule 14 is checked first and wins.

`core/straddle.py: rank_bucket(), score_delta()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| CE + / PE +  → IV SPIKE (avoid) | `on` | same | Direction Rules |

**30. The 15-minute straddle above zero is the BARE MINIMUM. The 60-minute is the one to trade. Do not wait for all three to agree.** **· amended**

> 'I am more keen to trade 60 minutes rather than trading the 15 minute part', and against over-waiting: 'if I wait for all the signals to come it won't be good, you have to take the major signals of the initials.' Matches rule 15, so no weight changes.  AMENDED 7 Sep. The rule used to open 'the 60-minute straddle is the trade signal, 15m and 30m are early warning'. Sir made the floor explicit: the 15-minute above zero is the minimum condition, and holding out for the 60-minute to join is the over-waiting he warns against. The preference for trading the hourly is unchanged -- it stopped being the GATE. Two things follow. The rule 37 filter mode now tests the 15-minute rather than the 60-minute, and the 15-minute up-cross now reaches Telegram. The same class gave the five EXPANSION STATES, which say how far up the 15 -> 30 -> 60 ladder a name has travelled: ACTIVE (15m), STRONG (15m + 30m), FULL (all three), COOLING (15m back below while something longer holds) and DECAY (all three below). They are shown BESIDE the A/B/C/D rank, not instead of it -- the letter says what the straddle adds to the direction, the state says how far along the expansion is, and those are different questions.

`core/straddle.py: minimum_met(), expansion()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| 60m weight | `50` | same | Scoring & Ranking |
| How it affects ranking | `display` | same | Straddle |

**31. Exit on the 15-minute of the LEG YOU HOLD, not the straddle. Exit alerts are for trades actually taken.** **· amended**

> Sir: '15 minute goes below zero, book it out.' Implemented as a FLAG on the row and a Telegram message, and nothing more. The scanner places, modifies and cancels nothing, and has no stop, target or position size -- that has not been taught and must not be invented. Q3 settled: the straddle alone decides it; the traded leg's own 15m does not also have to turn.  AMENDED 7 Sep. An exit only means something on a position you hold, so the ALERT is now gated on an open entry in the trade journal, and it fires on the CONFIRMED cross only -- exiting on an intrabar cross that then fades closes a trade for nothing. The weakening STATE is still computed and shown on EVERY row, because it is information about the name; only the phone message is gated. A held position's exit is also exempt from the Telegram score floor and from the timeframe preference: a weakening name is by definition losing score, so filtering exits by score would silence the alert exactly as it became urgent, and with telegram_straddle_tf set to 60m the 15-minute exit was being discarded before it could be sent at all. Nothing here places an order; the journal is the user's own record and is read, never written.  AMENDED AGAIN 14 Sep, and this one REVERSES Q3. Asked directly -- 'do we see the straddle when it comes to 15, or strike, or when both align?' -- sir answered: 'Individual call/put. We will follow the individual call/put for our exit because that will give you much quicker... How will it happen in straddle? It's a total, right? So it might take its own time to give you an exit. Individually, you will get exit before.' Q3 had been recorded the other way: that the straddle alone decided it and the leg did not have to turn. The reason is arithmetic rather than preference, which is why it is worth stating: a straddle is CE + PE, so when the call you hold starts bleeding the put is firming at the same moment and the TOTAL moves less than either leg. The straddle's cross below zero therefore arrives LATER than the held leg's -- not sometimes, always. Reading the total made every exit alert late by construction. The straddle's own weakening is still computed and still shown on the row, because 'the pair is cooling' is a real thing to know; it simply no longer fires the alert, and the Telegram wording no longer calls it rule 31.

`core/straddle.py: exit_signal(); app.py: _telegram_push()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Flag the 15m exit signal | `on` | same | Straddle |
| Exit alerts only for open trades | `on` | same | Straddle |
| Telegram: straddle crossings | `on` | same | Alerts & Automation |

**32. The straddle is drawn as a LINE chart and a zigzag may be drawn on it. The zigzag never raises a signal, never enters the score and never filters a row.** **· amended**

> Zigzag is read on the line chart, not candles: 'candlestick will not work on this.' Drawing it saves opening a second screen; obeying it automatically would cross the line sir drew round automation.  AMENDED 7 Sep: the word COMPULSORY is withdrawn. The note used to read 'zigzag is compulsory before a trade -- you won't work without zigzag'. Sir corrected that in the 7 Sep class: zigzag is how HE reads a reversal, on his own screen, and it is not a condition the straddle has to satisfy before a name counts. Nothing in the code changes, because the zigzag was never a gate here -- but a rule that says 'compulsory' invites someone to make it one later, which is exactly what must not happen. STILL NOT BUILT: the settings exist and default OFF and the data is all present, but the chart drawing itself is still to be written. Nothing is missing from the SIGNALS -- rules 23-31 and 34-38 are complete and tested; this is the display half of rules 32-33.

`frontend: straddle chart`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Draw the charts | `off` | same | Straddle |
| Zigzag on the straddle line | `off` | same | Straddle |

**33. The spot chart, the structure and the level above, and direction versus retracement all stay manual.** **· amended**

> 'Everything cannot be automated and should be avoided. Automation should be that much from which we can see.' The scanner shows the data and never scores these. Q4 settled: all three charts ship switched OFF, and the spot chart is to be fetched only for the symbol you open -- board-wide it would be ~220 extra broker calls, about 90 seconds on every sweep. NOT YET BUILT: the toggles and the cost decision are in place, the drawing is not.  CLARIFIED 7 Sep, three points. This is the UNDERLYING's chart, not the locked strike's -- the review is of where the stock or index is, which the option chart cannot show. HOURLY AND DAILY are the compulsory pair, weekly is occasional. And 2-HOUR AND 3-HOUR MUST NOT BE ADDED: 'don't put it in software, software is 60 minutes.' Sir uses them by eye; putting them in the scanner would be inventing a timeframe he deliberately kept out. Nothing here is fetched for the board, scored, or ranked.

`frontend: detail panel`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Spot chart beside it | `off` | same | Straddle |

**34. Straddle only. The strangle is not automated, anywhere.** **· amended**

> 'Feeding strangle and straddle will do the same work, so just feed straddle... right now don't create a complex methodology.' Every stock and every index carries ONE straddle on its locked ATM pair (rules 4-6). NIFTY may additionally carry a ladder of five STRADDLES under rule 38 -- five straddles, not a strangle.  REWRITTEN 8 Sep, and the change removes code rather than adding it. The rule used to end '...: R1 and S1 are shown as two numbers, with no series, no MACD and no signals', and the scanner put those two numbers on all 208 straddle rows. That was MINE, not sir's. R1 and S1 ARE the strangle's two strikes; sir's only instruction on the strangle was not to build it, and the justification recorded at the time -- 'they cost nothing and keep the door open' -- was arguing with a door he had closed. The clause was also written into the RULE TEXT rather than declared in OURS, which made an addition of mine read as his instruction. The user settled it on 8 Sep: 'Straddle I need for all stocks, not strangle. And nifty also no strangle.' range_levels() is deleted, r1/s1 are gone from the row, the export and the settings. This also closes the strike-versus-spot question for rule 34: with no levels to base, there is no base to argue about. It survives for rule 38's ladder alone.

`removed; nothing computes R1/S1 any more`

**35. A straddle cross that has not been followed through goes stale after a few trading days and is demoted. It is never deleted.**

> 'How much is the shelf life of coriander leaves? Three days, four days... I call these options coriander leaves only. Because if it doesn't do the movement in a matter of 2 days, 3 days, then how will it start again? My money is spent.' Q6 open: default 3 trading days, against the 2 the legs use. History stays permanent per sir's standing instruction.  SETTLED 6 Sep: sir answered Q6 with 'whole history', so this rule is OFF by default (straddle_stale_days = 0) and nothing is demoted for age. What follows describes the behaviour if a day count is set. TWO conditions, both required: the cross is older than its shelf life AND the MACD line has stopped extending. Age alone is not staleness -- a straddle that crossed three weeks ago and has been expanding since is the best thing on the board, not a dead signal. Caught in testing: the first implementation marked any old cross stale, which flagged 59% of the board.

`core/straddle.py: stale()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Shelf life (trading days) | `0` | same | Straddle |

**36. A leg that has decayed to a negligible premium is marked, and its own crossings stop counting toward alignment.**

> '15 minutes is pure time pass, because now the value of this put is negligible.' Q7 open: measured as a SHARE of the straddle (default 12%) so the setting means the same thing on a 5-rupee option and a 500-rupee one; a rupee floor is selectable instead.  SCOPED 7 Sep. The flag applies to the LOCKED ATM straddle only. On a rule 38 ladder rung the far leg is deep out of the money by construction, so a lopsided weight there is arithmetic and not decay -- flagging it would light up four of the five NIFTY rungs and train the eye to ignore the marker on the one row where it means something. Rungs carry the leg WEIGHT as a plain percentage instead, and that weight is now shown on every row whether or not the flag fires, because the share is the number sir actually reads.  Q7 ANSWERED 14 Sep, and it is not a threshold. Asked about the 12%, sir talked about the WEIGHT RATIO instead: HAL total 265, call 200, put 48 -- 'like an 80-20 ratio... the power is obviously with the 80 percent'. And he put a clock on it: 'some point of time your puts might do because now negligible value... that problem we will get I think in the LAST ONE AND A HALF WEEK of the expiry. Prior to that you will never be troubled with anything.' So the flag now waits for that window (straddle_negligible_dte, 8 trading days) while the WEIGHT is shown at every distance. Checked against 22,175 cached observations before changing it: the share of rows with a leg under 12% runs 0.6-1.3% at five to seven weeks out, 4.7% at four weeks, 13.7% at three -- a ten-fold rise as expiry nears, still climbing. He is right that it is an end-of-cycle problem.

`core/straddle.py: negligible_leg(), leg_weight()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Mark a negligible leg | `on` | same | Straddle |
| Negligible measured as | `share` | same | Straddle |
| Negligible below (% of total) | `12` | same | Straddle |
| Negligible below (Rs) | `3` | same | Straddle |
| Only flag within (trading days of expiry) | `8` | same | Straddle |

**37. Whether the straddle touches the score is a SETTING. It never changes any existing weight.** **· amended**

> Sir asked directly: 'you have created that power meter... how do you incorporate this? That is the question, because this will play a very big role.' Q8 open. Option A: +15 for a fresh 60m straddle cross, +8 for simply above zero, 0 with no straddle data, -20 below zero. Option B shows the column and changes nothing. Option C hides names below the rule 30 minimum. Evidence for A: sir's three working trades (RBL, IDFC First, LIC Housing) all sat at 65-67, not at the top -- 'generally start picking up the ones which are around 65'.  AMENDED 7 Sep: the DEFAULT is now B (display), and the choice is a switch the user owns rather than a rule. Reason, from 60,771 backtested observations measured on the leg the scanner actually names (rules 11-12, no hindsight): the adjustment HELPED bullish rows (-0.52% against -3.75% over a day) and HURT bearish ones (-1.51% against +1.63%). An effect that flips sign with direction cannot justify a blanket +15/+8/-20. The CE/PE score from rules 11-18 is untouched in every mode; option A is one setting away for anyone who wants it back. Option C also changed -- it now filters on rule 30's 15-minute minimum rather than the 60-minute state, because filtering on the hourly dropped every name at the START of an expansion.

`core/straddle.py: score_delta(), engine._analyze()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| How it affects ranking | `display` | same | Straddle |
| Bonus: fresh 60m cross | `15` | same | Straddle |
| Bonus: above zero | `8` | same | Straddle |
| Penalty: below zero | `20` | same | Straddle |

**38. NIFTY may carry a ladder of five straddles. Stocks always carry exactly one; Bank Nifty carries none.** **· amended**

> 'NIFTY we create 5... in NIFTY that is taken on the total, so the difference is created based on the strike, the total of the strike ATM, that is added and subtracted... it's like the method in Jodi Sheet.' Bank Nifty excluded on sir's own instruction: 'bank NIFTY even I have stopped it.' Stocks stay on one because 'load will be too much on the system'. Q5 settled: built as a setting, OFF by default. Q10 open: the gap is derived from the ATM straddle total by default, with a fixed-points mode selectable.  CORRECTED 7 Sep. Each rung is now rounded to a ROUND FIGURE (straddle_ladder_round, 100 for NIFTY) with an exact tie broken AWAY from the ATM. The previous version snapped the GAP to the strike step and spaced the rungs evenly, and that is demonstrably wrong against sir's own worked example. ATM 24,050 with a straddle total of 250: sir gives 23,500 / 23,800 / 24,050 / 24,300 / 24,600; the old code gave 23,550 and 24,550 at the ends. The two middle rungs already landed on round figures, which is why the error showed only at the outer pair -- 23,550 sits exactly between 23,500 and 23,600 and sir takes the further one. The resulting gaps are deliberately UNEVEN: every rung is a strike a human would name rather than an arithmetic waypoint. Verified against all five of his numbers. CORRECTED AGAIN 14 Sep, after watching sir build the range live in Excel for the 15 Sep cycle: close 23,635, total 255, giving 23,100 / 23,400 / 23,600 / 23,900 / 24,100. Two things were wrong. The base was the locked STRIKE snapped to a 50-step (23,650) where sir measures from the CLOSE (23,635) -- fifteen points, but the top rung sits on a rounding boundary, so 24,160 rounded up to 24,200 where 24,145 rounds down to 24,100 and the tab watched the wrong contract. And the middle rung was left unrounded at 23,650 where sir writes 23,600; his reason, same call: 'You do not have to take 50-50 strike... NIFTY has 100 strike. So liquidity is there.' Both bases are frozen at lock, so this was a fixed offset rather than a drift. The ladder centre may now differ from the board's locked pair, and the page says so rather than showing two ATMs for one symbol. BUILT 8 Sep as its own NIFTY 50 TAB. The user's worked example -- spot 24,330, ATM 24,300, total 300 -- gives 23,700 / 24,000 / 24,300 / 24,600 / 24,900, and the code reproduces that and sir's 7 Sep numbers exactly; both are asserted in the audit. Each rung carries its OWN straddle, analysed on 5m/15m/30m/60m like any other, so the tab shows five straddles rather than five strike numbers. It is a separate tab and not board rows because it is five PAIRS for one symbol against the board's one locked pair per name (rules 4-6), and because it costs ~40 broker calls, spent only when the tab is opened. THE GAP IS FROZEN at the cycle reference and stored (nifty_ladder_total = locked). Read live it would shrink with theta -- a median 33% over a cycle, measured across 210 locked names -- and the rungs would walk inward until the tab watched a different set of strikes than it started with, which is exactly what rules 4-6 forbid. The live total is shown beside the frozen one so the drift is visible rather than silent, and a Re-freeze button re-derives it deliberately.

`core/nifty.py; core/straddle.py: ladder_strikes(), _round_rung()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Nifty: five straddles | `off` | same | Straddle |
| Ladder spacing | `derived` | same | Straddle |
| Ladder gap (points) | `300` | same | Straddle |
| Ladder size | `5` | same | Straddle |
| Round each rung to | `100` | same | Straddle |

### 200 EMA

**39. On the 15-minute timeframe only, show whether price is above or below its 200 EMA, alongside the existing MACD information.**

> Sir, Oct 2026: '200 EMA condition/status for the 15-minute timeframe. Not all timeframes. Ideally scanner should be able to show something like: Above 200 EMA (tick) or Below 200 EMA (down-triangle) alongside existing MACD information.' Read on EACH LEG's premium, on the STRADDLE line, and on the UNDERLYING (the user's choice, Oct 2026: both). For a commodity the underlying is the futures month. A contract with fewer than 200 bars on the timeframe shows 'EMA n/a' rather than a half-seeded line. A STATUS: it keeps, drops, ranks and alerts on nothing.

`core/indicators.py: ema_status(); engine.leg_analysis(), ema_cell(), Scanner._underlying_ema()`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Show 200 EMA status | `on` | same | 200 EMA & Highlight |
| 200 EMA on CE / PE | `off` | same | 200 EMA & Highlight |
| 200 EMA on the straddle | `on` | same | 200 EMA & Highlight |
| EMA timeframe | `15m` | same | 200 EMA & Highlight |
| EMA length | `200` | same | 200 EMA & Highlight |
| Underlying's 200 EMA too | `on` | same | 200 EMA & Highlight |

**40. When the 200 EMA and the MACD are both positive on the same leg, highlight it. This is a highlighter and filter, not a compulsory automated strategy.**

> Sir's progressive state: '200 EMA (tick), MACD (cross) -- then MACD crosses appropriately: 200 EMA (tick), MACD (tick). Now both are highlighted. This helps instantly identify a stronger candidate without making the software automatically execute a trade.' On the EMA timeframe a CE or PE lights when its premium is above its 200 EMA AND its MACD is above zero; the straddle lights on its 200 EMA plus speed. Shown as a ringed cell and a tag by the name; the 'EMA + MACD' chip filters the board to it. Alerts and Telegram can be narrowed to it, both OFF by default.  ADDED by the user, 16 Oct -- the mirror, for selling: on the same timeframe the STRADDLE gets a red box when its MACD is below zero AND it closes below its 200 EMA. The same kind of highlighter: a red cell, a red tag by the name and a 'Below EMA + MACD' chip, and nothing traded, scored or alerted on it.

`engine.combo_state(), engine.bear_state(), Scanner._combo(); frontend: combo-lit, combo-bear`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| EMA + MACD highlight | `on` | same | 200 EMA & Highlight |
| Red box: straddle below 200 EMA + MACD below zero | `on` | same | 200 EMA & Highlight |
| Highlight needs the underlying too | `off` | same | 200 EMA & Highlight |
| Panel: EMA + MACD highlight only | `off` | same | Alerts & Automation |
| Telegram: EMA + MACD highlight only | `off` | same | Alerts & Automation |

### Research

**41. Store each signal and its state historically -- instrument, strike, leg, timestamp, expiry, the MACD on every timeframe, the 200 EMA, the zigzag, the straddle and what happened afterwards -- so rule combinations can be tested later, and make each one inspectable on a chart.**

> Sir: 'This is VERY important ... whatever data architecture we build should preserve sufficient raw information to test these later, rather than hard-coding today's preferred rules.' Every FRESH crossing on CE, PE or the straddle, on any timeframe, is recorded -- before any alert preference or score floor narrows it -- with the whole board row compressed alongside, 120 candles before it, and up to research_horizon candles after with the MACD and 200 EMA on them. The 'after' is filled by later sweeps from candles already fetched, so it costs no broker call. History rows replay as a chart; the Lab compares MACD only, + 200 EMA, + ZigZag, + Straddle and every permutation on the premium's subsequent move. Nothing recorded here decides anything.

`core/research.py; app.py: /api/research*`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Record every signal | `on` | same | Research Log |
| Bars kept after a signal | `60` | same | Research Log |
| Keep zigzag swings with signals | `on` | same | 200 EMA & Highlight |
| Zigzag reversal % | `8` | same | 200 EMA & Highlight |

### Commodities

**42. Scan MCX GOLD, SILVER, CRUDEOIL and COPPER options -- full-size contracts only -- through the full MCX session. Pick each series' strike exactly like an F&O stock, from the previous series' expiry price; GOLD and SILVER on the nearest round 5,000 strike.**

> Sir, Oct 2026: 'Only big. Liquidity is in difference of 5k round figure. Rest all non liquid. Abv for gold and silver. Full hrs. Lock at the first scan. Full size contracts.' Read exactly like a stock otherwise: one locked ATM pair (rules 4-6), CE/PE MACD, the straddle, the 200 EMA. The underlying is the futures month the option series is written on. After 15:30 the autopilot sweeps the commodities alone until the MCX close (23:30, or 23:55 while the US is on standard time) and rolls to the next series five minutes before the close on expiry day. CRUDEOIL and COPPER use the ordinary ATM.  CHANGED by sir, 15 Oct: 'for commodities do the same as F&O stocks, but for gold and silver select the nearest in 5000s for liquidity.' The reference is the previous series' expiry, five minutes before the MCX close; then the nearest strike, the rounder-strike preference and the liquidity check, as for stocks. GOLD and SILVER take the nearest 5,000 strike, and step to the next 5,000 strike only if it is too thin for a 60m MACD. Applied from each commodity's next series -- the locks held on 15 Oct stay (rule 6). Where the previous series' expiry is not known, that series locks at its first scan as before.

`core/universe.py; core/locking.py: commodity_cycle(), previous_series_expiry(), _lock_round_figure(), _lock_first_scan(); providers: MCX`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Scan MCX commodities | `on` | same | Commodities (MCX) |
| Which commodities | `none` | same | Commodities (MCX) |
| Scan through the MCX evening | `on` | same | Commodities (MCX) |
| Gold & Silver round figure | `5000` | same | Commodities (MCX) |
| How a commodity's strike is picked | `prev_expiry` | same | Commodities (MCX) |
| MCX roll time on expiry day | `auto` | same | Commodities (MCX) |

### Alerts

**43. Alerts and Telegram messages are chosen per leg and per timeframe. Telegram defaults to CE and PE on the 60-minute and the straddle on 15m / 30m / 60m, plus the 5-minute for NIFTY only; the alerts panel defaults to the rules as they stand.**

> The user, Oct 2026: 'in settings I want option to select what alerts I want for what time frame, should be highly customisable ... default keep alerts as per rule ... default telegram setup will include alerts at CE-PE individual 60 mins and straddles all time frames.' Each of CE, PE and the straddle has its own timeframes, plus direction, segment and the optional highlight, separately for the panel and for Telegram. The panel choice is applied when the panel READS, so History, Excel and the research log still keep every crossing. A held position's rule 31 exit is exempt, as before.  CONFIRMED by sir, 9 Oct: Telegram CE and PE on the 60-minute only; the straddle on 15m / 30m / 60m for stocks and 5m / 15m / 30m / 60m for indices -- with the 5-minute straddle for NIFTY only; crossings both ways; no minimum score; commodities throughout the MCX session. The alerts panel unchanged.

`app.py: matrix_wants(), _telegram_push(), /api/alerts`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Panel: CE crossings on | `5m, 15m, 30m, 60m` | same | Alerts & Automation |
| Panel: PE crossings on | `5m, 15m, 30m, 60m` | same | Alerts & Automation |
| Panel: straddle crossings on | `5m, 15m, 30m, 60m` | same | Alerts & Automation |
| Panel: crossing direction | `up, down` | same | Alerts & Automation |
| Panel: segments | `stock, index, commodity` | same | Alerts & Automation |
| Telegram: CE crossings on | `60m` | same | Alerts & Automation |
| Telegram: PE crossings on | `60m` | same | Alerts & Automation |
| Telegram: straddle crossings on | `5m, 15m, 30m, 60m` | same | Alerts & Automation |
| Telegram: 5-minute straddle only for | `NIFTY` | same | Alerts & Automation |
| Telegram: crossing direction | `up, down` | same | Alerts & Automation |
| Telegram: segments | `stock, index, commodity` | same | Alerts & Automation |

### Backtest

**44. Keep all data locally -- every candle of every locked contract, its neighbours, next month and the underlying -- and backtest the scanner on it. A score learned from that backtest may be chosen instead of the rule score; the rule score stays the default.**

> Sir: backtesting or front-testing (collecting live data) -- you cannot automate properly without data. Brokers serve history for LIVE contracts only (Kite returns HTTP 400 for an expired option), so the vault (data/vault.db) is filled on every sweep and by a nightly harvest, before anything expires. The backtest replays the scanner bar by bar with no lookahead -- sir's rule score and setup tiers computed by the engine's own functions -- buys at the next bar's open, exits under 29 rules, nets costs, chooses combinations on one period and judges them on a later one, and re-runs the finalists as a real book. The learned score is an OPTION (score_model) and is GATED: it ranks the board only after beating chance and sir's score on a walk-forward holdout. It retrains nightly with the rebuild and takes effect only when it passes. Exits found by the backtest are REPORTED for sir, never built into the scanner -- the rulebook still has no stop, target or sizing.

`core/vault.py, core/harvest.py, core/btlab.py, core/labq.py, core/scoremodel.py; tools/backtest_lab.py`


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Keep every candle (data vault) | `on` | same | Data Vault & Backtest |
| Nightly harvest | `on` | same | Data Vault & Backtest |
| Harvest at | `15:50` | same | Data Vault & Backtest |
| Neighbour strikes to keep | `1` | same | Data Vault & Backtest |
| Rebuild the backtest after the harvest | `on` | same | Data Vault & Backtest |
| Score model | `rules` | same | Scoring & Ranking |
| Compute the model score | `on` | same | Scoring & Ranking |

## From the flowchart

Instructions that are not numbered rules but change how the scanner behaves.

**MACD line only** — Use the MACD line. Ignore the signal line and the histogram.

> U-turn and 'still extending' both read the MACD line. The two controls that read the signal line / histogram are kept, off, and labelled off-spec.


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Also use signal-line cross | `off` | same | MACD Engine |
| Require MACD still extending | `off` | same | MACD Engine |

**Analyse CE and PE independently** — Do not assume opposite movement. CE down does not mean PE up.

> Every leg on every timeframe is reported on its own merit in 'Signals by leg'. The combined read is the interpretation; the per-leg list is the evidence.


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Show each leg's own signal | `on` | same | Direction Rules |

**Do not gate the timeframes** — Do not require 60m before showing 15m. Do not require all three to align.

> Both gating controls exist but are OFF by default.


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| 60m must confirm | `off` | same | Direction Rules |
| All enabled TFs must agree | `off` | same | Direction Rules |
| Min timeframes agreeing | `1` | same | Direction Rules |

**Show when each zero-cross happened** — Every crossing carries the candle it happened on.

> 'Last cross' column shows the newest; the drawer lists the full history per leg per timeframe.

**Check the previous two trading days** — An existing signal inside the window is marked carry-forward.

> This is a SEPARATE instruction from the withdrawn two-day data fetch, and still stands. It governs how far back a crossing still counts as live, not how much data is loaded.


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Signal window (trading days) | `2` | same | Fresh Cross & U-Turn |
| Show carry-forward signals | `on` | same | Fresh Cross & U-Turn |

**Fetch previous two trading days** *(withdrawn)* — WITHDRAWN. The flowchart originally asked for a two-day data fetch.

> Removed on sir's instruction, 26 Aug 2026. It could not be honoured anyway: two days of 60-minute candles is about 13 bars and MACD(12,26,9) needs 35 before it returns a value, so a two-day fetch would have produced no 60m and no 30m MACD at all -- disabling rule 15. The scanner loads whatever history the indicators need (30 days by default). Note this does NOT affect the separate carry-forward window, which is its own instruction.


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| History days to load | `30` | same | Data & Refresh |

**Signal history is permanent** — Every signal ever raised is kept and downloadable as Excel.

> Sir: old signals remain in history, and all signals must be downloadable in an Excel sheet. Signals persist in SQLite and are only removed if you press Clear. The History tab lists them by day; the Excel button exports the lot with the exact timestamp of each crossing.

**The six signal cells** — Name, then CE 15m/30m/60m, then PE 15m/30m/60m. Each cell reads BUY when that leg's MACD is above zero and SELL when below.

> Sir's own layout. The words are the signal; colour and icons are added on top, never instead. The MACD value, the last zero-cross direction and its timestamp are on the cell tooltip and in the detail panel.

**Full alignment** — CE BUY on 15m, 30m and 60m = CE full alignment. PE BUY on all three = PE full alignment. High-priority candidate.

> Marked CE 3/3 or PE 3/3 beside the name and called out in the Setup column. Full alignment is NOT an automatic entry -- the underlying chart and structure must still be checked by eye.

**60-minute freshness has FOUR states** — A fresh cross; a RE-ENTRY; an existing positive; and an existing positive whose shorter timeframes have turned against it.

> FRESH 60M CROSS -- the hourly just went from at-or-below zero to above it. High priority, exact timestamp shown. RE-ENTRY (added 7 Sep) -- the hourly never went below zero while 15m and 30m fell below and later crossed BACK up. Sir's ICICI example: 'fresh trade does not always require a brand-new 60m zero cross.' RE-ENTRY FORMING is the same pattern one step earlier, with only the 15-minute back up -- the earliest the pattern is visible, given his 15 -> 30 -> 60 sequence. EXISTING 60M POSITIVE -- above zero, but it crossed a while ago; a standing state, not a fresh trade. LOWER TIMEFRAMES REVERSING -- the hourly is still positive while 15m and 30m have turned SELL. Sir said explicitly he is not interested in these, so they are capped at a low score and ranked below every genuine setup, though they stay visible.


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Fresh window (bars) | `3` | same | Fresh Cross & U-Turn |

**Ranking** — Fresh 60m cross with 15m/30m agreeing ranks highest, then a fresh cross alone, then a RE-ENTRY, then full alignment, then a re-entry forming, then existing 60m positives.

> Earlier 15m or 30m signals are never hidden while waiting for the 60m to confirm -- they are shown, just ranked below a confirmed hourly cross. The two RE-ENTRY tiers were added on 7 Sep. Before them the board had no freshness test on the lower timeframes at all: a name aligned for three days and one that re-crossed twenty minutes ago ranked identically, and the earliest and most useful stage of the pattern sat below every dormant hourly. The board's default order is (rank, then score), so the tier decides position far more than the score does.


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Sort by | `score` | same | Scoring & Ranking |

**Indices use the weekly expiry where one exists** — An index that lists weeklies is locked to the weekly series, not the monthly.

> Currently NIFTY and SENSEX list weeklies; BANKNIFTY, FINNIFTY, MIDCPNIFTY, BANKEX and NIFTYNXT50 do not and stay monthly, like stocks. Where a weekly is used it becomes 'the series' for rule 4: the strike is set by the previous weekly's close and held for that week, then re-locked at the next one.


| Setting | Now | Default | Where |
| --- | --- | --- | --- |
| Indices use weekly expiry | `on` | same | Expiry & ATM Lock |

**Signals only, no execution** — The objective is to get the signals right. Nothing is automated beyond that.

> No automatic entry, no stop loss, no target, no position sizing, no order placement. Those rules have not been taught yet and must not be invented. The scanner finds candidates; the chart check and the decision are yours.

**Check zigzag / chart manually** — Confirm the structure by eye before acting.

> Deliberately not automated. The scanner ranks; it does not decide. Nothing places orders.

## What changed, and when

| Date | Source | Change |
| --- | --- | --- |
| 2026-10-17 | User - sorts and scoring from the backtest | No rule changed. Two sorts: 'Fresh buy signal today, best score first' (CE / PE up-crosses on the board's day, by the crossed leg's backtest points) and 'Lab setup: 30m cross + straddle 60m UP' (the lab's most robust buying combination). A third choice for Settings -> Score model: 'Backtest points (CE / PE buying)', the seven-point score shown 0-100 (+4 = 100, +1 = 57). Sir's rule score stays the default. Backtest scope corrected: the straddle is an indicator only; selling is sir's hedged spread (NIFTY 200 pts, BANKNIFTY 500, stocks 5%); hedge legs saved nightly. |
| 2026-10-16 | User - backtest, scoring and sorts | No rule changed. (1) The backtest replay had skipped the CURRENT series entirely: its locks are stored as auto / provisional / first scan and were matched on source, not label. Fixed in btlab.windows_for; hand-set (manual) strikes are excluded as hindsight. (2) tools/bt_strategies.py compares buying CE / PE, selling the straddle and a one-strike iron fly, net of costs, walk-forward Aug-Sep -> Oct. (3) A backtest points score for buying a leg (engine.bt_points: +1 leg blue box, +1 straddle blue, +1 agrees with the verdict, +1 opposite leg 60m below zero; -1 fresh 60m, -1 straddle 60m up, -1 just off a zigzag low). Chosen on Aug-Sep; on October its top fifth won 52.5% (+1.98%, PF 1.34) against 43.2% (-0.24%) for the rule score's top fifth. Shown as five new sorts at the top of the list (not the default) and a BT tag; the rule score is untouched. |
| 2026-10-16 | User - blue box on Telegram | The blue box (rule 40: 15m MACD above zero AND above the 200 EMA) gets the same Telegram alert as the red box -- on the straddle, and on CE / PE while their 200 EMA is shown. Off -> on only, 60-minute repeat guard, segment and starred-only filters; setting tg_bluebox (on). Before this the blue box had no alert of its own: tg_combo_only only FILTERS crossings. |
| 2026-10-16 | User - red box on Telegram | A Telegram message when a straddle's red box lights (15m straddle MACD below zero AND below its 200 EMA). Sent on the change from off to on only -- never on the first scan, nor while a new series builds its 200 EMA -- and not again for the same straddle within 60 minutes. Follows the Telegram segment and starred-only choices; setting tg_redbox (on). |
| 2026-10-16 | User - sector trend | Display only, no rule changed: under the IST clock, the sectors where MORE than sector_trend_pct (default 50%) of their stocks share one verdict -- blue when BULLISH (rule 11), red when BEARISH (rule 12) -- strongest first, sectors of sector_trend_min (default 3) stocks or more; click to filter the board to that sector. Index, Commodity and Unclassified are left out. |
| 2026-10-16 | User - the red box | Rule 40 gains its mirror: on the 15-minute the straddle cell gets a RED box when the straddle's MACD is below zero AND it closes below its 200 EMA ('exactly the same but opposite ... for selling'). Display only, like the blue highlight; setting combo_bear_on (default on). |
| 2026-10-15 | Sir - commodity strikes | Rule 42: commodities now pick their strike like F&O stocks -- the previous series' expiry price at five minutes before the MCX close, nearest strike, rounder-strike preference, liquidity check -- instead of locking at the first scan. GOLD and SILVER take the nearest round 5,000 strike, stepping to the next 5,000 strike only if it is too thin for a 60m MACD. From each commodity's next series (CRUDEOIL rolls first, 15 Oct); locks already held are not moved (rule 6). Setting mcx_lock_method keeps the old first-scan rule selectable. ALSO: a strike can be typed in by hand on the strike picker (checked against the ladder and its history before saving), and a manual strike change now locks on the symbol's own series -- NIFTY's weekly, each commodity's date -- where it had used the stock monthly. |
| 2026-10-09 | Sir - alert settings reviewed | Sir approved the alert settings with one change: the 5-minute straddle alert on Telegram is for NIFTY only (new setting tg_st_5m_only, default NIFTY). Confirmed as they were: Telegram CE/PE on 60m only; straddle 15/30/60 for stocks and 5/15/30/60 for indices; up and down crossings; no minimum score; MCX alerts throughout the session; the alerts panel unchanged. Question 6 (alerts only when the EMA + MACD highlight is lit) is open pending an explanation to sir; it stays OFF. |
| 2026-10-08 | Sir - V3 changes and additions | FIVE NEW RULES, 39-43, added beside 1-38 and changing none of them. 39: the 200 EMA status on the 15-minute, on each leg, the straddle and the underlying. 40: the EMA + MACD highlight, a filter and never a strategy. 41: the research log -- every signal with its full state and what followed, replayable as a chart and comparable in the Lab. 42: MCX commodities, full-size GOLD / SILVER / CRUDEOIL / COPPER, full session, locked at the first scan, GOLD and SILVER on 5,000 strikes. 43: alerts and Telegram chosen per leg and timeframe; Telegram keeps sir's default of CE/PE 60m and the straddle on every timeframe. ALSO: the NIFTY ladder's five rungs now show as full board rows (rule 38 unchanged -- same strikes, same frozen gap). FIXES: the Alerts panel re-opened itself after every scan (and marked every alert seen) because the page re-applied the #alerts URL hash on each result -- most visible on the Windows machine that keeps the page open all day; History and Trades gained Clear, which hides and never deletes. And the Dhan provider could not resolve any option: it assigned an attribute OptionRef does not allow. |
| 2026-08-24 | Original 22 rules | Initial rulebook: expiry setup, live scanning, direction, timeframes, additional. |
| 2026-08-25 | Class - flowchart | Rule 14 defined as IV SPIKE (avoid), gated on the hourly. MACD line only - signal line and histogram no longer gate. CE and PE analysed independently, no assumed inverse. Timeframes no longer gate each other. Zero-cross timestamps and carry-forward marking over a two-day signal window. |
| 2026-08-25 | Correction | Rule 10 narrowed to zero-line CROSSOVERS only. 'MACD > 0' and 'MACD < 0' removed as standing-state signals. |
| 2026-08-26 | Sir - setup procedure | Step 1 is the reference close plus a nearby CE/PE with ample liquidity and available history; step 2 is that pair staying fixed until the series expires. Signals confirmed as zero-line crossings only, on 15m/30m/60m. Sir's phrase 'yesterday's close' referred to the 25 Aug expiry close (yesterday was expiry), so rule 2 is unchanged and the roll still uses the expiry close. All 201 strikes derived from the 25 Aug close; 13 stepped off the exact ATM for liquidity or history. |
| 2026-08-27 | Indices | 5-minute added as a fourth signal column, so an index reads 5m/15m/30m/60m on each side; it is not counted toward full alignment. The grid previously read only 15/30/60, so an index whose sole usable timeframe was 5m showed blank cells. Indices that list weeklies (NIFTY, SENSEX) now lock to the weekly series. Fixed the frontend sending its whole settings object with every scan, which was silently reverting the Indices mode the moment it was clicked. |
| 2026-08-27 | Correction | Rule 10 restored to both halves. It had been over-narrowed to crossovers only, which was hiding names whose state was perfectly readable -- 8 of 210 on the day it was caught. State (above/below zero = BUY/SELL) and event (the crossing, with timestamp) now stand together. Rule 14 widened: an IV spike is detected on every timeframe and marked on both cells, rather than only being tested on the hourly; the 60m keeps prominence per rule 15. |
| 2026-08-27 | Sir - call | Main table restructured to sir's six signal cells: Name, CE 15/30/60, PE 15/30/60, each reading BUY or SELL in words. Full alignment (all three of one leg BUY) marked and prioritised. 60-minute freshness split into fresh cross, existing positive, and lower-timeframes-reversing -- the last capped and demoted because sir is not interested in it. Rule 13 relabelled BOTH SIDES SELL; 'sideways' is no longer asserted as a rule since the start of the explanation was not recorded. Confirmed: no entry, stop, target or sizing logic. |
| 2026-08-27 | Latency | Live tick feed added. One WebSocket carries every locked CE and PE (404 contracts, 1092 series), candles are built from the ticks, and a zero-line crossing is raised within a second of its candle closing instead of waiting for the rate-limited sweep. Scans now run in priority order (starred, then indices, then last sweep's strongest), publish results as they land without blanking the board, fire on the 15-minute close rather than a blind timer, and skip refetching candles that cannot have changed. |
| 2026-08-27 | Hardening | Independent data audit added (./audit.sh) -- MACD, aggregation and crossings verified against separately written maths, matching exactly. Post-close prints after 15:30 are now dropped before aggregation; they were silently setting the day's closing candle on 9 of 20 days. Rows whose deciding timeframe has too little history to settle the MACD are marked 'warming up'. Added a just-crossed filter, an indices-only mode, a sector breakdown, and per-control explanations. |
| 2026-08-26 | Sir - review | IGNORE (rule 13) now monitored and shown by default, alongside IV SPIKE (rule 14). Strike selection prefers ample liquidity and available history, stepping off the exact ATM only when that contract cannot support a MACD. Signal history made permanent and exportable to Excel, with the crossing timestamp on every row. |
| 2026-08-26 | Fix | Rule 3: corporate-action adjusted strikes are now excluded before snapping to the ladder. HINDPETRO had locked on 370.75 (an adjusted contract) instead of the round 370; re-derived. 1 of 212 locks was affected. |
| 2026-08-26 | Sir - removal | The 'fetch previous two trading days' instruction is withdrawn. History loaded is now whatever the indicators require (30 days by default). The separate two-day carry-forward window is unaffected and still applies. |
| 2026-08-27 | Class notes - Day 1 item 6 | Rule 3: round strikes are now preferred. Sir's COFORGE example was ~1686, where the nearest strike is 1680, and he chose 1700 because round strikes carry the liquidity. The lock now moves onto a century when one sits within a single ladder step and the ATM is not already a century. It deliberately stops there: it will not chase a 500- or 1000-multiple, and it does nothing on ladders where centuries are not scarce (NIFTY steps in 50s, so 24350 stays). 34 of 211 names are affected at the next lock; no index is. Toggle: prefer_round_strike. |
| 2026-08-27 | Class notes - Part VII | The Excel export now carries the per-timeframe data the notes ask us to retain. A second sheet gives one row per contract per timeframe with the close, MACD line value, BUY/SELL state, last cross direction and timestamp, signal age, carry-forward flag, alignment, IV-spike flag and candle count. The board sheet also now writes out the six (eight for an index) BUY/SELL cells. |
| 2026-08-27 | Class notes - Day 2 item 29 | Rule 18: on an index's own expiry day the 5-minute timeframe switches on by itself, even when the 5m toggle is off. Sir: 5m can be used more actively on expiry day for faster signals. Stock options get no such exception. Toggle: expiry_day_5m. |
| 2026-08-28 | Fix - rule 18 was not being applied | Indices were only getting 15m, 30m and 60m. Rule 18 says an index is 5, 15, 30 and 60, but the 5-minute was gated behind the global 5-minute toggle, which is off because rule 17 keeps stocks at 15m and above. Indices now carry the 5-minute by default (toggle: index_5m); stocks still do not. Same fault in the live tick feed, which was forcing 5m on for every contract including stocks -- it now applies rules 17 and 18 per contract. |
| 2026-08-28 | Ours - cadence | The board now refreshes itself server-side instead of relying on a browser tab being open. The full sweep of 220 names runs on each 15-minute close; the indices get their own pass on the 5-minute closes, since rule 18 gives them a 5-minute timeframe and five names take seconds. Nothing runs outside market hours -- one final sweep after the close, then the tick feed is dropped until the next session. |
| 2026-08-30 | Sir - review of the live scanner | Scanning now runs to 15:40, not 15:30. Sir: the bell is not the end of the data -- the last 15-minute bar settles just after it. This extends the SCAN window only; candles are still cut at 15:30, so no post-close print enters a bar. Setting: scan_until. |
| 2026-08-30 | Sir - review of the live scanner | The signals list can be filtered to one timeframe. Sir wants to read a day's 60-minute crossings on their own -- 'only the 60 minutes, I don't want anything else' -- and was explicit that this filters the SIGNALS, not the board's columns. Counts stay visible so a filter never silently hides everything. |
| 2026-08-30 | Sir - review of the live scanner | The locked strike is editable from the row it appears on, and each nearby strike reports its candle depth and open interest so the choice is informed. Sir's case: the software locked GLENMARK 2380, too thin to carry a 60-minute MACD, and 2400 works. A manual lock persists for the series. The strike itself is still derived automatically -- this is the override for when liquidity has moved, not a new rule. |
| 2026-08-30 | Ours - cadence | Prices refresh every 60 seconds. A full sweep is 440 rate-limited calls and cannot run every minute, but quotes batch 200 to a call, so premiums, spot and LTP for the whole board cost about four calls. MACD is deliberately not recomputed on that pass: it only changes when a candle closes, and reading a forming bar would repaint. |
| 2026-08-30 | Fix | Switching to indices view no longer switches on the STOCK 5-minute flag as a side effect, and no longer leaves it on afterwards. Indices carry the 5-minute by their own rule now (rule 18), so the mode switch has no business touching rule 17. |
| 2026-08-30 | Fix | A sweep that returns nothing no longer wipes the board. An expired token used to blank both the screen and the saved copy, so a restart lost everything until the next good scan. The last good board is kept, flagged stale, with the reason shown. |
| 2026-08-30 | Sir - naming | The 'Fresh' filter is renamed 'Fresh 60m - crossed today', and its logic now matches the name: an hourly zero cross dated today, on either leg. It previously meant any fresh signal on any timeframe, which is a much larger set -- the label would have been a lie. |
| 2026-08-30 | Sir - the strike override | Changing a strike is now explicit: pick a strike, then press Save. It used to apply on click and only appear after the next sweep, which read as 'it didn't save'. The row is now rebuilt immediately. The edit control is a labelled button rather than a small pencil, and no longer opens the detail drawer as a side effect. The picker renders the ladder at once and fills in candle depth after -- measuring depth is about eleven seconds cold. |
| 2026-08-30 | Fix - rule 22 | A PROVISIONAL lock is now re-derived once the reference close exists. Provisional locks are taken from live spot when that close is not yet available, and ensure_lock returned them unchanged forever -- so a lock made early kept a placeholder strike for the whole series. Manual and auto locks are still left alone (rule 6), and manual overrides still apply to their own expiry only: locks are keyed by cycle, so the next expiry derives a fresh strike (rule 22). |
| 2026-08-30 | Fix - strike change dropped mid-sweep | A strike changed while a sweep was running was stored but never shown: the row rebuild was skipped to avoid merging into a half-built board, and then forgotten. Since a sweep runs every 15 minutes and takes about four, that was most of the time -- the change worked once and then appeared to stop. Rebuilds now queue and a worker drains them the moment the scan ends, and the UI waits for the board to show the new strike rather than assuming it worked. |
| 2026-08-30 | Fix - rule 18 was invisible | The 5-minute column was hidden even though indices were being scanned on it. The column keyed off tf_5m -- the STOCK toggle, correctly off under rule 17 -- so an index's 5-minute MACD was computed, fed the direction and raised alerts, but never appeared on screen. The column now follows the data: it shows when any row actually has a 5-minute reading. The header is also rebuilt when the board changes, which it was not -- it was built once at startup while the board was still empty. |
| 2026-08-30 | Sir - tidy the top bar | The All symbols / Indices mode button is removed from the top bar. The Indices chip in the filter row covers it, and the board already carries every index, so scanning them in isolation bought nothing. The chip no longer changes the scan universe either -- doing so switched stocks off and persisted, which left the scanner stuck on indices. |
| 2026-08-30 | Fix - a narrowed universe was silent | The board can be cut to a handful of rows by a stored setting -- scan_stocks off, or watchlist-only -- and nothing said so. A stale browser tab still running the old mode button switched stocks off, the setting persisted, and the board came back with 7 rows and no explanation. Every scan now reports what is narrowing it, and the board shows a banner naming the restriction with a one-click way out. |
| 2026-08-30 | Fix - the Excel file would not open | The hand-written .xlsx broke three parts of the OOXML spec, any one of which a strict reader can refuse: <cols> was written before <sheetViews> (the element order is fixed), docProps was missing entirely, and every sheetView pointed at workbookViewId=0 while no <bookViews> existed for it to point at. Text also moved from inline strings to a shared string table, which is the form every reader supports and is smaller as well. A CSV export was added alongside, so a viewer that cannot read .xlsx never blocks getting the numbers out. No scanner rule is involved. |
| 2026-08-30 | Fix - Excel compatibility, round two | Compared the workbook part by part against a real Excel file and closed every remaining gap: added xl/theme/theme1.xml (styles.xml is defined against a theme, and Excel always writes one), added dxfs and tableStyles to complete the stylesheet sequence, and declared the XML standalone as Excel does. The only parts a real file still has that this one does not are calcChain (formulas), printerSettings and custom properties -- none of which apply. No scanner rule is involved. |
| 2026-08-30 | Ours - early warning, NOT a rule | New filter: 'Almost crossing'. A row qualifies when its hourly MACD is closing on zero and would reach it within a few candles at the current rate. Distance is measured in CANDLES, not MACD units: MACD runs from about 0.005 on a cheap option to 88 on SENSEX, so no fixed threshold could mean the same thing on both. Every cell also now shows its MACD value, with a countdown on the ones inside the window. This is a watch list and changes nothing: rule 10 remains the crossing itself, and an approach never affects the direction, the score, the ranking or the alerts. |
| 2026-08-30 | Fix - a scan that failed looked healthy | _read_grid lost its @staticmethod during an edit, so it was called with the wrong arguments and EVERY symbol failed. The guard that keeps the last good board when a scan returns nothing then served day-old data with no error shown -- the scan reported success and the board looked normal. The guard now logs the failure and the board carries a visible 'this board is stale' banner with the reason. |
| 2026-08-30 | Fix - the tick feed stayed up overnight | Every scan re-opened the live tick feed, so a manual scan outside market hours left a socket subscribed to 426 contracts that could not trade. It now refuses to open outside the scanning window while 'scan only in market hours' is on; the Start button in the Live panel still forces it, because that is an explicit instruction. |
| 2026-08-30 | Clarity - the cadence settings | 'Refresh indices every 5 minutes' sat under Timeframes, which read like a timeframe. It is a cadence, so it now lives in Data & Refresh beside the other two, and the help explains why the numbers differ: a full sweep is 440 broker calls and cannot fit in a minute, and scanning faster than the candle closes changes nothing because MACD only moves when a bar completes. |
| 2026-08-30 | Fix - sector counts did not add up | Both-sides-sell rows were counted in no bucket at all. The sector tally mapped the direction 'IGNORE', which is only the older alias -- the engine emits BOTH_SELL -- so FMCG reported 14 names but classified 11. Now mapped, and every sector's parts sum to its total. Counting only; no rule is involved. |
| 2026-08-30 | Ours - the sector page | The sector dropdown answers 'which sector do I want?' but not 'what is the market doing?'. A full page now shows the whole board at once: the market-wide split, which sectors are most one-sided, and per sector a stacked bar of bullish / bearish / both-sides-sell / IV spike with the actual symbols, colour coded and marked where one just crossed. Clicking a sector filters the board; clicking a symbol opens it. Display only -- no rule is involved. |
| 2026-08-31 | Fix - Clear destroyed the history | The Clear button on the alerts panel ran DELETE FROM alert_feed, and the History tab reads that same table -- so tidying the panel permanently destroyed every signal ever raised, against sir's explicit 'old signal remains in history'. The function's own docstring said nothing is ever pruned while a button one click away pruned all of it. Clear now moves a dismiss marker: the panel empties, history and the Excel export keep everything. Verified: 50 alerts, panel 0 after clear, history still 50. |
| 2026-08-31 | Ours - housekeeping | The daily instrument master is about 3.5 MB and only the newest is ever read, and nothing pruned it -- roughly 900 MB a year on every machine the scanner runs on, including everyone it is shared with. Startup now keeps the last five masters and forty exports. Both are regenerable. |
| 2026-08-31 | Fix - the pill lied about the token | The 'KITE connected' pill could show green while the access token was already dead. The code only recognised an expired token when Kite's error contained the text 'TokenException', but the /user/profile check returns a bare 'Forbidden' with no such text -- so an expired session showed as connected while every fetch failed. Any 403/401 from a broker call now marks the session dead. |
| 2026-08-31 | Fix - minute price refresh was starved | Prices are meant to refresh every 60 seconds, but the refresh lived inside the sweep loop and was skipped whenever a scan was running -- and on a live market a sweep is running almost continuously, so it almost never fired (quotes_at stayed null). Moved to its own thread. Confirmed live: 430 contracts refreshed every ~60s alongside the sweeps. MACD is still never recomputed on that pass. |
| 2026-08-31 | Hardening - autopilot | The idle loop could sleep up to 15 minutes; near the open it now polls every 20 seconds so it can never sleep through 09:15. Added a heartbeat so a stalled loop is visible in /api/autopilot rather than silent. |
| 2026-08-31 | Fix - wrong local clock was silent | The scanner's IST is the local clock's instant plus a fixed +5:30 -- so a machine set to the wrong absolute time showed the wrong IST, and worse, mis-read market hours, cross freshness and sweep timing, all silently. The broker's own Date header is now compared to the local clock; if they differ by more than about 45 seconds a red banner says the computer clock is off by X and to fix it. Verified against live Kite time (drift 0.4s on a correct clock). The old 'machine is Nh from IST' toast, which fired on any non-Indian timezone even when correct, is gone -- timezone is fine; a wrong instant is the real fault. No rule involved. |
| 2026-08-31 | Class - stock selection (transcript) | LIVE (intrabar) MACD, per sir: 'make that scanning to be 1 minute ... it should check every minute for MACD crossover ... so your trades will be on time, you will not get late trades', and on how to align it to the higher timeframes: 'on the basis of history your big picture is made; now on real time basis every one minute the data is coming into the system, so based on that we can do the calculation for 15, 30 and 60 -- we don't have to wait for the candle'. Implemented exactly: the confirmed closes are the big picture, the tick feed's forming bar supplies the running close, and 15m/30m/60m MACD is recomputed every 60s. No broker call is added. NO RULE CHANGED. Same MACD(12,26,9) line, same timeframes, same zero line, same CE/PE independence, same locked strikes; the only difference is WHEN we look. Because an intrabar cross can un-cross -- sir acknowledged the repaint and said it is not a problem -- crossings now carry a tier: LIVE while the candle is forming, CONFIRMED once it closes on the cross, FADED if it closes back. Rule 10 continues to mean the CONFIRMED tier and nothing else, so the earlier look adds speed without redefining a signal. Faded rows are kept in history, never deleted, per sir's standing instruction. Measured effect: a 60m cross at 10:20 was reported at 11:15 (its candle close) and is now reported at ~10:21. |
| 2026-09-05 | Sir - classes of 3 and 5 Sep, approved | V2: the STRADDLE, added as rules 23-38. The locked ATM CE and PE are summed bar by bar into one line with its own MACD, which answers whether there is SPEED in a name -- the case sir put as 'call is doing the needful, put is doing the needful, but what if these guys are not ready to do that, money won't be made'. It never gives direction (rule 28); rules 11-14 still decide the side. RULES 1-22 ARE UNTOUCHED: the audit keeps a separate fingerprint over those 22 alone, still 207010299865da6a, byte-identical to V1. Costs no broker call, since both legs are already fetched for rules 8 and 9. Sir approved all 16 rule texts; six questions (Q2, Q6, Q7, Q8, Q9, Q10) are answered Monday 7 Sep and every one of them is already a setting, so each answer is a one-line change. |
| 2026-09-07 | Live market testing - three real faults | Found by running against a live session rather than a simulator, which is the only way any of these surface. (1) EVERY LIVE TELEGRAM ALERT WAS BEING DROPPED. A live crossing is raised by the watcher, which does not know what the board scored the row, so it arrives with score None. The push filter read `float(score or 0) < min_score`, turning None into 0, so any minimum score discarded the lot -- measured against 51 live crossings on 7 Sep, zero would have been sent. Now the alert is ENRICHED BEFORE it is filtered, enrichment fills the score from the board, and an unknown score is no longer treated as a zero. (2) THE 5-MINUTE INDICES PASS CORRUPTED THE SAVED BOARD. It merges its handful of index rows into the full board in memory, but scan() had already persisted its own result, and the merged board was never written back -- so the saved copy was seven rows. A restart then restored seven rows and re-subscribed the tick feed to fourteen contracts instead of four hundred, with the screen looking almost normal. Hit live. The merged board is now re-persisted. (3) THE LIVE TIER CAN BE DARK WITH NOTHING SAYING SO. Contracts register only when a scan COMPLETES, so no crossing is detected until then. On 7 Sep the broker token had expired overnight, every sweep from 09:15 failed, and the first good scan landed at 11:34 -- two hours of the session with no intrabar detection and a board that read perfectly normally. The board now carries meta.live_blind and shows a banner whenever the market is open and the feed is watching nothing, quoting the scan error when there is one. It clears itself the moment contracts register. No rule is involved in any of the three. |
| 2026-09-06 | Ours - keep cycles replayable after expiry | EXPIRY ARCHIVE. Brokers publish an instrument master for LIVE contracts only, so the moment a monthly expiry passes its CE and PE stop being listed, their tokens cannot be resolved, and that cycle can never be back-tested again. This is why the straddle backtest could only use one cycle. On EXPIRY DAY, at 15:20 IST -- before the close, so the session's own bars are in -- every locked leg's candles on 5m/15m/30m/60m are written to data/archive/<expiry>/, together with the locks and the contract master. Roughly 1,300 rate-limited calls, about nine minutes, ~6 MB gzipped per cycle; twelve cycles kept by default, under 80 MB for a year. Once a month by design: sir's point about load stands, and this is the one day it is worth paying. The manifest is written LAST and is what marks a cycle archived, so a run killed half-way re-runs rather than leaving a partial archive that looks complete. tools/straddle_backtest.py now replays an archived cycle with NO broker at all -- verified by sabotaging the provider so every call raises, and still replaying 1,216 observations off disk. Settings: archive_on_expiry, archive_at, archive_keep. Manual run: POST /api/archive/run. No rule is involved; this reads candles and writes files. |
| 2026-09-06 | Sir - answers to Q2, Q6, Q9, Q10 and the cadence | Q2 UP / DOWN, which is what shipped -- no change. Q6 'whole history': NOTHING is aged out. straddle_stale_days goes to 0 and rule 35's demotion is off by default, which also puts it back in line with sir's standing 'an old signal remains in history'. The day-count setting is kept for anyone who wants the demotion back. Q9 'you're trying to make things your way, there's nothing wrong with that' -- nothing overrides rules 1-22. Q10 the ATM STRADDLE TOTAL sets the gaps: CE premium plus PE premium at the locked strike, added to and subtracted from the SPOT -- not from the strike, which is what the first implementation did. The spot used is the expiry reference print (spot_at_lock), so the range stays fixed for the cycle the way the strike does under rules 4-6. CADENCE, sir: 'we update every 5 or 15 minutes; one minute would create too much noise at times for straddle MACD.' The straddle now has its OWN interval (straddle_live_sec, default 300s, selectable 1/3/5/15 min). The CE and PE legs stay on their 60-second pass, because sir asked for that separately on 31 Aug -- 'so your trades will be on time, you will not get late trades' -- and a single global setting would have silently reversed it. Set both the same for one cadence. |
| 2026-09-06 | Backtest - rule 27 stands, rule 37 does not | 60,771 observations, 208 symbols, one expiry cycle, walked forward one closed 15m bar at a time with the 30m/60m read as-of (no lookahead). RULE 27 IS BROADLY SUPPORTED as a speed gauge: with the straddle above zero on 15/30/60 the better leg peaks 31.4% on average over 4h and 55% of cases see a >=20% move, against 23.8% and 45% when it is below zero on all three. BUT its wording is too strong. Below zero is NOT range bound: 45% of those cases still produced a >=20% move, and that state is 40,797 of the 60,771 observations. Sir said 'if this is not going up that means you are range bound, I can't be a buyer of either a call or a put' -- the data says there is still plenty to catch. Worth putting back to him. RULE 37 IS NOT SUPPORTED and is OURS, not sir's. Measured on the leg the scanner actually names (rules 11-12, no hindsight), the 60m straddle sign helps BULLISH rows (-0.52% vs -3.75% over a day) and hurts BEARISH ones (-1.51% vs +1.63%). The effect flips sign with direction, so a blanket +15/+8/-20 cannot be justified from it. Recommended default while Q8 is open with sir: straddle_score_mode = display, which shows the straddle and changes no ranking. LIMITS: one cycle, ~12 trading days, one regime; consecutive 15m bars overlap heavily so the effective sample is far below 60,771; and a fixed 4h/1d hold is not sir's method, which enters on a zigzag reversal and exits on the 15m. Reproduce: tools/straddle_backtest.py then tools/straddle_report.py (candles cached, no API cost). |
| 2026-09-05 | Found in V2 testing - explains the Windows case | MOCK-DERIVED LOCKS POISON A REAL SCAN, and the symptom is 'contract not found' on most of the universe. Testing V2 against the simulator wrote 267 locks from simulated spot prices -- FEDERALBNK at strike 1850 when it trades near 200, NIFTYNXT50 at 66000. Rules 4-6 make a lock permanent for the cycle, so when Kite was connected those strikes were kept and 188 of 220 symbols failed: the CE/PE contracts at simulated strikes do not exist in the real instrument master. Matched went 32/220 before the rebuild and 219/220 after. This is almost certainly the same fault as the Windows 35-of-220 case, where the machine had been run against a different session while locks were being created. THE FIX is not a code change: press 'Re-derive cycle' under the Locked strikes panel once, with the real broker connected, then Scan now. Anyone switching a machine from the simulator to a live broker must do this, and the diagnose endpoint now says so. |
| 2026-09-14 | User - board history and scan cadence | TWO ADDITIONS, neither of them a rule. EVERY BOARD IS NOW KEPT. The expiry archive freezes candles and alert_feed keeps crossings, but neither could answer 'what did the whole board look like at 11:15 on 12 March' -- what was scored, what was ranked above what, what it chose NOT to fire on. last_scan held exactly one board and every sweep overwrote it. Each sweep now writes a gzipped copy to data/snapshots/<day>/<hhmmss>.json.gz. Measured: 88 ms and 234 KB per board, written on a BACKGROUND thread that returns in 0.49 ms, so a sweep never waits for it, and skipped entirely when the board has not changed since the last one. The per-timeframe sparkline block is dropped -- half the bytes and rebuildable from the candle archive -- while the grid, scores, ranks, setup and straddle blocks are all kept. SWEEP CADENCE IS NOW A CONTROL, beside Scan now. It was fixed at 15 minutes, aligned to the candle boundary; any value from 1 to 60 can now be set. 15 remains the default because the board reads CONFIRMED 15m/30m/60m candles, so sweeping inside a 15-minute bar re-reads numbers that have not moved. Shorter is cheaper than it looks -- the candle cache holds to the next 5-minute boundary, so extra passes inside one make no broker call -- but the ANALYSIS still runs, and if a pass is still going when the next is due the loop skips it rather than queueing. The box turns amber when the interval is shorter than the last sweep actually took, so a cadence that cannot be met says so instead of being silently missed. Neither of these touches a rule, a signal or a score. |
| 2026-09-14 | Sir - 14 Sep, storage and the 12% | ARCHIVING IS NOW PER CYCLE, not per monthly expiry. The scheduler asked 'is the monthly expiring today?' and archive_cycle() then kept only locks matching that date. Indices that list weeklies sit on their own cycles -- NIFTY 2026-09-15, SENSEX 2026-09-17, BANKEX 2026-09-24 against the stocks' 2026-09-29 -- so those never matched and were being delisted unarchived: roughly fifty NIFTY weeklies a year, the one instrument the rule 38 ladder is built on. due_cycles() now reads the lock table and freezes every cycle expiring today, whatever kind it is, with no special case for weeklies. NIFTY's ladder rungs are archived alongside its lock (extra_strikes), because the locks alone would let a replayed cycle rebuild the board's NIFTY row but not the ladder page. Seven scheduling cases asserted. RULE 36 IS NOW DTE-AWARE, which answers Q7. Sir: the 12% is a weight ratio, not a threshold, and 'that problem we will get in the last one and a half week of the expiry. Prior to that you will never be troubled.' Researched before changing: across 22,175 cached observations the share of rows with a leg under 12% runs 0.6-1.3% at five to seven weeks out, 4.7% at four weeks and 13.7% at three -- ten-fold and accelerating, so his reading holds. The flag waits for an 8-trading-day window; the leg weight is still shown at every distance. BUNCH IS CLOSED, on the user's instruction: he reads it from the indicator on his own chart, and it does not go in the scanner. This matches sir's own scoping -- 'software only MACD, that's it done.' |
| 2026-09-14 | Sir - class of 14 Sep (straddle + hedge) | TWO CORRECTIONS, both places the scanner was doing something sir has now said is wrong. RULE 31 REVERSED, and this undoes Q3. Asked which to exit on, sir said: 'Individual call/put... it's a total, right? So it might take its own time to give you an exit. Individually, you will get exit before.' Q3 had been recorded the other way -- the straddle alone decides, the leg need not turn. The reason is arithmetic: a straddle is CE + PE, so when the held leg bleeds the other firms and the total moves less than either. The straddle's cross is therefore late EVERY time, not sometimes. Every exit alert since the feature was built has been late by construction. The exit now reads the 15-minute MACD of the leg in the journal; the straddle's own cooling is still shown as a separate chip and no longer claims to be rule 31. Two bugs were introduced and caught by test while making this change: the Telegram filter still ANDed the exit test with 'leg == ST', which could only be False once the exit became a CE/PE crossing and would have silenced every exit alert; and telegram_fresh_60m (True in the stored settings) would have dropped the 15-minute leg exit. Both exempted, 11 cases asserted. RULE 38 REBASED. Sir built the NIFTY range live in Excel for the 15 Sep cycle -- close 23,635, total 255 -- and wrote 23,100 / 23,400 / 23,600 / 23,900 / 24,100. The scanner gave 23,100 / 23,400 / 23,650 / 23,900 / 24,200. Two rungs wrong, from two causes: the base was the locked strike snapped to a 50-step rather than the raw close, and the middle rung was left unrounded. Fifteen points of base difference moved the top rung a full hundred because 24,160 and 24,145 fall either side of a boundary. Both worked examples we can reproduce now do reproduce exactly. THIS ALSO SETTLES the strike-versus-spot question deferred on 8 Sep: sir measures from the spot. STILL OPEN: his 7 Sep example shows the ATM as 24,050, not a round hundred, while 14 Sep rounds 23,635 to 23,600. No single setting reproduces both; straddle_ladder_round_atm switches it, default on, and the question goes back to him. |
| 2026-09-08 | User - the ladder became a full page | RULE 38's ladder moved out of the dock panel and into a FULL-WIDTH PAGE, reached from a NIFTY 50 button in the top bar. Two reasons, both found by using it. The dock's tabs live inside the dock, so with the panel closed the ladder was unreachable -- built, served, and impossible to open. And the ladder wants eleven columns; in the ~420px panel the 30m and 60m cells fell off the edge, hiding the timeframe rule 15 calls primary. Full width fits every timeframe, both legs' weights and the contract names at once. EACH STRIKE OPENS ITS CHART, through the same menu the board uses -- CE, PE or the underlying, on Kite or TradingView, with the user's own layout id. Reused rather than rewritten so the two screens cannot drift apart on ticker format: verified NIFTY2691523650CE on Kite and NSE:NIFTY260915C23650 on TradingView. A TIMEFRAME WITH TOO FEW CANDLES now says so instead of showing a dash. The far rungs' in-the-money leg barely trades: on 8 Sep the 23100 CE had 20 sixty-minute bars against the 45 a MACD needs, and asking for 60 or 90 days returned the same 20 -- the contract did not trade. That thinness is information about the strike, not a fault of ours, so the cell reads 'thin CE' and names the shortfall. |
| 2026-09-08 | Correction - found on the first live build | RULE 38's frozen gap was reading the WRONG BAR, and live NIFTY data caught it within minutes of the first real build. The gap is taken from the straddle bar at the cycle reference. The first version took the first bar at-or-after that moment and fell back to the EARLIEST bar held when there was none. For a weekly NIFTY there never is one: the reference is the previous weekly close at 15:25 and the newest 60-minute bar closes at 15:15, so the fallback fired every time and reached eight days back to 31 August. Measured: a gap of 599.15 against a true 255.0, a 57% error, which put the rungs at 22500 / 23100 / 23650 / 24200 / 24800 instead of 23100 / 23400 / 23650 / 23900 / 24200 -- every rung wrong by hundreds of points, and four wrong contracts being watched. FIXED: the NEAREST bar to the reference in either direction. After the reference, take the first such bar; before it, take the last bar held. A pick more than 24h from the reference is labelled with how far off it is, so a stale gap says so rather than looking authoritative. Three regression checks added. Note this was not caught by the simulator, which generates bars right up to the current minute and so never produced the empty at-or-after case. |
| 2026-09-08 | User - provenance confirmations | THREE decisions. None changes behaviour; all three make the rulebook honest about what is sir's and what is ours. MACD 12/26/9 STAYS, confirmed by the user. Rule 26 now records that these are the standard defaults every chart package ships with and that sir never stated them, so the rule text is not read as his instruction. All three stay configurable. What IS his, explicitly, is the MACD line only and the zero-line test. PREFER LIQUID STRIKES stays, confirmed by the user. Rule 3 now records that his instruction is qualitative -- ample liquidity, available history, no numbers -- and that the thresholds are ours: a 120-candle floor, a two-strike search span, and an OI floor shipping at 0 so it gates nothing. TELEGRAM_MIN_SCORE STAYS AT 70. I recommended 60 twice, on the grounds that sir's three working trades sat at 65-67 and would not reach the phone. The user has decided: keep 70. Recorded so it is not raised a third time. |
| 2026-09-08 | User - NIFTY 50 gets its own tab | RULE 38 IS NOW BUILT, as a separate NIFTY 50 tab. Five rungs: the ATM strike plus and minus the ATM straddle total, once and twice, each rounded to a round figure with ties broken away from the ATM. The user's worked example (spot 24,330, ATM 24,300, total 300 -> 23,700 / 24,000 / 24,300 / 24,600 / 24,900) and sir's 7 Sep example (ATM 24,050, total 250 -> 23,500 / 23,800 / 24,050 / 24,300 / 24,600) both reproduce exactly and are asserted in tools/audit.py. EVERY RUNG CARRIES ITS OWN STRADDLE, built and analysed on 5m/15m/30m/60m exactly as the board's straddles are, with its own expansion state and leg weights -- 'we monitor straddles for them as well'. NIFTY ONLY, enforced in one place (core/nifty.py SYMBOL). Bank Nifty is excluded on sir's own instruction and so is every other index; stocks keep exactly one straddle each. THE GAP IS FROZEN at the cycle reference and stored, so the five contracts do not move during the cycle. A live gap would shrink with theta -- median 33% over a cycle across 210 locked names -- walking the rungs inward until the tab watched different strikes than it started with, which rules 4-6 exist to prevent. nifty_ladder_total = live switches to the other behaviour; the live total is shown beside the frozen one either way. COST: about 40 broker calls on a cold build, cached to the next candle boundary, and spent only when the tab is opened. The ladder's ten legs join the live feed like any other contract. Nothing here places, changes or cancels an order. |
| 2026-09-08 | User - NIFTY needs a faster straddle | The straddle live-recalculation clock is now PER SYMBOL, not one global timestamp. Indices run on straddle_live_sec_index (default 60s, NIFTY as asked) while stocks stay on straddle_live_sec (default 300s, which is sir's 6 Sep instruction that one minute is too noisy for the straddle MACD). Both are selectable in Settings. No rule changes: rule 26 still defines the straddle on completed 15m/30m/60m candles, and this only governs how often the FORMING candle is re-read for the LIVE tier. It costs no broker call and no rate limit -- the ticks already stream and the straddle is arithmetic on bars in memory -- and it applies to seven index symbols rather than 210 stocks. Previously a single _last_straddle_pass timestamp meant one cadence could serve either the stocks or the indices, never both. |
| 2026-09-08 | User - the strangle was never wanted | RULE 34 REWRITTEN, and it removes code. R1 and S1 are gone from every row, the xlsx export and the settings, and range_levels() is deleted. They were the STRANGLE's two strikes. Sir's only instruction on the strangle was 'feeding strangle and straddle will do the same work, so just feed straddle... right now don't create a complex methodology' -- that is an instruction NOT to build it. Showing the two numbers anyway, on all 208 straddle rows rather than only where the NIFTY ladder was discussed, was an addition of mine recorded nowhere: it went into the RULE TEXT instead of the OURS list, so it read as sir's instruction rather than as mine. The user settled it: 'Straddle I need for all stocks, not strangle. And nifty also no strangle.' WHAT STAYS: the straddle itself on every stock and index, one per locked ATM pair, unchanged -- that is the product. And rule 38's NIFTY ladder, which is five STRADDLES, not a strangle; it remains off by default. SIDE EFFECT: the strike-versus-spot question is now closed for rule 34, because there are no levels left to base. It survives only as the base for rule 38's ladder, which is off. |
| 2026-09-08 | Sir - class of 7 Sep, applied on approval | NINE changes from the 7 Sep class. RANKING, the largest: two new tiers for the RE-ENTRY pattern sir taught with his ICICI example -- the hourly stays above zero throughout while 15m and 30m fall below and cross back up. 'Fresh trade does not always require a brand-new 60m zero cross.' The board had no freshness test on the lower timeframes at all, so a row aligned for three days and a row that re-crossed twenty minutes ago both read FULL ALIGNMENT and ranked identically; at its EARLIEST and most useful stage (15m back up, 30m not yet) it ranked below every dormant hourly. Tier 2 is a completed re-entry, tier 4 a forming one; full alignment moves 2->3 and the two 'existing 60m' tiers to 5 and 6. The default sort is (rank, score), so this decides board position far more than any score nudge would. RULE 30: the bare minimum is now the 15-minute straddle above zero, not the 60-minute. The hourly is still what sir prefers to trade -- it stopped being the gate. Five EXPANSION STATES (ACTIVE / STRONG / FULL / COOLING / DECAY) show how far up the 15->30->60 ladder a name has come; they are shown BESIDE the A/B/C/D rank, not instead of it, because the letter and the state answer different questions. RULE 31: exit alerts are gated on an open entry in the trade journal and on the CONFIRMED cross, never the live one. The weakening state still shows on every row. A held exit is exempt from the Telegram score floor and the timeframe preference -- with telegram_straddle_tf on '60m' the 15-minute exit was being discarded before it could be sent. RULE 38: each ladder rung is rounded to a round figure with ties broken away from the ATM. The old even spacing gave 23,550 / 24,550 where sir's worked example gives 23,500 / 24,600. Now reproduces all five of his numbers. RULE 37: default is now display -- the straddle does not touch the score unless you switch it on. Backtest: the adjustment helps bullish rows and hurts bearish ones, and an effect that flips sign with direction cannot justify a blanket +15/+8/-20. Filter mode now tests rule 30's 15-minute minimum instead of the 60-minute state. RULE 27: wording only -- expansion and cooling, not a permission and a prohibition. 45% of the below-zero observations still produced a >=20% move. RULE 32: 'zigzag is compulsory' withdrawn. It is how sir reads a reversal on his own screen, not a condition. RULE 33: the underlying's chart, hourly and daily compulsory, weekly occasional, and 2-hour / 3-hour must NOT be added -- 'software is 60 minutes.' RULE 36: the negligible flag is scoped to the locked ATM straddle; ladder rungs carry the leg weight as a percentage instead, and that weight now shows on every row. RULE 34: R1/S1 on stock rows is switchable. NOT CHANGED, deliberately: whether R1/S1 and the ladder are based on the reference SPOT or the locked STRIKE. Settled as spot on 6 Sep; the 7 Sep notes say strike. Both are frozen at lock time so they differ by at most half a strike step, constant for the cycle. Left alone pending that decision. |
| 2026-09-05 | Correction - found by testing | Rule 24's REASON was wrong and is corrected. It claimed that adding the two legs' MACD values gives a different line that 'crosses zero on different bars'. MACD is a LINEAR operator, so MACD(CE+PE) == MACD(CE)+MACD(PE) to floating point on identical bars -- measured max gap 7.1e-14, and still within 0.0003 with a leg missing twenty prints. The INSTRUCTION is unchanged (align first, one MACD on the total) because the real reasons are procedural: the legs do not always share a bar set, a leg under 35 bars yields no MACD at all, and the straddle needs the full reading two summed scalars cannot give. The audit now asserts the linearity so the note cannot rot. Sir was told of the correction. |
| 2026-08-31 | Sir's request - Telegram | Telegram pushes the LIVE crossing as it happens ('as soon as the candle crosses we need the notification -- like your MACD is crossing in real time'), badged LIVE, followed by a short CONFIRMED or FADED message when that candle closes. Both tiers are separately switchable so the volume can be turned down without losing any signal from the board. No rule involved: this is delivery, not detection. |

## Not from sir

Added on my own judgement. **All of it defaults off** — switching any of
it on takes the scanner away from the ruleset above.

| Area | What |
| --- | --- |
| Trend filters | EMA stack, underlying trend confirm, Supertrend, ADX, VWAP |
| Momentum & volatility | RSI, MACD divergence, squeeze, ATR expansion, rate of change |
| Liquidity & premium | premium range, min volume, min OI, max spread, turnover |
| Open interest & IV | OI build-up, PCR, IV band, IV-crush window, greeks |
| Session & timing | signal window hours, skip open/close, weekday filter |
| Extra patterns | bull/bear flag, triangle and wedge |
| Extra timeframes | 5-minute for stocks, daily |
| Alerts | sound, browser notification, CSV log |
| Telegram push | new zero-line crossings to a Telegram bot. Off by default; 60-minute crossings only when on, so it stays a handful of messages a day. Bot token lives in config.local.yaml |

## Changing a rule

1. Edit the entry in `backend/rules.py` (and add a line to `AMENDMENTS`).
2. Change the matching default in `backend/settings.py` if the default moves.
3. Run `./rules.sh`.

The scanner also regenerates this file on startup, so it stays current
even if step 3 is forgotten.

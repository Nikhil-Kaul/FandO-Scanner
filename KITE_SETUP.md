# Connecting Zerodha Kite

## 1. Create the app

Go to **developers.kite.trade** → sign in with your Zerodha account →
**Create new app**.

| Field | What to enter |
| --- | --- |
| **Type** | `Connect` |
| **App name** | `FnO ATM Scanner` |
| **Zerodha Client ID** | your own client ID, e.g. `AB1234` |
| **Redirect URL** | `http://127.0.0.1:8778/kite/callback` |
| **Postback URL** | leave blank |
| **Description** | `Personal scanner that reads MACD on fixed ATM CE and PE option premiums across NSE F&O underlyings. Read-only market data. No order placement.` |

Two things that will bite you:

- **The redirect URL must match character for character.** Not `localhost`,
  not a trailing slash, not port 8777. If you ever run the scanner on a
  different port, change it in both places.
- **Avoid "Zerodha" or "Kite" in the app name.** Zerodha rejects app names
  that imply you are them.

After it is created you get an **API key** and an **API secret**.

## 2. Put the keys in the project

Create `config.local.yaml` (git-ignored, never committed):

```yaml
kite:
  api_key: "your_api_key_here"
  api_secret: "your_api_secret_here"
  historical_enabled: true
```

Leave `access_token` out entirely — the scanner mints it for you.

## 3. Log in

Start the scanner, switch **Data provider** to *Zerodha Kite* in the sidebar,
then click **Connect Kite** in the top bar. That sends you to Zerodha, you log
in, and it drops you back with a working session.

**The access token expires around 6 AM every morning.** This is Zerodha's
rule, not a bug. Each trading day, click **Re-login** once. The button says
"Connect Kite" when there is no session and "Re-login" when there is.

## 4. Check historical data before you rely on it

This matters more than anything else on this page.

The scanner computes MACD on 15m / 30m / 60m option candles. That needs the
**Historical Data** API, which on Kite Connect is a **separate subscription
from the base API**. Without it, live quotes work but every symbol fails with
no candles, and the scanner is useless for sir's method.

To check: log in, run a scan, and look at the provider pill in the top bar.
If historical access is missing you will see the error there rather than
silent empty results. You can also set:

```yaml
kite:
  historical_enabled: false
```

which makes the scanner say so plainly instead of retrying.

If your plan does not include historical data, **Dhan includes intraday
historical candles with its data plan** and the scanner already supports it —
switch the provider and fill in the `dhan:` block instead.

## 5. Rate limits

Kite allows roughly 3 historical requests/second and 1 quote request/second.
The scanner throttles itself, but for 220 symbols a cold scan makes a lot of
calls. If you get throttled:

- lower **Parallel requests** (Data & Refresh) to 2
- raise **Candle cache TTL**
- or cut the universe with **Max symbols per scan** / a watchlist

## Troubleshooting

| Symptom | Cause |
| --- | --- |
| `Invalid redirect URL` on login | The URL in the console does not match `http://127.0.0.1:8778/kite/callback` exactly |
| `Token exchange failed` | `api_secret` is wrong, or the request token was already used — request tokens are single-use, just log in again |
| Connected, but every symbol is skipped | No Historical Data subscription — see step 4 |
| Works, then fails next morning | Normal. Click **Re-login** |
| `api_key missing` | `config.local.yaml` not created, or the scanner was started before you created it |

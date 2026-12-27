# Petrichor

A private weather app for iPhone (iOS 17 and later), made for Germany.

- **Today:** the current weather, the coming hours and cards to arrange as you like; swipe between saved places
- **Radar:** DWD rain radar, the last half hour and the next two
- **Widgets** for the Home and Lock Screen, and rain and warning notifications
- **Ten days:** daily highs, lows and chance of rain or snow
- **Warnings:** official DWD warnings for your municipality

Forecasts, air quality and place search come from [Open-Meteo](https://open-meteo.com/) (non-commercial use). Warnings come from Deutscher Wetterdienst through [Bright Sky](https://brightsky.dev/). Both receive your position rounded to about 1 km.

## Push server

`server/` holds an optional Cloudflare Worker that sends the notifications on time. `node --test server/*.test.mjs` tests it.

## Building

GitHub Actions tests every push and uploads `main` to TestFlight. See [docs/testflight.md](docs/testflight.md).

The background pictures are drawn by `node scripts/backgrounds/render.js`, which needs Playwright.

On a Mac: `brew install xcodegen && xcodegen generate && open Weathervane.xcodeproj` (the project keeps its first name; the app shows as Petrichor)

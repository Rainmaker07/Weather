# Petrichor

A private weather app for iPhone (iOS 17 and later), made for Germany.

- **Today:** the current weather in front of a background that shows it, and cards to arrange as you like
- **Ten days:** daily highs, lows and chance of rain or snow
- **Warnings:** official DWD warnings for your municipality

Forecasts, air quality and place search come from [Open-Meteo](https://open-meteo.com/) (non-commercial use). Warnings come from Deutscher Wetterdienst through [Bright Sky](https://brightsky.dev/). Both receive your position rounded to about 1 km.

## Building

GitHub Actions tests every push and uploads `main` to TestFlight. See [docs/testflight.md](docs/testflight.md).

The background pictures are drawn by `node scripts/backgrounds/render.js`, which needs Playwright.

On a Mac: `brew install xcodegen && xcodegen generate && open Weathervane.xcodeproj` (the project keeps its first name; the app shows as Petrichor)

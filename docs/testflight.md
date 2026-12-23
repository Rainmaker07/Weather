# Getting builds onto TestFlight

Do this once. You can do all of it in a browser.

1. **Register the app ID.** On [developer.apple.com](https://developer.apple.com/account/resources/identifiers/list), go to Identifiers, then +, App IDs, App. Choose *Explicit* and enter `com.rainmaker07.weathervane`. Tick **WeatherKit** on both the *Capabilities* and the *App Services* tab.
2. **Create the app.** On [App Store Connect](https://appstoreconnect.apple.com/apps), choose +, New App, iOS, and pick that bundle ID. The name must be unique on the App Store, but you can change it later.
3. **Create an API key.** In App Store Connect, go to Users and Access, Integrations, App Store Connect API, Team Keys. Give the key the **Admin** role, because lesser roles can't sign with Apple's cloud certificate. Download the `.p8` file. Apple lets you download it only once.
4. **Add four secrets on GitHub.** In this repository, go to Settings, Secrets and variables, Actions, New repository secret.

   | Name | Value |
   |---|---|
   | `ASC_KEY_ID` | The key's ID |
   | `ASC_ISSUER_ID` | The issuer ID shown above the list of keys |
   | `ASC_KEY_P8` | The whole text of the `.p8` file, including the BEGIN and END lines |
   | `APPLE_TEAM_ID` | Your 10-character team ID, from the Membership page |

   Never commit the key or paste it into a chat. This repository is public.
5. **Add the testers.** Your partner needs a user account under Users and Access. Then, in the app's TestFlight tab, create an internal group with automatic distribution and add you both.

Every push to `main` that passes the tests is then uploaded. You can also start a build by hand from the Actions tab.

Builds expire after 90 days, so a new one is made on the 1st of each month. GitHub pauses scheduled builds in public repositories after 60 days without activity. If that happens, turn the workflow back on in the Actions tab.

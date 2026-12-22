# App Sales Overview

All your apps at a glance, on your iPhone: downloads, proceeds, how often your apps are seen in the App Store,
what's waiting for review, and new reviews. Read straight from App Store Connect with your own API key.

Apple is retiring Sales and Trends in App Store Connect, and its new Analytics shows one app at a time.
App Sales Overview puts every app of your account on one screen again.

## What it shows

- **Overview:** downloads and proceeds of yesterday, the last 7 or 30 days, over all apps and per app, with the
  countries they come from. Proceeds are converted to one currency with the European Central Bank's daily rates,
  with what customers paid before Apple's share below them. In-app purchases and subscriptions one by one.
- **Store:** the discovery funnel from Apple's analytics (impressions, product page views, downloads, conversion,
  and where people found the app), every version waiting at Apple grouped by its state, and the newest reviews of all apps.
- **Explore:** a chart you put together yourself: downloads, proceeds, updates, re-downloads, refunds, impressions
  or page views over 7 to 180 days, split by app, country, device or store source, exported as CSV. With the average
  day per weekday, and per country what a download brings in.
- **Releases** in the exports: on the day a version first shows up in Apple's reports, its number is in the Release column.
- **App pages:** per app its numbers over 7 to 90 days, downloads or proceeds per day, its rating in the store,
  its places in the top charts with their trend, its versions on a timeline, countries, in-app purchases and reviews.
- **Top charts:** where each app stands in Apple's top 100 (free, paid and grossing, in its category and overall), in
  this iPhone's country and the four countries it's downloaded most in, with the history kept on the device.
- **Answering reviews:** write, change or remove the public answer to a review, right below it.
- **Subscriptions:** paying subscribers over time, new ones, conversions from trials, cancellations and why,
  churn, and what they bring in a month, from Apple's daily subscription reports.
- **Monthly statement:** a month's proceeds per app, country and currency, and Apple's financial report, as PDF and CSV.
- **Notifications** for review status, new reviews, yesterday's numbers and download milestones.
- **Widgets** for the Home Screen and the Lock Screen, small, medium and large, with the last 7 or 30 days as a chart.
  They fetch on their own, so yesterday's numbers are there in the morning without opening the app.
- **Colours:** grayscale, colourful or a pastel tone, for the charts in the app and the widgets.

## Your key stays with you

There is no server. The app talks to Apple directly:

- Your API key is stored in the iPhone's Keychain, on this device only (not in iCloud Keychain, not in backups).
  It is sent nowhere but to `api.appstoreconnect.apple.com`.
- Reports are kept on the device, in the app's own container.
- The only other requests are public files without anything about you: the ECB's exchange rates, the
  App Store listings and icons of your apps (`itunes.apple.com/lookup`) and Apple's public top charts
  (`itunes.apple.com/…/rss`).
- No analytics, no tracking, no account.

This repository is the whole app's source, so you can check every line of that.

## Setting it up

1. In App Store Connect, open **Users and Access › Integrations › Team Keys** and generate a key.
   The **Admin** role is needed for the store analytics (the app asks Apple to produce them once);
   **Finance** is enough for downloads and proceeds.
2. Download the key (`AuthKey_<KeyID>.p8`, possible only once) and put it in the Files app.
3. Note the **Issuer ID** (above the list of keys) and your **vendor number** (Payments and Financial Reports, top left).
4. Open the app, enter both, choose the `.p8` file, and tap **Connect**.

Apple publishes each day's sales report the next morning (Pacific time) and the store analytics a day or two later.
The first analytics arrive one to two days after the first launch.

## Building it yourself

Requirements: Xcode 27, iOS 26, an Apple developer account.

```sh
open AppSales.xcodeproj
```

Set your own team and bundle identifiers in the project (the app, the widget and the App Group
`group.<your bundle ID>`), then build the `AppSales` scheme.

The App Store Connect client lives in `Sources/ASCKit` and is also a Swift package. For trying the API from the
command line, see [asc-peek](https://github.com/k4lb1/asc-peek), which builds on it.

## Layout

| Folder | What's in it |
|---|---|
| `Sources/ASCKit` | App Store Connect API: token, apps and versions, sales reports, analytics reports, reviews |
| `Sources/ASCKit/Figures` | What the apps make of the reports: Keychain, report cache, figures, exchange rates, Explore, statement |
| `Shared` | The look the app and the widget share |
| `App` | The iPhone app |
| `Widget` | Home Screen and Lock Screen widgets |
| `Sources/PlayKit` | Google Play for the Mac app: service account key, report files, reviews, crash rates (tests in `Tests/PlayKitTests`) |

## License

The source is available under the [PolyForm Noncommercial License 1.0.0](LICENSE): you may read it, check it,
build the app for yourself and change it for any noncommercial purpose. Selling it or using it commercially is not
permitted. The name "App Sales Overview" and the app icon are not licensed: please use your own if you share a
version you built.

Made by [0xdeploy.studio](https://0xdeploy.studio).

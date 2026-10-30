Logo images (`lib/core/constants/app_images.dart`): a ground seen from above with a gold ball, on a
maroon tile with a gold rim, drawn by `scripts/build_logo.mjs`. Change the drawing there and run it
again; it writes every file below.

- `images/logo_stacked.png` – the mark above the name: the phone's splash
- `images/web_logo_mark.png` and `images/web_logo_wordmark.png` – app bars, Welcome, the website,
  and the grounds' posters
- `images/logo/Kuzu Help Website Logo Pack/` – the brand pack (not in the app)

The script also writes the app icons and launch screens (`ios/Runner/Assets.xcassets/`,
`android/app/src/main/res/`) and the website's icons (`web/`).

The old dzong logo, the phone app's while it had home services, has been deleted; commit `fd72241`
still has its packs in `images/logo/`.

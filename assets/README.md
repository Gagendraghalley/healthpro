Logo images, two logos (`lib/core/constants/app_images.dart` picks by where the app runs):

- The phone app, for home services: the dzong, made from the brand pack in `images/logo/Kuzu Help Logo Pack 3D/`
  - `images/logo_stacked.png` – splash and welcome screens
  - `images/logo_mark.png` and `images/logo_wordmark.png` – app bars
- The website, the system for sports grounds and tournaments: a ground seen from above with a gold ball, drawn by
  `scripts/build_logo.mjs`, which also writes its brand pack (`images/logo/Kuzu Help Website Logo Pack/`)
  and the website's icons (`web/`)
  - `images/web_logo_mark.png` and `images/web_logo_wordmark.png` – the same places on the website,
    and the grounds' posters

The app icons and launch screens are in `ios/Runner/Assets.xcassets/` and
`android/app/src/main/res/` (the Android 8+ icon is drawn from the vectors in `drawable/`).

Put one icon per service category in `icons/categories/`
(plumber.png, electrician.png, carpenter.png, appliance_repair.png, painter.png, mason.png).

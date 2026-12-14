# Opalin for Android

A lightweight, ad-free YouTube client for Android (built for the Galaxy S24 Ultra), signed in to your
own YouTube account, with 4K HDR playback.

Opalin is an Android rebuild inspired by **[Opaline](https://github.com/verback2308/Opaline)** by
verback2308 (GPL-3.0); its sign-in and Innertube logic is ported from Opaline's source.

Also uses: [SponsorBlock](https://sponsor.ajay.app), [Return YouTube Dislike](https://returnyoutubedislike.com),
[NewPipe Extractor](https://github.com/TeamNewPipe/NewPipeExtractor).

Not affiliated with Google or YouTube. For personal use; sideload only. License: GPL-3.0.

## Build

```
cd opalin
gradle :core:test :app:assembleRelease
```

CI (`.github/workflows/opalin.yml`) builds a signed APK on every push to `opalin/` and publishes it as a
GitHub Release tagged `opalin-1.0.<run>`.

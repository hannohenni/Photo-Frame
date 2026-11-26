# Photo Frame — Progressive Web App

This folder adds a browser-based PWA edition of Photo Frame. It can live beside the original Swift/Xcode project in the repository; the native `App/` folder and `Project.json` do not need to be removed.

## Features

- Full-screen single-photo slideshow with a gentle crossfade
- Random mosaic layout
- Slide interval: 1, 2, 5, 10, or 30 minutes
- Optional clock/date and current-weather overlays
- Select individual images or import a whole folder
- Photos and settings are stored locally in the browser using IndexedDB and local storage
- Cached app shell and previously imported photos work without an internet connection
- Installable on supported browsers, including iPhone and iPad from Safari's Share menu
- Automatically follows the device light/dark appearance setting (including changes while the app is open)
- Uses the Screen Wake Lock API where the browser supports it

## Publish on GitHub Pages

1. Copy the contents of this folder into the **root** of the existing `Photo-Frame` repository. Keep the existing Swift files and Xcode project files.
2. In GitHub, open **Settings → Pages**.
3. Set the source to **Deploy from a branch**, select `main` and `/ (root)`, then save.
4. Open `https://hannohenni.github.io/Photo-Frame/` over HTTPS.
5. Load the app once while online. Add your photos; they are stored locally in that browser on that device.
6. On iPhone/iPad, open the site in Safari, tap **Share**, then **Add to Home Screen**. On desktop, use the browser's Install option when offered.

GitHub Pages is static hosting; no server or database is required.

## How photo storage works

A PWA cannot enumerate the private iOS Photos library or automatically read its named albums. Use **Add photos** to pick multiple images, or **Import folder** to select a folder of images (where the browser supports folder selection). The imported originals are stored in the browser's IndexedDB database and are not sent to a server. They remain available after closing the app and while offline, subject to the browser's local-storage limits and the user not clearing website data.

For best results, keep a separate backup of your original photos. Browser storage is not a replacement for a photo backup. The app asks the browser to preserve its storage when supported, but the browser ultimately controls retention.

## Offline behavior

The service worker caches the app shell. Imported photos remain in IndexedDB and can be displayed offline. Weather needs an internet connection and location permission; the clock and slideshow do not. Open the hosted app at least once online before relying on offline use.

## Local testing

Service workers require HTTPS or `localhost`; opening `index.html` directly as a `file://` URL will not enable PWA installation or offline caching. For example, from this folder run:

```bash
python3 -m http.server 8080
```

Then open `http://localhost:8080`.

# Media Saver (Flutter)

Android app for saving direct media URLs and resolving supported social-media URLs through a Cobalt-compatible API server.

## Supported platforms

- TikTok
- Facebook (publicly accessible videos)
- Instagram (publicly accessible posts/reels)
- YouTube (availability depends on the resolver instance and its configuration)
- X / Twitter

Support is subject to upstream platform changes, the resolver's enabled services, and the accessibility of the post. Private or protected posts are not bypassed.

## Required resolver setup

Social-media page URLs are not direct MP4/MP3 files. This app now detects the supported domains and sends those URLs to a Cobalt-compatible resolver. **You must provide your own resolver instance or obtain permission from an instance owner.** The official Cobalt API documentation explicitly says hosted instances such as `api.cobalt.tools` use bot protection and are not intended for use by other projects without permission.

1. Deploy your own Cobalt API instance by following the official instructions: https://github.com/imputnet/cobalt
2. Configure the instance and enable the services you want. See the API docs: https://github.com/imputnet/cobalt/blob/main/docs/api.md
3. Deploy the server so it has a public HTTPS address. Build/install this app, open Settings, and enter the server base URL (for example `https://media-resolver.example`). Do not enter a social-media URL. The app sends `POST /` requests to this address.
4. If the server owner enabled Cobalt API-key authentication, enter the API key in the optional API key field. The app sends it as `Authorization: Api-Key ...`.
5. Paste a supported social link, choose Video or Audio, and tap Download.

The resolver URL is stored locally on the device. Do not use a resolver you do not trust; it receives the URLs you submit.

## Direct media links

Direct `.mp4`, `.mp3`, `.m4a`, `.webm`, and similar URLs can still be downloaded without configuring a resolver.

## Build APK with GitHub Actions

Push this project to GitHub. The included Actions workflow generates the Android platform files, builds a release APK, and uploads it as the `media-saver-apk` artifact. Run it manually from the Actions tab if needed.

## Legal and platform notes

Use only for media you own or are authorized to save. The app does not bypass DRM, account restrictions, paywalls, or private-post access controls. Platform access and download support can change at any time.


## Why the resolver error appears

The resolver address field is empty by default because this project does not include a hosted backend. A Flutter APK cannot resolve social-media pages by itself. You must deploy a Cobalt-compatible API (or obtain permission to use an existing instance) and enter its base URL in Settings. There is no universal public resolver URL that can safely or reliably be hard-coded. The hosting guide above explains the official Docker Compose deployment. The app also supports an optional API key for instances that require authentication.

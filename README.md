# Media Saver (Flutter)

Android app for saving direct media URLs and resolving supported social-media URLs through a Cobalt-compatible API server.

## Supported platforms

- TikTok
- Facebook (publicly accessible videos)
- Instagram (publicly accessible posts/reels)
- YouTube (availability depends on the resolver instance and its configuration)
- X / Twitter

Support is subject to upstream platform changes, the resolver's enabled services, and the accessibility of the post. Private or protected posts are not bypassed.

## Preconfigured resolver

Social-media page URLs are sent to the Cobalt-compatible resolver already configured in the app. Fresh installs automatically use the supplied server URL and API key; users do not need to enter them in Settings. The values can still be edited in Settings if the server owner changes them.

The resolver receives the social-media URLs submitted by users. The API key is bundled in the APK, so it must be treated as public: APK users can potentially extract it. For a production public release, use a restricted/rate-limited key or put authentication behind a backend you control. Do not rely on an API key embedded in a client app as a secret.

The app sends `POST /` requests to the resolver and uses `Authorization: Api-Key ...` for authentication.

## Direct media links

Direct `.mp4`, `.mp3`, `.m4a`, `.webm`, and similar URLs can still be downloaded without configuring a resolver.

## Build APK with GitHub Actions

Push this project to GitHub. The included Actions workflow generates the Android platform files, builds a release APK, and uploads it as the `media-saver-apk` artifact. Run it manually from the Actions tab if needed.

## Legal and platform notes

Use only for media you own or are authorized to save. The app does not bypass DRM, account restrictions, paywalls, or private-post access controls. Platform access and download support can change at any time.


## Resolver troubleshooting

If social-link resolution fails, the configured resolver may be asleep, unavailable, rate-limited, or may have changed its authentication requirements. Check the resolver service logs and update its URL or key in Settings. A Flutter APK cannot guarantee that a third-party resolver will remain online.

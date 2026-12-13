<div align="center">
    <img width="200" height="200" src="assets/images/logo/logo.png" alt="PiliPlus logo">
    <h1>PiliPlus</h1>
    <p>A third-party BiliBili client built with Flutter</p>
    <p>This fork adds auto check-in and a few interaction improvements on top of upstream</p>

[中文](README.md) | English

</div>

<br/>

## Platforms

- [x] Android (arm64-v8a / armeabi-v7a / x86_64)
- [x] iOS
- [x] Windows x64
- [x] Linux x64
- [x] macOS

<br/>

## What this fork adds

> Everything below is a change relative to upstream. All other behaviour is unchanged.

### 1. Auto check-in

Settings → Auto check-in. Runs once on the first launch each day; you can also trigger it manually.

**Four modules, each toggleable:**

| Task | What it does | Notes |
|---|---|---|
| VIP daily experience | `vipExpAdd` | `69198` (already claimed) is treated as claimed, not as a failure |
| VIP monthly privileges | `vipReceive` | `69818` likewise; 24 offline items are skipped |
| Big points | `sign` + 11 tasks | Sign-in +5; the four browse tasks settle 4/4 for VIP (+40) |
| Game center Biu coin | `sign_in` + `task` | Sign-in +50; task rewards activate once the server offers tasks |

**Implementation notes:**

- **Already-claimed is not a failure.** `69198` / `69818` / `235004` are all mapped to `already`. Treating them as failures meant `lastCheckinDate` was never written, so the whole run repeated on every launch.
- **`allOk` depends only on `failed`.** `skipped` (not a VIP) and `rejected` (business refusal) are deterministic — retrying cannot change them.
- **Browse tasks are re-checked twice** (8s + 8s). A `code 0` on report does not mean the points landed; `state` has to reach 3.
- **Non-VIP accounts skip the four browse tasks.** Those points are VIP-only: a normal account gets `code 0` on every report but stays at `0/4` after two rounds. Checking VIP status first saves 28 seconds and four pointless requests per run.
- **Biu coin's `.biligame.com` session is written by the client, not the server.** At login the official app copies the same cookie values into every domain passport returns; the server never sets them over HTTP. So the cookies must be mirrored before calling the API, and **every POST needs `csrf_token`** (the H5 interceptor injects it unconditionally).

**Logging** is always on, independent of the app's own log switch.

| Platform | Path |
|---|---|
| Windows | `%APPDATA%\com.example.piliplus\logs\checkin.log` |
| Android | `/data/data/com.example.piliplus/files/logs/checkin.log` |
| Linux / macOS | `<appSupportDir>/logs/checkin.log` |

Settings → Auto check-in → "View log" shows the last 300 lines. On mobile there is a Share button that opens the system share sheet, so no root is needed to get the log out.

Writes are serialised through a single Future chain. Concurrent open/write/close on the same append handle truncates lines — we hit that and it produced half-line garbage in the log.

### 2. Skip cropping after picking an image (optional, per scene)

Settings → Other settings, three independent switches, **all off by default** (upstream behaviour):

| Switch | Effect |
|---|---|
| Skip crop for avatar | Edit profile → tap avatar uploads the original, no crop screen |
| Skip crop for dynamics | Hides the crop button on image thumbnails; originals are used as-is |
| Skip crop for favourite cover | Creating a favourite uploads the picked cover directly |

When enabled:

- Original bytes preserved: `imageQuality: 100` with no size constraint means `image_picker` does not decode and re-encode, so PNG alpha survives.
- Real MIME is sent (sniffed from the file header), so the server does not treat a PNG as a JPEG.
- The original is moved into the app's temp dir before upload — `image_picker` cleans up its own temp files, and reusing the path throws `PathNotFoundException`.
- GIFs are rejected for avatars, because that endpoint does not accept animated images.

> The three switches are independent. Turning on only the avatar one leaves dynamics and favourites cropping as before.

<br/>

## Building

### Signing (Android release only)

CI expects four repository secrets with these exact names:

```
KEYSTORE_BASE64      # base64 of the keystore
KEYSTORE_PASSWORD    # store password
KEY_ALIAS            # key alias
KEY_PASSWORD         # key password
```

If any is missing the `Write key` step fails loudly instead of silently producing a debug-signed APK.

### Triggering a build

Actions → Build → Run workflow. Pick the platforms; leave `tag` empty to only produce artifacts, or fill it in to also create a Release.

<br/>

## Disclaimer

For learning and personal use only. All content belongs to its original authors and to BiliBili. Use at your own risk.

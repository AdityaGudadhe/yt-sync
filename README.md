# YT Sync

A phone-only Android app. You sign in each of your YouTube accounts once. Then one **Sync** tap copies every account's playlists (plus Liked videos) to the other accounts as private playlists named `name/Playlist`.

* Runs entirely on the phone. Refresh tokens are kept in the phone's secure storage.
* Safe to re-run: it compares video IDs and only adds what's missing. If the daily quota runs out, the next tap picks up where it stopped.
* Mirrors carry a `[yt-sync mirror]` tag in their description, so they are never mirrored again.
* **Watch Later can't be synced.** The YouTube API doesn't expose it. Save videos to your own playlist (for example "Later") instead, and that playlist will sync.

GitHub Actions builds the APK, so you never need a computer. Everything below can be done in your phone's browser. Turn on **Desktop site** for the Google Cloud console.

## 1. Google Cloud (one time)

1. Go to console.cloud.google.com, create a project, and enable **YouTube Data API v3**.
2. Open **OAuth consent screen** (also called Google Auth Platform). Choose user type **External** and leave it on **Testing**. Add the scope `.../auth/youtube`. Add **every Google account you want to sync** as a test user.
3. Open **Credentials → Create credentials → OAuth client ID → Android**:
   * Package name: `com.adityagudadhe.ytsync`
   * SHA-1: `D1:51:BE:A7:25:27:07:6E:8F:1E:A4:B0:EA:B5:1B:37:91:19:F3:8C`
4. Open the new client, go to **Advanced settings**, tick **Enable custom URI scheme**, and save. Google turns this off by default for new Android clients, and sign-in fails without it.
5. Copy the **Client ID** (it ends in `.apps.googleusercontent.com`).

## 2. GitHub secrets (one time)

In this repo, go to **Settings → Secrets and variables → Actions → New repository secret** and add:

| Name | Value |
|---|---|
| `ANDROID_CLIENT_ID` | the client ID from step 1.5 |
| `DEBUG_KEYSTORE_B64` | the full contents of `DEBUG_KEYSTORE_B64.txt` (the app's fixed signing key, sent separately, not committed) |

The signing key keeps the same SHA-1 on every build, so new versions install over old ones and your signed-in accounts survive updates.

## 3. Build and install

1. Open **Actions → Build APK → Run workflow**. This also runs automatically on every push to `main`. A build takes about 5–8 minutes.
2. Open **Releases** and tap `yt-sync.apk` in the latest release.
3. Install it. Allow your browser to install apps if Android asks.

## Limits to know

| Thing | Limit |
|---|---|
| Daily quota (shared by all your accounts) | 10,000 units, resets at 1:30 PM IST |
| Reading a playlist | 1 unit per 50 videos |
| Adding a video or creating a playlist | 50 units, so about 200 adds per day |
| "Testing" mode | Sign-ins expire after 7 days. The account turns orange; tap it to sign in again. To avoid this, set the consent screen to **In production**. You'll see a "Google hasn't verified this app" screen; tap Advanced → Continue. That's fine for personal use. |

The first sync of a big library takes several days of quota. After that, each sync only adds new videos and costs very little. Deleted, private, and made-for-kids videos are skipped and remembered, so they aren't retried.

## Files

* `.github/workflows/build-apk.yml`: generates the Android project, builds, and publishes the APK
* `lib/config.dart`: client ID (injected at build time) and scopes
* `lib/auth.dart`: Google sign-in (AppAuth), one refresh token per account
* `lib/youtube.dart`: small YouTube API client with retries and quota detection
* `lib/store.dart`: accounts, playlist mapping and settings, stored in secure storage
* `lib/sync.dart`: the sync engine
* `lib/main.dart`: the single screen (accounts, toggles, Sync button, log)

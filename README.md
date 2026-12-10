# YT Sync

A phone-only Flutter app. You sign in each of your YouTube accounts once. Then one **Sync** tap copies every account's playlists (plus Liked videos) to the other accounts as private playlists named `name/Playlist`.

* Runs entirely on the phone. Refresh tokens are kept in the phone's secure storage.
* Safe to re-run: it compares video IDs and only adds what's missing. If the daily quota runs out, the next tap picks up where it stopped.
* Mirrors carry a `[yt-sync mirror]` tag in their description, so they are never mirrored again.
* **Watch Later can't be synced.** The YouTube API doesn't expose it. Save videos to your own playlist (for example "Later") instead, and that playlist will sync.

## 1. Create the project

```bash
flutter create --org com.yourname ytsync
cd ytsync
flutter pub add flutter_appauth flutter_secure_storage http
```

Replace the generated `lib/` folder with the `lib/` folder from this zip.

> The package name must not contain an underscore (`_`), because it is also used as the sign-in redirect scheme. `com.yourname.ytsync` is fine.

## 2. Google Cloud setup (one time, about 10 minutes)

1. Go to console.cloud.google.com, create a new project, and enable **YouTube Data API v3**.
2. Open **OAuth consent screen**. Choose user type **External** and leave the publishing status on **Testing**. Add the scope `.../auth/youtube`. Add **every Google account you want to sync** as a test user.
3. Open **Credentials → Create credentials → OAuth client ID → Android**.
   * Package name: `com.yourname.ytsync`
   * SHA-1: get it with
     `keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android`
   * After creating the client, open it, go to **Advanced settings**, and tick **Enable custom URI scheme**. Google turns this off by default for new Android clients, and sign-in fails without it.
4. Copy the client ID into `lib/config.dart` as `androidClientId`. Set `androidRedirect` to `com.yourname.ytsync:/oauth2redirect`.
5. iPhone only: create an **iOS** OAuth client with your bundle ID, then fill in `iosClientId` and `iosRedirect` (the redirect is the reversed client ID followed by `:/oauth2redirect`).

## 3. Platform config

**Android**: in `android/app/build.gradle.kts`, inside `defaultConfig { }`, add:

```kotlin
minSdk = 23
manifestPlaceholders["appAuthRedirectScheme"] = "com.yourname.ytsync"
```

(If your project uses the older Groovy `build.gradle`, write `minSdkVersion 23` and `manifestPlaceholders += [appAuthRedirectScheme: 'com.yourname.ytsync']` instead.)

**iOS**: add this to `ios/Runner/Info.plist`:

```xml
<key>CFBundleURLTypes</key>
<array>
  <dict>
    <key>CFBundleURLSchemes</key>
    <array><string>com.googleusercontent.apps.YOUR_IOS_CLIENT_ID</string></array>
  </dict>
</array>
```

## 4. Run

```bash
flutter run            # with your phone plugged in and USB debugging on
flutter build apk      # to make an installable APK
```

## Limits to know

| Thing | Limit |
|---|---|
| Daily quota (shared by all your accounts) | 10,000 units, resets at 1:30 PM IST |
| Reading a playlist | 1 unit per 50 videos |
| Adding a video or creating a playlist | 50 units, so about 200 adds per day |
| "Testing" mode | Sign-ins expire after 7 days. The account turns orange; tap it to sign in again. To avoid this, set the consent screen to **In production**. You'll see a "Google hasn't verified this app" screen; tap Advanced → Continue. That's fine for personal use. |

The first sync of a big library takes several days of quota. After that, each sync only adds new videos and costs very little. Deleted, private, and made-for-kids videos are skipped and remembered, so they aren't retried.

## Files

* `config.dart`: client IDs and scopes
* `auth.dart`: Google sign-in (AppAuth), one refresh token per account
* `youtube.dart`: small YouTube API client with retries and quota detection
* `store.dart`: accounts, playlist mapping and settings, stored in secure storage
* `sync.dart`: the sync engine
* `main.dart`: the single screen (accounts, toggles, Sync button, log)

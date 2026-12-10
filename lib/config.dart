import 'dart:io' show Platform;

/// Fill these in from Google Cloud Console (see README.md).
class Config {
  // Android OAuth client. Package name must match applicationId, and
  // "Enable custom URI scheme" must be ticked in the client's Advanced settings.
  static const androidClientId = 'YOUR_ANDROID_CLIENT_ID.apps.googleusercontent.com';
  static const androidRedirect = 'com.yourname.ytsync:/oauth2redirect';

  // iOS OAuth client (only needed if you build for iPhone).
  static const iosClientId = 'YOUR_IOS_CLIENT_ID.apps.googleusercontent.com';
  static const iosRedirect = 'com.googleusercontent.apps.YOUR_IOS_CLIENT_ID:/oauth2redirect';

  static String get clientId => Platform.isIOS ? iosClientId : androidClientId;
  static String get redirectUrl => Platform.isIOS ? iosRedirect : androidRedirect;

  static const scopes = ['https://www.googleapis.com/auth/youtube'];

  /// Put in every mirror playlist's description so mirrors are never re-mirrored.
  static const mirrorMarker = '[yt-sync mirror]';
}

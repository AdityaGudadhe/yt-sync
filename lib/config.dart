import 'dart:io' show Platform;

/// Client IDs are injected at build time by GitHub Actions
/// (--dart-define from repo secrets), so nothing secret-ish is committed.
class Config {
  // Android OAuth client: package com.adityagudadhe.ytsync, with
  // "Enable custom URI scheme" ticked in the client's Advanced settings.
  static const androidClientId = String.fromEnvironment('ANDROID_CLIENT_ID');
  static const androidRedirect = 'com.adityagudadhe.ytsync:/oauth2redirect';

  // iOS OAuth client (only if you ever build for iPhone).
  static const iosClientId = String.fromEnvironment('IOS_CLIENT_ID');
  static const iosRedirect = String.fromEnvironment('IOS_REDIRECT');

  static String get clientId => Platform.isIOS ? iosClientId : androidClientId;
  static String get redirectUrl => Platform.isIOS ? iosRedirect : androidRedirect;

  static const scopes = ['https://www.googleapis.com/auth/youtube'];

  /// Put in every mirror playlist's description so mirrors are never re-mirrored.
  static const mirrorMarker = '[yt-sync mirror]';
}

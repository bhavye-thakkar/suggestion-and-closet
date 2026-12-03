// The phone's own "save as" and "open" windows (MainActivity.kt answers; no plugin needed).

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

const _files = MethodChannel('closet/files');

/// Asks where to save [bytes]; true once written, false when cancelled.
Future<bool> saveFile(String name, Uint8List bytes) async {
  try {
    return await _files.invokeMethod<bool>('save', {'name': name, 'bytes': bytes}) ?? false;
  } on MissingPluginException {
    // not Android: the share sheet can save it
    final r = await Share.shareXFiles([XFile.fromData(bytes, name: name, mimeType: 'application/json')]);
    return r.status != ShareResultStatus.dismissed;
  }
}

/// The picture on the phone's clipboard (a piece copied out of a photo), as bytes; null when there is none
/// (or not on Android).
Future<Uint8List?> pastedPicture() async {
  try {
    return await _files.invokeMethod<Uint8List>('paste');
  } on MissingPluginException {
    return null;
  }
}

/// What another app shared to "Add to Ambara" since the last time this was asked (ShareInActivity.kt): its text, or the
/// picture's bytes, and the same larger ([page]), to read an order's text from (shot_flow.dart). null: nothing, or not
/// Android. Never throws: it runs at every start and every return to the app.
Future<({String? text, Uint8List? picture, Uint8List? page})?> sharedIn() async {
  try {
    final m = await _files.invokeMapMethod<String, Object?>('shared');
    final text = m?['text'], picture = m?['picture'], page = m?['page'];
    return m == null ? null : (text: text is String ? text : null, picture: picture is Uint8List ? picture : null, page: page is Uint8List ? page : null);
  } catch (_) {
    return null;
  }
}

/// Shows or hides "Add to Ambara" in Android's share menu (there while Shopping is on).
Future<void> shareMenu(bool on) async {
  try {
    await _files.invokeMethod<void>('shareIn', {'on': on});
  } catch (_) {} // not Android
}

/// Opens [u] (https only) in the phone's browser; false when it can't (no browser, or not Android).
Future<bool> openLink(Uri u) async {
  if (u.scheme != 'https') return false;
  try {
    return await _files.invokeMethod<bool>('view', {'url': '$u'}) ?? false;
  } on MissingPluginException {
    return false;
  }
}

/// ChatGPT's sign-in as kept on this phone (Secret.kt); null when there is none, or not Android.
Future<String?> readSecret() async {
  try {
    return await _files.invokeMethod<String>('secret');
  } on MissingPluginException {
    return null;
  }
}

Future<void> writeSecret(String text) => _files.invokeMethod<void>('keepSecret', {'text': text});

/// OpenAI's own sign-in page in the browser; false when there is none.
Future<bool> openSignIn(Uri u) async => await _files.invokeMethod<bool>('signIn', {'url': '$u'}) ?? false;

/// Ambara again, over the browser's tab. Never throws.
Future<void> toFront() async {
  try {
    await _files.invokeMethod<void>('front');
  } catch (_) {} // not Android, or Android says no: the page says to go back
}

/// Lets the owner choose a file; null when cancelled.
Future<Uint8List?> openFile() async {
  try {
    final copy = await _files.invokeMethod<String>('open');
    if (copy == null) return null;
    final f = File(copy);
    try {
      return await f.readAsBytes();
    } finally {
      f.delete().ignore();
    }
  } on MissingPluginException {
    throw const FormatException('Import works in the Android app and on the website.');
  }
}

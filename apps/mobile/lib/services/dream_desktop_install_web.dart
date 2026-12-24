import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

@JS('window.__dreamIsStandalone')
external JSBoolean? _jsIsStandalone();

@JS('window.__dreamCanInstallPwa')
external JSBoolean? _jsCanInstallPwa();

@JS('window.__dreamPromptInstallPwa')
external JSPromise<JSString>? _jsPromptInstallPwa();

@JS('window.__dreamCurrentOrigin')
external JSString? _jsCurrentOrigin();

bool isDesktopPwaStandalone() {
  try {
    return _jsIsStandalone()?.toDart ?? false;
  } catch (_) {
    return false;
  }
}

bool canTriggerNativeDesktopInstall() {
  try {
    return _jsCanInstallPwa()?.toDart ?? false;
  } catch (_) {
    return false;
  }
}

Future<String> promptDesktopPwaInstall() async {
  try {
    final promise = _jsPromptInstallPwa();
    if (promise == null) return 'unavailable';
    final res = await promise.toDart;
    return res.toDart;
  } catch (_) {
    return 'unavailable';
  }
}

Future<bool> downloadDesktopQuickLauncher({String? appUrl}) async {
  try {
    final origin = (appUrl != null && appUrl.trim().isNotEmpty)
        ? appUrl.trim()
        : (_jsCurrentOrigin()?.toDart ?? 'https://localhost');
    final safeUrl = origin.replaceAll('"', '').replaceAll('\n', '').replaceAll('\r', '');
    final script = '''@echo off
title Dream Music Desktop
set "APP_URL=$safeUrl"
set "PROFILE_DIR=%LOCALAPPDATA%\\DreamMusicDesktop\\Profile"
if exist "%ProgramFiles(x86)%\\Microsoft\\Edge\\Application\\msedge.exe" (
  start "" "%ProgramFiles(x86)%\\Microsoft\\Edge\\Application\\msedge.exe" --app="%APP_URL%" --user-data-dir="%PROFILE_DIR%" --class="DreamMusicDesktop" --ignore-certificate-errors
  exit /b 0
)
if exist "%ProgramFiles%\\Google\\Chrome\\Application\\chrome.exe" (
  start "" "%ProgramFiles%\\Google\\Chrome\\Application\\chrome.exe" --app="%APP_URL%" --user-data-dir="%PROFILE_DIR%" --class="DreamMusicDesktop" --ignore-certificate-errors
  exit /b 0
)
start "" "%APP_URL%"
''';
    final bytes = Uint8List.fromList(utf8.encode(script));
    final blob = web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: 'text/plain;charset=utf-8'),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url
      ..download = 'Dream-Music-Desktop.cmd';
    anchor.click();
    web.URL.revokeObjectURL(url);
    return true;
  } catch (_) {
    return false;
  }
}

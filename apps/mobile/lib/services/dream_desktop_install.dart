import 'dream_desktop_install_io.dart'
    if (dart.library.js_interop) 'dream_desktop_install_web.dart' as impl;

/// Returns true if the web app is already running inside an installed Desktop
/// standalone window (PWA / app-mode).
bool isDesktopPwaStandalone() => impl.isDesktopPwaStandalone();

/// Returns true if the browser captured a native `beforeinstallprompt` event.
bool canTriggerNativeDesktopInstall() => impl.canTriggerNativeDesktopInstall();

/// Triggers the native Chrome/Edge Desktop PWA install dialog if available.
/// Returns `'accepted'`, `'dismissed'`, or `'unavailable'`.
Future<String> promptDesktopPwaInstall() => impl.promptDesktopPwaInstall();

/// Downloads a lightweight Windows standalone app launcher (`Dream-Music-Desktop.cmd`)
/// that opens the current Dream Music URL in a clean frameless desktop window.
Future<bool> downloadDesktopQuickLauncher({String? appUrl}) =>
    impl.downloadDesktopQuickLauncher(appUrl: appUrl);

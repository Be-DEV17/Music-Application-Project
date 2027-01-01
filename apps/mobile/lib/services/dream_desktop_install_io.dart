bool isDesktopPwaStandalone() => true;

bool canTriggerNativeDesktopInstall() => false;

Future<String> promptDesktopPwaInstall() async => 'unavailable';

Future<bool> downloadDesktopQuickLauncher({String? appUrl}) async => false;

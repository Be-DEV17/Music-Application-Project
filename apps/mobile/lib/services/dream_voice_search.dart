import 'dream_voice_search_io.dart'
    if (dart.library.js_interop) 'dream_voice_search_web.dart' as impl;

/// Cross-platform voice search helper:
/// - On Web (Chrome/Edge): invokes native browser Web Speech API (`vi-VN`).
/// - On IO / unsupported browsers: returns null so UI smoothly opens quick voice prompt.
Future<String?> captureVoiceSearchTranscript({String lang = 'vi-VN'}) {
  return impl.captureVoiceSearchTranscript(lang: lang);
}

bool get isNativeWebSpeechSupported => impl.isNativeWebSpeechSupported;

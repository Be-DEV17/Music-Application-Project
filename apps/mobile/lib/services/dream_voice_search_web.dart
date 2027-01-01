import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:web/web.dart' as web;

bool get isNativeWebSpeechSupported {
  final win = web.window as JSObject;
  return win.has('SpeechRecognition') || win.has('webkitSpeechRecognition');
}

/// Captures a single Vietnamese/English spoken query via the browser Web Speech API.
Future<String?> captureVoiceSearchTranscript({String lang = 'vi-VN'}) async {
  if (!isNativeWebSpeechSupported) return null;
  final win = web.window as JSObject;
  final ctor = (win.has('SpeechRecognition')
      ? win.getProperty('SpeechRecognition'.toJS)
      : win.getProperty('webkitSpeechRecognition'.toJS)) as JSFunction?;
  if (ctor == null) return null;

  final completer = Completer<String?>();
  try {
    final recognition = ctor.callAsConstructor<JSObject>();
    recognition.setProperty('lang'.toJS, lang.toJS);
    recognition.setProperty('interimResults'.toJS, false.toJS);
    recognition.setProperty('maxAlternatives'.toJS, 1.toJS);

    recognition.setProperty(
      'onresult'.toJS,
      ((JSObject event) {
        if (completer.isCompleted) return;
        try {
          final results = event.getProperty('results'.toJS) as JSObject?;
          final firstList = results?.getProperty(0.toJS) as JSObject?;
          final firstAlt = firstList?.getProperty(0.toJS) as JSObject?;
          final transcript =
              (firstAlt?.getProperty('transcript'.toJS) as JSString?)?.toDart;
          completer.complete(transcript?.trim());
        } catch (_) {
          completer.complete(null);
        }
      }).toJS,
    );

    recognition.setProperty(
      'onerror'.toJS,
      ((JSAny? _) {
        if (!completer.isCompleted) completer.complete(null);
      }).toJS,
    );

    recognition.setProperty(
      'onend'.toJS,
      ((JSAny? _) {
        if (!completer.isCompleted) completer.complete(null);
      }).toJS,
    );

    recognition.callMethod('start'.toJS);
    return await completer.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        try {
          recognition.callMethod('stop'.toJS);
        } catch (_) {}
        return null;
      },
    );
  } catch (_) {
    return null;
  }
}

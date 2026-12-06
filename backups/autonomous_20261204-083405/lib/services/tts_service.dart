import 'package:flutter_tts/flutter_tts.dart';

abstract interface class TtsController {
  Future<void> initialize();
  Future<void> speak(String text);
  Future<void> pause();
  Future<void> stop();
  Future<void> setRate(double rate);
  void setCompletionHandler(void Function()? handler);
  void setProgressHandler(
    void Function(String text, int start, int end, String word)? handler,
  );
  Future<void> dispose();
}

class TtsService implements TtsController {
  TtsService({FlutterTts? flutterTts})
    : _flutterTts = flutterTts ?? FlutterTts();

  final FlutterTts _flutterTts;

  @override
  Future<void> initialize() async {
    await _flutterTts.setLanguage('en-US');
    await _flutterTts.setSpeechRate(1.0);
    await _flutterTts.setVolume(1.0);
    await _flutterTts.setPitch(1.0);
  }

  @override
  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    await _flutterTts.speak(text);
  }

  @override
  Future<void> pause() async {
    await _flutterTts.pause();
  }

  @override
  Future<void> stop() async {
    await _flutterTts.stop();
  }

  @override
  Future<void> setRate(double rate) async {
    await _flutterTts.setSpeechRate(rate);
  }

  @override
  void setCompletionHandler(void Function()? handler) {
    _flutterTts.completionHandler = handler;
  }

  @override
  void setProgressHandler(
    void Function(String text, int start, int end, String word)? handler,
  ) {
    _flutterTts.progressHandler = handler;
  }

  @override
  Future<void> dispose() async {
    _flutterTts.completionHandler = null;
    _flutterTts.progressHandler = null;
    await _flutterTts.stop();
  }
}

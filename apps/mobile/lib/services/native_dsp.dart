import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';

// Bateria
typedef ProcessAudioC = Double Function(
    Pointer<Double> buffer,
    Int32 length,
    Int32 sampleRate,
    Int32 drumType,
    Double targetHz);

typedef ProcessAudioDart = double Function(
    Pointer<Double> buffer,
    int length,
    int sampleRate,
    int drumType,
    double targetHz);

// Cordas (YIN em C++)
typedef ProcessStringC = Double Function(
    Pointer<Double> buffer,
    Int32 length,
    Int32 sampleRate);

typedef ProcessStringDart = double Function(
    Pointer<Double> buffer,
    int length,
    int sampleRate);

typedef ProcessStringConfidenceC = Double Function(
    Pointer<Double> buffer,
    Int32 length,
    Int32 sampleRate,
    Pointer<Double> confidence);

typedef ProcessStringConfidenceDart = double Function(
    Pointer<Double> buffer,
    int length,
    int sampleRate,
    Pointer<Double> confidence);

class NativeDsp {
  late final DynamicLibrary _lib;
  late final ProcessAudioDart _processAudio;
  late final ProcessStringDart _processString;
  late final ProcessStringConfidenceDart _processStringWithConfidence;

  NativeDsp() {
    if (Platform.isAndroid) {
      _lib = DynamicLibrary.open('libdsp_engine.so');
    } else {
      throw UnsupportedError('Apenas Android configurado por enquanto');
    }

    _processAudio = _lib
        .lookup<NativeFunction<ProcessAudioC>>('processAudioBuffer')
        .asFunction();
    _processString = _lib
        .lookup<NativeFunction<ProcessStringC>>('processStringBuffer')
        .asFunction();
    _processStringWithConfidence = _lib
        .lookup<NativeFunction<ProcessStringConfidenceC>>(
          'processStringBufferWithConfidence')
        .asFunction();
  }

  /// Bateria
  double processarAudio(
    List<double> audio,
    int sampleRate,
    int drumType,
    double targetHz,
  ) {
    final Pointer<Double> bufferPtr = calloc<Double>(audio.length);
    try {
      for (int i = 0; i < audio.length; i++) {
        bufferPtr[i] = audio[i];
      }
      return _processAudio(bufferPtr, audio.length, sampleRate, drumType, targetHz);
    } finally {
      calloc.free(bufferPtr);
    }
  }

  /// Cordas (YIN). Retorna 0.0 se silêncio ou sem pitch.
  double processarString(List<double> audio, int sampleRate) {
    final Pointer<Double> bufferPtr = calloc<Double>(audio.length);
    try {
      for (int i = 0; i < audio.length; i++) {
        bufferPtr[i] = audio[i];
      }
      return _processString(bufferPtr, audio.length, sampleRate);
    } finally {
      calloc.free(bufferPtr);
    }
  }

  ({double frequency, double confidence}) processarStringComConfianca(
      List<double> audio, int sampleRate) {
    final bufferPtr = calloc<Double>(audio.length);
    final confidencePtr = calloc<Double>();
    try {
      for (int i = 0; i < audio.length; i++) {
        bufferPtr[i] = audio[i];
      }
      final frequency = _processStringWithConfidence(
          bufferPtr, audio.length, sampleRate, confidencePtr);
      return (frequency: frequency, confidence: confidencePtr.value);
    } finally {
      calloc.free(confidencePtr);
      calloc.free(bufferPtr);
    }
  }
}

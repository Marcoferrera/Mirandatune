import 'dart:math';
import 'package:dsp/dsp.dart';
import 'package:test/test.dart';

/// Gera uma onda com fundamental F0 + primeiro sobretom F1 (modo 1,1)
List<double> gerarTomComSobretom({
  required double f0,
  required double f1,
  required double amplF1, // Amplitude relativa do sobretom (0-1)
  required int sampleRate,
  required int numSamples,
}) {
  final samples = List<double>.filled(numSamples, 0.0);
  for (int i = 0; i < numSamples; i++) {
    final t = i / sampleRate;
    samples[i] = sin(2 * pi * f0 * t) + amplF1 * sin(2 * pi * f1 * t);
  }
  // Normaliza para evitar clipping
  final maxAbs = samples.map((s) => s.abs()).reduce(max);
  return samples.map((s) => s / maxAbs * 0.8).toList();
}

void main() {
  group('DrumPitchDetector - Análise RTF', () {
    const sampleRate = 22050;
    const windowSize = 4096;

    test('Detecta F0 corretamente (Tom a 160 Hz)', () {
      final buffer = gerarTomComSobretom(
        f0: 160.0, f1: 240.0, amplF1: 0.5,
        sampleRate: sampleRate, numSamples: windowSize,
      );
      final result = DrumPitchDetector.detect(buffer, sampleRate, drumType: 'Tom 1');

      expect(result.isSilent, isFalse);
      expect(result.f0, closeTo(160.0, 5.0)); // Tolerância ±5 Hz
    });

    // NOTE: DrumPitchDetector.detect() (Dart) does not populate f1/rtf today —
    // they are always null. These assertions document current behavior.
    test('f1 and rtf are null (not yet implemented in Dart detector)', () {
      final buffer = gerarTomComSobretom(
        f0: 160.0, f1: 240.0, amplF1: 0.5,
        sampleRate: sampleRate, numSamples: windowSize,
      );
      final result = DrumPitchDetector.detect(buffer, sampleRate, drumType: 'Tom 1');

      expect(result.f1, isNull);
      expect(result.rtf, isNull);
    });

    test('Silêncio retorna isSilent=true', () {
      final buffer = List<double>.filled(windowSize, 0.0);
      final result = DrumPitchDetector.detect(buffer, sampleRate, drumType: 'Tom 1');

      expect(result.isSilent, isTrue);
      expect(result.f0, equals(0.0));
    });

    // O detector escolhe uma janela de 2048 amostras após localizar o onset.
    test('Bumbo detecta 60 Hz com buffer de 8192', () {
      final buffer = gerarTomComSobretom(
        f0: 60.0, f1: 90.0, amplF1: 0.6,
        sampleRate: sampleRate, numSamples: 8192,
      );
      final result = DrumPitchDetector.detect(buffer, sampleRate, drumType: 'Bumbo');

      expect(result.isSilent, isFalse);
      expect(result.f0, closeTo(60.0, 3.0)); // Tolerância maior para graves
    });
  });
}

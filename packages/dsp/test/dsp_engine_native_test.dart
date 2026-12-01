import 'dart:ffi';
import 'dart:io';
import 'dart:math';
import 'package:ffi/ffi.dart';
import 'package:test/test.dart';

/// Assinatura nativa de processAudioBuffer (dsp_engine.cpp).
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

typedef ProcessStringC = Double Function(
    Pointer<Double> buffer, Int32 length, Int32 sampleRate);
typedef ProcessStringDart = double Function(
    Pointer<Double> buffer, int length, int sampleRate);
typedef ProcessStringConfidenceC = Double Function(
    Pointer<Double> buffer, Int32 length, Int32 sampleRate,
    Pointer<Double> confidence);
typedef ProcessStringConfidenceDart = double Function(
    Pointer<Double> buffer, int length, int sampleRate,
    Pointer<Double> confidence);

/// Carrega a biblioteca nativa do motor DSP.
/// No Android isso é libdsp_engine.so; em testes locais pode ser um .dll/.so
/// gerado a partir de apps/mobile/android/app/src/main/cpp/dsp_engine.cpp.
DynamicLibrary _loadNativeLib() {
  return DynamicLibrary.open(Platform.environment['DSP_ENGINE_LIB']!);
}

double _run(ProcessAudioDart processAudio, List<double> samples,
    int sampleRate, int drumType, double targetHz) {
  final pointer = calloc<Double>(samples.length);
  try {
    for (var i = 0; i < samples.length; i++) {
      pointer[i] = samples[i];
    }
    return processAudio(pointer, samples.length, sampleRate, drumType, targetHz);
  } finally {
    calloc.free(pointer);
  }
}

double _runString(ProcessStringDart processString, List<double> samples,
    int sampleRate) {
  final pointer = calloc<Double>(samples.length);
  try {
    for (var i = 0; i < samples.length; i++) {
      pointer[i] = samples[i];
    }
    return processString(pointer, samples.length, sampleRate);
  } finally {
    calloc.free(pointer);
  }
}

({double frequency, double confidence}) _runStringWithConfidence(
    ProcessStringConfidenceDart processString, List<double> samples,
    int sampleRate) {
  final pointer = calloc<Double>(samples.length);
  final confidence = calloc<Double>();
  try {
    for (var i = 0; i < samples.length; i++) {
      pointer[i] = samples[i];
    }
    final frequency = processString(
        pointer, samples.length, sampleRate, confidence);
    return (frequency: frequency, confidence: confidence.value);
  } finally {
    calloc.free(confidence);
    calloc.free(pointer);
  }
}

double gerarSeno(double frequencia, int sampleRate, int indice, double amplitude) {
  final t = indice / sampleRate;
  return amplitude * sin(2 * pi * frequencia * t);
}

List<double> gerarBufferSeno({
  required double frequencia,
  required int sampleRate,
  required int duracaoSegundos,
  double amplitude = 0.5,
}) {
  final n = sampleRate * duracaoSegundos;
  return List<double>.generate(n, (i) => gerarSeno(frequencia, sampleRate, i, amplitude));
}

List<double> gerarRuidoBranco({
  required int sampleRate,
  required int duracaoSegundos,
  required int seed,
  double amplitude = 0.5,
}) {
  final n = sampleRate * duracaoSegundos;
  final random = Random(seed);
  return List<double>.generate(n, (_) => (random.nextDouble() * 2 - 1) * amplitude);
}

void main() {
  group('DSP engine nativo via FFI (dsp_engine.cpp)', () {
    late final ProcessAudioDart processAudio;

    setUpAll(() async {
      final lib = _loadNativeLib();
      processAudio = lib
          .lookup<NativeFunction<ProcessAudioC>>('processAudioBuffer')
          .asFunction();
    });

    const sampleRate = 44100;
    const duracao = 1; // segundos

    test('seno 95 Hz, bumbo, alvo 65 Hz => leitura próxima de 95 Hz', () {
      final buffer = gerarBufferSeno(
        frequencia: 95.0, sampleRate: sampleRate, duracaoSegundos: duracao,
      );
      final resultado = _run(processAudio,
        buffer, sampleRate, 1 /* bumbo */, 65.0,
      );
      expect(resultado, closeTo(95.0, 1.0));
    });

    test('seno 60 Hz, bumbo (drumType=1), alvo 65 Hz -> dentro da faixa alvo => ~60 Hz', () {
      final buffer = gerarBufferSeno(
        frequencia: 60.0, sampleRate: sampleRate, duracaoSegundos: duracao,
      );
      final resultado = _run(processAudio,
        buffer, sampleRate, 1 /* bumbo */, 65.0,
      );
      expect(resultado, closeTo(60.0, 5.0));
    });

    test('seno 95 Hz, bumbo (drumType=1), sem alvo (0) => detecta ~95 Hz', () {
      final buffer = gerarBufferSeno(
        frequencia: 95.0, sampleRate: sampleRate, duracaoSegundos: duracao,
      );
      final resultado = _run(processAudio,
        buffer, sampleRate, 1 /* bumbo */, 0.0,
      );
      expect(resultado, closeTo(95.0, 1.0));
    });

    test('seno 150 Hz, caixa (drumType=0), sem alvo => ~150 Hz', () {
      final buffer = gerarBufferSeno(
        frequencia: 150.0, sampleRate: sampleRate, duracaoSegundos: duracao,
      );
      final resultado = _run(processAudio,
        buffer, sampleRate, 0 /* caixa */, 0.0,
      );
      expect(resultado, closeTo(150.0, 1.0));
    });

    test('160 e 190 Hz, alvo 160 Hz => prioriza 160 Hz', () {
      final buffer = List<double>.generate(sampleRate, (i) {
        final t = i / sampleRate;
        return 0.3 * sin(2 * pi * 160 * t) +
            0.5 * sin(2 * pi * 190 * t);
      });
      expect(_run(processAudio, buffer, sampleRate, 2, 160.0),
          closeTo(160.0, 8.0));
    });

    test('silêncio e buffer curto não geram leitura', () {
      expect(_run(processAudio, List<double>.filled(4096, 0),
          sampleRate, 1, 65.0), 0.0);
      expect(_run(processAudio, List<double>.filled(1024, 0.5),
          sampleRate, 1, 65.0), 0.0);
    });

    test('ruído branco, bumbo (drumType=1), alvo 65 Hz => 0 em 30 blocos', () {
      for (int s = 0; s < 30; s++) {
        final buffer = gerarRuidoBranco(
          sampleRate: sampleRate, duracaoSegundos: duracao, seed: 1000 + s,
        );
        final r = _run(processAudio, buffer, sampleRate, 1, 65.0);
        expect(r, 0.0, reason: 'seed ${1000 + s}');
      }
    });
    test('ruído branco, caixa (drumType=0), alvo 100 Hz => 0 em 30 blocos', () {
      for (int s = 0; s < 30; s++) {
        final buffer = gerarRuidoBranco(
          sampleRate: sampleRate, duracaoSegundos: duracao, seed: 2000 + s,
        );
        expect(_run(processAudio, buffer, sampleRate, 0, 100.0), 0.0,
            reason: 'seed ${2000 + s}');
      }
    });
  }, skip: Platform.environment['DSP_ENGINE_LIB'] == null
      ? 'Defina DSP_ENGINE_LIB com o caminho da biblioteca nativa compilada.'
      : null);

  group('Motor nativo de cordas', () {
    late final ProcessStringDart processString;
    late final ProcessStringConfidenceDart processStringWithConfidence;
    setUpAll(() {
      final lib = _loadNativeLib();
      processString = lib
          .lookup<NativeFunction<ProcessStringC>>('processStringBuffer')
          .asFunction();
      processStringWithConfidence = lib
          .lookup<NativeFunction<ProcessStringConfidenceC>>(
              'processStringBufferWithConfidence')
          .asFunction();
    });

    const sampleRate = 22050;
    for (final frequency in <double>[
      36.708, 41.203, 55.0, 73.416, 82.407, 98.0,
      110.0, 146.832, 196.0, 246.942, 261.626, 293.665,
      329.628, 392.0, 440.0, 493.883, 587.330, 659.255,
    ]) {
      test('tom puro $frequency Hz', () {
        final buffer = gerarBufferSeno(
          frequencia: frequency, sampleRate: sampleRate,
          duracaoSegundos: 1,
        );
        final measured = _runString(processString, buffer, sampleRate);
        expect(1200 * log(measured / frequency) / ln2,
            closeTo(0.0, 2.0));
      });
    }

    test('silêncio retorna zero', () {
      expect(_runString(processString,
          List<double>.filled(4096, 0), sampleRate), 0.0);
    });

    test('confiança nativa acompanha leitura e silêncio', () {
      final tone = _runStringWithConfidence(
          processStringWithConfidence,
          gerarBufferSeno(frequencia: 440, sampleRate: sampleRate,
              duracaoSegundos: 1), sampleRate);
      expect(tone.frequency, closeTo(440, 0.5));
      expect(tone.confidence, inInclusiveRange(0.9, 1.0));
      final silence = _runStringWithConfidence(
          processStringWithConfidence,
          List<double>.filled(4096, 0), sampleRate);
      expect(silence.frequency, 0.0);
      expect(silence.confidence, 0.0);
    });

    test('harmônico mais forte ainda identifica a fundamental E2', () {
      final buffer = List<double>.generate(sampleRate, (i) {
        final t = i / sampleRate;
        return 0.2 * sin(2 * pi * 82.407 * t) +
            0.6 * sin(2 * pi * 164.814 * t);
      });
      expect(_runString(processString, buffer, sampleRate),
          closeTo(82.407, 0.5));
    });

    test('duas cordas A2 e D3 não inventam subfrequência', () {
      final buffer = List<double>.generate(sampleRate, (i) {
        final t = i / sampleRate;
        return 0.4 * sin(2 * pi * 110 * t) +
            0.4 * sin(2 * pi * 146.832 * t);
      });
      expect(_runString(processString, buffer, sampleRate), 0.0);
    });
  }, skip: Platform.environment['DSP_ENGINE_LIB'] == null
      ? 'Defina DSP_ENGINE_LIB com o caminho da biblioteca nativa compilada.'
      : null);
}

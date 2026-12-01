# Pacote `dsp`

Biblioteca Dart do [Mirandatune](../../README.md). Exporta `PitchDetector`, `DrumPitchDetector` e `NoteConverter` por `lib/dsp.dart`.

- `PitchDetector`: detecção de frequência de cordas em Dart.
- `DrumPitchDetector`: análise FFT de bateria em Dart; atualmente não calcula `f1` nem `rtf`.
- `NoteConverter`: frequência, nota, oitava e desvio em cents, com referência A4 ajustável.

O equalizador de parafusos usa `DrumPitchDetector`. As telas de cordas e afinação por nota da bateria usam o motor **C++** em `apps/mobile/android/app/src/main/cpp/dsp_engine.cpp` por Dart FFI. Portanto, os resultados dos detectores Dart não substituem os testes do motor nativo.

## Exemplo

```dart
import 'package:dsp/dsp.dart';

final note = NoteConverter.frequencyToNote(440.0);
print('${note.note}${note.octave}'); // A4
```

## Testes

Neste diretório:

```bash
dart pub get
dart test
```

`test/dsp_engine_native_test.dart` requer uma biblioteca compartilhada compilada e a variável `DSP_ENGINE_LIB` com seu caminho absoluto. Sem essa variável, somente os grupos nativos são ignorados; os demais testes Dart continuam disponíveis. Veja as instruções de compilação no [README principal](../../README.md#testes).

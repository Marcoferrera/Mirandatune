# App Mirandatune

Este diretório contém o app Flutter. Consulte o [README principal](../../README.md) para a visão do projeto, requisitos, resultados de testes e pendências.

## Fluxos

- `lib/main.dart`: inicialização, onboarding e navegação.
- `lib/screens/strings_tuner_screen.dart`: captura PCM e afinação de cordas pelo motor C++ via `NativeDsp`.
- `lib/screens/drum_note_tuner_screen.dart`: afinação de bateria por nota pelo motor C++.
- `lib/screens/lug_equalizer_screen.dart`: equalização de parafusos pelo detector Dart do pacote `dsp`.
- `lib/services/log_service.dart`: diagnósticos locais, exportação e exclusão de logs.

O app só configura a ponte nativa para Android. O build de release ainda está assinado com a chave de debug e não deve ser publicado.

## Comandos

Execute neste diretório:

```bash
flutter pub get
flutter test
flutter run
flutter build apk --debug
```

O código C++ e a configuração CMake estão em `android/app/src/main/cpp`. Os sons OGG em `assets/audio` são usados pelos botões de referência e pelo diálogo de calibração experimental.

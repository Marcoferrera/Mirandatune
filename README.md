# Mirandatune

Afinador offline para cordas e bateria, desenvolvido em Flutter. O processamento nativo usado pelas telas principais está configurado para **Android**; os projetos de outras plataformas são os arquivos gerados pelo Flutter e ainda não foram validados com o motor nativo.

## Funcionalidades atuais

- Cordas: afinador cromático e presets de violão, baixo, ukulele e violino; referência A4 ajustável e capotraste. O motor C++ usa YIN e informa frequência e confiança.
- Bateria: leitura de bumbo, caixa, Tom 1, Tom 2 e surdo por FFT nativa. O alvo orienta a escolha entre picos plausíveis, sem ocultar uma leitura válida fora da região do alvo.
- Equalização de parafusos: fluxo de 6 ou 8 parafusos com sequência cruzada; esta tela usa o detector Dart de bateria.
- Sons de referência, onboarding, diagnósticos locais e exportação de logs.

O app não envia automaticamente áudio ou diagnósticos a um servidor.

## Estrutura

| Caminho | Conteúdo |
| --- | --- |
| `apps/mobile` | App Flutter, telas, captura de áudio e ponte Dart FFI |
| `apps/mobile/android/app/src/main/cpp/dsp_engine.cpp` | Motores C++ de bateria e cordas |
| `packages/dsp` | FFT, detectores Dart e conversão de frequência para nota |

As telas de cordas e afinação por nota usam C++ via FFI. O equalizador de parafusos usa `DrumPitchDetector` em Dart. Os cinco arquivos OGG em `apps/mobile/assets/audio` são reproduzidos como sons de referência.

## Desenvolvimento Android

Pré-requisitos: Flutter com Dart **3.13.7 ou posterior na série 3.x** (restrição de `packages/dsp/pubspec.yaml`), Android SDK, NDK e CMake. Para usar um aparelho, configure também o ADB. A configuração CMake compila `libdsp_engine.so` durante o build Android.

```bash
git clone https://github.com/Marcoferrera/Mirandatune.git
cd Mirandatune/apps/mobile
flutter pub get
flutter doctor
flutter devices
flutter run
```

Para gerar um APK de desenvolvimento:

```bash
flutter build apk --debug
```

**Não distribua o build de release atual.** A configuração em `apps/mobile/android/app/build.gradle.kts` ainda usa a chave de debug para o tipo `release`. A assinatura própria e os testes físicos são etapas pendentes antes da publicação.

## Testes

Execute cada bloco a partir da raiz do repositório.

```bash
cd packages/dsp
dart pub get
dart test
```

```bash
cd apps/mobile
flutter pub get
flutter test
```

O teste FFI em `packages/dsp/test/dsp_engine_native_test.dart` é ignorado quando `DSP_ENGINE_LIB` não está definido. Para executá-lo, compile `dsp_engine.cpp` como biblioteca compartilhada para o sistema local e informe o caminho absoluto da biblioteca. Exemplo no Linux, a partir da raiz do repositório:

```bash
g++ -std=c++11 -O2 -fPIC -shared apps/mobile/android/app/src/main/cpp/dsp_engine.cpp -o /tmp/libdsp_engine.so
DSP_ENGINE_LIB=/tmp/libdsp_engine.so python3 tools/check_native.py
cd packages/dsp
DSP_ENGINE_LIB=/tmp/libdsp_engine.so dart test test/dsp_engine_native_test.dart
```

No Windows, use uma DLL e defina `DSP_ENGINE_LIB` antes de rodar os testes. `tools/check_native.py` usa apenas a biblioteca padrão do Python e executa os casos sintéticos mesmo sem Flutter/Dart. A biblioteca também exporta `processStringBufferWithConfidence`, além de `processAudioBuffer` e `processStringBuffer`.

### Validação sintética registrada

O motor C++ foi compilado em Windows com GCC (`-std=c++11 -O2 -Wall -Wextra`) e exercitado com áudio sintético: **27/27 verificações passaram**. Um seno de 95 Hz em modo bumbo com alvo 65 Hz resultou em **94,1569 Hz** a 44,1 kHz; a mistura de 160 e 190 Hz com alvo 160 Hz resultou em **160,0807 Hz** a 22,05 kHz; ruído branco retornou zero em **60/60 blocos** (30 para bumbo e 30 para caixa). Dezoito tons puros de cordas, de 36,708 a 659,255 Hz, tiveram erro máximo de **0,34 cent**. Uma mistura A2+D3 deixou de gerar uma subfrequência falsa.

Esses números descrevem sinais sintéticos e o binário de teste em Windows. Ainda faltam validação no APK Android, gravações de instrumentos reais, latência medida e testes físicos com bateria.

## Próximas validações

1. Executar `dart test` e `flutter test` em ambiente com dependências instaladas e corrigir eventuais falhas.
2. Confirmar carregamento de `libdsp_engine.so`, permissões de microfone, pausa e retomada, troca rápida de presets e reprodução dos sons de referência no Android.
3. Medir cordas reais com força de ataque e afinações diferentes; medir bateria real por peça, tensão, centro e borda, com três batidas por posição.
4. Repetir o teste em outro aparelho Android, verificar acessibilidade e logs, medir latência com sinal gravado e configurar assinatura de release própria.

O registro histórico de configuração inicial está em `docs/history/RELATORIO_MARCO_FASE0.md`; ele não substitui o estado e as pendências descritos aqui.

## Licença

Consulte [LICENSE](LICENSE).

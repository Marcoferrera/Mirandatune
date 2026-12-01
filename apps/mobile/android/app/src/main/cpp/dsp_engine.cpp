#include <string>
#include <vector>
#include <cmath>
#include <complex>
#include <algorithm>

constexpr double kPi = 3.14159265358979323846;

#if defined(_WIN32)
#define DSP_EXPORT __declspec(dllexport)
#else
#define DSP_EXPORT __attribute__((visibility("default")))
#endif

void fft(std::vector<std::complex<double>>& a) {
    int n = a.size();
    for (int i = 1, j = 0; i < n; i++) {
        int bit = n >> 1;
        for (; j & bit; bit >>= 1) j ^= bit;
        j ^= bit;
        if (i < j) std::swap(a[i], a[j]);
    }
    for (int len = 2; len <= n; len <<= 1) {
        double ang = 2 * kPi / len * -1;
        std::complex<double> wlen(cos(ang), sin(ang));
        for (int i = 0; i < n; i += len) {
            std::complex<double> w(1);
            for (int j = 0; j < len / 2; j++) {
                std::complex<double> u = a[i + j];
                std::complex<double> v = a[i + j + len / 2] * w;
                a[i + j] = u + v;
                a[i + j + len / 2] = u - v;
                w *= wlen;
            }
        }
    }
}

extern "C" DSP_EXPORT double processAudioBuffer(
    double* buffer, 
    int length, 
    int sampleRate,
    int drumType,
    double targetHz
) {
    if (buffer == nullptr || length < 2048 || sampleRate <= 0) return 0.0;

    // 1. Achar o Onset (janela de 256 amostras para precisão)
    int onsetIndex = 0;
    double maxRms = 0.0;
    int hopSize = 256;
    for (int i = 0; i <= length - hopSize; i += hopSize) {
        double sum = 0.0;
        for (int j = 0; j < hopSize; j++) sum += buffer[i + j] * buffer[i + j];
        double rms = std::sqrt(sum / hopSize);
        if (rms > maxRms) { maxRms = rms; onsetIndex = i; }
    }
    if (maxRms < 0.01) return 0.0;

    // 2. Pular o estalo inicial e pegar exatamente 2048 amostras (com zero-padding)
    int fftSize = 2048;
    int startIndex = std::min(onsetIndex + 128, length - fftSize); // Pula o transiente de 128 amostras (aprox 6ms)

    std::vector<std::complex<double>> fftData(fftSize);
    for (int i = 0; i < fftSize; i++) {
        double val = 0.0;
        if (startIndex + i < length) {
            val = buffer[startIndex + i];
        }
        double hann = 0.5 * (1.0 - std::cos(2.0 * kPi * i / (fftSize - 1)));
        fftData[i] = std::complex<double>(val * hann, 0.0);
    }

    // 3. FFT
    fft(fftData);

    // 4. A faixa física da peça limita a busca. O alvo orienta apenas a escolha
    // entre picos plausíveis; não deve ocultar uma afinação distante.
    double minFreq = 40.0, maxFreq = 300.0;
    if (drumType == 0) { minFreq = 140.0; maxFreq = 260.0; }
    if (drumType == 1) { minFreq = 40.0;  maxFreq = 110.0; }
    if (drumType == 2) { minFreq = 110.0; maxFreq = 220.0; }
    if (drumType == 3) { minFreq = 90.0;  maxFreq = 180.0; }
    if (drumType == 4) { minFreq = 55.0;  maxFreq = 145.0; }

    double binWidth = (double)sampleRate / fftSize;
    int minBin = std::max(1, (int)std::ceil(minFreq / binWidth));
    int maxBin = std::min(fftSize / 2 - 2, (int)std::floor(maxFreq / binWidth));
    if (minBin > maxBin) return 0.0;

    double maxMag = 0.0;
    int peakBin = minBin;
    for (int i = minBin; i <= maxBin && i < fftSize / 2; i++) {
        double m = std::abs(fftData[i]);
        if (m > maxMag) { maxMag = m; peakBin = i; }
    }

    if (maxMag <= 1e-8) return 0.0;
    // 5. Proeminência tonal em todo o espectro: ruído branco não tem pico dominante.
    //    Relação pico/média medida: seno puro > 400x, ruído branco ~3x. Limiar 8.0 separa bem.
    double globalSumMag = 0.0;
    int halfBins = fftSize / 2;
    for (int i = 1; i < halfBins; i++) {
        double m = std::abs(fftData[i]);
        globalSumMag += m;
    }
    double globalMeanMag = globalSumMag / (double)(halfBins - 1);
    const double tonalRatio = 8.0;
    // Exige que o pico escolhido, e não um pico fora da faixa, seja tonal.
    if (globalMeanMag <= 0.0 || maxMag < tonalRatio * globalMeanMag) return 0.0;

    // Se houver vários picos relevantes, use o alvo para desempatar. Um pico
    // isolado longe do alvo permanece válido (por exemplo 95 Hz, alvo 65 Hz).
    if (std::isfinite(targetHz) && targetHz > 0.0) {
        const double minCandidateRatio = 0.25;
        double bestDistance = std::abs(peakBin * binWidth - targetHz);
        for (int i = minBin; i <= maxBin && i < halfBins; i++) {
            const double m = std::abs(fftData[i]);
            if (m < minCandidateRatio * maxMag || m < tonalRatio * globalMeanMag) continue;
            if (m < std::abs(fftData[i - 1]) || m < std::abs(fftData[i + 1])) continue;
            const double distance = std::abs(i * binWidth - targetHz);
            if (distance < bestDistance) {
                peakBin = i;
                bestDistance = distance;
            }
        }
    }

    // 6. Interpolação Parabólica
    double refinedBin = peakBin;
    if (peakBin > 0 && peakBin < fftSize / 2 - 1) {
        double alpha = std::abs(fftData[peakBin - 1]);
        double beta = std::abs(fftData[peakBin]);
        double gamma = std::abs(fftData[peakBin + 1]);
        double denominator = 2 * (2 * beta - gamma - alpha);
        if (denominator != 0) refinedBin = peakBin + (gamma - alpha) / denominator;
    }

    const double frequency = refinedBin * binWidth;
    return (frequency >= minFreq && frequency <= maxFreq) ? frequency : 0.0;
}

static double processStringBufferImpl(const double* buffer, int length,
                                     int sampleRate, double* confidence) {
    if (confidence != nullptr) *confidence = 0.0;
    if (buffer == nullptr || length <= 0 || sampleRate <= 0) return 0.0;

    // RMS para detectar silêncio
    double sumSq = 0.0;
    for (int i = 0; i < length; i++) sumSq += buffer[i] * buffer[i];
    double rms = std::sqrt(sumSq / (double)length);
    if (rms < 0.01) return 0.0;

    // Limites dinâmicos de frequência
    const double minFreq = 30.0;
    const double maxFreq = 1700.0;
    int tauMin = (int)std::floor((double)sampleRate / maxFreq);
    int tauMax = (int)std::ceil((double)sampleRate / minFreq);
    if (tauMin < 1) tauMin = 1;
    if (tauMax >= length / 2) tauMax = length / 2 - 1;
    if (tauMax <= tauMin) return 0.0;

    const int windowSize = length - tauMax;
    if (windowSize <= 0) return 0.0;

    // (a) Função de Diferença
    std::vector<double> diff(tauMax + 1, 0.0);
    for (int tau = tauMin; tau <= tauMax; tau++) {
        double sum = 0.0;
        for (int j = 0; j < windowSize; j++) {
            double d = buffer[j] - buffer[j + tau];
            sum += d * d;
        }
        diff[tau] = sum;
    }

    // (b) CMNDF
    std::vector<double> cmndf(tauMax + 1, 0.0);
    cmndf[0] = 1.0;
    double running = 0.0;
    for (int tau = 1; tau <= tauMax; tau++) {
        running += diff[tau];
        if (running <= 0.0) {
            cmndf[tau] = 1.0;
        } else {
            cmndf[tau] = diff[tau] * (double)tau / running;
        }
    }

    // (c) Limiar absoluto: primeiro mínimo local abaixo de 0.15
    const double threshold = 0.15;
    int tauEstimate = -1;
    for (int tau = tauMin; tau <= tauMax; tau++) {
        if (cmndf[tau] < threshold) {
            while (tau + 1 <= tauMax && cmndf[tau + 1] < cmndf[tau]) tau++;
            tauEstimate = tau;
            break;
        }
    }
    if (tauEstimate < 0) return 0.0;

    // (d) Interpolação parabólica
    double betterTau = (double)tauEstimate;
    if (tauEstimate > 0 && tauEstimate < tauMax) {
        double x0 = cmndf[tauEstimate - 1];
        double x1 = cmndf[tauEstimate];
        double x2 = cmndf[tauEstimate + 1];
        double denom = 2.0 * (2.0 * x1 - x2 - x0);
        if (denom != 0.0) {
            betterTau = (double)tauEstimate + (x2 - x0) / denom;
        }
    }
    if (betterTau <= 0.0) return 0.0;

    const double frequency = (double)sampleRate / betterTau;

    // Uma mistura de duas cordas pode ser periódica no maior divisor comum
    // das notas, mesmo sem haver energia nessa fundamental. Exige suporte
    // espectral na frequência encontrada, preservando harmônicos dominantes.
    double fundamentalMagnitude = 0.0;
    double maxHarmonicMagnitude = 0.0;
    for (int harmonic = 1; harmonic <= 4; harmonic++) {
        const double hz = frequency * harmonic;
        if (hz >= sampleRate / 2.0) break;
        double real = 0.0;
        double imaginary = 0.0;
        for (int i = 0; i < length; i++) {
            const double window = 0.5 * (1.0 - std::cos(2.0 * kPi * i / (length - 1)));
            const double phase = 2.0 * kPi * hz * i / sampleRate;
            real += buffer[i] * window * std::cos(phase);
            imaginary -= buffer[i] * window * std::sin(phase);
        }
        const double magnitude = std::hypot(real, imaginary);
        if (harmonic == 1) fundamentalMagnitude = magnitude;
        else maxHarmonicMagnitude = std::max(maxHarmonicMagnitude, magnitude);
    }
    if (maxHarmonicMagnitude > 0.0 &&
        fundamentalMagnitude < 0.15 * maxHarmonicMagnitude) return 0.0;

    if (confidence != nullptr) {
        *confidence = std::max(0.0, std::min(1.0, 1.0 - cmndf[tauEstimate]));
    }
    return frequency;
}

extern "C" DSP_EXPORT double processStringBuffer(
    const double* buffer, int length, int sampleRate) {
    return processStringBufferImpl(buffer, length, sampleRate, nullptr);
}

extern "C" DSP_EXPORT double processStringBufferWithConfidence(
    const double* buffer, int length, int sampleRate, double* confidence) {
    return processStringBufferImpl(buffer, length, sampleRate, confidence);
}

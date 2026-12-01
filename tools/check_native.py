import ctypes
import math
import os
import random
from pathlib import Path

if 'DSP_ENGINE_LIB' not in os.environ:
    raise SystemExit('Defina DSP_ENGINE_LIB com o caminho da biblioteca compilada.')
library = ctypes.CDLL(str(Path(os.environ['DSP_ENGINE_LIB']).resolve()))
double_pointer = ctypes.POINTER(ctypes.c_double)
drum = library.processAudioBuffer
drum.argtypes = [double_pointer, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_double]
drum.restype = ctypes.c_double
strings = library.processStringBuffer
strings.argtypes = [double_pointer, ctypes.c_int, ctypes.c_int]
strings.restype = ctypes.c_double

def run(function, signal, sample_rate, *args):
    buffer = (ctypes.c_double * len(signal))(*signal)
    return function(buffer, len(signal), sample_rate, *args)

def sine(hz, sample_rate, duration=1.0, amp=0.5):
    return [amp * math.sin(2 * math.pi * hz * i / sample_rate)
            for i in range(int(sample_rate * duration))]

checks = []
def check(name, value, expected, tolerance):
    passed = abs(value - expected) <= tolerance
    checks.append(passed)
    print(f'{name}: {value:.4f} Hz (expected {expected:.4f} +/- {tolerance}; {"PASS" if passed else "FAIL"})')

check('95 Hz kick target 65', run(drum, sine(95, 44100), 44100, 1, 65), 95, 1)
check('95 Hz kick no target', run(drum, sine(95, 44100), 44100, 1, 0), 95, 1)
check('60 Hz kick target 65', run(drum, sine(60, 44100), 44100, 1, 65), 60, 5)
check('150 Hz snare', run(drum, sine(150, 44100), 44100, 0, 0), 150, 1)
mixed = [0.3 * math.sin(2 * math.pi * 160 * i / 22050) +
         0.5 * math.sin(2 * math.pi * 190 * i / 22050) for i in range(22050)]
check('160+190 Hz tom target 160', run(drum, mixed, 22050, 2, 160), 160, 8)
for drum_type, target in [(1, 65), (0, 100)]:
    nonzero = []
    for seed in range(30):
        rng = random.Random(seed + drum_type * 1000)
        noise = [rng.uniform(-0.5, 0.5) for _ in range(44100)]
        value = run(drum, noise, 44100, drum_type, target)
        if value != 0:
            nonzero.append((seed, value))
    passed = not nonzero
    checks.append(passed)
    print(f'noise drum {drum_type}: {30-len(nonzero)}/30 zero; {"PASS" if passed else "FAIL"}; nonzero={nonzero}')
for hz in [36.708, 41.203, 55.0, 73.416, 82.407, 98.0,
           110.0, 146.832, 196.0, 246.942, 261.626, 293.665,
           329.628, 392.0, 440.0, 493.883, 587.330, 659.255]:
    value = run(strings, sine(hz, 22050), 22050)
    cents = 1200 * math.log2(value / hz) if value > 0 else float('inf')
    passed = abs(cents) <= 2
    checks.append(passed)
    print(f'string {hz} Hz: {value:.4f} Hz, {cents:.3f} cents; {"PASS" if passed else "FAIL"}')
rate = 22050
times = [i/rate for i in range(rate)]
harmonic = [0.2*math.sin(2*math.pi*82.407*t) +
            0.6*math.sin(2*math.pi*164.814*t) for t in times]
check('string E2 strong harmonic', run(strings, harmonic, rate), 82.407, 0.5)
two_strings = [0.4*math.sin(2*math.pi*110*t) +
               0.4*math.sin(2*math.pi*146.832*t) for t in times]
check('two strings avoid false subfrequency', run(strings, two_strings, rate), 0, 0)
print(f'TOTAL {sum(checks)}/{len(checks)} passed')
raise SystemExit(0 if all(checks) else 1)

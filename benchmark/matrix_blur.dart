import 'support/comparison.dart';

// 2D separable 5-tap Gaussian blur + Sobel edge energy on a flat List<double>.
// dart compile exe benchmark/matrix_blur.dart -o .dart_tool/matrix_blur.exe
// .dart_tool/matrix_blur.exe [rounds] [samples]
const _source = r'''
int main(int rounds) {
  const w = 48;
  const h = 48;
  final n = w * h;
  final src = List<double>.filled(n, 0.0);
  final tmp = List<double>.filled(n, 0.0);
  final dst = List<double>.filled(n, 0.0);

  for (var y = 0; y < h; y++) {
    final row = y * w;
    for (var x = 0; x < w; x++) {
      src[row + x] = ((x * 17 + y * 31) % 256) / 255.0;
    }
  }

  var checksum = 0;
  for (var r = 0; r < rounds; r++) {
    // Horizontal 5-tap blur: [1, 4, 6, 4, 1] / 16
    for (var y = 0; y < h; y++) {
      final row = y * w;
      for (var x = 2; x < w - 2; x++) {
        final idx = row + x;
        tmp[idx] = (src[idx - 2] +
                4.0 * src[idx - 1] +
                6.0 * src[idx] +
                4.0 * src[idx + 1] +
                src[idx + 2]) *
            0.0625;
      }
    }

    // Vertical 5-tap blur
    for (var y = 2; y < h - 2; y++) {
      final row = y * w;
      for (var x = 2; x < w - 2; x++) {
        final idx = row + x;
        dst[idx] = (tmp[idx - 2 * w] +
                4.0 * tmp[idx - w] +
                6.0 * tmp[idx] +
                4.0 * tmp[idx + w] +
                tmp[idx + 2 * w]) *
            0.0625;
      }
    }

    // Sobel edge energy accumulation
    var energy = 0.0;
    for (var y = 3; y < h - 3; y++) {
      final row = y * w;
      for (var x = 3; x < w - 3; x++) {
        final idx = row + x;
        final gx = -dst[idx - w - 1] +
            dst[idx - w + 1] -
            2.0 * dst[idx - 1] +
            2.0 * dst[idx + 1] -
            dst[idx + w - 1] +
            dst[idx + w + 1];
        final gy = -dst[idx - w - 1] -
            2.0 * dst[idx - w] -
            dst[idx - w + 1] +
            dst[idx + w - 1] +
            2.0 * dst[idx + w] +
            dst[idx + w + 1];
        energy += gx * gx + gy * gy;
      }
    }

    // Perturb a few pixels for the next round
    src[(r * 13) % n] = dst[(r * 29) % n];
    checksum += (energy * 1000.0).truncate();
  }
  return checksum;
}
''';

void main(List<String> args) => runComparison(
  args,
  name: 'matrix_blur',
  source: _source,
  parameter: 'rounds',
  unit: 'round',
  iterations: 60,
  warmupIterations: 5,
);

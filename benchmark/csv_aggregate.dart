import 'support/comparison.dart';

// Parse CSV telemetry rows, aggregate metrics by service+region, and sort top
// groups with a custom comparator closure.
// dart compile exe benchmark/csv_aggregate.dart -o .dart_tool/csv_aggregate.exe
// .dart_tool/csv_aggregate.exe [rounds] [samples]
const _source = r'''
class Stats {
  Stats(this.key);
  final String key;
  int count = 0;
  int totalMs = 0;
  int maxMs = 0;
  int errors = 0;
}

List<String> buildRows(int n) {
  final services = <String>['auth', 'billing', 'search', 'feed', 'media', 'edge'];
  final regions = <String>['us-east', 'us-west', 'eu-west', 'ap-south'];
  final rows = <String>[];
  var seed = 1337;
  for (var i = 0; i < n; i++) {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    final svc = services[seed % services.length];
    final reg = regions[(seed >> 4) % regions.length];
    final status = ((seed >> 8) % 17 == 0) ? 500 : 200;
    final latency = 5 + ((seed >> 11) % 240);
    final bytes = 128 + ((seed >> 15) % 4096);
    rows.add('$svc,$reg,$status,$latency,$bytes');
  }
  return rows;
}

int main(int rounds) {
  final rows = buildRows(120);
  var checksum = 0;
  for (var r = 0; r < rounds; r++) {
    final groups = <String, Stats>{};
    for (var i = 0; i < rows.length; i++) {
      final line = rows[i];
      final c1 = line.indexOf(',');
      final c2 = line.indexOf(',', c1 + 1);
      final c3 = line.indexOf(',', c2 + 1);
      final c4 = line.indexOf(',', c3 + 1);
      final key = line.substring(0, c2);
      final status = int.parse(line.substring(c2 + 1, c3));
      final latency = int.parse(line.substring(c3 + 1, c4));

      var s = groups[key];
      if (s == null) {
        s = Stats(key);
        groups[key] = s;
      }
      s.count += 1;
      s.totalMs += latency;
      if (latency > s.maxMs) s.maxMs = latency;
      if (status >= 500) s.errors += 1;
    }

    final list = <Stats>[];
    for (final v in groups.values) {
      list.add(v);
    }
    list.sort((a, b) {
      final diff = b.totalMs - a.totalMs;
      if (diff != 0) return diff;
      return a.key.compareTo(b.key);
    });

    for (var j = 0; j < 5 && j < list.length; j++) {
      final s = list[j];
      checksum += s.totalMs + s.maxMs * 3 + s.errors * 17 + s.count;
    }
  }
  return checksum;
}
''';

void main(List<String> args) => runComparison(
  args,
  name: 'csv_aggregate',
  source: _source,
  parameter: 'rounds',
  unit: 'round',
  iterations: 400,
  warmupIterations: 20,
);

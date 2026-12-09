/// Everything in the estate that runs on a clock (the Schedules destination): every CronJob the
/// cluster holds and every Dagster schedule, as the ops service reads them (`GET /schedules`,
/// `QuantlaySchedulesV1`). Off the live service the destination shows [ScheduleBoard.sampleAt] and
/// says so.
library;

/// One run of a schedule: the Job (or Dagster run) and how it ended.
class ScheduleRun {
  const ScheduleRun({required this.job, required this.status, this.startedAt, this.finishedAt, this.url});
  final String job;

  /// SUCCEEDED / FAILED / RUNNING (Kubernetes), SUCCESS / FAILURE / STARTED / … (Dagster).
  final String status;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final String? url;

  bool get failed => const {'FAILED', 'FAILURE', 'CANCELED'}.contains(status);
  bool get running => const {'RUNNING', 'STARTED', 'STARTING', 'QUEUED'}.contains(status);
  Duration? get took => startedAt == null || finishedAt == null ? null : finishedAt!.difference(startedAt!);

  factory ScheduleRun.fromJson(Map<String, dynamic> j) => ScheduleRun(
        job: j['job']?.toString() ?? '',
        status: j['status']?.toString().toUpperCase() ?? '',
        startedAt: _at(j['startedAt']),
        finishedAt: _at(j['finishedAt']),
        url: j['url']?.toString(),
      );
}

DateTime? _at(Object? v) => v is num ? DateTime.fromMillisecondsSinceEpoch((v * 1000).round(), isUtc: true) : null;

/// One schedule: a CronJob (`source: kubernetes`) or a Dagster schedule (`source: dagster`).
class ScheduleRow {
  const ScheduleRow({
    required this.id,
    required this.source,
    required this.name,
    required this.namespace,
    required this.schedule,
    this.location,
    this.timezone = 'UTC',
    this.words = '',
    this.suspended = false,
    this.nextAt,
    this.lastSuccessAt,
    this.active = 0,
    this.runs = const [],
    this.last,
    this.concurrency,
    this.image,
    this.managed = false,
  });

  final String id;
  final String source;
  final String name;
  final String namespace;

  /// A Dagster schedule's code location.
  final String? location;
  final String schedule;
  final String timezone;

  /// The schedule in words ("daily at 01:00"), when it has a common shape.
  final String words;
  final bool suspended;
  final DateTime? nextAt;
  final DateTime? lastSuccessAt;
  final int active;
  final List<ScheduleRun> runs;
  final String? last;
  final String? concurrency;
  final String? image;
  final bool managed;

  bool get dagster => source == 'dagster';
  bool get failing => runs.isNotEmpty ? runs.first.failed : const {'FAILED', 'FAILURE'}.contains(last);
  String get cadence => words.isNotEmpty ? words : schedule;
  String get where => dagster ? 'Dagster · ${location ?? ''}' : namespace;

  factory ScheduleRow.fromJson(Map<String, dynamic> j) => ScheduleRow(
        id: j['id']?.toString() ?? '${j['namespace']}/${j['name']}',
        source: j['source']?.toString() ?? 'kubernetes',
        name: j['name']?.toString() ?? '',
        namespace: j['namespace']?.toString() ?? '',
        location: j['location']?.toString(),
        schedule: j['schedule']?.toString() ?? '',
        timezone: j['timezone']?.toString() ?? 'UTC',
        words: j['words']?.toString() ?? '',
        suspended: j['suspended'] == true,
        nextAt: _at(j['nextAt']),
        lastSuccessAt: _at(j['lastSuccessAt']),
        active: (j['active'] as num?)?.round() ?? 0,
        runs: [for (final r in j['runs'] as List? ?? const []) if (r is Map) ScheduleRun.fromJson(r.cast<String, dynamic>())],
        last: j['last']?.toString().toUpperCase(),
        concurrency: j['concurrency']?.toString(),
        image: j['image']?.toString(),
        managed: j['managed'] == true,
      );
}

/// The whole destination's data.
class ScheduleBoard {
  const ScheduleBoard({required this.rows, required this.at, this.sample = false});
  final List<ScheduleRow> rows;
  final DateTime at;
  final bool sample;

  static const String contract = 'QuantlaySchedulesV1';

  static ScheduleBoard? fromJson(Object? j) {
    if (j is! Map || j['object'] != contract) return null;
    return ScheduleBoard(
      rows: [for (final r in j['rows'] as List? ?? const []) if (r is Map) ScheduleRow.fromJson(r.cast<String, dynamic>())],
      at: _at(j['now']) ?? DateTime.now().toUtc(),
    );
  }

  int get suspended => rows.where((r) => r.suspended).length;
  int get failing => rows.where((r) => r.failing).length;
  int nextDay(DateTime now) => rows.where((r) => r.nextAt != null && r.nextAt!.difference(now) <= const Duration(hours: 24)).length;

  /// A sample shaped like the estate's own schedules, for the console off the live service.
  static ScheduleBoard sampleAt(DateTime now) {
    DateTime t(int minutes) => now.add(Duration(minutes: minutes));
    ScheduleRun run(String job, String status, int minutesAgo, int took) =>
        ScheduleRun(job: job, status: status, startedAt: t(-minutesAgo), finishedAt: status == 'RUNNING' ? null : t(-minutesAgo + took));
    return ScheduleBoard(sample: true, at: now, rows: [
      ScheduleRow(id: 'quantlay/odds-refresh', source: 'kubernetes', name: 'odds-refresh', namespace: 'quantlay', schedule: '*/10 * * * *', words: 'every 10 minutes', nextAt: t(4), managed: true,
          runs: [run('odds-refresh-29341', 'SUCCEEDED', 6, 1), run('odds-refresh-29340', 'SUCCEEDED', 16, 1), run('odds-refresh-29339', 'SUCCEEDED', 26, 1)]),
      ScheduleRow(id: 'dagster:quantlay-lab/ingest_hourly', source: 'dagster', name: 'ingest_hourly', namespace: 'ml', location: 'quantlay-lab', schedule: '0 * * * *', words: 'hourly at :00', nextAt: t(33),
          runs: [run('a81f02c4', 'SUCCESS', 27, 4), run('77c1d9e0', 'SUCCESS', 87, 5)]),
      ScheduleRow(id: 'datalake/sources-poller', source: 'kubernetes', name: 'sources-poller', namespace: 'datalake', schedule: '15 */6 * * *', words: 'every 6 hours at :15', nextAt: t(105), managed: true,
          runs: [run('sources-poller-29340', 'FAILED', 255, 3), run('sources-poller-29339', 'SUCCEEDED', 615, 3)]),
      ScheduleRow(id: 'nemo-gym/dataset-fetch', source: 'kubernetes', name: 'dataset-fetch', namespace: 'nemo-gym', schedule: '0 2 * * *', words: 'daily at 02:00', nextAt: t(18 * 60 + 30), managed: true,
          runs: [run('dataset-fetch-29339', 'SUCCEEDED', 330, 42)]),
      ScheduleRow(id: 'shared-services/openbao-snapshot', source: 'kubernetes', name: 'openbao-snapshot', namespace: 'shared-services', schedule: '30 3 * * *', words: 'daily at 03:30', nextAt: t(20 * 60), managed: true,
          runs: [run('openbao-snapshot-29338', 'SUCCEEDED', 240, 1)]),
      ScheduleRow(id: 'dagster:quantmodel/weekly_refit', source: 'dagster', name: 'weekly_refit', namespace: 'ml', location: 'quantmodel', schedule: '0 3 * * 0', words: 'Sundays at 03:00', nextAt: t(5 * 24 * 60)),
      const ScheduleRow(id: 'nemo-gym/lora-sft-lightning', source: 'kubernetes', name: 'lora-sft-lightning', namespace: 'nemo-gym', schedule: '0 1 * * *', words: 'daily at 01:00', suspended: true, managed: true),
      const ScheduleRow(id: 'nemo-gym/lora-sft-omni', source: 'kubernetes', name: 'lora-sft-omni', namespace: 'nemo-gym', schedule: '0 1 * * *', words: 'daily at 01:00', suspended: true, managed: true),
    ]);
  }
}

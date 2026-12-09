/// The estate: one object with everything the console draws. `EstateData.fixtures` is the
/// board's sample estate (values simulated, as every map caption says); `EstateData.current`
/// is what the console shows and is replaced by the live reader (`LiveEstate`) when the ops
/// service answers. Static members read `current`, so every widget follows the swap.
library;

import 'dart:ui' show Rect, Size;

/// One reading per node: throughput, p99, errors, saturation. A reading the service did not
/// measure comes down as JSON null: its `…Known` flag is false, it draws as "—", raises no alert
/// and adds no weight to the lens contours.
class Reading {
  const Reading({required this.thr, required this.p99, required this.err, required this.sat, this.breakerOpen = false, this.thrKnown = true, this.p99Known = true, this.errKnown = true, this.satKnown = true, this.headline, this.headlineKnown = false});
  final double thr;
  final int p99;
  final double err;
  final double sat;
  final bool breakerOpen;
  final bool thrKnown;
  final bool p99Known;
  final bool errKnown;
  final bool satKnown;

  /// `reading.headline: {label, value}`: the one reading worth drawing on the glyph; null when
  /// the service sent none worth drawing. [headlineKnown] says the service sent the key at all:
  /// without it the map keeps the four station readings.
  final (String label, String value)? headline;
  final bool headlineKnown;

  bool get p99Bad => p99Known && p99 > 400;
  bool get errBad => errKnown && err > 1;
  bool get satBad => satKnown && sat > 0.9;

  factory Reading.fromJson(Map<String, dynamic> j) => Reading(
        thr: (j['thr'] as num?)?.toDouble() ?? 0,
        p99: (j['p99'] as num?)?.round() ?? 0,
        err: (j['err'] as num?)?.toDouble() ?? 0,
        sat: (j['sat'] as num?)?.toDouble() ?? 0,
        breakerOpen: j['breakerOpen'] == true,
        thrKnown: j['thr'] is num,
        p99Known: j['p99'] is num,
        errKnown: j['err'] is num,
        satKnown: j['sat'] is num,
        headline: headlineFromJson(j['headline']),
        headlineKnown: j.containsKey('headline'),
      );

  /// `{label, value}` → (label, value as words); null for anything else or a null value.
  static (String, String)? headlineFromJson(Object? h) {
    if (h is! Map) return null;
    final Object? label = h['label'], value = h['value'];
    if (label == null || value == null) return null;
    final String words = value is num ? (value == value.roundToDouble() ? value.round().toString() : value.toStringAsFixed(2)) : value.toString();
    if (words.isEmpty) return null;
    return (label.toString(), words);
  }

  /// The alert tuples: [chip text, sentence]. Empty when within objective.
  List<(String, String)> alerts(String type) {
    final List<(String, String)> out = [];
    if (breakerOpen) out.add(('BREAKER OPEN · FAILING FAST', 'breaker open, failing fast'));
    if (errBad) out.add(('ERRORS ${err.toStringAsFixed(1)}% · OBJECTIVE 1%', 'errors at ${err.toStringAsFixed(1)}% against a 1% objective'));
    if (p99Bad && type != 'DATA PLATFORM') out.add(('P99 $p99 MS · OBJECTIVE 400 MS', 'p99 at $p99 ms against 400 ms'));
    if (satBad) out.add(('SATURATED ${(sat * 100).round()}%', 'saturated at ${(sat * 100).round()}%'));
    return out;
  }
}

class Slo {
  const Slo(this.success, this.p99, {this.text, this.budgetLeft, this.burn});
  final double success;
  final int? p99;

  /// Live: the objective's words, the 30-day budget left (0..1) and the burn rate, from Prometheus.
  final String? text;
  final double? budgetLeft;
  final double? burn;

  String get objective => text ?? (p99 == null ? '$success% of requests succeed' : '$success% of requests succeed, p99 under $p99 ms');
  bool get measured => budgetLeft != null;

  factory Slo.fromJson(Map<String, dynamic> j) => Slo(99.0, null, text: j['objective']?.toString(), budgetLeft: (j['budgetLeft'] as num?)?.toDouble(), burn: (j['burn'] as num?)?.toDouble());
}

class Fleet {
  const Fleet(this.size, this.what, {this.bad = 0});
  final int size;
  final String what;
  final int bad;
  factory Fleet.fromJson(Map<String, dynamic> j) => Fleet((j['size'] as num?)?.round() ?? 1, j['what']?.toString() ?? '', bad: (j['bad'] as num?)?.round() ?? 0);
}

/// A step of a node's runbook: READ, ACTION or PR, with the operator's action key when it has one.
class RunbookStep {
  const RunbookStep(this.step, this.kind, {this.action});
  final String step;
  final String kind;
  final String? action;
  factory RunbookStep.fromJson(Map<String, dynamic> j) => RunbookStep(j['step']?.toString() ?? '', j['kind']?.toString() ?? 'READ', action: actionKind(j['action']));

  /// The operator's action key from `action: {kind}` (the service) or a bare string.
  static String? actionKind(Object? action) {
    if (action is Map) return action['kind']?.toString();
    if (action is String && action.isNotEmpty) return action;
    return null;
  }
}

/// The Kubernetes workload behind a node, when it has one.
class Workload {
  const Workload({required this.kind, required this.namespace, required this.name, this.container});
  final String kind;
  final String namespace;
  final String name;
  final String? container;
  factory Workload.fromJson(Map<String, dynamic> j) => Workload(kind: j['kind']?.toString() ?? 'deployment', namespace: j['namespace']?.toString() ?? '', name: j['name']?.toString() ?? '', container: j['container']?.toString());
}

// ---- words for numbers the pod connection reads ----

/// A clock reading (`HH:MM`, or `HH:MM:SS` with [seconds]) in local time from an epoch in
/// seconds or an ISO stamp; `—` when there is none.
String clockWords(Object? at, {bool seconds = false}) {
  DateTime? t;
  if (at is num) {
    t = DateTime.fromMillisecondsSinceEpoch((at * 1000).round(), isUtc: true).toLocal();
  } else if (at is String && at.isNotEmpty) {
    t = DateTime.tryParse(at)?.toLocal();
  }
  if (t == null) return '—';
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)}${seconds ? ':${two(t.second)}' : ''}';
}

/// Bytes as the console says them, in decimal units: `512 B`, `3.4 MB`, `1.2 GB`, `4.0 TB`; `—`
/// for none.
String bytesWords(num? bytes) {
  if (bytes == null) return '—';
  if (bytes < 1000) return '${bytes.round()} B';
  if (bytes < 1e6) return '${(bytes / 1e3).toStringAsFixed(bytes < 1e4 ? 1 : 0)} kB';
  if (bytes < 1e9) return '${(bytes / 1e6).toStringAsFixed(bytes < 1e7 ? 1 : 0)} MB';
  if (bytes < 1e12) return '${(bytes / 1e9).toStringAsFixed(1)} GB';
  return '${(bytes / 1e12).toStringAsFixed(1)} TB';
}

/// Seconds as an age: `42s`, `12m`, `3h 10m`, `4d 2h`; `—` for none.
String ageWords(num? seconds) {
  if (seconds == null) return '—';
  final int s = seconds.round();
  if (s < 60) return '${s}s';
  if (s < 3600) return '${s ~/ 60}m';
  if (s < 86400) return '${s ~/ 3600}h ${(s % 3600) ~/ 60}m';
  return '${s ~/ 86400}d ${(s % 86400) ~/ 3600}h';
}

/// CPU in millicores: `120m` under a core, `2.5` cores above; `—` for none.
String cpuWords(num? millis) {
  if (millis == null) return '—';
  if (millis < 1000) return '${millis.round()}m';
  return (millis / 1000).toStringAsFixed(1);
}

/// A container's state or last state: `running | waiting | terminated`, the reason, the message.
class ContainerState {
  const ContainerState({required this.kind, this.reason, this.message, this.exitCode, this.since});
  final String kind;
  final String? reason;
  final String? message;
  final int? exitCode;
  final String? since;

  static ContainerState? fromJson(Object? j) => j is Map
      ? ContainerState(kind: j['kind']?.toString() ?? '', reason: j['reason']?.toString(), message: j['message']?.toString(), exitCode: (j['exitCode'] as num?)?.round(), since: j['since']?.toString())
      : null;

  /// `running`, `waiting · CrashLoopBackOff`, `terminated · Error (1)`.
  String get words => [kind, if (reason case final String r when r.isNotEmpty) r, if (exitCode case final int code) '($code)'].join(' · ');
}

/// CPU millicores and memory bytes, as requested, limited or used.
class ResourceAmounts {
  const ResourceAmounts({this.cpuMillis, this.memBytes});
  final num? cpuMillis;
  final num? memBytes;
  factory ResourceAmounts.fromJson(Object? j) => j is Map ? ResourceAmounts(cpuMillis: j['cpuMillis'] as num?, memBytes: j['memBytes'] as num?) : const ResourceAmounts();
}

/// One container of a pod.
class ContainerRow {
  const ContainerRow({required this.name, this.image, this.imageID, required this.ready, required this.restarts, this.state, this.lastState, this.requests = const ResourceAmounts(), this.limits = const ResourceAmounts(), this.usage = const ResourceAmounts()});
  final String name;
  final String? image;
  final String? imageID;
  final bool ready;
  final int restarts;
  final ContainerState? state;
  final ContainerState? lastState;
  final ResourceAmounts requests;
  final ResourceAmounts limits;
  final ResourceAmounts usage;

  factory ContainerRow.fromJson(Map<String, dynamic> j) => ContainerRow(
        name: j['name']?.toString() ?? '',
        image: j['image']?.toString(),
        imageID: j['imageID']?.toString(),
        ready: j['ready'] == true,
        restarts: (j['restarts'] as num?)?.round() ?? 0,
        state: ContainerState.fromJson(j['state']),
        lastState: ContainerState.fromJson(j['lastState']),
        requests: ResourceAmounts.fromJson(j['requests']),
        limits: ResourceAmounts.fromJson(j['limits']),
        usage: ResourceAmounts.fromJson(j['usage']),
      );
}

/// One pod of a workload, as `/k8s/workload` serves it (worst first).
class PodRow {
  const PodRow({
    required this.name,
    this.node,
    this.ip,
    this.hostIP,
    this.phase,
    required this.ready,
    this.qos,
    this.startTime,
    this.ageSeconds,
    required this.restarts,
    this.lastReason,
    this.lastReasonAt,
    this.deleting = false,
    this.conditions = const {},
    this.containers = const [],
    this.initContainers = const [],
  });

  final String name;
  final String? node;
  final String? ip;
  final String? hostIP;
  final String? phase;
  final bool ready;
  final String? qos;
  final String? startTime;
  final num? ageSeconds;
  final int restarts;
  final String? lastReason;
  final String? lastReasonAt;
  final bool deleting;
  final Map<String, String> conditions;
  final List<ContainerRow> containers;
  final List<ContainerRow> initContainers;

  factory PodRow.fromJson(Map<String, dynamic> j) => PodRow(
        name: j['name']?.toString() ?? '',
        node: j['node']?.toString(),
        ip: j['ip']?.toString(),
        hostIP: j['hostIP']?.toString(),
        phase: j['phase']?.toString(),
        ready: j['ready'] == true,
        qos: j['qos']?.toString(),
        startTime: j['startTime']?.toString(),
        ageSeconds: j['ageSeconds'] as num?,
        restarts: (j['restarts'] as num?)?.round() ?? 0,
        lastReason: j['lastReason']?.toString(),
        lastReasonAt: j['lastReasonAt']?.toString(),
        deleting: j['deleting'] == true,
        conditions: {for (final e in ((j['conditions'] as Map?) ?? const {}).entries) e.key.toString(): e.value?.toString() ?? ''},
        containers: [for (final c in (j['containers'] as List? ?? const [])) if (c is Map) ContainerRow.fromJson(c.cast<String, dynamic>())],
        initContainers: [for (final c in (j['initContainers'] as List? ?? const [])) if (c is Map) ContainerRow.fromJson(c.cast<String, dynamic>())],
      );

  /// Not ready, not running, or going away.
  bool get bad => !ready || deleting || (phase != null && phase != 'Running' && phase != 'Succeeded');

  /// `2/2` ready containers.
  String get readyWords => '${containers.where((c) => c.ready).length}/${containers.length}';
  num? get cpuMillis => _sum([for (final c in containers) c.usage.cpuMillis]);
  num? get memBytes => _sum([for (final c in containers) c.usage.memBytes]);
  String get age => ageWords(ageSeconds);
  String get cpu => cpuWords(cpuMillis);
  String get mem => bytesWords(memBytes);

  /// Every container name the logs can read: containers first, then init containers.
  List<String> get containerNames => [for (final c in containers) c.name, for (final c in initContainers) c.name];

  static num? _sum(List<num?> values) {
    final List<num> known = [for (final v in values) ?v];
    return known.isEmpty ? null : known.fold<num>(0, (a, b) => a + b);
  }
}

/// A ReplicaSet revision of a Deployment: the images, the release, the replicas it holds.
class WorkloadRevision {
  const WorkloadRevision({required this.revision, this.replicaSet, this.images = const [], this.release, this.replicas = 0, this.created, this.current = false});
  final int revision;
  final String? replicaSet;
  final List<String> images;
  final String? release;
  final int replicas;
  final String? created;
  final bool current;

  factory WorkloadRevision.fromJson(Map<String, dynamic> j) => WorkloadRevision(
        revision: (j['revision'] as num?)?.round() ?? 0,
        replicaSet: j['replicaSet']?.toString(),
        images: [for (final i in (j['images'] as List? ?? const [])) i.toString()],
        release: j['release']?.toString(),
        replicas: (j['replicas'] as num?)?.round() ?? 0,
        created: j['created']?.toString(),
        current: j['current'] == true,
      );

  /// `rev 12 · web@c675c2d8` or `rev 12 · registry.local/x@sha256:…`.
  String get words => 'rev $revision · ${release ?? (images.isEmpty ? '—' : images.first.split('/').last)}${current ? ' · current' : ''}';
}

/// One image a workload runs: the container, the reference, the digest, whether it is pinned.
class WorkloadImage {
  const WorkloadImage({required this.container, this.image, this.digest, this.pinned = false});
  final String container;
  final String? image;
  final String? digest;
  final bool pinned;
  factory WorkloadImage.fromJson(Map<String, dynamic> j) => WorkloadImage(container: j['container']?.toString() ?? '', image: j['image']?.toString(), digest: j['digest']?.toString(), pinned: j['pinned'] == true);
}

/// A workload condition (`Available`, `Progressing`, …).
class WorkloadCondition {
  const WorkloadCondition({required this.type, required this.status, this.reason, this.since});
  final String type;
  final String status;
  final String? reason;
  final String? since;
  factory WorkloadCondition.fromJson(Map<String, dynamic> j) => WorkloadCondition(type: j['type']?.toString() ?? '', status: j['status']?.toString() ?? '', reason: j['reason']?.toString(), since: j['since']?.toString());
}

/// A Service's endpoints among the workload's pods.
class EndpointRow {
  const EndpointRow({required this.service, this.ready = const [], this.notReady = const []});
  final String service;
  final List<String> ready;
  final List<String> notReady;
  factory EndpointRow.fromJson(Map<String, dynamic> j) => EndpointRow(service: j['service']?.toString() ?? '', ready: [for (final ip in (j['ready'] as List? ?? const [])) ip.toString()], notReady: [for (final ip in (j['notReady'] as List? ?? const [])) ip.toString()]);
}

/// A PersistentVolumeClaim the workload mounts.
class PvcRow {
  const PvcRow({required this.name, this.phase, this.storage, this.storageClass, this.mountedBy = const []});
  final String name;
  final String? phase;
  final String? storage;
  final String? storageClass;
  final List<String> mountedBy;
  factory PvcRow.fromJson(Map<String, dynamic> j) => PvcRow(name: j['name']?.toString() ?? '', phase: j['phase']?.toString(), storage: j['storage']?.toString(), storageClass: j['class']?.toString(), mountedBy: [for (final p in (j['mountedBy'] as List? ?? const [])) p.toString()]);
}

/// A Kubernetes event, newest first as served: the time, Normal or Warning, the reason, the
/// object and the message.
class EventRow {
  const EventRow({this.at, this.type, this.reason, this.object, this.message = '', this.count = 1});
  final String? at;
  final String? type;
  final String? reason;
  final String? object;
  final String message;
  final int count;

  factory EventRow.fromJson(Map<String, dynamic> j) => EventRow(at: j['at']?.toString(), type: j['type']?.toString(), reason: j['reason']?.toString(), object: j['object']?.toString(), message: j['message']?.toString() ?? '', count: (j['count'] as num?)?.round() ?? 1);

  bool get warning => type == 'Warning';
  String get clock => clockWords(at);

  /// `09:14 BackOff · Back-off restarting failed container (×3)`.
  String get line => '$clock ${reason ?? type ?? ''} · $message${count > 1 ? ' (×$count)' : ''}';
}

/// `GET /k8s/workload`: the workload behind a node with its revisions, pods, endpoints, PVCs
/// and events, from the watcher's retained snapshot.
class WorkloadDetail {
  const WorkloadDetail({
    required this.kind,
    required this.namespace,
    required this.name,
    this.at,
    this.snapshotAt,
    this.generation = 0,
    this.observedGeneration = 0,
    this.wanted = 0,
    this.ready = 0,
    this.updated = 0,
    this.available = 0,
    this.strategy,
    this.maxSurge,
    this.maxUnavailable,
    this.selector = const {},
    this.release,
    this.managed = true,
    this.manifest,
    this.revision,
    this.images = const [],
    this.conditions = const [],
    this.node,
    this.revisions = const [],
    this.pods = const [],
    this.endpoints = const [],
    this.pvcs = const [],
    this.events = const [],
  });

  final String kind;
  final String namespace;
  final String name;
  final num? at;
  final Object? snapshotAt;
  final int generation;
  final int observedGeneration;
  final int wanted;
  final int ready;
  final int updated;
  final int available;
  final String? strategy;
  final String? maxSurge;
  final String? maxUnavailable;
  final Map<String, String> selector;
  final String? release;
  final bool managed;
  final String? manifest;
  final int? revision;
  final List<WorkloadImage> images;
  final List<WorkloadCondition> conditions;
  final String? node;
  final List<WorkloadRevision> revisions;
  final List<PodRow> pods;
  final List<EndpointRow> endpoints;
  final List<PvcRow> pvcs;
  final List<EventRow> events;

  factory WorkloadDetail.fromJson(Map<String, dynamic> j) {
    final Map<String, dynamic> w = (j['workload'] as Map?)?.cast<String, dynamic>() ?? const {};
    final Map<String, dynamic> replicas = (w['replicas'] as Map?)?.cast<String, dynamic>() ?? const {};
    final Map<String, dynamic> strategy = (w['strategy'] as Map?)?.cast<String, dynamic>() ?? const {};
    List<T> rows<T>(String key, T Function(Map<String, dynamic>) read) => [for (final r in (j[key] as List? ?? const [])) if (r is Map) read(r.cast<String, dynamic>())];
    return WorkloadDetail(
      kind: w['kind']?.toString() ?? 'deployment',
      namespace: w['namespace']?.toString() ?? '',
      name: w['name']?.toString() ?? '',
      at: j['at'] as num?,
      snapshotAt: j['snapshotAt'],
      generation: (w['generation'] as num?)?.round() ?? 0,
      observedGeneration: (w['observedGeneration'] as num?)?.round() ?? 0,
      wanted: (replicas['wanted'] as num?)?.round() ?? 0,
      ready: (replicas['ready'] as num?)?.round() ?? 0,
      updated: (replicas['updated'] as num?)?.round() ?? 0,
      available: (replicas['available'] as num?)?.round() ?? 0,
      strategy: strategy['type']?.toString(),
      maxSurge: strategy['maxSurge']?.toString(),
      maxUnavailable: strategy['maxUnavailable']?.toString(),
      selector: {for (final e in ((w['selector'] as Map?) ?? const {}).entries) e.key.toString(): e.value?.toString() ?? ''},
      release: w['release']?.toString(),
      managed: w['managed'] != false,
      manifest: w['manifest']?.toString(),
      revision: (w['revision'] as num?)?.round(),
      images: [for (final i in (w['images'] as List? ?? const [])) if (i is Map) WorkloadImage.fromJson(i.cast<String, dynamic>())],
      conditions: [for (final c in (w['conditions'] as List? ?? const [])) if (c is Map) WorkloadCondition.fromJson(c.cast<String, dynamic>())],
      node: w['node']?.toString(),
      revisions: rows('revisions', WorkloadRevision.fromJson),
      pods: rows('pods', PodRow.fromJson),
      endpoints: rows('endpoints', EndpointRow.fromJson),
      pvcs: rows('pvcs', PvcRow.fromJson),
      events: rows('events', EventRow.fromJson),
    );
  }

  /// `quantlay/quantlay-web`.
  String get ref => '$namespace/$name';
  int get notReady => pods.where((p) => !p.ready).length;
  int get restarts => pods.fold(0, (a, p) => a + p.restarts);

  /// `2 pods · 1 not ready · 3 restarts`.
  String get fleetLine => '${pods.length} pod${pods.length == 1 ? '' : 's'} · $notReady not ready · $restarts restart${restarts == 1 ? '' : 's'}';

  /// The revisions a rollback can return to: every one that is not current, newest first.
  List<WorkloadRevision> get earlierRevisions => [for (final r in revisions) if (!r.current && r.revision != revision) r];
}

/// One alert from the service: the node it sits on, the chip text and the sentence.
class EstateAlert {
  const EstateAlert(this.node, this.chip, this.sentence);
  final String node;
  final String chip;
  final String sentence;
  factory EstateAlert.fromJson(Map<String, dynamic> j) => EstateAlert(j['node']?.toString() ?? '', j['chip']?.toString() ?? '', j['sentence']?.toString() ?? '');
}

/// A flow on the map. `kind`: traffic (solid), lookup (grey, faint dash), settle (dash 1 3) or
/// async (dash 6 2 1 2). The service sends `{from, to, kind}`; the older `[from, to]` pair reads
/// as traffic. A measured line also carries `rate` (a second) and `source` (who measured it); a
/// declared line has neither.
class MapEdge {
  const MapEdge(this.from, this.to, {this.kind = 'traffic', this.rate, this.source});
  final String from;
  final String to;
  final String kind;
  final double? rate;
  final String? source;

  /// Measured by a source, at its own rate (zero is a measurement: the line is idle).
  bool get measured => source != null && rate != null;

  static const Set<String> kinds = {'traffic', 'lookup', 'settle', 'async'};

  static MapEdge? fromJson(Object? e) {
    if (e is List && e.length == 2) return MapEdge(e[0].toString(), e[1].toString());
    if (e is Map) {
      final String? from = e['from']?.toString(), to = e['to']?.toString();
      if (from == null || to == null) return null;
      final String kind = e['kind']?.toString() ?? 'traffic';
      final Object? rate = e['rate'];
      return MapEdge(from, to, kind: kinds.contains(kind) ? kind : 'traffic', rate: rate is num && rate >= 0 ? rate.toDouble() : null, source: e['source']?.toString());
    }
    return null;
  }
}

/// One pod of a map node as the estate sends it (`nodes[].pods`): the name, the node it runs
/// on, readiness and restarts. The fuller [PodRow] comes from `/k8s/workload`.
class MapPod {
  const MapPod({required this.name, this.node, required this.ready, this.restarts = 0});
  final String name;
  final String? node;
  final bool ready;
  final int restarts;
  factory MapPod.fromJson(Map<String, dynamic> j) => MapPod(name: j['name']?.toString() ?? '', node: j['node']?.toString(), ready: j['ready'] == true, restarts: (j['restarts'] as num?)?.round() ?? 0);
}

/// A node of the cluster as `k8s.nodes[name]` sends it. Everything beyond the name is optional:
/// a field the service did not send is null (or empty) and the strip and the identity card
/// leave it out. The id on the map is `node:<name>`; selecting it dims every workload without a
/// pod on the node.
class K8sNode {
  const K8sNode({
    required this.name,
    this.ready,
    this.ip,
    this.version,
    this.net = const {},
    this.roles = const [],
    this.taints = const [],
    this.memoryPressure = false,
    this.diskPressure = false,
    this.pidPressure = false,
    this.cpuAllocatable,
    this.memTotalGb,
    this.memAvailableGb,
    this.memRequestsGb,
    this.diskFreeGb,
    this.diskTotalGb,
    this.pods,
    this.arm,
    this.localPathGb,
    this.cpuFrac,
    this.memFrac,
    this.color = 0,
    this.alerts = const [],
  });

  final String name;
  final bool? ready;
  final String? ip;
  final String? version;

  /// `net: {policy: state}`: each network policy fabric and its state word.
  final Map<String, String> net;
  final List<String> roles;

  /// `taints: [{key, effect}]`.
  final List<(String key, String effect)> taints;
  final bool memoryPressure;
  final bool diskPressure;
  final bool pidPressure;
  final double? cpuAllocatable;
  final double? memTotalGb;
  final double? memAvailableGb;
  final double? memRequestsGb;
  final double? diskFreeGb;
  final double? diskTotalGb;

  /// Running pods on the node.
  final int? pods;

  /// The GPU arm the node hosts: `omni`, `lightning`, or none.
  final String? arm;
  final double? localPathGb;

  /// CPU and working-set memory as fractions of the node (metrics-server).
  final double? cpuFrac;
  final double? memFrac;

  /// The node's colour index into the console's node palette.
  final int color;

  /// The service's alerts whose node is `node:<name>`.
  final List<(String, String)> alerts;

  static const String idPrefix = 'node:';
  String get id => '$idPrefix$name';
  bool get voterOnly => roles.contains('voter-only');
  String get roleBadge => voterOnly ? 'VOTER ONLY' : 'CONTROL PLANE';
  bool get diskRead => diskTotalGb != null;
  bool get alerting => alerts.isNotEmpty;
  List<String> get pressureFlags => [if (memoryPressure) 'MEMORY PRESSURE', if (diskPressure) 'DISK PRESSURE', if (pidPressure) 'PID PRESSURE'];

  /// `Ready`, `Not ready`, or `not read` when the service did not say.
  String get readyWords => switch (ready) { true => 'Ready', false => 'Not ready', null => 'not read' };

  /// `name` → the node; a bare `node:<name>` id reads too. Null for anything that is not a map.
  static K8sNode? fromJson(String name, Object? j, {List<(String, String)> alerts = const []}) {
    if (j is! Map) return null;
    final Map<String, dynamic> m = j.cast<String, dynamic>();
    final Map<String, dynamic> conditions = (m['conditions'] as Map?)?.cast<String, dynamic>() ?? const {};
    double? gb(String key) => (m[key] as num?)?.toDouble();
    return K8sNode(
      name: name,
      ready: m['ready'] is bool ? m['ready'] as bool : null,
      ip: m['ip']?.toString(),
      version: m['version']?.toString(),
      net: {for (final e in ((m['net'] as Map?) ?? const {}).entries) e.key.toString(): e.value?.toString() ?? ''},
      roles: [for (final r in (m['roles'] as List? ?? const [])) r.toString()],
      taints: [for (final t in (m['taints'] as List? ?? const [])) if (t is Map) (t['key']?.toString() ?? '', t['effect']?.toString() ?? '')],
      memoryPressure: conditions['memoryPressure'] == true,
      diskPressure: conditions['diskPressure'] == true,
      pidPressure: conditions['pidPressure'] == true,
      cpuAllocatable: gb('cpuAllocatable'),
      memTotalGb: gb('memTotalGb'),
      memAvailableGb: gb('memAvailableGb'),
      memRequestsGb: gb('memRequestsGb'),
      diskFreeGb: gb('diskFreeGb'),
      diskTotalGb: gb('diskTotalGb'),
      pods: (m['pods'] as num?)?.round(),
      arm: m['arm']?.toString(),
      localPathGb: gb('localPathGb'),
      cpuFrac: gb('cpu_frac'),
      memFrac: gb('mem_frac'),
      color: (m['color'] as num?)?.round() ?? 0,
      alerts: alerts,
    );
  }
}

/// `map.grid`: the column grid the service laid the namespace boxes on, kept for the record;
/// the client paints the boundaries it is given.
class MapGrid {
  const MapGrid({required this.cols, required this.cellW, required this.cellH, required this.gutter});
  final int cols;
  final double cellW;
  final double cellH;
  final double gutter;
  static MapGrid? fromJson(Object? j) => j is Map
      ? MapGrid(cols: (j['cols'] as num?)?.round() ?? 0, cellW: (j['cellW'] as num?)?.toDouble() ?? 0, cellH: (j['cellH'] as num?)?.toDouble() ?? 0, gutter: (j['gutter'] as num?)?.toDouble() ?? 0)
      : null;
}

/// GiB as the console says them: `36 GiB`, `1.2 GiB`; `not read` for none.
String gibWords(double? gb) {
  if (gb == null) return 'not read';
  if (gb >= 10) return '${gb.round()} GiB';
  return '${gb.toStringAsFixed(1)} GiB';
}

class ServiceNode {
  const ServiceNode({
    required this.id,
    required this.name,
    required this.type,
    required this.vendor,
    required this.x,
    required this.y,
    required this.env,
    required this.owner,
    required this.path,
    required this.cost,
    required this.reading,
    required this.slo,
    required this.fleet,
    this.instances,
    this.status = 'OK',
    this.detail = '',
    this.actions = const ['Scale out', 'Restart', 'Fail over', 'Roll back'],
    this.runbook = const [RunbookStep('Check health and recent changes', 'READ'), RunbookStep('Roll back the last deploy', 'ACTION'), RunbookStep('Restart one instance at a time', 'ACTION'), RunbookStep('Page the owner', 'PAGE')],
    this.group = '',
    this.workload,
    this.serverAlerts,
    this.kind,
    this.pods,
    this.tier,
  });

  final String id;
  final String name;
  final String type;
  final String vendor;
  final double x;
  final double y;
  final String env;
  final String owner;
  final String path;
  final double cost;
  final Reading reading;
  final Slo slo;
  final Fleet fleet;
  final int? instances;
  final String status;
  final String detail;
  final List<String> actions;
  final List<RunbookStep> runbook;

  /// Where the node sits on the map: `edge`, `host:<node>` or `ns:<namespace>`.
  final String group;
  final Workload? workload;

  /// The service's alerts for this node when the estate carries an `alerts` list; null = derive
  /// them from the status and the readings (the board's rules).
  final List<(String, String)>? serverAlerts;

  /// The workload's kind (`Deployment`, `StatefulSet`, `DaemonSet`, `CronJob`, `Job`), its pods
  /// with the node each runs on, and the tier band it sits in (`edge`, `app`, `platform`,
  /// `control`); each null when the service did not send it.
  final String? kind;
  final List<MapPod>? pods;
  final String? tier;

  factory ServiceNode.fromJson(Map<String, dynamic> j, {List<(String, String)>? alerts}) => ServiceNode(
        id: j['id'].toString(),
        name: j['name']?.toString() ?? j['id'].toString(),
        type: j['type']?.toString() ?? 'CONTAINERS',
        vendor: j['vendor']?.toString() ?? '',
        x: (j['x'] as num?)?.toDouble() ?? 0,
        y: (j['y'] as num?)?.toDouble() ?? 0,
        env: j['env']?.toString() ?? 'prod',
        owner: j['owner']?.toString() ?? '',
        path: j['path']?.toString() ?? '',
        cost: (j['cost'] as num?)?.toDouble() ?? 0,
        reading: Reading.fromJson((j['reading'] as Map?)?.cast<String, dynamic>() ?? const {}),
        slo: j['slo'] is Map ? Slo.fromJson((j['slo'] as Map).cast<String, dynamic>()) : const Slo(99.9, null),
        fleet: Fleet.fromJson((j['fleet'] as Map?)?.cast<String, dynamic>() ?? const {}),
        instances: (j['instances'] as num?)?.round(),
        status: j['status']?.toString() ?? 'OK',
        detail: j['detail']?.toString() ?? '',
        runbook: [for (final r in (j['runbook'] as List? ?? const [])) if (r is Map) RunbookStep.fromJson(r.cast<String, dynamic>())],
        group: j['group']?.toString() ?? '',
        workload: j['workload'] is Map ? Workload.fromJson((j['workload'] as Map).cast<String, dynamic>()) : null,
        serverAlerts: alerts,
        kind: j['kind']?.toString(),
        pods: j['pods'] is List ? [for (final p in j['pods'] as List) if (p is Map) MapPod.fromJson(p.cast<String, dynamic>())] : null,
        tier: j['tier']?.toString(),
      );

  String get costLine => '\$${cost.toStringAsFixed(2)}/h';
  bool get statusBad => status == 'DOWN' || status == 'DEGRADED' || status == 'STALE';

  /// The status ring's word: `ok`, `degraded` (DEGRADED, STALE), `failing` (DOWN, FAILING),
  /// `starting` (a deploy coming up cleanly: a model reading its weights is minutes of it),
  /// `yielded` (an arm that gave its node to the weekly refit, by design), else `unknown`.
  String get statusKind => switch (status.toUpperCase()) {
        'OK' || 'READY' || 'RUNNING' => 'ok',
        'DEGRADED' || 'STALE' || 'WARNING' => 'degraded',
        'DOWN' || 'FAILING' || 'FAILED' || 'ERROR' => 'failing',
        'STARTING' => 'starting',
        'YIELDED' => 'yielded',
        _ => 'unknown',
      };

  /// The caption under the glyph: the workload's kind in small caps, else the type word.
  String get caption => kind?.toUpperCase() ?? type;

  /// Whether one of the node's pods runs on the cluster node `nodeName`.
  bool runsOn(String nodeName) => pods?.any((p) => p.node == nodeName) ?? false;

  /// The namespace the node sits in, when its group is one.
  String? get namespace => group.startsWith('ns:') ? group.substring(3) : null;

  /// Whether the node belongs to the ML workspace: its group is `ns:ml` or its id `k8s:ml/…`.
  /// Its Now tab carries the Dagster section and its fleet table lists the runs.
  bool get inMlNamespace => namespace == MlWorkspace.namespace || id.startsWith('k8s:${MlWorkspace.namespace}/');

  /// Whether the node belongs to the data lake: its group is `ns:datalake` or its id
  /// `k8s:datalake/…`. Its Now tab carries the lake section and its fleet table lists the prefixes.
  bool get inLakeNamespace => namespace == LakeWorkspace.namespace || id.startsWith('k8s:${LakeWorkspace.namespace}/');

  List<(String, String)> get alerts =>
      serverAlerts ??
      [
        if (statusBad) ('$status · ${name.toUpperCase()}', '$name is ${status.toLowerCase()}${detail.isEmpty ? '' : ' · $detail'}'),
        ...reading.alerts(type),
      ];
  bool get alerting => alerts.isNotEmpty;
}

/// A boundary on the map: an account (dashed national border), a namespace or host (land), or a
/// tier band (`tier`: APPS, PLATFORM, CONTROL PLANE inside the cluster frame).
class Boundary {
  const Boundary(this.kind, this.label, this.x, this.y, this.w, this.h);
  final String kind;
  final String label;
  final double x;
  final double y;
  final double w;
  final double h;
  factory Boundary.fromJson(Map<String, dynamic> j) => Boundary(j['kind']?.toString() ?? 'namespace', j['label']?.toString() ?? '', (j['x'] as num?)?.toDouble() ?? 0, (j['y'] as num?)?.toDouble() ?? 0, (j['w'] as num?)?.toDouble() ?? 0, (j['h'] as num?)?.toDouble() ?? 0);

  Rect get rect => Rect.fromLTWH(x, y, w, h);

  /// The namespace a `NS · <NAME>` box stands for, lower-cased to match the nodes' `ns:<name>`.
  String? get namespace => kind == 'namespace' && label.startsWith('NS · ') ? label.substring(5).toLowerCase() : null;
}

class Deploy {
  const Deploy(this.at, this.node, this.text);
  final int at;
  final String node;
  final String text;
}

/// A change stage bar: DEV / PROD / TENANT with a fill and a label.
class Stage {
  const Stage(this.name, this.fill, this.label);
  final String name;
  final double fill;
  final String label;
}

enum ChangeStatus { blocked, awaiting, ready, deployingDev, deployingTenant, inDev, rollingProd, live }

extension ChangeStatusWords on ChangeStatus {
  bool get accent => this == ChangeStatus.blocked || this == ChangeStatus.deployingDev || this == ChangeStatus.deployingTenant || this == ChangeStatus.rollingProd;
  bool get deploying => this == ChangeStatus.deployingDev || this == ChangeStatus.deployingTenant || this == ChangeStatus.rollingProd;
}

class Change {
  const Change({
    required this.pr,
    required this.title,
    required this.status,
    required this.approvedN,
    required this.approvers,
    required this.files,
    required this.add,
    required this.del,
    required this.by,
    required this.checks,
    required this.why,
    required this.stages,
    this.blocked = false,
    this.target,
    this.hasProd = true,
    this.code = const [],
    this.file = 'network/nsg-snet-app.tf',
  });

  final int pr;
  final String title;
  final ChangeStatus status;
  final int approvedN;
  final int approvers;
  final int files;
  final int add;
  final int del;
  final String by;
  final List<(String, bool, String?)> checks;
  final String why;
  final List<Stage> stages;
  final bool blocked;
  final String? target;
  final bool hasProd;
  final List<(String, String)> code;
  final String file;

  factory Change.fromJson(Map<String, dynamic> j) {
    final String word = (j['status']?.toString() ?? 'live').toLowerCase();
    final bool live = word == 'live' || word == 'applied' || word == 'done';
    final bool rolling = word.contains('roll') || word.contains('progress') || word.contains('deploy') || word.contains('updat');
    final bool failed = word.contains('fail') || word.contains('block') || word.contains('error');
    return Change(
      pr: (j['pr'] as num?)?.round() ?? 0,
      title: j['title']?.toString() ?? '',
      status: live ? ChangeStatus.live : rolling ? ChangeStatus.rollingProd : failed ? ChangeStatus.blocked : ChangeStatus.ready,
      approvedN: 0,
      approvers: 0,
      files: 1,
      add: 0,
      del: 0,
      by: j['by']?.toString() ?? 'pipeline',
      checks: const [],
      why: live ? 'Applied from quantlay-infra.' : rolling ? 'Rolling out.' : failed ? 'Not applied: $word.' : word,
      stages: [Stage('PROD', live ? 1 : rolling ? 0.5 : 0, live ? 'done' : rolling ? 'rolling' : word)],
      blocked: failed,
      file: 'k8s/',
    );
  }

  String get id => 'PR #$pr';
  String get meta => 'infra-live · $files file · +$add −$del · by $by';
  String get statusWord => switch (status) {
        ChangeStatus.blocked => 'BLOCKED BY POLICY',
        ChangeStatus.awaiting => 'AWAITING REVIEW $approvedN/$approvers',
        ChangeStatus.ready => 'READY TO MERGE',
        ChangeStatus.deployingDev => 'DEPLOYING DEV',
        ChangeStatus.deployingTenant => 'DEPLOYING TENANT',
        ChangeStatus.inDev => 'IN DEV · PROMOTE WHEN READY',
        ChangeStatus.rollingProd => 'ROLLING OUT PROD',
        ChangeStatus.live => 'LIVE',
      };
}

class Agent {
  const Agent({required this.id, required this.kind, required this.owner, required this.model, required this.mi, required this.rph, required this.steps, required this.fail, required this.tok, required this.bud, required this.status, required this.scopes, this.denied, this.runs = const ['c', 'c', 'c', 'c', 'c', 'c'], this.runSteps = const [], this.note});
  final String id;
  final String kind;
  final String owner;
  final String model;
  final String mi;
  final int rph;
  final int steps;
  final int fail;
  final double tok;
  final double bud;
  final String status;
  final List<String> scopes;
  final String? denied;
  final List<String> runs;

  /// Live: the last run's steps (name, milliseconds, result) and a one-line note.
  final List<(String, int, String)> runSteps;
  final String? note;

  bool get live => note != null;
  bool get statusAccent => status != 'RUNNING' && status != 'HOLD' && status != 'NOT SCHEDULED';
  bool get stopped => status == 'STOPPED';
  factory Agent.fromJson(Map<String, dynamic> j) => Agent(
        id: j['id'].toString(), kind: j['kind']?.toString() ?? 'OPERATOR', owner: j['owner']?.toString() ?? '', model: j['model']?.toString() ?? '', mi: j['mi']?.toString() ?? '',
        rph: (j['rph'] as num?)?.round() ?? 0, steps: (j['steps'] as num?)?.round() ?? 0, fail: (j['fail'] as num?)?.round() ?? 0, tok: (j['tok'] as num?)?.toDouble() ?? 0, bud: (j['bud'] as num?)?.toDouble() ?? 0,
        status: j['status']?.toString() ?? 'RUNNING', scopes: [for (final s in (j['scopes'] as List? ?? const [])) s.toString()], denied: j['denied']?.toString(),
        runs: [for (final r in (j['runs'] as List? ?? const ['c', 'c', 'c', 'c', 'c', 'c'])) r.toString()],
        runSteps: [for (final s in (j['runSteps'] as List? ?? const [])) if (s is Map) (s['step'].toString(), (s['ms'] as num?)?.round() ?? 0, s['result']?.toString() ?? '')],
        note: j['note']?.toString() ?? '',
      );
}

/// A server dry run: what the action would do, from the retained snapshot.
class DryRun {
  const DryRun({this.summary = '', this.risk, this.path, this.flux, this.lines = const [], this.expectedMinutes, this.diff, this.from, this.to});
  final String summary;
  final String? risk;
  final String? path;
  final String? flux;
  final List<String> lines;
  final int? expectedMinutes;
  final Map<String, dynamic>? diff;
  final Object? from;
  final Object? to;

  static DryRun? fromJson(Object? j) => j is Map
      ? DryRun(
          summary: j['summary']?.toString() ?? '',
          risk: j['risk']?.toString(),
          path: j['path']?.toString(),
          flux: j['flux']?.toString(),
          lines: [for (final l in (j['lines'] as List? ?? const [])) l.toString()],
          expectedMinutes: (j['expectedMinutes'] as num?)?.round(),
          diff: (j['diff'] as Map?)?.cast<String, dynamic>(),
          from: j['from'],
          to: j['to'],
        )
      : null;
}

/// The pull request an approved scale or rollback opened.
class AskPr {
  const AskPr({required this.repo, required this.number, this.url, this.head, this.base, this.state, this.title, this.file, this.applied});
  final String repo;
  final int number;
  final String? url;
  final String? head;
  final String? base;
  final String? state;
  final String? title;
  final String? file;
  final Object? applied;

  static AskPr? fromJson(Object? j) => j is Map
      ? AskPr(repo: j['repo']?.toString() ?? '', number: (j['number'] as num?)?.round() ?? 0, url: j['url']?.toString(), head: j['head']?.toString(), base: j['base']?.toString(), state: j['state']?.toString(), title: j['title']?.toString(), file: j['file']?.toString(), applied: j['applied'])
      : null;
}

/// The operator's receipt for an executed action.
class Receipt {
  const Receipt({this.executedAt, this.by, this.approver, this.askId, this.calls = const [], this.observed = const {}});
  final String? executedAt;
  final String? by;
  final String? approver;
  final String? askId;
  final List<Map<String, dynamic>> calls;
  final Map<String, dynamic> observed;

  static Receipt? fromJson(Object? j) => j is Map
      ? Receipt(executedAt: j['executedAt']?.toString(), by: j['by']?.toString(), approver: j['approver']?.toString(), askId: j['askId']?.toString(), calls: [for (final c in (j['calls'] as List? ?? const [])) if (c is Map) c.cast<String, dynamic>()], observed: (j['observed'] as Map?)?.cast<String, dynamic>() ?? const {})
      : null;

  /// `generation 13` when the operator observed one.
  String? get observedWords => observed['generation'] == null ? null : 'generation ${observed['generation']}';
}

/// A proposed action waiting for a person (the board's four words), extended live with the
/// typed action, its dry run, and what approving it did (a receipt or a pull request).
class Ask {
  const Ask(
    this.id,
    this.who,
    this.request,
    this.why, {
    this.kind = '',
    this.target,
    this.params = const {},
    this.reason = '',
    this.ticket = '',
    this.actorEmail,
    this.status = 'proposed',
    this.path = '',
    this.dryRun,
    this.pr,
    this.receipt,
    this.error,
    this.proposedAt,
    this.decidedAt,
    this.decidedBy,
    this.executedAt,
  });

  final String id;
  final String who;
  final String request;
  final String why;
  final String kind;
  final Workload? target;
  final Map<String, dynamic> params;
  final String reason;
  final String ticket;
  final String? actorEmail;
  final String status;
  final String path;
  final DryRun? dryRun;
  final AskPr? pr;
  final Receipt? receipt;
  final String? error;
  final num? proposedAt;
  final num? decidedAt;
  final String? decidedBy;
  final num? executedAt;

  factory Ask.fromJson(Map<String, dynamic> j) => Ask(
        j['id'].toString(),
        j['who']?.toString() ?? '',
        j['request']?.toString() ?? '',
        j['why']?.toString() ?? '',
        kind: j['kind']?.toString() ?? '',
        target: j['target'] is Map ? Workload.fromJson((j['target'] as Map).cast<String, dynamic>()) : null,
        params: (j['params'] as Map?)?.cast<String, dynamic>() ?? const {},
        reason: j['reason']?.toString() ?? '',
        ticket: j['ticket']?.toString() ?? '',
        actorEmail: (j['actor'] as Map?)?['email']?.toString(),
        status: j['status']?.toString() ?? 'proposed',
        path: j['path']?.toString() ?? '',
        dryRun: DryRun.fromJson(j['dryRun']),
        pr: AskPr.fromJson(j['pr']),
        receipt: Receipt.fromJson(j['receipt']),
        error: j['error']?.toString(),
        proposedAt: j['proposedAt'] as num?,
        decidedAt: j['decidedAt'] as num?,
        decidedBy: (j['decidedBy'] as Map?)?['email']?.toString(),
        executedAt: j['executedAt'] as num?,
      );

  bool get pending => status == 'proposed';
  bool get executed => status == 'executed';
  bool get prOpened => status == 'pr_opened' || status == 'applied';
  bool get failed => status == 'failed';

  /// What the decision did: `Restarted · generation 13 · by you`, `PR #14 opened`,
  /// `Rejected · reason`, `Failed · detail`; null while proposed.
  String? get decidedWords => switch (status) {
        'executed' => [_done, if (receipt?.observedWords != null) receipt!.observedWords!, if (receipt?.approver != null) 'by ${receipt!.approver}'].join(' · '),
        'pr_opened' => 'PR #${pr?.number ?? '?'} opened${pr?.title == null ? '' : ' · ${pr!.title}'}',
        'applied' => 'PR #${pr?.number ?? '?'} applied to the cluster',
        'approved' => 'Approved · running',
        'rejected' => 'Rejected${error == null || error!.isEmpty ? '' : ' · $error'}',
        'failed' => 'Failed${error == null || error!.isEmpty ? '' : ' · $error'}',
        _ => null,
      };

  String get _done => switch (kind) { 'restart' => 'Restarted', 'scale' => 'Scaled', 'rollback' => 'Rolled back', _ => 'Executed' };
}

class Crew {
  const Crew(this.id, this.arch, this.why, this.task, this.status, this.tph, this.hops, this.ok, this.tok, this.members);
  final String id;
  final String arch;
  final String why;
  final String task;
  final String status;
  final int tph;
  final int hops;
  final int ok;
  final double tok;
  final List<(String, String, String)> members;
  factory Crew.fromJson(Map<String, dynamic> j) => Crew(
        j['id'].toString(), j['arch']?.toString() ?? '', j['why']?.toString() ?? '', j['task']?.toString() ?? '', j['status']?.toString() ?? '',
        (j['tph'] as num?)?.round() ?? 0, (j['hops'] as num?)?.round() ?? 0, (j['ok'] as num?)?.round() ?? 0, (j['tok'] as num?)?.toDouble() ?? 0,
        [for (final m in (j['members'] as List? ?? const [])) if (m is List && m.length == 3) (m[0].toString(), m[1].toString(), m[2].toString())],
      );
}

/// One half hour of the agents' runs.
class RunBin {
  const RunBin(this.at, this.runs, this.failed);
  final double at;
  final int runs;
  final int failed;
  factory RunBin.fromJson(Map<String, dynamic> j) => RunBin((j['at'] as num?)?.toDouble() ?? 0, (j['runs'] as num?)?.round() ?? 0, (j['failed'] as num?)?.round() ?? 0);
}

class ModelDeployment {
  const ModelDeployment(this.id, this.kind, this.rt, this.ver, this.status, this.rps, this.ttft, this.err, this.sat, this.cost, {this.running, this.waiting});
  final String id;
  final String kind;
  final String rt;
  final String ver;
  final String status;
  final int rps;
  final int ttft;
  final double err;
  final double sat;
  final double cost;

  /// Live: requests the engine is running and those waiting for a slot (vLLM's gauges).
  final double? running;
  final double? waiting;
  bool get statusAccent => status.startsWith('THROTTLING') || status == 'DOWN';
  factory ModelDeployment.fromJson(Map<String, dynamic> j) => ModelDeployment(j['id'].toString(), j['kind']?.toString() ?? 'SELF-HOSTED', j['rt']?.toString() ?? '', j['ver']?.toString() ?? '', j['status']?.toString() ?? 'OK', (j['rps'] as num?)?.round() ?? 0, (j['ttft'] as num?)?.round() ?? 0, (j['err'] as num?)?.toDouble() ?? 0, (j['sat'] as num?)?.toDouble() ?? 0, (j['cost'] as num?)?.toDouble() ?? 0,
      running: (j['running'] as num?)?.toDouble(), waiting: (j['waiting'] as num?)?.toDouble());
}

class PlatformService {
  const PlatformService(this.id, this.team, this.template, this.behind, this.drift, this.lead, this.deploysPerWeek, this.changeFail, this.costPerDay, this.exceptions, this.escape, {this.checks = const [], this.ready, this.wanted, this.restarts, this.memoryGb, this.revisions, this.pinned, this.onRoadLive, this.kind, this.image});
  final String id;
  final String team;
  final String? template;
  final int behind;
  final List<String> drift;
  final int lead;
  final double deploysPerWeek;
  final int changeFail;
  final int costPerDay;
  final List<String> exceptions;
  final String? escape;

  /// Live (the ops service): the paved-road checks and the workload's own numbers.
  final List<(String, bool)> checks;
  final int? ready;
  final int? wanted;
  final int? restarts;
  final double? memoryGb;
  final int? revisions;
  final bool? pinned;
  final bool? onRoadLive;
  final String? kind;
  final String? image;

  bool get live => onRoadLive != null;
  bool get onRoad => onRoadLive ?? (template != null && behind == 0 && drift.isEmpty);
  String get name => id.contains('/') ? id.split('/').last : id;
  factory PlatformService.fromJson(Map<String, dynamic> j) => PlatformService(
        j['id'].toString(), j['team']?.toString() ?? '', j['template']?.toString(), (j['behind'] as num?)?.round() ?? 0,
        [for (final d in (j['drift'] as List? ?? const [])) d.toString()], (j['lead'] as num?)?.round() ?? 0, (j['deploysPerWeek'] as num?)?.toDouble() ?? 0,
        (j['changeFail'] as num?)?.round() ?? 0, (j['costPerDay'] as num?)?.round() ?? 0, [for (final e in (j['exceptions'] as List? ?? const [])) e.toString()], j['escape']?.toString(),
        checks: [for (final c in (j['checks'] as List? ?? const [])) if (c is List && c.length == 2) (c[0].toString(), c[1] == true)],
        ready: (j['ready'] as num?)?.round(), wanted: (j['wanted'] as num?)?.round(), restarts: (j['restarts'] as num?)?.round(), memoryGb: (j['memoryGb'] as num?)?.toDouble(),
        revisions: (j['revisions'] as num?)?.round(), pinned: j['pinned'] as bool?, onRoadLive: j['onRoad'] as bool?, kind: j['kind']?.toString(), image: j['image']?.toString(),
      );
}

/// One day of delivery: pull requests merged (spec changes) and failures (restarts).
class DeliveryDay {
  const DeliveryDay(this.at, this.merged, this.failed);
  final double at;
  final int merged;
  final int failed;
  factory DeliveryDay.fromJson(Map<String, dynamic> j) => DeliveryDay((j['at'] as num?)?.toDouble() ?? 0, (j['merged'] as num?)?.round() ?? 0, (j['failed'] as num?)?.round() ?? 0);
}

/// A pull request on GitHub, with the console's stages PR → LAB → PROD from the Flux
/// Kustomizations, and the ask that opened it when the console did.
class DeliveryPr {
  const DeliveryPr({
    required this.repo,
    required this.number,
    required this.title,
    this.author,
    this.head,
    this.base,
    this.draft = false,
    this.state = 'open',
    this.updatedAt,
    this.mergedAt,
    this.url,
    this.byConsole = false,
    this.askId,
    this.applied,
    this.stages = const [],
    this.conflict = false,
  });

  final String repo;
  final int number;
  final String title;
  final String? author;
  final String? head;
  final String? base;
  final bool draft;
  final String state;
  final String? updatedAt;
  final String? mergedAt;
  final String? url;
  final bool byConsole;
  final String? askId;
  final Object? applied;
  final List<Stage> stages;

  /// A console PR in conflict with main (another merged first): it re-renders on main.
  final bool conflict;

  factory DeliveryPr.fromJson(Map<String, dynamic> j) => DeliveryPr(
        repo: j['repo']?.toString() ?? '',
        number: (j['number'] as num?)?.round() ?? 0,
        title: j['title']?.toString() ?? '',
        author: j['author']?.toString(),
        head: j['head']?.toString(),
        base: j['base']?.toString(),
        draft: j['draft'] == true,
        state: j['state']?.toString() ?? 'open',
        updatedAt: j['updatedAt']?.toString(),
        mergedAt: j['mergedAt']?.toString(),
        url: j['url']?.toString(),
        byConsole: j['byConsole'] == true,
        askId: j['askId']?.toString(),
        applied: j['applied'],
        stages: [for (final s in (j['stages'] as List? ?? const [])) if (s is Map) Stage(s['name']?.toString() ?? '', (s['fill'] as num?)?.toDouble() ?? 0, s['label']?.toString() ?? '')],
        conflict: j['conflict'] == true,
      );

  /// `quantlay-infra#12` (the repo without its owner).
  String get id => '$shortRepo#$number';
  String get shortRepo => repo.contains('/') ? repo.split('/').last : repo;
  bool get open => state == 'open';
  bool get merged => state == 'merged';

  /// `development → main` on the infra repo: the promotion to prod.
  bool get isPromotion => head == 'development' && base == 'main';

  String get statusWord => applied != null ? 'APPLIED' : draft ? 'DRAFT' : switch (state) { 'merged' => 'MERGED', 'closed' => 'CLOSED', _ => 'OPEN · AWAITING REVIEW' };
  bool get statusAccent => open && !draft;

  /// `quantlay-infra#12 · development → main · by alice`.
  String get meta => [id, if (head != null && base != null) '$head → $base', if (author != null) 'by $author', if (byConsole) 'opened by the console'].join(' · ');
}

/// A Flux Kustomization: ready, suspended, the revision applied and the one attempted.
class Kustomization {
  const Kustomization({required this.name, this.namespace, this.ready = false, this.suspended = false, this.revision, this.attempted, this.message = '', this.path});
  final String name;
  final String? namespace;
  final bool ready;
  final bool suspended;
  final String? revision;
  final String? attempted;
  final String message;
  final String? path;

  factory Kustomization.fromJson(Map<String, dynamic> j) => Kustomization(
        name: j['name']?.toString() ?? '',
        namespace: j['namespace']?.toString(),
        ready: j['ready'] == true,
        suspended: j['suspended'] == true,
        revision: j['revision']?.toString(),
        attempted: j['attempted']?.toString(),
        message: j['message']?.toString() ?? '',
        path: j['path']?.toString(),
      );

  /// Reconciling: not ready and not suspended.
  bool get deploying => !ready && !suspended;
  String get statusWord => suspended ? 'SUSPENDED' : ready ? 'READY' : 'RECONCILING';

  /// The short revision: `main@sha1:0b4c2e1` → `main@0b4c2e1`.
  String get shortRevision {
    final String? r = revision ?? attempted;
    if (r == null) return '—';
    final RegExpMatch? m = RegExp(r'^(.*)@sha1:([0-9a-f]{7})').firstMatch(r);
    return m == null ? (r.length > 24 ? r.substring(0, 24) : r) : '${m[1]}@${m[2]}';
  }
}

/// A CI workflow run.
class CiRun {
  const CiRun({required this.repo, required this.name, this.branch, this.event, this.status, this.conclusion, this.url, this.at, this.sha, this.id, this.title, this.createdAt, this.startedAt, this.actor});
  final String repo;
  final String name;
  final String? branch;
  final String? event;
  final String? status;
  final String? conclusion;
  final String? url;
  final String? at;
  final String? sha;

  /// GitHub's run id (its jobs and their logs are read by it); null from an older service.
  final int? id;

  /// The run's title (the commit or pull request), when it was created and started, who ran it.
  final String? title;
  final String? createdAt;
  final String? startedAt;
  final String? actor;

  factory CiRun.fromJson(Map<String, dynamic> j) => CiRun(
        repo: j['repo']?.toString() ?? '',
        name: j['name']?.toString() ?? '',
        branch: j['branch']?.toString(),
        event: j['event']?.toString(),
        status: j['status']?.toString(),
        conclusion: j['conclusion']?.toString(),
        url: j['url']?.toString(),
        at: j['at']?.toString(),
        sha: j['sha']?.toString(),
        id: (j['id'] as num?)?.toInt(),
        title: j['title']?.toString(),
        createdAt: j['createdAt']?.toString(),
        startedAt: j['startedAt']?.toString(),
        actor: j['actor']?.toString(),
      );

  /// `success`, `failure`, or the status while it runs.
  String get outcome => conclusion ?? status ?? '—';
  bool get bad => conclusion == 'failure' || conclusion == 'timed_out' || conclusion == 'cancelled';

  /// Still moving: queued, waiting or running.
  bool get inFlight => status != null && status != 'completed';

  /// The first seven of the commit.
  String get sha7 => sha == null ? '' : sha!.substring(0, sha!.length < 7 ? sha!.length : 7);

  /// One run, whatever list it comes from: GitHub's id, else its repo, workflow, branch and commit.
  String get key => id != null ? '$repo#$id' : '$repo#$name@$branch:$sha';
}

/// One line of the ops audit: who did what to which workload, when.
class AuditRow {
  const AuditRow({required this.seq, this.at, required this.kind, required this.actor, this.workload, this.ref, required this.summary, this.detail = const {}});
  final int seq;
  final num? at;
  final String kind;
  final String actor;
  final String? workload;
  final String? ref;
  final String summary;
  final Map<String, dynamic> detail;

  factory AuditRow.fromJson(Map<String, dynamic> j) => AuditRow(
        seq: (j['seq'] as num?)?.round() ?? 0,
        at: j['at'] as num?,
        kind: j['kind']?.toString() ?? '',
        actor: j['actor']?.toString() ?? '',
        workload: j['workload']?.toString(),
        ref: j['ref']?.toString(),
        summary: j['summary']?.toString() ?? '',
        detail: (j['detail'] as Map?)?.cast<String, dynamic>() ?? const {},
      );

  /// `09:14 alice@example.com · restart executed`.
  String get line => '${clockWords(at)} $actor · $summary';
}

class Team {
  const Team(this.name, this.road, this.of, this.byHand);
  final String name;
  final int road;
  final int of;
  final int byHand;
  factory Team.fromJson(Map<String, dynamic> j) => Team(j['name'].toString(), (j['road'] as num?)?.round() ?? 0, (j['of'] as num?)?.round() ?? 0, (j['byHand'] as num?)?.round() ?? 0);
}

class Policy {
  const Policy(this.name, this.status, this.decisions, this.rego, {this.kind = 'rego'});
  final String name;
  final String status;
  final List<String> decisions;
  final List<String> rego;
  final String kind;
  String get title => kind == 'rego' ? '$name.rego' : name;
  factory Policy.fromJson(Map<String, dynamic> j) => Policy(j['name'].toString(), j['status']?.toString() ?? '', [for (final d in (j['decisions'] as List? ?? const [])) d.toString()], [for (final l in (j['lines'] as List? ?? j['rego'] as List? ?? const [])) l.toString()], kind: j['kind']?.toString() ?? 'rego');
}

class BriefRow {
  const BriefRow(this.title, this.sub, {this.who, this.accentTitle = false, this.accentSub = false, this.accentWho = false, this.go});
  final String title;
  final String sub;
  final String? who;
  final bool accentTitle;
  final bool accentSub;
  final bool accentWho;
  final String? go;
  factory BriefRow.fromJson(Map<String, dynamic> j) => BriefRow(j['title']?.toString() ?? '', j['sub']?.toString() ?? '', who: j['who']?.toString(), accentTitle: j['accentTitle'] == true, accentSub: j['accentSub'] == true, accentWho: j['accentWho'] == true, go: j['go']?.toString());
}

class Source {
  const Source(this.name, this.scope, this.mode, this.sync, {this.connected = true});
  final String name;
  final String scope;
  final String mode;
  final String sync;
  final bool connected;
  factory Source.fromJson(Map<String, dynamic> j) => Source(j['name']?.toString() ?? '', j['scope']?.toString() ?? '', j['mode']?.toString() ?? 'READ', j['sync']?.toString() ?? '', connected: j['connected'] == true);
}

// ---- the ML workspace: Dagster runs, assets and schedules, read by the ops service ----

/// A number from the JSON: a num, or a string that reads as one; null for anything else.
num? _mlNum(Object? v) => v is num ? v : v is String ? num.tryParse(v) : null;

/// A string from the JSON; null for a null or an empty one.
String? _mlStr(Object? v) {
  final String? s = v?.toString();
  return s == null || s.isEmpty ? null : s;
}

/// The objects of a JSON list; empty for anything else.
List<Map<String, dynamic>> _mlRows(Object? v) => [for (final r in (v is List ? v : const [])) if (r is Map) r.cast<String, dynamic>()];

/// The console's age words for a span in seconds (the members named `ageWords` shadow it).
String _mlAge(num seconds) => ageWords(seconds < 0 ? 0 : seconds);

/// A code location of the Dagster workspace (`ml.locations[]`): its name, the env it serves
/// (`lab`, `prod`, or null), LOADED or ERROR with the load error, whether its code server is
/// deployed at all, and its page in the Dagster UI.
class MlLocation {
  const MlLocation({required this.name, this.env, this.status, this.error, this.deployed = true, this.url});
  final String name;
  final String? env;
  final String? status;
  final String? error;

  /// False when the workspace names the location but nothing serves its code; an absent key
  /// reads as deployed.
  final bool deployed;
  final String? url;

  factory MlLocation.fromJson(Map<String, dynamic> j) => MlLocation(name: j['name']?.toString() ?? '', env: _mlStr(j['env']), status: _mlStr(j['status'])?.toUpperCase(), error: _mlStr(j['error']), deployed: j['deployed'] != false, url: _mlStr(j['url']));

  /// `LOADED`, `ERROR`, or `NOT DEPLOYED` (which says more than the load error it causes).
  String get statusWord => deployed ? status ?? 'NOT READ' : 'NOT DEPLOYED';

  /// A deployed location that does not load: the one state drawn in the error colour.
  bool get failing => deployed && status == 'ERROR';

  /// `quantmodel-lab · lab`.
  String get label => env == null ? name : '$name · $env';
}

/// A Dagster run (`ml.runs[]`, newest first, at most 20): its id and the first eight of it, the
/// job, the status, the code location and env, when it started and ended (epoch s), how long it
/// took, its pool, the schedule that launched it, who launched it, its page in the Dagster UI.
class MlRun {
  const MlRun({required this.id, required this.id8, this.job = '', this.status = '', this.location, this.env, this.startedAt, this.endedAt, this.durationS, this.pool, this.schedule, this.launchedBy, this.url});
  final String id;
  final String id8;
  final String job;
  final String status;
  final String? location;
  final String? env;
  final num? startedAt;
  final num? endedAt;
  final num? durationS;
  final String? pool;
  final String? schedule;
  final String? launchedBy;
  final String? url;

  factory MlRun.fromJson(Map<String, dynamic> j) {
    final String id = j['id']?.toString() ?? '';
    return MlRun(
      id: id,
      id8: _mlStr(j['id8']) ?? (id.length > 8 ? id.substring(0, 8) : id),
      job: j['job']?.toString() ?? '',
      status: (j['status']?.toString() ?? '').toUpperCase(),
      location: _mlStr(j['location']),
      env: _mlStr(j['env']),
      startedAt: _mlNum(j['startedAt']),
      endedAt: _mlNum(j['endedAt']),
      durationS: _mlNum(j['durationS']),
      pool: _mlStr(j['pool']),
      schedule: _mlStr(j['schedule']),
      launchedBy: _mlStr(j['launchedBy']),
      url: _mlStr(j['url']),
    );
  }

  /// The status chip's kind: `ok` (SUCCESS), `running` (STARTING, STARTED), `queued` (QUEUED,
  /// NOT_STARTED), `failed` (FAILURE), `cancelled` (CANCELING, CANCELED); `unknown` for anything
  /// else (MANAGED: a run Dagster does not control).
  String get statusKind => switch (status) {
        'SUCCESS' => 'ok',
        'STARTING' || 'STARTED' => 'running',
        'QUEUED' || 'NOT_STARTED' => 'queued',
        'FAILURE' => 'failed',
        'CANCELING' || 'CANCELED' => 'cancelled',
        _ => 'unknown',
      };

  /// How long the run took: `16.3 s`, `2m 05s`, `1h 02m`; `—` when not measured.
  String get durationWords => durationOf(durationS);

  /// Seconds as a run's duration: tenths under a minute, then minutes and seconds, then hours and
  /// minutes; `—` for none.
  static String durationOf(num? seconds) {
    if (seconds == null) return '—';
    final num s = seconds < 0 ? 0 : seconds;
    if (s < 59.95) return '${s.toStringAsFixed(1)} s';
    final int whole = s.round();
    if (whole < 3600) return '${whole ~/ 60}m ${(whole % 60).toString().padLeft(2, '0')}s';
    return '${whole ~/ 3600}h ${((whole % 3600) ~/ 60).toString().padLeft(2, '0')}m';
  }

  /// What launched it and where it queued: `schedule nflverse_ingest_on_update_times · pool
  /// ingest`, `first-run-check`; empty when the service named neither.
  String get origin => [if (schedule != null) 'schedule $schedule' else ?launchedBy, if (pool != null) 'pool $pool'].join(' · ');
}

/// A concurrency pool (`ml.pools[]`): its limit, and its runs running and waiting now.
class MlPool {
  const MlPool({required this.pool, this.limit, this.running = 0, this.queued = 0});
  final String pool;
  final int? limit;
  final int running;
  final int queued;

  factory MlPool.fromJson(Map<String, dynamic> j) => MlPool(pool: j['pool']?.toString() ?? '', limit: _mlNum(j['limit'])?.round(), running: _mlNum(j['running'])?.round() ?? 0, queued: _mlNum(j['queued'])?.round() ?? 0);

  /// `gpu 0/1` (running of the limit), with `· 2 queued` when any wait.
  String get words => '$pool $running/${limit ?? '—'}${queued > 0 ? ' · $queued queued' : ''}';
}

/// An asset check and how its execution against the latest materialization went.
class MlCheck {
  const MlCheck({required this.name, this.status = ''});
  final String name;
  final String status;

  factory MlCheck.fromJson(Map<String, dynamic> j) => MlCheck(name: j['name']?.toString() ?? '', status: (j['status']?.toString() ?? '').toUpperCase());

  /// The chip's kind, in the runs' words: `ok` (SUCCEEDED), `running` (IN_PROGRESS), `failed`
  /// (FAILED, EXECUTION_FAILED), `cancelled` (SKIPPED); `unknown` for anything else.
  String get statusKind => switch (status) {
        'SUCCEEDED' => 'ok',
        'IN_PROGRESS' => 'running',
        'FAILED' || 'EXECUTION_FAILED' => 'failed',
        'SKIPPED' => 'cancelled',
        _ => 'unknown',
      };

  /// `✓ name`, `✗ name`, `… name`, `– name`: the state reads without the colour.
  String get words => '${switch (statusKind) { 'ok' => '✓', 'failed' => '✗', 'running' => '…', _ => '–' }} $name';
}

/// A software-defined asset (`ml.assets[]`): its key (`a/b`), group and code location, when it
/// was last materialized (epoch s; null = never) by which run for which partition, how many
/// minutes late its freshness policy says it is, its checks, and its page in the Dagster UI.
class MlAsset {
  const MlAsset({required this.key, this.group, this.location, this.lastMaterializedAt, this.lastRunId, this.partition, this.minutesLate, this.checks = const [], this.url});
  final String key;
  final String? group;
  final String? location;
  final num? lastMaterializedAt;
  final String? lastRunId;
  final String? partition;
  final num? minutesLate;
  final List<MlCheck> checks;
  final String? url;

  factory MlAsset.fromJson(Map<String, dynamic> j) => MlAsset(
        key: j['key']?.toString() ?? '',
        group: _mlStr(j['group']),
        location: _mlStr(j['location']),
        lastMaterializedAt: _mlNum(j['lastMaterializedAt']),
        lastRunId: _mlStr(j['lastRunId']),
        partition: _mlStr(j['partition']),
        minutesLate: _mlNum(j['minutesLate']),
        checks: [for (final c in _mlRows(j['checks'])) MlCheck.fromJson(c)],
        url: _mlStr(j['url']),
      );

  bool get materialized => lastMaterializedAt != null;
  bool get late => (minutesLate ?? 0) > 0;

  /// Late or a check failed: listed first.
  bool get needsAttention => late || checks.any((c) => c.statusKind == 'failed');

  /// `LATE 12m`, `LATE 2h 5m`.
  String get lateWords => 'LATE ${_mlAge((minutesLate ?? 0) * 60)}';
}

/// A schedule (`ml.schedules[]`): its cron strings and time zone, RUNNING or STOPPED, and the next
/// tick (epoch s).
class MlSchedule {
  const MlSchedule({required this.name, this.location, this.cron = const [], this.timezone, this.status = '', this.nextTickAt});
  final String name;
  final String? location;
  final List<String> cron;
  final String? timezone;
  final String status;
  final num? nextTickAt;

  factory MlSchedule.fromJson(Map<String, dynamic> j) => MlSchedule(
        name: j['name']?.toString() ?? '',
        location: _mlStr(j['location']),
        cron: j['cron'] is List ? [for (final c in j['cron'] as List) c.toString()] : [?_mlStr(j['cron'])],
        timezone: _mlStr(j['timezone']),
        status: (j['status']?.toString() ?? '').toUpperCase(),
        nextTickAt: _mlNum(j['nextTickAt']),
      );

  bool get running => status == 'RUNNING';

  /// `20 0,6,12,18 * * * · 20 7 * * * (UTC)`.
  String get cronWords => '${cron.join(' · ')}${timezone == null ? '' : ' ($timezone)'}';
}

/// A sensor (`ml.sensors[]`): RUNNING or STOPPED.
class MlSensor {
  const MlSensor({required this.name, this.location, this.status = ''});
  final String name;
  final String? location;
  final String status;

  factory MlSensor.fromJson(Map<String, dynamic> j) => MlSensor(name: j['name']?.toString() ?? '', location: _mlStr(j['location']), status: (j['status']?.toString() ?? '').toUpperCase());

  bool get running => status == 'RUNNING';
}

/// `GET /api/estate` → `ml`: the ML workspace as the ops service reads it through Dagster's
/// GraphQL API on the webserver: the code locations, the last runs, the run counts, the pools,
/// the assets with their checks, the schedules and sensors, and the Dagster UI to open. Every key
/// is optional: an absent block shows nothing, and an `error` shows one muted line instead.
class MlWorkspace {
  const MlWorkspace({
    this.uiUrl,
    this.readAt,
    this.error,
    this.locations = const [],
    this.runs = const [],
    this.queued,
    this.running,
    this.succeeded24h,
    this.failed24h,
    this.pools = const [],
    this.maxConcurrentRuns,
    this.assets = const [],
    this.schedules = const [],
    this.sensors = const [],
  });

  /// The namespace the workspace runs in on the map.
  static const String namespace = 'ml';

  final String? uiUrl;
  final num? readAt;
  final String? error;
  final List<MlLocation> locations;
  final List<MlRun> runs;

  /// `counts`: runs queued and running now, succeeded and failed in the last 24 h; null when the
  /// service did not send the count.
  final int? queued;
  final int? running;
  final int? succeeded24h;
  final int? failed24h;
  final List<MlPool> pools;
  final int? maxConcurrentRuns;
  final List<MlAsset> assets;
  final List<MlSchedule> schedules;
  final List<MlSensor> sensors;

  /// The block, or null when `ml` is absent or not an object.
  static MlWorkspace? fromJson(Object? j) {
    if (j is! Map) return null;
    final Map<String, dynamic> m = j.cast<String, dynamic>();
    final Object? counts = m['counts'];
    int? count(String key) => counts is Map ? _mlNum(counts[key])?.round() : null;
    return MlWorkspace(
      uiUrl: _mlStr(m['uiUrl']),
      readAt: _mlNum(m['readAt']),
      error: _mlStr(m['error']),
      locations: [for (final l in _mlRows(m['locations'])) MlLocation.fromJson(l)],
      runs: [for (final r in _mlRows(m['runs'])) MlRun.fromJson(r)],
      queued: count('queued'),
      running: count('running'),
      succeeded24h: count('succeeded24h'),
      failed24h: count('failed24h'),
      pools: [for (final p in _mlRows(m['pools'])) MlPool.fromJson(p)],
      maxConcurrentRuns: _mlNum(m['maxConcurrentRuns'])?.round(),
      assets: [for (final a in _mlRows(m['assets'])) MlAsset.fromJson(a)],
      schedules: [for (final s in _mlRows(m['schedules'])) MlSchedule.fromJson(s)],
      sensors: [for (final s in _mlRows(m['sensors'])) MlSensor.fromJson(s)],
    );
  }

  /// The read failed: one muted line says so, and nothing else of the block draws.
  bool get failed => error != null;

  /// What relative times count from: the read (the service's clock, the same as the runs'), else
  /// the reader's clock.
  num get now => readAt ?? DateTime.now().millisecondsSinceEpoch / 1000;

  /// How long before the read an epoch stamp was: `42s ago`, `12m ago`, `3h 10m ago`; `—` for none.
  String ageWords(num? at) => at == null ? '—' : '${_mlAge(now - at)} ago';

  /// The materialized assets: the late and the failing first, then the newest.
  List<MlAsset> get materialized {
    final List<MlAsset> out = [for (final a in assets) if (a.materialized) a];
    out.sort((a, b) => a.needsAttention != b.needsAttention ? (a.needsAttention ? -1 : 1) : b.lastMaterializedAt!.compareTo(a.lastMaterializedAt!));
    return out;
  }

  /// The assets never materialized.
  List<MlAsset> get neverMaterialized => [for (final a in assets) if (!a.materialized) a];

  /// `gpu 0/1 · ingest 0/1 · refresh 0/1` (with `· 2 queued` after a pool where runs wait); null
  /// without pools.
  String? get poolsWords => pools.isEmpty ? null : pools.map((p) => p.words).join(' · ');

  /// `max 3 runs at once`: the run queue's ceiling; null when not sent.
  String? get ceilingWords {
    final int? max = maxConcurrentRuns;
    return max == null ? null : 'max $max run${max == 1 ? '' : 's'} at once';
  }

  /// Both on one line: `gpu 0/1 · ingest 0/1 · refresh 0/1 · max 3 runs at once`; null when
  /// neither came.
  String? get poolsLine {
    final List<String> parts = [?poolsWords, ?ceilingWords];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// `RUNS · LAST 24 H · 1 SUCCEEDED · 3 FAILED`, with what runs and waits now when any does.
  String get runsCaption => [
        'RUNS',
        if ((running ?? 0) > 0) '$running RUNNING',
        if ((queued ?? 0) > 0) '$queued QUEUED',
        if (succeeded24h != null || failed24h != null) 'LAST 24 H · ${succeeded24h ?? 0} SUCCEEDED · ${failed24h ?? 0} FAILED',
      ].join(' · ');

  /// The run with [id], or null.
  MlRun? run(String id) => runs.where((r) => r.id == id).firstOrNull;
}

// ---- the data lake: Garage S3 in namespace datalake, read by the ops service ----

/// An instant from the JSON as epoch seconds: a number, a string that reads as one, or an ISO
/// stamp; null for anything else.
num? _lakeAt(Object? v) {
  if (v is num) return v;
  if (v is! String || v.isEmpty) return null;
  final num? n = num.tryParse(v);
  if (n != null) return n;
  final DateTime? t = DateTime.tryParse(v);
  return t == null ? null : t.millisecondsSinceEpoch / 1000;
}

/// A whole number from the JSON (a num, or a string that reads as one); null for anything else.
int? _lakeInt(Object? v) => _mlNum(v)?.round();

/// A day (`2026-10-02`) in the reader's time zone from epoch seconds.
String _lakeDay(num at) {
  final DateTime t = DateTime.fromMillisecondsSinceEpoch((at * 1000).round(), isUtc: true).toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)}';
}

/// [rows] with the newest [at] first and those without one last; equal stamps keep the service's
/// order.
List<T> _newestFirst<T>(List<T> rows, num? Function(T) at) {
  final List<(int, T)> indexed = [...rows.indexed];
  indexed.sort((a, b) {
    final num? x = at(a.$2), y = at(b.$2);
    final int c = x == null ? (y == null ? 0 : 1) : y == null ? -1 : y.compareTo(x);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  return [for (final (_, r) in indexed) r];
}

/// A count as the console says it: `340`, `12.3k`, `456k`, `1.2M`; `—` for none.
String countWords(num? n) {
  if (n == null) return '—';
  if (n < 10000) return '${n.round()}';
  if (n < 1e6) return '${(n / 1e3).toStringAsFixed(n < 1e5 ? 1 : 0)}k';
  return '${(n / 1e6).toStringAsFixed(1)}M';
}

/// `lake.health`: Garage's cluster health (`GetClusterHealth`): `healthy`, `degraded` (every
/// partition has a write quorum, not every replica is up) or `unavailable` (a partition has no
/// write quorum: writes fail, reads may still answer); the nodes known, connected and storing; the
/// partitions with a write quorum and with every replica up.
class LakeHealth {
  const LakeHealth({this.status, this.knownNodes, this.connectedNodes, this.storageNodes, this.storageNodesUp, this.partitions, this.partitionsQuorum, this.partitionsAllOk});

  /// Lower-cased; null when the service sent none.
  final String? status;
  final int? knownNodes;
  final int? connectedNodes;
  final int? storageNodes;
  final int? storageNodesUp;
  final int? partitions;
  final int? partitionsQuorum;
  final int? partitionsAllOk;

  /// The block, or null when `health` is absent or not an object.
  static LakeHealth? fromJson(Object? j) => j is Map
      ? LakeHealth(
          status: _mlStr(j['status'])?.toLowerCase(),
          knownNodes: _lakeInt(j['knownNodes']),
          connectedNodes: _lakeInt(j['connectedNodes']),
          storageNodes: _lakeInt(j['storageNodes']),
          storageNodesUp: _lakeInt(j['storageNodesUp']),
          partitions: _lakeInt(j['partitions']),
          partitionsQuorum: _lakeInt(j['partitionsQuorum']),
          partitionsAllOk: _lakeInt(j['partitionsAllOk']),
        )
      : null;

  bool get healthy => status == 'healthy';

  /// `healthy`, `degraded`, `unavailable`; `not read` when the service sent no status.
  String get statusWord => status ?? 'not read';

  /// `2/2 nodes`: the storage nodes up of those in the layout, else the nodes connected of those
  /// known; null when neither pair came.
  String? get nodesWords {
    if (storageNodes != null && storageNodesUp != null) return '$storageNodesUp/$storageNodes nodes';
    if (knownNodes != null && connectedNodes != null) return '$connectedNodes/$knownNodes nodes';
    return null;
  }

  /// `256/256 partitions` (those with a write quorum), then `· 200/256 all replicas up` when fewer
  /// have every replica up; null without a partition count.
  String? get partitionsWords {
    final int? total = partitions;
    if (total == null) return null;
    final int? quorum = partitionsQuorum ?? partitionsAllOk;
    final int? allOk = partitionsAllOk;
    final String head = '${quorum ?? '—'}/$total partitions';
    return quorum != null && allOk != null && allOk < quorum ? '$head · $allOk/$total all replicas up' : head;
  }

  /// What follows the status word: `2/2 nodes · 256/256 partitions`.
  String get detailWords => [?nodesWords, ?partitionsWords].join(' · ');

  /// The HEALTH line: `healthy · 2/2 nodes · 256/256 partitions`.
  String get line => [statusWord, ?nodesWords, ?partitionsWords].join(' · ');

  /// Every count the service sent, for the line's tooltip.
  String get countsWords => [
        if (knownNodes != null) '$knownNodes known',
        if (connectedNodes != null) '$connectedNodes connected',
        if (storageNodes != null) '$storageNodes storing${storageNodesUp == null ? '' : ' ($storageNodesUp up)'}',
        if (partitions != null) '$partitions partitions',
        if (partitionsQuorum != null) '$partitionsQuorum with a write quorum',
        if (partitionsAllOk != null) '$partitionsAllOk with every replica up',
      ].join(' · ');
}

/// A Garage node (`lake.nodes[]`, `GetClusterStatus`): its hostname and zone, up or not, its layout
/// capacity, the free and total bytes of its data and metadata disks, its version, and how long
/// since it was last seen (null while connected).
class LakeNode {
  const LakeNode({required this.hostname, this.zone, this.isUp, this.capacity, this.dataAvailable, this.dataTotal, this.metaAvailable, this.metaTotal, this.version, this.lastSeenSecsAgo});
  final String hostname;
  final String? zone;
  final bool? isUp;
  final num? capacity;
  final num? dataAvailable;
  final num? dataTotal;
  final num? metaAvailable;
  final num? metaTotal;
  final String? version;
  final num? lastSeenSecsAgo;

  factory LakeNode.fromJson(Map<String, dynamic> j) => LakeNode(
        hostname: j['hostname']?.toString() ?? '',
        zone: _mlStr(j['zone']),
        isUp: j['isUp'] is bool ? j['isUp'] as bool : null,
        capacity: _mlNum(j['capacity']),
        dataAvailable: _mlNum(j['dataAvailable']),
        dataTotal: _mlNum(j['dataTotal']),
        metaAvailable: _mlNum(j['metaAvailable']),
        metaTotal: _mlNum(j['metaTotal']),
        version: _mlStr(j['version']),
        lastSeenSecsAgo: _mlNum(j['lastSeenSecsAgo']),
      );

  bool get down => isUp == false;

  /// `garage-0 · spark1`.
  String get label => [if (hostname.isNotEmpty) hostname, ?zone].join(' · ');

  /// `UP`, `DOWN`, or `NOT READ` when the service did not say.
  String get upWord => switch (isUp) { true => 'UP', false => 'DOWN', null => 'NOT READ' };

  /// The data disk's free share (0..1), the bar's fill; null unless both numbers came.
  double? get dataFree {
    final num? free = dataAvailable, total = dataTotal;
    return free == null || total == null || total <= 0 ? null : (free / total).clamp(0.0, 1.0).toDouble();
  }

  /// Under a tenth free (kubelet's default DiskPressure line): the bar takes the error colour.
  bool get dataLow => (dataFree ?? 1) < 0.1;

  /// `1.0 TB free of 4.0 TB`; `data not read` without a total.
  String get dataWords => dataTotal == null ? 'data not read' : '${bytesWords(dataAvailable)} free of ${bytesWords(dataTotal)}';

  /// `last seen 5m ago`; null while connected.
  String? get lastSeenWords => lastSeenSecsAgo == null ? null : 'last seen ${_mlAge(lastSeenSecsAgo!)} ago';

  /// What the row's tooltip adds: version, layout capacity, the metadata disk, the last sighting.
  String get tooltip => [
        label,
        ?version,
        if (capacity != null) 'layout capacity ${bytesWords(capacity)}',
        if (metaTotal != null) 'metadata ${bytesWords(metaAvailable)} free of ${bytesWords(metaTotal)}',
        ?lastSeenWords,
      ].join(' · ');
}

/// A key's grant on a bucket (`buckets[].grants[]`): read, write, owner.
class LakeGrant {
  const LakeGrant({required this.key, this.read = false, this.write = false, this.owner = false});
  final String key;
  final bool read;
  final bool write;
  final bool owner;

  factory LakeGrant.fromJson(Map<String, dynamic> j) => LakeGrant(key: j['key']?.toString() ?? '', read: j['read'] == true, write: j['write'] == true, owner: j['owner'] == true);

  /// Garage's letters: `rw`, `r`, `rwo`; `—` for a grant of nothing.
  String get rights {
    final String letters = [if (read) 'r', if (write) 'w', if (owner) 'o'].join();
    return letters.isEmpty ? '—' : letters;
  }

  /// `sources-poller rw`.
  String get words => '$key $rights';
}

/// A prefix of a bucket (`buckets[].prefixes[]`): its objects, bytes and last write (epoch s);
/// `truncated` when the listing stopped at its cap, so the counts are at least these.
class LakePrefix {
  const LakePrefix({required this.prefix, this.objects, this.bytes, this.lastModified, this.truncated = false});
  final String prefix;
  final int? objects;
  final num? bytes;
  final num? lastModified;
  final bool truncated;

  factory LakePrefix.fromJson(Map<String, dynamic> j) => LakePrefix(
        prefix: j['prefix']?.toString() ?? '',
        objects: _lakeInt(j['objects']),
        bytes: _mlNum(j['bytes']),
        lastModified: _lakeAt(j['lastModified']),
        truncated: j['truncated'] == true,
      );

  /// `240`, `240+` when the listing was cut short; `—` when not counted.
  String get objectsCount => objects == null ? '—' : '${countWords(objects)}${truncated ? '+' : ''}';

  /// `240 obj · 18 MB`.
  String get sizeWords => '$objectsCount obj · ${bytesWords(bytes)}';
}

/// A bucket (`lake.buckets[]`): its objects and bytes, uploads left unfinished, when it was created
/// and last written (epoch s; null = never), the keys granted on it, its prefixes.
class LakeBucket {
  const LakeBucket({required this.name, this.objects, this.bytes, this.unfinishedUploads, this.created, this.lastWrite, this.grants = const [], this.prefixes = const []});
  final String name;
  final int? objects;
  final num? bytes;
  final int? unfinishedUploads;
  final num? created;
  final num? lastWrite;
  final List<LakeGrant> grants;
  final List<LakePrefix> prefixes;

  factory LakeBucket.fromJson(Map<String, dynamic> j) => LakeBucket(
        name: j['name']?.toString() ?? '',
        objects: _lakeInt(j['objects']),
        bytes: _mlNum(j['bytes']),
        unfinishedUploads: _lakeInt(j['unfinishedUploads']),
        created: _lakeAt(j['created']),
        lastWrite: _lakeAt(j['lastWrite']),
        grants: [for (final g in _mlRows(j['grants'])) LakeGrant.fromJson(g)],
        prefixes: [for (final p in _mlRows(j['prefixes'])) LakePrefix.fromJson(p)],
      );

  /// No objects and no bytes.
  bool get empty => (objects ?? 0) == 0 && (bytes ?? 0) == 0;

  /// `250 obj · 968 MB`; `empty`.
  String get sizeWords => empty ? 'empty' : '${countWords(objects)} obj · ${bytesWords(bytes)}';

  /// The prefixes, the newest write first.
  List<LakePrefix> get prefixesByWrite => _newestFirst(prefixes, (p) => p.lastModified);

  /// `sources-poller rw · ml-lab r · …`; empty without grants.
  String get grantsWords => grants.map((g) => g.words).join(' · ');

  /// The row's tooltip: the name, the day it was created, uploads left unfinished.
  String get tooltip => [
        name,
        if (created case final num at) 'created ${_lakeDay(at)}',
        if ((unfinishedUploads ?? 0) > 0) '$unfinishedUploads unfinished upload${unfinishedUploads == 1 ? '' : 's'}',
      ].join(' · ');
}

/// A poller's last Job (`pollers[].lastJob`): its name, SUCCEEDED / FAILED / RUNNING, when it
/// started and finished (epoch s), how long it ran.
class LakeJob {
  const LakeJob({required this.name, this.status = '', this.startedAt, this.finishedAt, this.durationS});
  final String name;
  final String status;
  final num? startedAt;
  final num? finishedAt;
  final num? durationS;

  /// The job, or null when `lastJob` is absent or not an object.
  static LakeJob? fromJson(Object? j) => j is Map
      ? LakeJob(
          name: j['name']?.toString() ?? '',
          status: (j['status']?.toString() ?? '').toUpperCase(),
          startedAt: _lakeAt(j['startedAt']),
          finishedAt: _lakeAt(j['finishedAt']),
          durationS: _mlNum(j['durationS']),
        )
      : null;

  /// The chip's kind, in the runs' words: `ok` (SUCCEEDED), `failed` (FAILED), `running`
  /// (RUNNING); `unknown` for anything else.
  String get statusKind => switch (status) {
        'SUCCEEDED' || 'SUCCESS' || 'COMPLETE' => 'ok',
        'FAILED' || 'FAILURE' => 'failed',
        'RUNNING' || 'ACTIVE' => 'running',
        _ => 'unknown',
      };

  /// `12.0 s`, `2m 05s`; `—` when not measured.
  String get durationWords => MlRun.durationOf(durationS);
}

/// A source poller (`lake.pollers[]`): a CronJob that writes the lake — its schedule, suspended or
/// not, when it was last scheduled and last succeeded (epoch s), its Jobs running now, its last
/// Job, and whether the service counts it late against its schedule.
class LakePoller {
  const LakePoller({required this.name, this.namespace, this.schedule, this.suspended = false, this.lastScheduleAt, this.lastSuccessAt, this.active = 0, this.lastJob, this.late = false});
  final String name;
  final String? namespace;
  final String? schedule;
  final bool suspended;
  final num? lastScheduleAt;
  final num? lastSuccessAt;
  final int active;
  final LakeJob? lastJob;
  final bool late;

  factory LakePoller.fromJson(Map<String, dynamic> j) => LakePoller(
        name: j['name']?.toString() ?? '',
        namespace: _mlStr(j['namespace']),
        schedule: _mlStr(j['schedule']),
        suspended: j['suspended'] == true,
        lastScheduleAt: _lakeAt(j['lastScheduleAt']),
        lastSuccessAt: _lakeAt(j['lastSuccessAt']),
        active: j['active'] is List ? (j['active'] as List).length : _lakeInt(j['active']) ?? 0,
        lastJob: LakeJob.fromJson(j['lastJob']),
        late: j['late'] == true,
      );

  /// `odds`; `odds · sources` for a poller outside the lake's namespace.
  String get label => namespace == null || namespace == LakeWorkspace.namespace ? name : '$name · $namespace';

  /// The schedule in words: `every 10 min` for `*/10 * * * *`, else the cron as written.
  String get scheduleWords => scheduleWordsOf(schedule);

  /// `*/N * * * *` → `every N min` (`every minute` for 1); any other cron as it is (spaces
  /// collapsed); `—` for none.
  static String scheduleWordsOf(String? cron) {
    final String text = (cron ?? '').trim();
    if (text.isEmpty) return '—';
    final List<String> fields = text.split(RegExp(r'\s+'));
    final RegExpMatch? every = fields.length == 5 && fields.skip(1).every((f) => f == '*') ? RegExp(r'^\*/([1-9]\d*)$').firstMatch(fields.first) : null;
    if (every != null) return every[1] == '1' ? 'every minute' : 'every ${every[1]} min';
    return fields.join(' ');
  }

  /// The last Job failed.
  bool get failing => lastJob?.statusKind == 'failed';
}

/// `lake.endpoints`: the S3 endpoint in the cluster, the region, and the LAN endpoints the host
/// pipeline reads through until it retires (`lanTransitional`).
class LakeEndpoints {
  const LakeEndpoints({this.inCluster, this.region, this.lan = const [], this.lanTransitional = false});
  final String? inCluster;
  final String? region;
  final List<String> lan;
  final bool lanTransitional;

  /// The block, or null when `endpoints` is absent or not an object.
  static LakeEndpoints? fromJson(Object? j) => j is Map
      ? LakeEndpoints(
          inCluster: _mlStr(j['inCluster']),
          region: _mlStr(j['region']),
          lan: j['lan'] is List ? [for (final u in j['lan'] as List) ?_mlStr(u)] : [?_mlStr(j['lan'])],
          lanTransitional: j['lanTransitional'] == true,
        )
      : null;

  bool get isEmpty => inCluster == null && region == null && lan.isEmpty;
}

/// `GET /api/estate` → `lake`: the data lake (Garage S3 in namespace `datalake`, the shared home
/// for raw and curated data) as the ops service reads it through Garage's admin API and an S3
/// listing: the cluster's health, its nodes, the buckets with their grants and prefixes, the source
/// pollers (CronJobs) and the endpoints. Every key is optional: an absent block shows nothing, and
/// an `error` shows one muted line instead.
class LakeWorkspace {
  const LakeWorkspace({this.readAt, this.error, this.health, this.nodes = const [], this.buckets = const [], this.pollers = const [], this.endpoints});

  /// The namespace the lake runs in on the map.
  static const String namespace = 'datalake';

  final num? readAt;
  final String? error;
  final LakeHealth? health;
  final List<LakeNode> nodes;
  final List<LakeBucket> buckets;
  final List<LakePoller> pollers;
  final LakeEndpoints? endpoints;

  /// The block, or null when `lake` is absent or not an object.
  static LakeWorkspace? fromJson(Object? j) {
    if (j is! Map) return null;
    final Map<String, dynamic> m = j.cast<String, dynamic>();
    return LakeWorkspace(
      readAt: _lakeAt(m['readAt']),
      error: _mlStr(m['error']),
      health: LakeHealth.fromJson(m['health']),
      nodes: [for (final n in _mlRows(m['nodes'])) LakeNode.fromJson(n)],
      buckets: [for (final b in _mlRows(m['buckets'])) LakeBucket.fromJson(b)],
      pollers: [for (final p in _mlRows(m['pollers'])) LakePoller.fromJson(p)],
      endpoints: LakeEndpoints.fromJson(m['endpoints']),
    );
  }

  /// The read failed: one muted line says so, and nothing else of the block draws.
  bool get failed => error != null;

  /// What relative times count from: the read (the service's clock), else the reader's clock.
  num get now => readAt ?? DateTime.now().millisecondsSinceEpoch / 1000;

  /// How long before the read an epoch stamp was: `42s ago`, `4m ago`, `2h 3m ago`; `—` for none.
  String ageWords(num? at) => at == null ? '—' : '${_mlAge(now - at)} ago';

  /// Every bucket's objects and bytes.
  int get objects => buckets.fold(0, (a, b) => a + (b.objects ?? 0));
  num get bytes => buckets.fold<num>(0, (a, b) => a + (b.bytes ?? 0));

  /// The version every node runs (`v2.4.1`); null when they differ or none said.
  String? get version {
    final Set<String> versions = {for (final n in nodes) ?n.version};
    return versions.length == 1 ? versions.single : null;
  }

  /// `BUCKETS · 5 · 250 OBJ · 968 MB`, `BUCKETS · 5 · ALL EMPTY`; `BUCKETS` without any.
  String get bucketsCaption {
    if (buckets.isEmpty) return 'BUCKETS';
    if (buckets.every((b) => b.empty)) return 'BUCKETS · ${buckets.length} · ALL EMPTY';
    return 'BUCKETS · ${buckets.length} · ${countWords(objects)} OBJ · ${bytesWords(bytes).toUpperCase()}';
  }

  /// `POLLERS`, with the failed, the late and the suspended counted: `POLLERS · 1 FAILED · 1 LATE`.
  String get pollersCaption {
    final int failing = pollers.where((p) => p.failing).length, late = pollers.where((p) => p.late).length, suspended = pollers.where((p) => p.suspended).length;
    return ['POLLERS', if (failing > 0) '$failing FAILED', if (late > 0) '$late LATE', if (suspended > 0) '$suspended SUSPENDED'].join(' · ');
  }

  /// Every bucket's prefixes, the newest write first: the fleet table's rows.
  List<(LakeBucket, LakePrefix)> get prefixesByWrite => _newestFirst([for (final b in buckets) for (final p in b.prefixes) (b, p)], (e) => e.$2.lastModified);
}

/// The estate: one object with everything the console draws.
class Estate {
  const Estate({
    required this.nodes,
    required this.edges,
    required this.boundaries,
    required this.deploys,
    required this.events,
    required this.changes,
    required this.agents,
    required this.asks,
    required this.crews,
    required this.models,
    required this.platformServices,
    required this.teams,
    required this.policies,
    this.delivery = const [],
    this.agentTools = const [],
    this.agentRuns = const [],
    required this.sources,
    required this.needsYou,
    required this.overnight,
    required this.changedByWho,
    required this.different,
    required this.comingToday,
    required this.handoffCaption,
    required this.handoffText,
    required this.principals,
    this.isFixture = true,
    this.at = '',
    this.board = const Size(844, 616),
    this.pitch = const Size(60, 80),
    this.mapLegend,
    this.alerts,
    this.deliveryPrs = const [],
    this.deliveryKustomizations = const [],
    this.deliveryCi = const [],
    this.deliveryReadAt,
    this.deliveryError,
    this.prs = const [],
    this.kustomizations = const [],
    this.ci = const [],
    this.nodeOrder = const [],
    this.k8sNodes = const {},
    this.tiers = const [],
    this.grid,
    this.ml,
    this.lake,
    this.counters = const {},
  });

  final List<ServiceNode> nodes;
  final List<MapEdge> edges;
  final List<Boundary> boundaries;
  final List<Deploy> deploys;
  final List<(int, String, String)> events;
  final List<Change> changes;
  final List<Agent> agents;
  final List<Ask> asks;
  final List<Crew> crews;
  final List<ModelDeployment> models;
  final List<PlatformService> platformServices;
  final List<Team> teams;
  final List<Policy> policies;
  final List<DeliveryDay> delivery;
  final List<(String, String)> agentTools;
  final List<RunBin> agentRuns;
  final List<Source> sources;
  final List<BriefRow> needsYou;
  final List<BriefRow> overnight;
  final List<BriefRow> changedByWho;
  final List<BriefRow> different;
  final List<BriefRow> comingToday;
  final String handoffCaption;
  final String handoffText;
  final List<(String, String, String, String, String, String?)> principals;
  final bool isFixture;
  final String at;

  /// The map's board (the drawing's size, in board units) and the pitch: the cell every node
  /// owns (`map.pitch`, the service's contract; the fixture's nodes sit on a 60×80 hit target).
  final Size board;
  final Size pitch;

  /// The map's legend line from the service (`map.legend`); null = the console's own caption.
  final String? mapLegend;

  /// The service's alert list, in its order; null when the service did not send one and the
  /// nodes derive their own.
  final List<EstateAlert>? alerts;

  /// Delivery beyond the days: open pull requests, Flux Kustomizations and CI runs, as the
  /// service sends them (the tray reads them later).
  final List<Map<String, dynamic>> deliveryPrs;
  final List<Map<String, dynamic>> deliveryKustomizations;
  final List<Map<String, dynamic>> deliveryCi;
  final String? deliveryReadAt;
  final String? deliveryError;

  /// The same delivery block, typed: the tray's cards, the Flux state behind the DEPLOYING chip,
  /// the CI runs.
  final List<DeliveryPr> prs;
  final List<Kustomization> kustomizations;
  final List<CiRun> ci;

  /// Any Kustomization reconciling (not ready, not suspended).
  bool get deploying => kustomizations.any((k) => k.deploying);

  /// The cluster's nodes: `k8s.nodeOrder` (the strip's order) and `k8s.nodes[name]`; empty when
  /// the service sent neither, and the strip stays hidden.
  final List<String> nodeOrder;
  final Map<String, K8sNode> k8sNodes;

  /// `map.tiers` (the bands' order) and `map.grid`, as sent.
  final List<String> tiers;
  final MapGrid? grid;

  /// `ml`: the ML workspace (Dagster) as the ops service reads it; null when the service sent no
  /// block, and nothing ML shows.
  final MlWorkspace? ml;

  /// `lake`: the data lake (Garage S3) as the ops service reads it; null when the service sent no
  /// block, and nothing lake shows.
  final LakeWorkspace? lake;

  /// The service's running counters (`cf_total`, `omni_success`, `nats_in`, …) since each started.
  final Map<String, num> counters;

  /// The nodes in the strip's order: `nodeOrder` first (a name without a record is a bare card),
  /// then any node the order left out.
  List<K8sNode> get k8sNodeList => [
        for (final name in nodeOrder) k8sNodes[name] ?? K8sNode(name: name),
        for (final n in k8sNodes.values) if (!nodeOrder.contains(n.name)) n,
      ];

  /// The live estate from the ops service's JSON, with the fixtures filling what the
  /// service does not send (agents, crews, teams, policies, principals).
  factory Estate.fromJson(Map<String, dynamic> j) {
    final Estate f = fixtures;
    List<BriefRow> rows(String key) => [for (final r in ((j['sinceYouLeft'] as Map?)?[key] as List? ?? const [])) BriefRow.fromJson((r as Map).cast<String, dynamic>())];
    final List<EstateAlert>? alerts = j['alerts'] is List ? [for (final a in j['alerts'] as List) if (a is Map) EstateAlert.fromJson(a.cast<String, dynamic>())] : null;
    final Map<String, List<(String, String)>> alertsByNode = {};
    for (final a in alerts ?? const <EstateAlert>[]) {
      (alertsByNode[a.node] ??= []).add((a.chip, a.sentence));
    }
    final List<ServiceNode> nodes = [
      for (final n in (j['nodes'] as List? ?? const []))
        if (n is Map) ServiceNode.fromJson(n.cast<String, dynamic>(), alerts: alerts == null ? null : alertsByNode[n['id'].toString()] ?? const []),
    ];
    final Map<String, dynamic> map = (j['map'] as Map?)?.cast<String, dynamic>() ?? const {};
    Size? pair(Object? v) => v is List && v.length == 2 && v[0] is num && v[1] is num ? Size((v[0] as num).toDouble(), (v[1] as num).toDouble()) : null;
    final Map<String, dynamic> k8s = (j['k8s'] as Map?)?.cast<String, dynamic>() ?? const {};
    final Map<String, dynamic> nodeMaps = (k8s['nodes'] as Map?)?.cast<String, dynamic>() ?? const {};
    final Map<String, K8sNode> k8sNodes = {
      for (final e in nodeMaps.entries)
        if (K8sNode.fromJson(e.key, e.value, alerts: alertsByNode['${K8sNode.idPrefix}${e.key}'] ?? const []) case final K8sNode n) e.key: n,
    };
    final List<String> nodeOrder = k8s['nodeOrder'] is List ? [for (final n in k8s['nodeOrder'] as List) n.toString()] : k8sNodes.keys.toList();
    final Object? delivery = j['delivery'];
    final Map<String, dynamic> deliveryMap = delivery is Map ? delivery.cast<String, dynamic>() : const {};
    final List deliveryDays = delivery is List ? delivery : deliveryMap['days'] as List? ?? const [];
    List<Map<String, dynamic>> maps(String key) => [for (final x in (deliveryMap[key] as List? ?? const [])) if (x is Map) x.cast<String, dynamic>()];
    return Estate(
      nodes: nodes.isEmpty ? f.nodes : nodes,
      edges: [for (final e in (j['edges'] as List? ?? const [])) if (MapEdge.fromJson(e) case final MapEdge edge) edge],
      boundaries: [for (final b in (j['boundaries'] as List? ?? const [])) if (b is Map) Boundary.fromJson(b.cast<String, dynamic>())],
      deploys: const [],
      events: const [],
      changes: [for (final c in (j['changes'] as List? ?? const [])) Change.fromJson((c as Map).cast<String, dynamic>())],
      agents: (j['agents'] as List?)?.isNotEmpty == true ? [for (final a in j['agents'] as List) Agent.fromJson((a as Map).cast<String, dynamic>())] : f.agents,
      asks: j['agents'] is List ? [for (final a in (j['asks'] as List? ?? const [])) Ask.fromJson((a as Map).cast<String, dynamic>())] : f.asks,
      crews: (j['crews'] as List?)?.isNotEmpty == true ? [for (final c in j['crews'] as List) Crew.fromJson((c as Map).cast<String, dynamic>())] : f.crews,
      agentTools: [for (final x in (j['agentTools'] as List? ?? const [])) if (x is List && x.length == 2) (x[0].toString(), x[1].toString())],
      agentRuns: [for (final b in (j['agentRuns'] as List? ?? const [])) RunBin.fromJson((b as Map).cast<String, dynamic>())],
      models: [for (final m in (j['models'] as List? ?? const [])) ModelDeployment.fromJson((m as Map).cast<String, dynamic>())],
      platformServices: [for (final p in (j['platformServices'] as List? ?? const [])) PlatformService.fromJson((p as Map).cast<String, dynamic>())],
      teams: (j['teams'] as List?)?.map((x) => Team.fromJson((x as Map).cast<String, dynamic>())).toList() ?? f.teams,
      policies: (j['policies'] as List?)?.map((x) => Policy.fromJson((x as Map).cast<String, dynamic>())).toList() ?? f.policies,
      delivery: [for (final d in deliveryDays) if (d is Map) DeliveryDay.fromJson(d.cast<String, dynamic>())],
      deliveryPrs: maps('prs'),
      deliveryKustomizations: maps('kustomizations'),
      deliveryCi: maps('ci'),
      deliveryReadAt: deliveryMap['readAt']?.toString(),
      deliveryError: deliveryMap['error']?.toString(),
      prs: [for (final m in maps('prs')) DeliveryPr.fromJson(m)],
      kustomizations: [for (final m in maps('kustomizations')) Kustomization.fromJson(m)],
      ci: [for (final m in maps('ci')) CiRun.fromJson(m)],
      sources: [for (final s in (j['sources'] as List? ?? const [])) Source.fromJson((s as Map).cast<String, dynamic>())],
      needsYou: rows('needsYou'),
      overnight: rows('overnight'),
      changedByWho: rows('changedByWho'),
      different: rows('different'),
      comingToday: rows('comingToday'),
      handoffCaption: 'HANDOFF · From the watcher, ${(j['at'] ?? '').toString().replaceFirst('T', ' ').substring(0, (j['at'] ?? '').toString().length.clamp(0, 16))}',
      handoffText: 'Live readings from the ops service. Values are measured; every number on the map came from a tool read at the time above.',
      principals: f.principals,
      isFixture: false,
      at: j['at']?.toString() ?? '',
      board: pair(map['board']) ?? const Size(844, 616),
      pitch: pair(map['pitch']) ?? const Size(60, 80),
      mapLegend: map['legend']?.toString(),
      alerts: alerts,
      nodeOrder: nodeOrder,
      k8sNodes: k8sNodes,
      tiers: [for (final t in (map['tiers'] as List? ?? const [])) t.toString()],
      grid: MapGrid.fromJson(map['grid']),
      ml: MlWorkspace.fromJson(j['ml']),
      lake: LakeWorkspace.fromJson(j['lake']),
      counters: {for (final e in ((j['counters'] as Map?) ?? const {}).entries) if (e.value is num) e.key.toString(): e.value as num},
    );
  }

  static const Estate fixtures = Estate(
    nodes: [
      ServiceNode(id: 'dns', name: 'public-dns', type: 'DNS', vendor: 'Azure DNS', x: 62, y: 108, env: 'shared', owner: 'platform', path: 'ORG › SUB · SHARED', cost: 0.2, reading: Reading(thr: 900, p99: 18, err: 0.0, sat: 0.12), slo: Slo(99.99, 50), fleet: Fleet(6, 'DNS zones')),
      ServiceNode(id: 'id', name: 'entra-id', type: 'IDENTITY', vendor: 'Entra ID', x: 214, y: 98, env: 'shared', owner: 'platform', path: 'ORG › SUB · SHARED', cost: 0.6, reading: Reading(thr: 320, p99: 140, err: 0.1, sat: 0.31), slo: Slo(99.9, 200), fleet: Fleet(1, 'identity tenant')),
      ServiceNode(id: 'fw', name: 'hub-fw', type: 'FIREWALL', vendor: 'Azure Firewall', x: 214, y: 214, env: 'shared', owner: 'platform', path: 'ORG › SUB · SHARED › VNET · HUB', cost: 1.8, reading: Reading(thr: 2100, p99: 9, err: 0.0, sat: 0.44), slo: Slo(99.99, 20), fleet: Fleet(3, 'firewalls'), actions: ['Reload rules', 'Roll back', 'Fail over', 'Scale out']),
      ServiceNode(id: 'vpn', name: 'vpn-gw', type: 'VPN GATEWAY', vendor: 'VPN Gateway', x: 174, y: 452, env: 'shared', owner: 'platform', path: 'ORG › SUB · SHARED › VNET · HUB', cost: 0.9, reading: Reading(thr: 210, p99: 38, err: 0.2, sat: 0.27), slo: Slo(99.5, 50), fleet: Fleet(5, 'branch connections')),
      ServiceNode(id: 'lb', name: 'lb-web', type: 'LOAD BALANCER', vendor: 'Azure LB', x: 404, y: 158, env: 'prod', owner: 'web', path: 'ORG › SUB · PROD › VNET · PROD › SNET-WEB', cost: 0.3, reading: Reading(thr: 1900, p99: 22, err: 0.1, sat: 0.4), slo: Slo(99.95, 50), fleet: Fleet(20, 'load balancers')),
      ServiceNode(id: 'web', name: 'web-svc', type: 'CONTAINERS', vendor: 'AKS', x: 556, y: 158, env: 'prod', owner: 'web', path: 'ORG › SUB · PROD › VNET · PROD › SNET-WEB', cost: 2.4, reading: Reading(thr: 1800, p99: 210, err: 0.4, sat: 0.62), slo: Slo(99.9, 300), fleet: Fleet(9, 'web services'), instances: 3, actions: ['Scale out', 'Restart', 'Roll back', 'Fail over']),
      ServiceNode(id: 'api', name: 'api-svc', type: 'CONTAINERS', vendor: 'AKS', x: 432, y: 318, env: 'prod', owner: 'api', path: 'ORG › SUB · PROD › VNET · PROD › SNET-APP', cost: 2.4, reading: Reading(thr: 1400, p99: 612, err: 3.2, sat: 0.95), slo: Slo(99.5, 400), fleet: Fleet(14, 'API services', bad: 2), instances: 3, runbook: [RunbookStep('Check queue depth and shed rate', 'READ'), RunbookStep('Scale out by two instances', 'ACTION'), RunbookStep('Lower the shed threshold to 60', 'PR'), RunbookStep('If sql-prod is slow, open the breaker', 'ACTION'), RunbookStep('Page the database owner', 'PAGE')]),
      ServiceNode(id: 'cache', name: 'redis-api', type: 'CACHE', vendor: 'Azure Cache for Redis', x: 612, y: 282, env: 'prod', owner: 'api', path: 'ORG › SUB · PROD › VNET · PROD › SNET-APP', cost: 0.7, reading: Reading(thr: 4100, p99: 4, err: 0.0, sat: 0.55), slo: Slo(99.9, 10), fleet: Fleet(3, 'caches')),
      ServiceNode(id: 'queue', name: 'events', type: 'QUEUE', vendor: 'Event Hubs', x: 612, y: 372, env: 'prod', owner: 'data', path: 'ORG › SUB · PROD › VNET · PROD › SNET-APP', cost: 0.5, reading: Reading(thr: 760, p99: 120, err: 0.0, sat: 0.48), slo: Slo(99.5, 200), fleet: Fleet(2, 'event hubs')),
      ServiceNode(id: 'db', name: 'sql-prod', type: 'DATABASE', vendor: 'Azure SQL', x: 432, y: 488, env: 'prod', owner: 'api', path: 'ORG › SUB · PROD › VNET · PROD › SNET-DATA', cost: 3.1, reading: Reading(thr: 980, p99: 180, err: 0.3, sat: 0.92), slo: Slo(99.9, 200), fleet: Fleet(4, 'databases'), actions: ['Open breaker', 'Close breaker', 'Fail over', 'Scale up'], runbook: [RunbookStep('Check long-running queries', 'READ'), RunbookStep('Kill queries over 30 s', 'ACTION'), RunbookStep('Fail over to the replica', 'ACTION'), RunbookStep('Page the DBA on call', 'PAGE')]),
      ServiceNode(id: 'spark', name: 'dbx-etl', type: 'DATA PLATFORM', vendor: 'Databricks', x: 590, y: 488, env: 'prod', owner: 'data', path: 'ORG › SUB · PROD › VNET · PROD › SNET-DATA', cost: 4.2, reading: Reading(thr: 60, p99: 2400, err: 0.0, sat: 0.7), slo: Slo(99, null), fleet: Fleet(2, 'Databricks workspaces')),
      ServiceNode(id: 'lake', name: 'adls-lake', type: 'OBJECT STORAGE', vendor: 'ADLS Gen2', x: 772, y: 488, env: 'prod', owner: 'data', path: 'ORG › SUB · PROD › private endpoint', cost: 0.4, reading: Reading(thr: 340, p99: 60, err: 0.0, sat: 0.2), slo: Slo(99.9, 100), fleet: Fleet(11, 'storage accounts')),
    ],
    edges: [
      MapEdge('fw', 'lb'), MapEdge('lb', 'web'), MapEdge('web', 'api'), MapEdge('api', 'cache'), MapEdge('api', 'db'), MapEdge('api', 'queue', kind: 'async'), MapEdge('queue', 'spark'), MapEdge('spark', 'lake', kind: 'settle'), MapEdge('vpn', 'fw', kind: 'async'), MapEdge('fw', 'api', kind: 'async'), MapEdge('web', 'id', kind: 'lookup'), MapEdge('dns', 'lb', kind: 'lookup'),
    ],
    boundaries: [],
    deploys: [
      Deploy(40, 'web', 'web-svc v2.14.0 by pipeline-web'),
      Deploy(70, 'api', 'api-svc pool size 64 → 32'),
      Deploy(120, 'fw', 'hub-fw rule 210 added'),
    ],
    events: [
      (80, 'API flood begins at G2', 'api'),
      (86, 'api-svc scaled to 5', 'api'),
      (88, 'Shedding 429s at api-svc', 'api'),
      (108, 'sql-prod outlet narrows', 'db'),
      (112, 'Breaker open on sql-prod', 'db'),
    ],
    changes: [
      Change(
        pr: 412,
        title: 'Grant Reader on sub-prod to data-analysts',
        status: ChangeStatus.deployingDev,
        approvedN: 1,
        approvers: 1,
        files: 1,
        add: 6,
        del: 0,
        by: 'composer for you',
        checks: [('terraform plan', true, null), ('plan: 1 to add, 0 to destroy', true, null)],
        why: 'Access to production: one approver.',
        stages: [Stage('DEV', 0.45, '45%'), Stage('PROD', 0, 'waiting')],
        target: 'api',
        file: 'identity/roles/sub-prod.tf',
        code: [(' ', 'data "azuread_group" "data_analysts" {'), (' ', '  display_name = "data-analysts"'), (' ', '}'), (' ', ''), ('+', 'resource "azurerm_role_assignment" "data_analysts_reader" {'), ('+', '  scope                = local.scopes["sub-prod"]'), ('+', '  role_definition_name = "Reader"'), ('+', '  principal_id         = data.azuread_group.data_analysts.object_id'), ('+', '}')],
      ),
      Change(
        pr: 411,
        title: 'Allow Tcp 443 from 10.20.0.0/16 (branch-b) to snet-app',
        status: ChangeStatus.awaiting,
        approvedN: 0,
        approvers: 1,
        files: 1,
        add: 12,
        del: 0,
        by: 'you',
        checks: [('terraform plan', true, null), ('plan: 1 to add, 0 to destroy', true, null), ('policy no-public-ingress', true, null)],
        why: 'Network change: one approver, then dev before prod.',
        stages: [Stage('DEV', 0, 'waiting'), Stage('PROD', 0, 'waiting')],
        file: 'network/nsg-snet-app.tf',
        code: [('+', 'resource "azurerm_network_security_rule" "branch_b_443" {'), ('+', '  priority  = 210'), ('+', '  direction = "Inbound"'), ('+', '  access    = "Allow"'), ('+', '  protocol  = "Tcp"'), ('+', '  source_address_prefix      = "10.20.0.0/16"'), ('+', '  destination_port_range     = "443"'), ('+', '}')],
      ),
      Change(
        pr: 410,
        title: 'Scale api-svc from 3 to 5 replicas',
        status: ChangeStatus.inDev,
        approvedN: 0,
        approvers: 0,
        files: 1,
        add: 1,
        del: 1,
        by: 'you',
        checks: [('terraform plan', true, null), ('plan: 0 to add, 1 to change', true, null), ('cost: +\$1.60/h', true, null)],
        why: 'Auto-deploys to dev. Production needs one approval.',
        stages: [Stage('DEV', 1, 'done'), Stage('PROD', 0, 'waiting')],
        target: 'api',
        file: 'services/api-svc/values.yaml',
        code: [('-', 'replicas: 3'), ('+', 'replicas: 5')],
      ),
    ],
    agents: [
      Agent(id: 'support-agent', kind: 'WORKLOAD', owner: 'support', model: 'model-large', mi: 'mi-support-agent', rph: 140, steps: 6, fail: 3, tok: 2.1, bud: 3, status: 'NEEDS YOU', scopes: ['search-mcp:read', 'orders-api:read', 'crm-mcp:write', 'refunds ≤ \$200']),
      Agent(id: 'triage-agent', kind: 'WORKLOAD', owner: 'platform', model: 'model-small', mi: 'mi-triage-agent', rph: 12, steps: 9, fail: 8, tok: 0.6, bud: 1, status: 'RUNNING', scopes: ['logs:read', 'metrics:read', 'jira-mcp:write']),
      Agent(id: 'composer', kind: 'OPERATOR', owner: 'platform', model: 'model-large', mi: 'mi-composer', rph: 6, steps: 5, fail: 0, tok: 0.3, bud: 1, status: 'RUNNING', scopes: ['github-mcp:open-pr', 'pipeline:read'], denied: 'merge a pull request'),
      Agent(id: 'finops-agent', kind: 'WORKLOAD', owner: 'finance', model: 'model-large', mi: 'mi-finops-agent', rph: 2, steps: 48, fail: 40, tok: 2.9, bud: 3, status: 'LOOPING', scopes: ['billing-api:read', 'adls-lake:read'], runs: ['c', 'l', 'd', 'c', 'x', 'l']),
      Agent(id: 'data-qa-agent', kind: 'WORKLOAD', owner: 'data', model: 'model-small', mi: 'mi-data-qa', rph: 20, steps: 7, fail: 12, tok: 0.4, bud: 1, status: 'DENIED ×3', scopes: ['dbx-etl:read', 'adls-lake:read'], denied: 'write to /curated'),
      Agent(id: 'release-bot', kind: 'OPERATOR', owner: 'platform', model: 'no model · rules', mi: 'mi-release-bot', rph: 3, steps: 4, fail: 0, tok: 0, bud: 0, status: 'NEEDS YOU', scopes: ['github-mcp:merge', 'pipeline:deploy']),
    ],
    asks: [
      Ask('ask-support', 'support-agent', 'Refund \$420 on order 88172', 'over its \$200 limit'),
      Ask('ask-release', 'release-bot', 'Deploy api-svc v3.3 to prod', 'production needs a human'),
    ],
    crews: [
      Crew('incident-crew', 'SUPERVISOR', 'A lead agent splits the work, workers report back, the lead decides.', 'Investigating api-svc shedding', 'INVESTIGATING', 4, 6, 92, 1.4, [('lead', 'lead', 'model-large'), ('logs-worker', 'worker', 'model-small'), ('metrics-worker', 'worker', 'model-small'), ('changes-worker', 'worker', 'model-small')]),
      Crew('support-desk', 'HANDOFF', 'Agents pass the conversation along to whoever owns the next step.', 'Refund request on order 88172', 'NEEDS YOU', 38, 3, 97, 2.2, [('greeter', 'triage', 'model-small'), ('orders', 'orders', 'model-large'), ('refunds', 'refunds', 'model-large'), ('you', 'human', 'human')]),
      Crew('data-quality', 'PIPELINE', 'Each agent does one stage and passes its output to the next.', 'Nightly data check', 'DENIED ×3', 1, 2, 88, 0.4, [('profiler', 'stage 1', 'model-small'), ('checker', 'stage 2', 'model-small'), ('writer', 'stage 3', 'model-small')]),
      Crew('change-council', 'COUNCIL', 'One agent drafts, several review in parallel, a judge decides.', 'Reviewing a network rule', 'DONE', 6, 4, 100, 0.9, [('drafter', 'drafts', 'model-large'), ('security-review', 'reviews', 'model-large'), ('cost-review', 'reviews', 'model-small'), ('judge', 'decides', 'model-large')]),
      Crew('finops-analyst', 'SINGLE AGENT', 'One agent in conversation with a person, using tools.', 'Why did dbx-etl cost go up?', 'LOOPING', 2, 0, 60, 2.9, [('finops-agent', 'analyst', 'model-large'), ('you', 'human', 'human')]),
    ],
    models: [
      ModelDeployment('model-large', 'HOSTED', 'Provider API · eastus2', '2026-06 pinned', 'THROTTLING', 64, 720, 4.1, 0.88, 38.0),
      ModelDeployment('model-large-next', 'CANARY', 'Provider API · eastus2', '2026-09 canary', 'CANARY 10%', 7, 690, 0.2, 0.3, 4.5),
      ModelDeployment('model-small', 'HOSTED', 'Provider API · eastus2', 'v1 · retires Nov 15', 'OK', 41, 210, 0.1, 0.5, 6.2),
      ModelDeployment('embed-v3', 'HOSTED', 'Provider API · eastus2', 'v3 pinned', 'OK', 120, 80, 0.0, 0.35, 2.1),
      ModelDeployment('llama-selfhost', 'SELF-HOSTED', 'vLLM on 4 × GPU · aks-gpu pool', '70B · int8', 'GPU 71%', 9, 480, 0.4, 0.71, 11.0),
    ],
    platformServices: [
      PlatformService('shared-network', 'platform', 'shared-network', 0, [], 6, 1, 0, 40, [], null),
      PlatformService('edge-gateway', 'platform', 'edge', 0, [], 8, 2, 4, 22, [], null),
      PlatformService('identity-sync', 'platform', 'identity', 0, [], 12, 0.5, 0, 9, [], null),
      PlatformService('obs-stack', 'platform', 'svc-container', 1, ['dashboard edited by hand'], 30, 1, 10, 31, [], null),
      PlatformService('api-svc', 'api', 'svc-container', 0, [], 7, 6, 4, 58, [], null),
      PlatformService('redis-api', 'api', 'data-store', 0, [], 9, 1, 0, 17, [], null),
      PlatformService('events', 'api', 'data-pipeline', 0, [], 11, 2, 5, 12, [], null),
      PlatformService('sql-prod', 'api', 'data-store', 1, ['firewall rule added in the portal'], 40, 0.5, 0, 74, [], null),
      PlatformService('search-api', 'api', 'svc-container', 1, ['replica count set by hand'], 20, 3, 8, 26, [], null),
      PlatformService('web-svc', 'web', 'svc-container', 0, [], 5, 9, 3, 58, [], null),
      PlatformService('lb-web', 'web', 'edge', 1, ['health probe path edited', 'certificate rotated by hand'], 18, 1, 0, 7, [], null),
      PlatformService('cdn-assets', 'web', 'edge', 0, ['cache rule set in the portal'], 14, 2, 0, 5, [], null),
      PlatformService('dbx-etl', 'data', 'data-pipeline', 0, ['cluster size edited in the workspace'], 16, 4, 6, 101, [], null),
      PlatformService('adls-lake', 'data', 'data-store', 0, [], 22, 1, 0, 10, [], null),
      PlatformService('feature-store', 'data', 'data-store', 1, [], 28, 1, 0, 19, [], null),
      PlatformService('reporting-wh', 'data', 'data-store', 0, [], 33, 0.5, 0, 48, [], null),
      PlatformService('pay-gateway', 'payments', 'svc-container', 2, [], 26, 2, 9, 44, ['public IP allowed until Oct 30'], null),
      PlatformService('pay-ledger', 'payments', 'svc-container', 2, [], 31, 1, 0, 36, [], null),
      PlatformService('pay-webhooks', 'payments', 'svc-function', 0, [], 12, 3, 2, 8, [], null),
      PlatformService('legacy-crm', 'growth', null, 0, ['runs on a VM built by hand', 'firewall rule added in the portal', 'OS patched by hand', 'disk resized in the portal', 'backup policy removed'], 0, 0.2, 30, 63, [], 'no pipeline run in 94 days'),
      PlatformService('growth-site', 'growth', 'svc-container', 0, [], 9, 4, 5, 21, [], null),
      PlatformService('campaign-svc', 'growth', 'svc-function', 1, [], 15, 2, 0, 6, [], null),
    ],
    teams: [
      Team('platform', 3, 4, 1),
      Team('api', 3, 5, 2),
      Team('web', 2, 3, 3),
      Team('data', 2, 4, 1),
      Team('payments', 1, 3, 0),
      Team('growth', 2, 3, 5),
    ],
    policies: [
      Policy('no-public-ingress', 'blocked 3 this week', ['Blocked · Allow tcp 443 from * to snet-app', 'Blocked · Allow tcp 22 from internet to snet-web', 'Blocked · Public IP on pay-ledger'], ['package estate.network', '', 'deny[msg] {', '  input.change.kind == "rule"', '  input.change.action == "Allow"', '  input.change.source == "*"', '  msg := "public ingress is not allowed"', '}']),
      Policy('least-privilege-roles', '2 waiting on justification', ['Held · Grant Owner on sub-prod to k.lee', 'Held · Grant Owner on rg-data to legacy-sp-2019'], ['package estate.roles', '', 'deny[msg] {', '  input.change.role == "Owner"', '  not input.change.justification', '  msg := "Owner needs a written justification"', '}']),
      Policy('agents-cannot-widen-limits', 'held 1 change', ['Held · finops-agent raised its own token budget'], ['package estate.agents', '', 'deny[msg] {', '  input.author_kind == "agent"', '  input.change.key in {"scopes", "max_steps_per_run", "token_budget_per_day"}', '  input.change.author == input.change.target', '  msg := "an agent cannot widen its own limits"', '}']),
      Policy('golden-path-for-new-services', '14 passed', [], ['package estate.platform', '', 'deny[msg] {', '  input.change.kind == "service"', '  not input.change.template', '  msg := "new services start on a golden path"', '}']),
      Policy('tag-owner-and-cost-centre', '6 auto-fixed', [], ['package estate.tags', '', 'deny[msg] {', '  some r in input.resources', '  not r.tags.owner', '  msg := sprintf("%v has no owner tag", [r.name])', '}']),
    ],
    sources: [
      Source('Azure Resource Graph', 'inventory, tags, boundaries', 'READ', 'synced 2 min ago'),
      Source('OpenTelemetry collector', 'metrics, logs, traces', 'READ', 'streaming'),
      Source('GitHub · infra-live', 'code, pull requests, reviews', 'WRITES VIA PR', 'webhook live'),
      Source('Terraform state', 'desired state, drift', 'READ', 'synced 6 min ago'),
      Source('Entra ID', 'identities, roles, groups', 'READ', 'synced 11 min ago'),
      Source('PagerDuty', 'on-call, pages, incidents', 'READ · PAGE', 'live'),
      Source('LangSmith', 'agent runs, prompts, evals', 'READ', 'synced 1 min ago'),
      Source('Cost Management', 'spend by resource and tag', 'READ', 'daily export 06:00'),
      Source('Datadog', 'dashboards, monitors', 'LINK ONLY', 'deep links', connected: false),
    ],
    needsYou: [
      BriefRow('release-bot wants to deploy api-svc v3.3 to prod', 'Waiting for your approval since 06:40', go: 'agents:release-bot'),
      BriefRow('support-agent wants to refund \$420 on order 88172', 'Over its \$200 limit · asked 07:12', go: 'agents:support-agent'),
      BriefRow('finops-agent is looping', '48 steps, no progress, 97% of its token budget', go: 'agents:finops-agent'),
    ],
    overnight: [
      BriefRow('api-svc shed 429s for 18 min from 02:10', 'A partner retry storm at G2. Recovered after scaling to 5 instances.', accentTitle: true, go: 'estate:api:80'),
      BriefRow('Circuit breaker on sql-prod opened for 4 min at 02:31', 'Failed fast while the database caught up. Closed on its own.', accentTitle: true, go: 'estate:db:112'),
    ],
    changedByWho: [
      BriefRow('web-svc v2.14.0 deployed', '17:40 · PR #405 · pipeline', who: 'YOU', go: 'estate:web:40'),
      BriefRow('Tag policy added to rg-app', '21:05 · PR #409 · approved by j.smith', who: 'COMPOSER', go: 'tray'),
      BriefRow('api-svc v3.2 to prod: pool size 64 → 32', '01:58 · PR #410 · approved by on-call', who: 'RELEASE-BOT', go: 'estate:api:70'),
      BriefRow('Firewall rule added to sql-prod in the portal', '03:12 · admin@contoso.com · outside the pipeline', who: 'BY HAND', accentWho: true, go: 'platform:sql-prod'),
      BriefRow('data-qa-agent denied a write to /curated 3 times', '04:00 – 05:30 · permission held', who: 'AGENTS', accentWho: true, go: 'agents:data-qa-agent'),
    ],
    different: [
      BriefRow('New log pattern: connection reset by redis-api', 'Only pod 3, only v3.2, since 01:59', accentSub: true, go: 'estate:api:logs'),
      BriefRow('api-svc used 28% of its monthly error budget overnight', 'p99 above its usual range for 6 h · budget left 44%', accentSub: true, go: 'estate:api:slo'),
      BriefRow('dbx-etl cost up 18%', 'Cluster size edited in the workspace', go: 'platform:dbx-etl:cost'),
      BriefRow('payments fell further behind its templates', 'pay-gateway and pay-ledger are 2 versions behind', go: 'platform:team:payments'),
    ],
    comingToday: [
      BriefRow('10:00 · web-svc v2.15 scheduled to deploy', 'PR #418 · approved', go: 'estate:web'),
      BriefRow('17:00 · k.lee loses temporary Owner on rg-data', 'Granted yesterday for a migration', go: 'platform:team:data'),
      BriefRow('Certificate for api.example.com expires in 6 days', 'Renewal is not automated for this one', accentSub: true, go: 'estate:lb'),
      BriefRow('Oct 30 · public IP exception on pay-gateway ends', 'Payments needs to move behind the gateway first', go: 'platform:pay-gateway'),
    ],
    handoffCaption: 'HANDOFF · From on-call (M. Chen), 07:30',
    handoffText: 'The 02:10 flood was a partner retrying without backoff; they have fixed their client. I think the pool size change in v3.2 made it worse. Worth a look before the 10:00 deploy.',
    principals: [
      ('group api-devs', 'GROUP', 'Contributor', 'rg-app · inherited', '2 h ago', null),
      ('m.chen', 'USER', 'Owner', 'sub-prod · inherited', '3 d ago', 'BROAD'),
      ('k.lee', 'USER', 'Owner', 'rg-data · until 17:00', 'yesterday', 'TEMPORARY'),
      ('mi-composer', 'AGENT', 'Contributor', 'sub-prod · only through the PR pipeline', '1 h ago', null),
      ('release-bot', 'AGENT', 'Deploy', 'api-svc · prod needs approval', '06:40', null),
      ('legacy-sp-2019', 'APP', 'Owner', 'sub-prod · inherited', '214 d ago', 'STALE'),
      ('group data-analysts', 'GROUP', 'Reader', 'sub-prod', '5 h ago', null),
    ],
  );
}

/// The widgets' API: static reads over the estate the console shows. `current` starts as the
/// board's fixtures and is replaced by the live reader.
class EstateData {
  const EstateData._();

  static Estate current = Estate.fixtures;
  static bool get isLive => !current.isFixture;

  // ---- static reads over `current` (the widgets' API) ----

  static List<ServiceNode> get nodes => current.nodes;
  static List<MapEdge> get edges => current.edges;
  static List<Boundary> get boundaries => current.boundaries;
  static Size get board => current.board;
  static Size get pitch => current.pitch;
  static String? get mapLegend => current.mapLegend;
  static List<EstateAlert>? get alerts => current.alerts;
  static List<Deploy> get deploys => current.deploys;
  static List<(int, String, String)> get events => current.events;
  static List<Change> get changes => current.changes;
  static List<Agent> get agents => current.agents;
  static List<Ask> get asks => current.asks;
  static List<Crew> get crews => current.crews;
  static List<ModelDeployment> get models => current.models;
  static List<PlatformService> get platformServices => current.platformServices;
  static List<Team> get teams => current.teams;
  static List<Policy> get policies => current.policies;
  static List<DeliveryDay> get delivery => current.delivery;
  static List<DeliveryPr> get prs => current.prs;
  static List<Kustomization> get kustomizations => current.kustomizations;
  static List<CiRun> get ci => current.ci;
  static List<(String, String)> get agentTools => current.agentTools;
  static List<RunBin> get agentRuns => current.agentRuns;
  static List<Source> get sources => current.sources;
  static MlWorkspace? get ml => current.ml;
  static LakeWorkspace? get lake => current.lake;
  static List<BriefRow> get needsYou => current.needsYou;
  static List<BriefRow> get overnight => current.overnight;
  static List<BriefRow> get changedByWho => current.changedByWho;
  static List<BriefRow> get different => current.different;
  static List<BriefRow> get comingToday => current.comingToday;
  static String get handoffCaption => current.handoffCaption;
  static String get handoffText => current.handoffText;
  static List<(String, String, String, String, String, String?)> get principals => current.principals;

  static ServiceNode node(String id) => nodes.firstWhere((n) => n.id == id, orElse: () => nodes.first);

  /// The map node with `id`, or null (a cluster node's `node:<name>` id is not one).
  static ServiceNode? nodeOrNull(String id) => nodes.where((n) => n.id == id).firstOrNull;

  /// The cluster's nodes in the strip's order; empty on the fixtures and on a service that
  /// sends no `k8s` block.
  static List<K8sNode> get k8sNodes => current.k8sNodeList;

  /// The cluster node for a `node:<name>` id or a bare name; null when there is none.
  static K8sNode? k8sNode(String? id) {
    if (id == null) return null;
    final String name = id.startsWith(K8sNode.idPrefix) ? id.substring(K8sNode.idPrefix.length) : id;
    return current.k8sNodes[name] ?? (current.nodeOrder.contains(name) ? K8sNode(name: name) : null);
  }

  /// Whether `id` names something on the estate: a map node or a cluster node.
  static bool has(String id) => nodeOrNull(id) != null || k8sNode(id) != null;

  static List<String> upstream(String id) => [for (final e in edges) if (e.to == id) e.from];
  static List<String> downstream(String id) => [for (final e in edges) if (e.from == id) e.to];
  static bool joined(String a, String b) => edges.any((e) => (e.from == a && e.to == b) || (e.from == b && e.to == a));
  static PlatformService platformService(String id) => platformServices.firstWhere((s) => s.id == id, orElse: () => platformServices.first);

  static const Map<String, int> templateLatest = {'svc-container': 4, 'svc-function': 2, 'data-pipeline': 3, 'data-store': 2, 'shared-network': 5, 'edge': 2, 'identity': 1, 'manifest': 1};

  static const Map<String, List<String>> suggestions = {
    'estate': ['Can web-svc reach sql-prod?', 'Add jane.doe@contoso.com to platform-oncall', 'Allow tcp 443 from branch-b to the app subnet', 'Draft the postmortem for last night'],
    'platform': ['Upgrade pay-gateway to the latest template', 'Bring hand changes on sql-prod into code', 'Move legacy-crm onto a golden path', 'Grant Reader on sub-prod to data-analysts'],
    'agents': ['Cap finops-agent at 20 steps per run', 'Require approval before support-agent refunds over \$200', 'Let data-qa-agent write to /curated with approval', 'Stop finops-agent'],
    'models': ['Shift 25% of traffic to model-large-next', 'Raise the model-large quota', 'Route web-svc through the model router', 'Pin model-large to 2026-06'],
    'schedules': ['what failed last night?', 'what runs in the next hour?', 'which jobs are suspended?'],
    'work': ['what waits on me?', 'add bug “Retry on 429” to QL-E1 p1', 'move #48 to done', 'show SB-E1'],
  };

  /// Reach verdicts by zone pair (the board's rules; the live estate answers by the same table
  /// over its own zones once the reader sends them).
  static String zone(String id) => switch (id) { 'dns' || 'id' => 'shared', 'fw' || 'vpn' => 'hub', 'lb' || 'web' => 'web', 'api' || 'cache' || 'queue' => 'app', 'db' || 'spark' => 'data', 'lake' => 'paas', _ => 'other' };

  static (bool, String) reach(String from, String to) {
    if (from == to) return (true, 'Same service.');
    final String a = zone(from), b = zone(to);
    if (to == 'internet') return a == 'data' ? (false, 'Egress from snet-data is blocked at hub-fw.') : (true, 'UDR → hub-fw → NAT · egress allowed.');
    if (from == 'internet') return to == 'lb' ? (true, 'Firewall G1 · 443 → lb-web · allowed.') : (false, 'hub-fw · no inbound rule for ${node(to).name} · blocked.');
    if (a == b) return (true, 'Same subnet · allowed by the default VNet rule.');
    if (to == 'id') return (true, 'Service tag AzureActiveDirectory · 443 · allowed.');
    if (to == 'dns') return (true, 'DNS 53 through the hub resolver · allowed.');
    if (a == 'web' && b == 'app') return (true, 'NSG snet-app rule 100 · 443 from snet-web · allowed.');
    if (a == 'app' && b == 'data') return (true, 'NSG snet-data rule 110 · 1433 from snet-app · allowed.');
    if (a == 'web' && b == 'data') return (false, 'NSG snet-data rule 65500 · deny all · blocked.');
    if ((a == 'app' || a == 'data') && b == 'paas') return (true, 'Private endpoint in snet-data · 443 · allowed.');
    if (a == 'web' && b == 'paas') return (false, 'No private endpoint route from snet-web · blocked.');
    if (a == 'hub' && b == 'app') return (true, 'NSG snet-app rule 210 · 443 from branch-b · allowed.');
    if (a == 'hub' && b == 'data') return (false, 'NSG snet-data rule 65500 · blocked.');
    if (b == 'web' || b == 'app' || b == 'hub') return (true, 'Return traffic inside the VNet · allowed.');
    if (!current.isFixture) return (joined(from, to), joined(from, to) ? 'A drawn flow joins them · allowed.' : 'No flow joins them · nothing inside the estate stops traffic; only the edge does.');
    return (false, 'No rule matches · default deny.');
  }

  static String dryRun(String nodeName, String action, {int? instances}) => switch (action) {
        'Scale out' when instances != null => '$nodeName: $instances → ${instances + 1} instances. Expected wait falls; cost rises about \$0.80/h.',
        'Roll back' => '$nodeName: revert the last deploy. Traffic drains from the current version over 2 minutes.',
        'Restart' => '$nodeName: rolling restart, one instance at a time. Capacity dips by one while it runs.',
        _ => '$nodeName: $action. Shown here before anything changes.',
      };

}

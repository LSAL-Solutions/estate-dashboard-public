import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'estate_data.dart';

/// Polls the ops service and swaps `EstateData.current` when it answers.
///
/// `baseUrl` is the service root (same-origin `/api` behind the console's nginx, or
/// `http://<host>:8710` in development). Every tick that fails leaves the last estate in
/// place and records the error; the console's SOURCES chip shows the gap.
class LiveEstate {
  LiveEstate(this.baseUrl, {required this.onEstate, this.onError, this.interval = const Duration(seconds: 10), this.client, this.headers});

  final String baseUrl;
  final void Function(Estate estate) onEstate;

  /// Called with the reason every time a poll fails; the console says STALE on the identity card.
  final void Function(String error)? onError;
  final Duration interval;

  /// The HTTP client to poll with; null = the platform's.
  final http.Client? client;

  /// Headers every read carries, asked for each read (the visitor view's bearer token renews).
  final Map<String, String> Function()? headers;

  Timer? _timer;
  String? lastError;
  DateTime? lastSuccess;
  int ticks = 0;
  bool _inFlight = false;

  bool get connected => lastSuccess != null && DateTime.now().difference(lastSuccess!) < interval * 3;

  /// Polling has begun.
  bool get started => _timer != null;

  void start() {
    if (_timer != null || baseUrl.isEmpty) return;
    unawaited(poll());
    _timer = Timer.periodic(interval, (_) => poll());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// How long to wait before the one quiet retry.
  static const Duration retryAfter = Duration(milliseconds: 400);

  Future<void> poll() async {
    if (_inFlight) return;
    _inFlight = true;
    try {
      // One quiet retry: a single dropped or cut-short answer is a blip, not a stale estate.
      String? error = await _read();
      if (error != null) {
        await Future<void>.delayed(retryAfter);
        error = await _read();
      }
      if (error != null) _failed(error);
    } finally {
      _inFlight = false;
    }
  }

  /// One read of `/estate`: null when it arrived and was handed on, else why not.
  Future<String?> _read() async {
    try {
      final Uri url = Uri.parse('$baseUrl/estate');
      final Map<String, String> headers = {'Accept': 'application/json', ...?this.headers?.call()};
      final http.Response response = await (client?.get(url, headers: headers) ?? http.get(url, headers: headers)).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        // a refusal names itself (the visitor view's VISITOR_TOKEN_EXPIRED): the console says it
        String? code;
        try {
          final Object? out = jsonDecode(response.body);
          if (out is Map) code = out['refusal']?.toString();
        } catch (_) {}
        return code == null ? 'HTTP ${response.statusCode}' : 'HTTP ${response.statusCode} · $code';
      }
      final Object? body = jsonDecode(response.body);
      if (body is! Map<String, dynamic> || body['object'] != 'QuantlayEstateV1') return 'unexpected body';
      final Estate estate = Estate.fromJson(body);
      lastError = null;
      lastSuccess = DateTime.now();
      ticks += 1;
      onEstate(estate);
      return null;
    } catch (error) {
      return error.toString();
    }
  }

  void _failed(String error) {
    lastError = error;
    onError?.call(error);
  }
}

/// A refusal from the ops service: the boundary's code (`ACCESS_JWT_MISSING`,
/// `TARGET_NOT_MANAGED`, `SCALE_TOO_HIGH`, …), the HTTP status, and the detail the service gave.
/// A plain `error` body (`bad_request`, `not_found`) and a bare HTTP status come through the same
/// way, so every caller catches one type. `toString()` is the sentence the panels show.
class OpsRefusal extends StateError {
  OpsRefusal(this.code, {this.status = 0, this.detail, this.reference}) : super(_words(code, status, detail));

  final String code;
  final int status;
  final String? detail;
  final String? reference;

  /// Not through Cloudflare Access: the service saw no JWT, so nothing can be written.
  bool get notSignedIn => code == 'ACCESS_JWT_MISSING' || status == 401;

  static String _words(String code, int status, String? detail) {
    if (code == 'ACCESS_JWT_MISSING' || status == 401) return 'Sign in through Cloudflare Access to act';
    return detail == null || detail.isEmpty ? code : '$code · $detail';
  }

  /// The sentence without Dart's "Bad state: " prefix.
  String get words => message.toString();
}

/// The ops service's routes beyond `/estate`: the pod connection (workload, logs, events), the
/// writer's identity, the typed actions and their asks, the audit, and the delivery block.
///
/// Every non-2xx answer becomes an [OpsRefusal] (a [StateError]): `refusal ?? error ?? 'HTTP n'`
/// with the service's detail. Give it a [client] to test it; without one it uses the platform's.
class OpsApi {
  const OpsApi(this.baseUrl, {this.client, this.headers});
  final String baseUrl;

  /// The HTTP client to call with; null = the platform's.
  final http.Client? client;

  /// Headers every call carries, asked for each call: the visitor view's bearer token.
  final Map<String, String> Function()? headers;

  static const Duration _timeout = Duration(seconds: 20);

  Uri _url(String path, [Map<String, String?>? query]) {
    final Uri base = Uri.parse('$baseUrl$path');
    if (query == null) return base;
    final Map<String, String> q = {for (final e in query.entries) if (e.value != null && e.value!.isNotEmpty) e.key: e.value!};
    return q.isEmpty ? base : base.replace(queryParameters: q);
  }

  Map<String, dynamic> _decode(http.Response response) {
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      decoded = null;
    }
    final Map<String, dynamic>? out = decoded is Map<String, dynamic> ? decoded : null;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      // A JSON refusal or error names itself; anything else (nginx's HTML, an empty body) is its status.
      final String code = out?['refusal']?.toString() ?? out?['error']?.toString() ?? 'HTTP ${response.statusCode}';
      throw OpsRefusal(code, status: response.statusCode, detail: out?['detail']?.toString(), reference: out?['reference']?.toString());
    }
    return out ?? (throw OpsRefusal('unexpected body', status: response.statusCode, detail: 'the service did not answer with JSON'));
  }

  Future<Map<String, dynamic>> _get(String path, [Map<String, String?>? query]) async {
    final Uri url = _url(path, query);
    final Map<String, String> headers = {'Accept': 'application/json', ...?this.headers?.call()};
    final http.Response response = await (client?.get(url, headers: headers) ?? http.get(url, headers: headers)).timeout(_timeout);
    return _decode(response);
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    final Uri url = _url(path);
    final Map<String, String> headers = {'Content-Type': 'application/json', 'Accept': 'application/json', ...?this.headers?.call()};
    final String encoded = jsonEncode(body);
    final http.Response response = await (client?.post(url, headers: headers, body: encoded) ?? http.post(url, headers: headers, body: encoded)).timeout(_timeout);
    return _decode(response);
  }

  // ---- the pod connection ----

  /// `GET /k8s/workload`: the workload, its revisions, pods, endpoints, PVCs and events.
  Future<Map<String, dynamic>> workload(String ns, String name, String kind) => _get('/k8s/workload', {'ns': ns, 'name': name, 'kind': kind});

  /// `GET /k8s/logs`: one container's log as JSON (`log`, `bytes`, `truncated`, `at`).
  Future<Map<String, dynamic>> logs(String ns, String pod, {String? container, int tailLines = 200, int? sinceSeconds, bool previous = false, bool timestamps = false}) =>
      _get('/k8s/logs', {'ns': ns, 'pod': pod, 'container': container, 'tailLines': '$tailLines', 'sinceSeconds': sinceSeconds?.toString(), 'previous': previous ? '1' : '0', 'timestamps': timestamps ? '1' : '0'});

  /// `GET /k8s/events`: the namespace's events, filtered by kind, name and type.
  Future<Map<String, dynamic>> events(String ns, {String? kind, String? name, String? type, int limit = 50}) => _get('/k8s/events', {'ns': ns, 'kind': kind, 'name': name, 'type': type, 'limit': '$limit'});

  // ---- identity, actions, audit ----

  /// `GET /whoami`: `{email, via, writer: true}` or `{email: null, writer: false, why}`.
  Future<Map<String, dynamic>> whoami() => _get('/whoami');

  /// `POST /ops/actions`: propose a typed action; the answer is the ask with its dry run.
  Future<Map<String, dynamic>> proposeAction(Map<String, dynamic> body) => _post('/ops/actions', body);

  /// `POST /ops/asks/{id}/approve`: the ask, executed (receipt) or opened as a PR.
  Future<Map<String, dynamic>> approveAsk(String id) => _post('/ops/asks/$id/approve', const {});

  /// `POST /ops/asks/{id}/reject`.
  Future<Map<String, dynamic>> rejectAsk(String id, String reason) => _post('/ops/asks/$id/reject', {'reason': reason});

  /// What the deploy form offers: namespaces, nodes (architecture, LAN address), services to talk
  /// to, host ports in use.
  Future<Map<String, dynamic>> deployOptions() => _get('/ops/deploy/options');

  /// A blueprint's dry run with no ask: its refusals in words, or the exact files of its PR.
  Future<Map<String, dynamic>> deployPreview(Map<String, dynamic> blueprint, {required String reason, required String ticket}) =>
      _post('/ops/deploy/preview', {'blueprint': blueprint, 'reason': reason, 'ticket': ticket});

  /// Chat's words → `{blueprint, assumptions, notes, dryRun}`; no ask is made.
  Future<Map<String, dynamic>> draftDeploy(String text) => _post('/ops/drafts/deploy', {'text': text});

  /// A deploy PR that conflicts with main (another deploy merged first), re-rendered on main.
  Future<Map<String, dynamic>> rerenderAsk(String id) => _post('/ops/asks/$id/rerender', const {});

  /// `GET /ops/asks?status=`: `{asks: […]}`.
  Future<Map<String, dynamic>> asks({String? status, int limit = 50}) => _get('/ops/asks', {'status': status, 'limit': '$limit'});

  /// `GET /ops/audit?limit&workload=ns/name`: `{rows: […]}`, newest first.
  Future<Map<String, dynamic>> audit({int limit = 50, String? workload}) => _get('/ops/audit', {'limit': '$limit', 'workload': workload});

  // ---- delivery ----

  /// `GET /delivery`: days, pull requests, Flux Kustomizations and CI runs.
  Future<Map<String, dynamic>> delivery() => _get('/delivery');

  /// `GET /delivery/run/{repo}/{id}/jobs`: a CI run's jobs, each with its steps and their times.
  Future<Map<String, dynamic>> runJobs(String repo, int runId) => _get('/delivery/run/$repo/$runId/jobs');

  /// `GET /delivery/job/{repo}/{id}/log`: a job's log once GitHub publishes it (when the job
  /// ends); before that `{available: false, why}`.
  Future<Map<String, dynamic>> jobLog(String repo, int jobId) => _get('/delivery/job/$repo/$jobId/log');

  /// `GET /delivery/pr/{repo}/{n}/diff`: `{diff}` (unified diff text).
  Future<Map<String, dynamic>> prDiff(String repo, int number) => _get('/delivery/pr/$repo/$number/diff');

  /// `POST /delivery/promote`: open `head → base` (development → main by default) on the infra repo.
  Future<Map<String, dynamic>> promote({String? repo, String? head, String? base}) => _post('/delivery/promote', {'repo': ?repo, 'head': ?head, 'base': ?base});

  // ---- schedules ----

  /// `GET /schedules`: every CronJob and Dagster schedule (`QuantlaySchedulesV1`).
  Future<Map<String, dynamic>> schedules() => _get('/schedules');

  // ---- work ----

  /// `GET /work`: the stored Work board (`QuantlayWorkV1`).
  Future<Map<String, dynamic>> work() => _get('/work');

  /// `POST /work/intents`: one change to the board, applied by the service as the writer;
  /// `{board, reply}`.
  Future<Map<String, dynamic>> workIntent(Map<String, dynamic> intent) => _post('/work/intents', intent);

  // ---- the owner's existing writes ----

  Future<Map<String, dynamic>> labAccess() => _get('/access/lab');
  Future<Map<String, dynamic>> addEmails(List<String> emails) => _post('/access/lab', {'add': emails});
  Future<Map<String, dynamic>> agentStop(String id) => _post('/agents/$id/stop', const {});
  Future<Map<String, dynamic>> agentResume(String id) => _post('/agents/$id/resume', const {});
  Future<Map<String, dynamic>> removeEmail(String email, {bool revoke = false}) => _post('/access/lab/remove', {'email': email, 'revoke': revoke});
}

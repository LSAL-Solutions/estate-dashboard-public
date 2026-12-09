import 'dart:async';

import 'package:flutter/foundation.dart';

import '../model/estate_data.dart';
import '../model/live_estate.dart';

/// Where one step of the analyst's run stands.
enum ReadState { waiting, running, done, failed }

/// One read the analyst runs by itself: what it reads, where it stands, what it found, and the
/// fact it cites (the chip under the summary).
class AnalystStep {
  AnalystStep(this.title);
  final String title;
  ReadState state = ReadState.waiting;
  String? result;
  String? cite;
}

/// The analyst on one node: every read-only step runs the moment it opens (the workload, its
/// warning events, the worst pod's log), then a summary is written from what the reads found,
/// every figure taken from a read. Actions are never run here: the runbook's action steps wait for
/// one tap, because no alert kind is in a reviewed policy file yet.
///
/// The summary is composed from the reads, not by a model: the analyst route on the ops service
/// (a deep-agent role on omni) replaces [summary] when it lands.
class AnalystRun extends ChangeNotifier {
  AnalystRun({required this.api, required this.node});

  final OpsApi? api;
  final ServiceNode node;

  late final AnalystStep workloadStep = AnalystStep('Read the workload');
  late final AnalystStep eventsStep = AnalystStep('Read the warning events');
  late final AnalystStep logStep = AnalystStep('Read the worst pod’s log');
  List<AnalystStep> get steps => [workloadStep, eventsStep, logStep];

  WorkloadDetail? detail;
  List<EventRow> warnings = const [];
  int warningsElsewhere = 0;
  PodRow? worst;
  List<String> logLines = const [];
  List<String> errorLines = const [];
  bool previousLog = false;

  /// The summary, written once the reads are in; empty until then.
  String summary = '';
  bool finished = false;
  bool _disposed = false;

  static final RegExp _error = RegExp(r'\b(error|exception|fatal|panic|traceback|refused|timed? ?out|oomkilled|killed|denied|unavailable)\b', caseSensitive: false);

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> start() async {
    final Workload? w = node.workload;
    final OpsApi? a = api;
    if (w == null || a == null) {
      for (final s in steps) {
        s
          ..state = ReadState.failed
          ..result = a == null ? 'no ops service to read from' : 'no workload behind ${node.name}';
      }
      summary = _compose();
      finished = true;
      _changed();
      return;
    }

    // 1 · the workload: replicas, revision, pods (worst first), its own events
    workloadStep.state = ReadState.running;
    _changed();
    try {
      final WorkloadDetail d = WorkloadDetail.fromJson(await a.workload(w.namespace, w.name, w.kind));
      detail = d;
      worst = d.pods.firstOrNull;
      workloadStep
        ..state = ReadState.done
        ..result = '${d.ready}/${d.wanted} ready${d.revision == null ? '' : ' · rev ${d.revision}'} · ${d.restarts} restart${d.restarts == 1 ? '' : 's'}'
        ..cite = 'workload ${w.namespace}/${w.name}';
    } catch (error) {
      workloadStep
        ..state = ReadState.failed
        ..result = _words(error);
    }
    if (_disposed) return;

    // 2 · warning events in the namespace: on this workload's objects, and elsewhere
    eventsStep.state = ReadState.running;
    _changed();
    try {
      final Map<String, dynamic> out = await a.events(w.namespace, type: 'Warning', limit: 40);
      final List<EventRow> all = [for (final r in (out['items'] as List? ?? const [])) if (r is Map) EventRow.fromJson(r.cast<String, dynamic>())];
      final Set<String> pods = {for (final p in detail?.pods ?? const <PodRow>[]) p.name};
      bool mine(EventRow e) {
        final String o = e.object ?? '';
        return o.contains(w.name) || pods.any(o.contains);
      }

      warnings = [
        for (final e in detail?.events ?? const <EventRow>[])
          if (e.warning) e,
        for (final e in all)
          if (mine(e) && !(detail?.events ?? const <EventRow>[]).any((d) => d.line == e.line)) e,
      ];
      warningsElsewhere = all.where((e) => !mine(e)).length;
      eventsStep
        ..state = ReadState.done
        ..result = warnings.isEmpty
            ? 'none on ${w.name}${warningsElsewhere > 0 ? ' · $warningsElsewhere elsewhere in ${w.namespace}' : ''}'
            : '${warnings.length} on ${w.name} · newest ${warnings.first.reason ?? 'warning'} at ${warnings.first.clock}'
        ..cite = 'events ${w.namespace}';
    } catch (error) {
      eventsStep
        ..state = ReadState.failed
        ..result = _words(error);
    }
    if (_disposed) return;

    // 3 · the worst pod's log; the previous container's too when it has restarted
    logStep.state = ReadState.running;
    _changed();
    final PodRow? pod = worst;
    if (pod == null) {
      logStep
        ..state = ReadState.failed
        ..result = detail == null ? 'no pods read' : 'no pods behind ${w.name}';
    } else {
      try {
        previousLog = pod.restarts > 0 && !pod.ready;
        final Map<String, dynamic> out = await a.logs(w.namespace, pod.name, container: w.container, tailLines: 150, previous: previousLog);
        final List<String> lines = (out['log']?.toString() ?? '').split('\n')..removeWhere((l) => l.trim().isEmpty);
        logLines = lines;
        errorLines = [for (final l in lines) if (_error.hasMatch(l)) l];
        logStep
          ..state = ReadState.done
          ..result = '${lines.length} line${lines.length == 1 ? '' : 's'}${previousLog ? ' (previous container)' : ''} · ${errorLines.isEmpty ? 'no error lines' : '${errorLines.length} error line${errorLines.length == 1 ? '' : 's'}'}'
          ..cite = 'log ${pod.name}';
      } catch (error) {
        logStep
          ..state = ReadState.failed
          ..result = _words(error);
      }
    }
    if (_disposed) return;
    summary = _compose();
    finished = true;
    _changed();
  }

  static String _words(Object error) => error is OpsRefusal ? error.words : error.toString().replaceFirst('Bad state: ', '');

  static String _clip(String s, int n) {
    final String t = s.trim();
    return t.length <= n ? t : '${t.substring(0, n - 1)}…';
  }

  /// The summary, sentence by sentence from the reads: what alerts, the pods, the newest
  /// warning, the newest error line, then what the reads point at.
  String _compose() {
    final List<String> out = [];
    final (String, String)? alert = node.alerts.firstOrNull;
    out.add(alert == null ? '${node.name} has no alert; read on request.' : '${node.name}: ${_clip(alert.$2, 160)}');
    final WorkloadDetail? d = detail;
    if (d == null) {
      if (node.workload == null) out.add('There is no workload behind it to read.');
      return out.join(' ');
    }
    out.add('${d.ready} of ${d.wanted} replica${d.wanted == 1 ? '' : 's'} ready${d.revision == null ? '' : ' on revision ${d.revision}'}${d.restarts > 0 ? ', ${d.restarts} restart${d.restarts == 1 ? '' : 's'} between the pods' : ''}.');
    final PodRow? p = worst;
    ContainerRow? hurt;
    for (final c in p?.containers ?? const <ContainerRow>[]) {
      if (!c.ready || c.restarts > 0) {
        hurt = c;
        break;
      }
    }
    if (p != null && (p.bad || p.restarts > 0)) {
      out.add('The worst pod, ${p.name}${p.node == null ? '' : ' on ${p.node}'}, is ${p.ready ? 'ready' : 'not ready'}${hurt?.state == null ? '' : ' (${hurt!.name}: ${hurt.state!.words})'}${hurt?.lastState == null ? '' : '; it last ended ${hurt!.lastState!.words}'}.');
    }
    if (warnings.isNotEmpty) {
      final EventRow e = warnings.first;
      out.add('The newest warning on it: ${e.reason ?? 'Warning'}, “${_clip(e.message, 140)}” at ${e.clock}${e.count > 1 ? ', seen ${e.count} times' : ''}.');
    } else if (eventsStep.state == ReadState.done) {
      out.add('No warning events on it in the snapshot.');
    }
    if (errorLines.isNotEmpty) {
      out.add('The newest error line in its log: “${_clip(errorLines.last, 160)}”.');
    } else if (logStep.state == ReadState.done) {
      out.add(switch (logLines.length) { 0 => 'Its log is empty.', 1 => 'Its one log line holds no error.', final n => 'The last $n log lines hold no error line.' });
    }
    // what the reads point at, only where a read says so
    final String? last = hurt?.lastState?.reason, waiting = hurt?.state?.reason;
    if (last == 'OOMKilled') {
      out.add('It was killed for memory${hurt?.limits.memBytes == null ? '' : ' at a ${bytesWords(hurt!.limits.memBytes)} limit'}: raising the limit is a pull request.');
    } else if (waiting == 'CrashLoopBackOff') {
      out.add('It keeps failing at start, so the previous container’s log is where the cause is.');
    } else if (waiting == 'ImagePullBackOff' || waiting == 'ErrImagePull') {
      out.add('It cannot pull its image: check the digest the overlay pins and the registry.');
    } else if (d.ready < d.wanted && d.restarts == 0) {
      out.add('Pods are not ready but have not crashed: the readiness probe or a dependency is the place to look.');
    } else if (d.ready >= d.wanted && warnings.isEmpty && errorLines.isEmpty) {
      out.add(alert == null ? 'Nothing in the reads looks wrong.' : 'Nothing in the reads explains the alert now; it may have cleared since it was raised.');
    }
    return out.join(' ');
  }
}

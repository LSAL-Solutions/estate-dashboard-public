import 'dart:math' as math;

import '../model/estate_data.dart';
import 'scene.dart';

/// The traffic the map knows on each line, from the estate's own readings, so the dots move
/// with what was measured and nothing else.
///
/// A line the service measured itself carries that rate. Otherwise a request line carries what is
/// left of its callee's measured inflow once the measured lines into it are taken out, shared
/// among the other request lines into it; a line to or from the message bus, the
/// bus's messages a second shared among the lines on that side; a line into storage, the store's
/// measured writes, or a short burst of deposits right after its writer last wrote. A lookup, or a
/// line into a service that measures nothing, has no rate: it is drawn still.
class FlowRates {
  FlowRates(this.estate, List<(String, String, FlowKind)> lines) : byId = {for (final n in estate.nodes) n.id: n} {
    for (final e in estate.edges) {
      if (e.measured) _measured['${e.from}>${e.to}'] = e.rate!;
    }
    for (final (from, to, kind) in lines) {
      final double? measured = _measured['$from>$to'];
      if (measured != null) {
        _measuredInto.update(to, (r) => r + measured, ifAbsent: () => measured);
        continue;
      }
      switch (kind) {
        case FlowKind.request || FlowKind.inference:
          _into.update(to, (n) => n + 1, ifAbsent: () => 1);
        case FlowKind.message:
          if (_isBus(to)) _busIn++;
          if (_isBus(from)) _busOut++;
        case FlowKind.storage:
          _stored.update(to, (n) => n + 1, ifAbsent: () => 1);
        default:
      }
    }
  }

  final Estate estate;
  final Map<String, ServiceNode> byId;
  final Map<String, int> _into = {}, _stored = {};

  /// The lines the service measured (`from>to` → a second), and their sum into each callee.
  final Map<String, double> _measured = {}, _measuredInto = {};
  int _busIn = 0, _busOut = 0;

  /// How long after a write its deposits keep settling on the map.
  static const double depositWindow = 120;

  bool _isBus(String id) {
    final ServiceNode? n = byId[id];
    return n != null && (n.id == 'nats' || (n.type.toUpperCase() == 'QUEUE' && n.name.toLowerCase() == 'nats'));
  }

  /// The estate's clock: when the service read it.
  late final double? _now = () {
    final DateTime? at = DateTime.tryParse(estate.at);
    return at == null ? null : at.millisecondsSinceEpoch / 1000;
  }();

  /// Seconds since a writer last wrote: a source poller's last success, an ML location's
  /// last finished run; null when the estate does not say.
  double? _sinceWrite(ServiceNode writer) {
    final double? now = _now;
    if (now == null) return null;
    num? last;
    for (final p in estate.lake?.pollers ?? const <LakePoller>[]) {
      if (p.name == writer.name && p.lastSuccessAt != null) last = math.max(last ?? 0, p.lastSuccessAt!);
    }
    for (final r in estate.ml?.runs ?? const <MlRun>[]) {
      if (r.location == writer.name && r.endedAt != null && r.statusKind == 'ok') last = math.max(last ?? 0, r.endedAt!);
    }
    return last == null ? null : now - last;
  }

  /// The line's traffic, a second; null when nothing measures it.
  double? of(String from, String to, FlowKind kind) {
    final double? measured = _measured['$from>$to'];
    if (measured != null) return measured;
    final ServiceNode? b = byId[to];
    switch (kind) {
      case FlowKind.request || FlowKind.inference:
        if (b == null || !b.reading.thrKnown) return null;
        return math.max(0.0, b.reading.thr - (_measuredInto[to] ?? 0)) / (_into[to] ?? 1);
      case FlowKind.message:
        final ServiceNode? bus = _isBus(to) ? b : _isBus(from) ? byId[from] : null;
        if (bus == null || !bus.reading.thrKnown) return null;
        return bus.reading.thr / math.max(1, _isBus(to) ? _busIn : _busOut);
      case FlowKind.storage:
        if (b != null && b.reading.thrKnown) return b.reading.thr / (_stored[to] ?? 1);
        final ServiceNode? a = byId[from];
        final double? since = a == null ? null : _sinceWrite(a);
        if (since == null) return null;
        // a fresh write settles in for a couple of minutes; otherwise the line is quiet
        return since < depositWindow ? 0.5 : 0;
      default:
        return null;
    }
  }
}

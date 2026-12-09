import 'package:material_ui/material_ui.dart';

import '../model/estate_data.dart';
import 'geometry.dart';
import 'glyph.dart';

/// The kind of traffic a line carries, each drawn its own way so colour is never alone:
/// requests solid with dots running to the callee; inference thick with one pulse per answer;
/// messages dashed with hollow dots held in a queue; storage dots that slow and settle; lookups
/// dotted, out and back; replication a double line; a deploy a ribbon.
enum FlowKind {
  request('Requests'),
  inference('Inference'),
  message('Messages'),
  storage('Storage'),
  lookup('Lookups'),
  replication('Replication'),
  deploy('Deploy');

  const FlowKind(this.label);
  final String label;

  /// The kinds a viewer can switch on and off (replication and deploys always show).
  static const List<FlowKind> filterable = [request, inference, message, storage, lookup];
}

/// One glyph on a scene: where it sits, how big, what it shows.
class SceneGlyph {
  SceneGlyph({
    required this.id,
    required this.kind,
    required this.center,
    this.radius = 13,
    this.label = '',
    this.sub,
    this.reading,
    this.sat,
    this.pods = const [],
    this.status = GlyphStatus.ok,
    this.breathe = false,
    this.ghost = false,
    this.node,
    this.labelAbove = false,
    this.selectable = true,
    this.count,
    this.iconless = false,
  });

  final String id;
  final GlyphKind kind;
  final Offset center;
  final double radius;
  final String label;
  final String? sub;
  final String? reading;
  final double? sat;

  /// Node colour indexes, one per pod.
  final List<int> pods;
  final GlyphStatus status;
  final bool breathe;

  /// Drawn dashed and quiet: a neighbour from another namespace, or something outside.
  final bool ghost;
  final ServiceNode? node;
  final bool labelAbove;
  final bool selectable;

  /// A badge with a member count (a namespace drawn as one well).
  final int? count;

  /// Drawn without its icon (a pod's station, whose chambers sit inside).
  final bool iconless;

  Rect get hitRect => Rect.fromCircle(center: center, radius: radius + 12);
}

/// A namespace drawn as a field of land; its policy fence hatched on the side traffic enters.
class SceneField {
  SceneField({required this.id, required this.label, required this.rect, required this.fill, this.ns, this.fenceGates = const [], this.fenced = true, this.openable = false, this.fenceAll = false, this.gatePoints = const []});

  final String id;
  final String label;
  final Rect rect;
  final Color fill;
  final String? ns;

  /// Where on the left edge a flow passes the fence (the gates).
  final List<double> fenceGates;
  final bool fenced;

  /// The field opens into the namespace view.
  final bool openable;

  /// Fenced all round (a namespace drilled into), with gates where traffic crosses.
  final bool fenceAll;
  final List<Offset> gatePoints;
}

/// A line of traffic between two glyphs.
class SceneFlow {
  SceneFlow({required this.from, required this.to, required this.kind, required this.points, this.phase = 0, this.bursty = false, this.rate, this.relayed = false})
      : length = polyLength(points);

  final String from;
  final String to;
  final FlowKind kind;
  final List<Offset> points;
  final double length;
  final double phase;

  /// The traffic measured on the line, a second (see FlowRates); null when nothing measures
  /// it, and then the line is drawn still.
  final double? rate;

  /// Released in bursts (a subscriber draining the queue).
  final bool bursty;

  /// A line into or out of the bus whose messages are drawn riding the whole way through it
  /// ([Scene.transits]): the line itself is drawn still.
  final bool relayed;
}

/// The message bus drawn as a tube the messages ride through.
class SceneTube {
  const SceneTube({required this.rect, required this.label, this.sat, this.id, this.rate});
  final Rect rect;
  final String label;
  final double? sat;
  final String? id;

  /// Messages a second into the bus, as measured; null when not read.
  final double? rate;
}

/// One layer of the lake.
class StratumBand {
  const StratumBand({required this.label, required this.rect, required this.fill, this.freshMinutes, this.hatched = false});
  final String label;
  final Rect rect;
  final Color fill;

  /// Minutes since the last deposit; recent layers glow.
  final double? freshMinutes;
  final bool hatched;
}

/// Text placed on a scene.
enum SceneTextStyle { fieldLabel, caption, clusterLabel, flowLabel }

class SceneText {
  const SceneText(this.at, this.text, {this.style = SceneTextStyle.caption, this.align = TextAlign.left, this.rotate = 0});
  final Offset at;
  final String text;
  final SceneTextStyle style;
  final TextAlign align;
  final double rotate;
}

/// Everything one map view draws.
class Scene {
  Scene({required this.size, this.fields = const [], this.glyphs = const [], this.flows = const [], this.transits = const [], this.tube, this.strata = const [], this.texts = const [], this.cluster, this.bandRect, this.deploying = const {}});

  /// The same scene with a deploy drawn on it: its ribbon(s) and the workloads it is rolling
  /// (glyph id → the phase in words).
  Scene withDeploys(List<SceneFlow> ribbons, Map<String, String> deploying) =>
      Scene(size: size, fields: fields, glyphs: glyphs, flows: [...flows, ...ribbons], transits: transits, tube: tube, strata: strata, texts: texts, cluster: cluster, bandRect: bandRect, deploying: deploying);

  /// Workloads a deploy is landing on now (glyph id → `BUILDING`, `ROLLING OUT`…).
  final Map<String, String> deploying;

  final Size size;
  final List<SceneField> fields;
  final List<SceneGlyph> glyphs;
  final List<SceneFlow> flows;

  /// Messages the whole way across the bus, publisher to subscriber: in along the publisher's
  /// line, down or up the tube, out along the subscriber's. They carry the dots the
  /// [SceneFlow.relayed] lines are drawn without, and have no line of their own.
  final List<SceneFlow> transits;
  final SceneTube? tube;
  final List<StratumBand> strata;
  final List<SceneText> texts;

  /// The cluster's heavy border.
  final Rect? cluster;

  /// The platform band at the foot of the cluster.
  final Rect? bandRect;

  SceneGlyph? glyph(String id) => glyphs.where((g) => g.id == id).firstOrNull;
}

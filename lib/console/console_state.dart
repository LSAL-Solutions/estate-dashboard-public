import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart' show launchUrl;

import 'model/deploy_form.dart';
import 'model/deploys.dart';
import 'model/estate_data.dart';
import 'model/live_estate.dart';
import 'model/schedules.dart';
import 'model/work.dart';
import 'model/work_commands.dart';
import 'model/work_fixtures.dart';
import 'visit/visit_link.dart';
import 'visit/visit_tour.dart';

/// The console's destinations, in the navigation rail's order.
enum ConsoleView {
  estate('Estate'),
  work('Work'),
  delivery('Delivery'),
  platform('Platform'),
  agents('Agents'),
  models('Models'),
  data('Data'),
  schedules('Schedules');

  const ConsoleView(this.label);
  final String label;
}

/// The Work overview's two views (board 12): the portfolio of projects, or one project's board.
enum WorkTab {
  portfolio('Portfolio'),
  board('Board');

  const WorkTab(this.label);
  final String label;
}

/// How far the Estate map is drilled in: the cluster whole, one namespace, one pod.
enum EstateZoom {
  cluster('Cluster'),
  namespace('Namespace'),
  pod('Pod');

  const EstateZoom(this.label);
  final String label;
}

enum ScopeKind { org, cluster, namespace }

/// Scope narrows the map: the org, one account (the cluster), one namespace. The choices follow
/// the estate: the board's three on the fixtures; ORG, the K3S cluster and the selection's
/// namespace on the live estate. `boundaryLabel` names the boundary the scope dims to;
/// `fixedRect` is the board's own rect where the fixtures draw no boundaries.
class ScopeChoice {
  const ScopeChoice(this.kind, this.label, {this.link = '', this.boundaryLabel, this.fixedRect});
  final ScopeKind kind;
  final String label;
  final String link;
  final String? boundaryLabel;
  final Rect? fixedRect;

  static const ScopeChoice org = ScopeChoice(ScopeKind.org, 'ORG');

  /// The board's three scopes, with the rects the fixture map dims to.
  static const List<ScopeChoice> board = [
    org,
    ScopeChoice(ScopeKind.cluster, 'ORG › SUB · PROD', link: 'sub-prod', fixedRect: Rect.fromLTWH(318, 22, 516, 572)),
    ScopeChoice(ScopeKind.namespace, 'ORG › SUB · PROD › VNET · PROD', link: 'sub-prod/vnet-prod', fixedRect: Rect.fromLTWH(334, 72, 362, 490)),
  ];

  /// The rect the scope narrows the map to; null for the org or when the boundary is absent.
  Rect? rect(List<Boundary> boundaries) {
    if (fixedRect != null) return fixedRect;
    final Boundary? b = boundaries.where((b) => b.label == boundaryLabel).firstOrNull;
    return b == null ? null : Rect.fromLTWH(b.x, b.y, b.w, b.h);
  }

  @override
  bool operator ==(Object other) => other is ScopeChoice && other.kind == kind && other.label == label;

  @override
  int get hashCode => Object.hash(kind, label);
}

enum ShowAs { map, list }

enum Lens {
  latency('Latency'),
  errors('Errors'),
  saturation('Saturation'),
  cost('Cost');

  const Lens(this.label);
  final String label;
}

enum PlatformLens {
  pavedRoad('Paved road'),
  drift('Drift'),
  delivery('Delivery'),
  cost('Cost');

  const PlatformLens(this.label);
  final String label;
}

enum Scenario {
  dbSlow('Database slow', 'Database slows'),
  dns('DNS change', 'DNS change'),
  branch('Branch down', 'Branch link down'),
  normal('Normal', 'Quiet day');

  const Scenario(this.value, this.label);
  final String value;
  final String label;
}

enum Compare {
  none('Nothing'),
  yesterday('Yesterday'),
  week('Last week');

  const Compare(this.label);
  final String label;
}

enum EstateTab {
  now('Now'),
  slo('SLO'),
  reach('Reach'),
  access('Access'),
  runbook('Runbook');

  const EstateTab(this.label);
  final String label;
}

/// The groups the Layers menu lists the map's layers under (the traffic kinds and the "show
/// only" filters are groups of their own there).
enum LayerGroup {
  services('ON THE SERVICES'),
  namespaces('NAMESPACES');

  const LayerGroup(this.caption);
  final String caption;
}

/// One thing the map draws that can be switched off: its id (in `layers` while on), its words
/// in the Layers menu, the key word beside them, whether it starts on, and its group.
class MapLayer {
  const MapLayer(this.id, this.label, this.key, this.on, this.group);
  final String id;
  final String label;
  final String key;
  final bool on;
  final LayerGroup group;

  /// Each one switches what the live map paints (`LiveLayers.of`): owner 2026-10-03, "make
  /// sure that all work".
  static const List<MapLayer> all = [
    MapLayer('pods', 'Pods', 'dots ×n', true, LayerGroup.services),
    MapLayer('memory', 'Memory', 'rings', true, LayerGroup.services),
    MapLayer('readings', 'Readings', '2.1 s', true, LayerGroup.services),
    MapLayer('deploys', 'Deploys', 'halo', true, LayerGroup.services),
    MapLayer('fences', 'Fences', 'gates', true, LayerGroup.namespaces),
  ];
}

/// A quick change: a form of a few fields that ends in a pull request.
class QuickChange {
  const QuickChange(this.key, this.title, this.hint, this.fields);
  final String key;
  final String title;
  final String hint;
  final List<String> fields;

  static const List<QuickChange> all = [
    QuickChange('user', 'Add a user to a group', '2 fields', ['User email', 'Add to group']),
    QuickChange('role', 'Grant a role to a group', '3 fields', ['Group', 'Role', 'Scope']),
    QuickChange('rule', 'New network rule', '6 fields', ['Direction', 'Source', 'Destination subnet', 'Port', 'Protocol', 'Action']),
    QuickChange('scale', 'Scale a service', '1 field', ['Service', 'Replicas']),
  ];
}

/// The whole console state: one object, one notifier. The permalink's fields
/// (scope, time, layers, lens, selection), the chrome, and the clock.
class ConsoleState extends ChangeNotifier {
  ConsoleState({bool reducedMotion = false, Uri? initialUri, Future<void> Function(Uri)? openLink})
      : paused = reducedMotion,
        initialUri = initialUri ?? Uri.base,
        openLink = openLink ?? openInNewTab {
    changes.addAll(EstateData.changes);
    _revalidate();
    _ticker = Timer.periodic(const Duration(milliseconds: 90), _tick);
  }

  // Estate
  ConsoleView view = ConsoleView.estate;
  final ScopeChoice _scope = ScopeChoice.org;
  String search = '';
  String sel = 'api';

  /// The environment and owner filters: `all` or one of the estate's own values.
  String env = 'all';
  String team = 'all';
  Lens lens = Lens.latency;
  bool whatIf = false;
  Scenario scenario = Scenario.dbSlow;
  final Set<String> layers = {for (final l in MapLayer.all) if (l.on) l.id};
  EstateTab etab = EstateTab.now;
  String reachTo = 'db';
  int principal = 5;

  // Time
  int t = 92;
  int frame = 0;
  bool paused;
  int speed = 1;
  Compare compare = Compare.yesterday;

  // Actions and incidents
  String? pendingAction;
  String ticket = '';
  final List<String> audit = [];
  final Set<String> acked = {};
  final Set<String> silenced = {};
  final Set<String> assigned = {};
  int? incident;
  bool postmortem = false;

  // Logs
  bool logs = false;

  // Changes and composer
  final List<Change> changes = [];
  bool composer = false;

  /// The analyst sheet: the node it reads, and the rect (global) it grows from — the alert chip
  /// when null. Alerts open it by themselves, once per alert; closing one keeps it closed until
  /// that alert clears and comes back.
  String? analystFor;
  Rect? analystFrom;
  final Set<String> _alertsSeen = {};
  final Set<String> _analystDismissed = {};
  QuickChange? form;
  bool newMenuOpen = false;
  bool trayOpen = false;
  Change? codeFor;
  String? toast;

  /// What the toast's button does (View → the deploy): label and action; null = none.
  (String, VoidCallback)? toastAction;

  /// The deploys being followed, newest first: from the moment a pipeline that ships something
  /// is seen in flight until its rollout settles or it fails (kept ten minutes after).
  final Map<String, DeployWatch> deploys = {};

  /// The run the Delivery page shows: a deploy chosen from the list, or null for the live one
  /// (and, with nothing live, the empty state).
  String? deliveryRun;

  /// Each CI run's jobs and steps as last read (by run key).
  final Map<String, List<RunJob>> runJobs = {};
  String? hover;

  // Chrome
  bool briefing = true;

  // The live map (the redesign): kinds of traffic switched off, the drill zoom, and whether the
  // supporting pane shows the selected service (or the cluster's own summary).
  final Set<String> flowsOff = {};
  EstateZoom zoom = EstateZoom.cluster;
  String? zoomNs;
  String? zoomNode;
  bool nodePane = false;

  /// The supporting pane: open (the screen split in two) or closed (the map full width).
  bool paneOpen = true;
  bool sourcesOpen = false;
  bool shareOpen = false;
  ShowAs showAs = ShowAs.map;
  String? fleet;

  /// The fleet table lists the ML workspace's Dagster runs (an ml node's "Show all") instead of
  /// the workload's pods.
  bool fleetRuns = false;

  /// The fleet table lists the data lake's prefixes (a datalake node's "Show all") instead of the
  /// workload's pods.
  bool fleetPrefixes = false;
  String? sortCol;
  bool sortDesc = true;

  // Other views
  String msel = 'model-large';
  PlatformLens plens = PlatformLens.pavedRoad;
  String psel = 'legacy-crm';
  String? pteam;
  String asel = 'finops-agent';
  final Set<String> stopped = {};
  final Map<String, bool> decided = {};
  Policy? policy;

  Timer? _ticker;
  Timer? _toastTimer;
  final Map<String, Timer> _silenceTimers = {};
  LiveEstate? live;
  String? liveError;
  bool _disposed = false;

  // ---- the pod connection and the management surface (live only) ----

  /// The ops service's routes beyond `/estate`; null on the fixtures.
  OpsApi? api;

  /// The writer's email from `/whoami`; null until read, and null when the session did not come
  /// through Cloudflare Access (then [whoamiWhy] says why and nothing can be confirmed).
  String? writerEmail;
  String? whoamiWhy;
  bool _whoamiRead = false;

  /// The selected node's workload (pods, revisions, events), loaded on select (debounced 200 ms,
  /// cached per node) and refreshed after every poll while selected.
  WorkloadDetail? detail;
  String? detailError;
  final Map<String, WorkloadDetail> _detailCache = {};
  final Set<String> _detailInFlight = {};
  Timer? _detailDebounce;

  // The Logs editor (live): which pod and container, how much, whether it follows.
  String? logsPod;
  String? logsContainer;
  bool logsPrevious = false;
  int logsTail = 100;
  bool logsFollow = false;
  bool logsTimestamps = false;
  List<String> logLines = const [];
  String? logsError;
  bool logsLoading = false;
  int logsBytes = 0;
  bool logsTruncated = false;
  DateTime? logsReadAt;
  Timer? _followTimer;
  bool _logsInFlight = false;
  bool _logsDirty = false;

  /// The tail sizes the editor offers.
  static const List<int> logsTails = [100, 500, 2000];

  // The Actions block (live): the form, the dry run the service answered, the audit lines.
  Ask? pendingAsk;
  String actionReason = '';
  int? actionReplicas;
  int? actionRevision;
  String? actionError;
  bool actionBusy = false;
  List<AuditRow> auditRows = const [];

  /// Asks decided from this console (the NEEDS YOU cards show the receipt or the PR until the
  /// next poll drops them), and the last error per ask.
  final Map<String, Ask> decidedAsks = {};
  final Map<String, String> askErrors = {};

  // Deploy a service (live): the form, what it offers, the dry run, the rendered file on show.
  bool deployOpen = false;
  DeployDraft deployDraft = DeployDraft();
  DeployOptions? deployOptions;
  DeployPlan? deployPlan;
  bool deployBusy = false;
  String? deployError;
  String? deployFile;

  /// Asks whose pull request is being re-rendered on main (a conflict).
  final Set<String> rerendering = {};

  /// The deploys chat drafted, oldest first; the composer's thread shows each as a card.
  final List<ChatDeployDraft> chatDrafts = [];

  // The Changes tray (live): the PR whose diff is open, the diffs read so far, a promotion.
  DeliveryPr? codeForPr;
  final Map<String, String> prDiffs = {};
  String? prDiffError;
  bool promoting = false;

  // ---- links and the page URL ----

  /// Opens a link in a new browser tab: url_launcher's `launchUrl` with `webOnlyWindowName:
  /// '_blank'` unless one is injected. Every link the console follows (the Dagster UI, a run, an
  /// asset, a pull request) goes through [openUrl] to this, so a test replaces it and reads the
  /// URLs.
  Future<void> Function(Uri) openLink;

  /// The page URL the console was opened at (`Uri.base`: the browser's location on the web). Its
  /// `?sel=` names the node to select once the first live estate arrives; tests inject their own.
  Uri initialUri;
  bool _permalinkRead = false;

  /// The default [openLink]: a new browser tab. An open the platform refuses throws, and
  /// [openUrl] says so.
  static Future<void> openInNewTab(Uri uri) async {
    if (!await launchUrl(uri, webOnlyWindowName: '_blank')) throw StateError('the browser did not open $uri');
  }

  /// Follow a link the service sent: http(s) only, in a new tab through [openLink]. A missing or
  /// unusable link, or an open the browser refused, is said in a toast.
  Future<void> openUrl(String? url, {required String what}) async {
    final Uri? uri = url == null ? null : Uri.tryParse(url.trim());
    if (uri == null || !(uri.isScheme('https') || uri.isScheme('http')) || uri.host.isEmpty) {
      showToast('No link for $what');
      return;
    }
    try {
      await openLink(uri);
    } catch (_) {
      if (!_disposed) showToast('Could not open $what · $uri');
    }
  }

  /// A row of the runs table: open that run in Dagster.
  Future<void> openMlRun(String id) {
    final MlRun? run = EstateData.ml?.run(id);
    return openUrl(run?.url, what: 'run ${run?.id8 ?? id}');
  }

  /// The node `?sel=` names in [uri]: in the query, or in a query inside the fragment
  /// (`#/?sel=…`); null when it names none or does not decode.
  static String? permalinkSel(Uri uri) {
    String? from(String query) {
      try {
        final String? v = Uri.splitQueryString(query)['sel']?.trim();
        return v == null || v.isEmpty ? null : v;
      } catch (_) {
        return null;
      }
    }

    final int q = uri.fragment.indexOf('?');
    return from(uri.query) ?? (q < 0 ? null : from(uri.fragment.substring(q + 1)));
  }

  /// Once, on the first live estate: select the node the page URL names when the estate has it (a
  /// map node by id or by name, a cluster node as `node:<name>` or by its name), on the Estate
  /// view's Now tab with the brief closed, so a shared link (or a screenshot) opens on that node.
  void _applyPermalink() {
    if (_permalinkRead) return;
    _permalinkRead = true;
    final String? want = permalinkSel(initialUri);
    if (want == null) return;
    final String? id = EstateData.nodeOrNull(want)?.id ?? EstateData.k8sNode(want)?.id ?? EstateData.nodes.where((n) => n.name == want).firstOrNull?.id;
    if (id == null) return;
    sel = id;
    view = ConsoleView.estate;
    etab = EstateTab.now;
    briefing = false;
    // a shared link to a node opens on it, in the pane
    nodePane = true;
    paneOpen = true;
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _workTimer?.cancel();
    _replayTimer?.cancel();
    _schedulesTimer?.cancel();
    _toastTimer?.cancel();
    _detailDebounce?.cancel();
    _followTimer?.cancel();
    for (final t in _silenceTimers.values) {
      t.cancel();
    }
    live?.stop();
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Start polling the ops service; every answer replaces the estate the console shows, and
  /// every failed poll is said on the identity card. The same [client] serves every route.
  void connectLive(String baseUrl, {http.Client? client}) {
    if (baseUrl.isEmpty) return;
    api = OpsApi(baseUrl, client: client);
    live = LiveEstate(baseUrl, client: client, onEstate: applyLive, onError: _liveFailed)..start();
    // the Work board: read now, then every 20 s while the page is open
    unawaited(loadWork());
    _workTimer?.cancel();
    _workTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (view == ConsoleView.work) unawaited(loadWork());
    });
  }

  void _liveFailed(String error) {
    liveError = error;
    _notify();
  }

  /// The live estate arrived: swap it in, keep every selection valid (the first time, the node
  /// the page URL's `?sel=` names), drop the board's pull requests and the region/what-if play,
  /// refresh the changes, then follow the selection (its workload detail and audit lines) and
  /// read who is acting, once.
  void applyLive(Estate estate) {
    final String before = sel;
    EstateData.current = estate;
    _revalidate();
    _applyPermalink();
    whatIf = false;
    changes
      ..removeWhere((c) => Estate.fixtures.changes.contains(c) || c.file == 'k8s/')
      ..addAll(estate.changes);
    liveError = live?.lastError;
    if (!visitor) _openAnalystOnAlerts();
    if (visitor) _selectVisit();
    _followDeploys(estate);
    if (sel != before) _selectionChanged();
    if (!_whoamiRead) unawaited(_loadWhoami());
    unawaited(_loadDetail(sel));
    unawaited(_loadAudit(sel));
    _notify();
  }

  /// The words for an error from the service: the refusal's sentence, or the exception's.
  static String errorWords(Object error) => error is OpsRefusal ? error.words : error.toString().replaceFirst('Bad state: ', '');

  Future<void> _loadWhoami() async {
    final OpsApi? a = api;
    if (a == null) return;
    _whoamiRead = true;
    try {
      final Map<String, dynamic> out = await a.whoami();
      writerEmail = out['writer'] == true ? out['email']?.toString() : null;
      whoamiWhy = out['why']?.toString();
    } catch (error) {
      // Read again on the next poll.
      _whoamiRead = false;
      writerEmail = null;
      whoamiWhy = errorWords(error);
    }
    _notify();
  }

  /// `GET /k8s/workload` for a node's workload; the cache fills, the panel follows when the
  /// node is still selected.
  Future<void> _loadDetail(String id) async {
    final OpsApi? a = api;
    final Workload? w = EstateData.nodeOrNull(id)?.workload;
    if (a == null || w == null) {
      if (sel == id) detail = null;
      return;
    }
    if (_detailInFlight.contains(id)) return;
    _detailInFlight.add(id);
    try {
      final WorkloadDetail d = WorkloadDetail.fromJson(await a.workload(w.namespace, w.name, w.kind));
      _detailCache[id] = d;
      if (sel == id) {
        detail = d;
        detailError = null;
        _logsFollowDetail(d);
      }
    } catch (error) {
      if (sel == id) detailError = errorWords(error);
    } finally {
      _detailInFlight.remove(id);
      _notify();
    }
  }

  /// The last two audit lines for a node's workload (`/ops/audit?workload=ns/name&limit=2`);
  /// a service without a store (503) leaves them empty.
  Future<void> _loadAudit(String id) async {
    final OpsApi? a = visitor ? null : api;
    final Workload? w = EstateData.nodeOrNull(id)?.workload;
    if (a == null || w == null) {
      if (sel == id) auditRows = const [];
      return;
    }
    try {
      final Map<String, dynamic> out = await a.audit(limit: 2, workload: '${w.namespace}/${w.name}');
      if (sel == id) auditRows = [for (final r in (out['rows'] as List? ?? const [])) if (r is Map) AuditRow.fromJson(r.cast<String, dynamic>())];
    } catch (_) {
      if (sel == id) auditRows = const [];
    }
    _notify();
  }

  /// Inject a workload detail (a test, or a reader that already holds it): cached per node and
  /// shown while that node is selected.
  void setDetail(String nodeId, WorkloadDetail? d) => _set(() {
        if (d == null) {
          _detailCache.remove(nodeId);
        } else {
          _detailCache[nodeId] = d;
        }
        if (sel == nodeId) {
          detail = d;
          detailError = null;
        }
      });

  /// A new node is selected live: show what the cache holds, clear the form, the logs and the
  /// audit lines, and read the rest after 200 ms of quiet.
  void _selectionChanged() {
    detail = _detailCache[sel];
    detailError = null;
    auditRows = const [];
    pendingAsk = null;
    pendingAction = null;
    actionError = null;
    actionBusy = false;
    logsPod = null;
    logsContainer = null;
    logLines = const [];
    logsError = null;
    logsBytes = 0;
    logsReadAt = null;
    _detailDebounce?.cancel();
    _detailDebounce = null;
    if (api == null) return;
    final String id = sel;
    _detailDebounce = Timer(const Duration(milliseconds: 200), () {
      _detailDebounce = null;
      unawaited(_loadDetail(id));
      unawaited(_loadAudit(id));
    });
  }

  /// Every selection and filter points at something the estate the console shows has: a map
  /// node, or a cluster node (`node:<name>`) from the strip.
  void _revalidate() {
    final Estate estate = EstateData.current;
    if (!EstateData.has(sel) && estate.nodes.isNotEmpty) sel = estate.nodes.first.id;
    // a selection that is not in this estate means none: the Platform pane shows the road as a whole
    if (!estate.platformServices.any((s) => s.id == psel)) psel = '';
    // a model not in this estate means none: the Models pane shows the day
    if (!estate.models.any((m) => m.id == msel)) msel = '';
    // an agent not in this estate means none: the Agents pane shows the crew
    if (!estate.agents.any((a) => a.id == asel)) asel = '';
    if (!envOptions.contains(env)) env = 'all';
    if (!teamOptions.contains(team)) team = 'all';
    if (reachTo != 'internet' && !estate.nodes.any((n) => n.id == reachTo)) reachTo = 'internet';
  }

  bool get isLive => EstateData.isLive;

  /// Why the live readings may be stale: the last poll's error, or no answer for a while.
  String? get staleReason {
    final LiveEstate? l = live;
    if (!isLive || l == null) return null;
    if (liveError != null) return liveError;
    if (l.connected) return null;
    final DateTime? last = l.lastSuccess;
    return last == null ? 'no answer yet' : 'no answer for ${DateTime.now().difference(last).inSeconds} s';
  }

  // ---- scope and filters ----

  /// The scopes the map can narrow to: the board's three on the fixtures; ORG, the K3S cluster
  /// and the selection's namespace on the live estate.
  List<ScopeChoice> get scopeChoices {
    if (!isLive) return ScopeChoice.board;
    final List<Boundary> boundaries = EstateData.boundaries;
    final List<ScopeChoice> out = [ScopeChoice.org];
    final Boundary? k3s = boundaries.where((b) => b.kind == 'account' && b.label.startsWith('K3S')).firstOrNull;
    if (k3s != null) out.add(ScopeChoice(ScopeKind.cluster, k3s.label, link: 'k3s', boundaryLabel: k3s.label));
    final String? ns = selectedNode?.namespace;
    if (ns != null) {
      final String label = 'NS · ${ns.toUpperCase()}';
      if (boundaries.any((b) => b.label == label)) out.add(ScopeChoice(ScopeKind.namespace, label, link: 'k3s/$ns', boundaryLabel: label));
    }
    return out;
  }

  ScopeChoice get scope => scopeChoices.firstWhere((c) => c == _scope, orElse: () => ScopeChoice.org);

  static const List<String> _boardEnvs = ['all', 'prod', 'shared'];
  static const List<String> _boardTeams = ['all', 'platform', 'web', 'api', 'data'];

  List<String> get envOptions => isLive ? ['all', ...({for (final n in EstateData.nodes) if (n.env.isNotEmpty) n.env}.toList()..sort())] : _boardEnvs;
  List<String> get teamOptions => isLive ? ['all', ...({for (final n in EstateData.nodes) if (n.owner.isNotEmpty) n.owner}.toList()..sort())] : _boardTeams;

  String envLabel(String v) => v == 'all' ? 'All' : isLive ? v : '${v[0].toUpperCase()}${v.substring(1)}';
  String teamLabel(String v) => v == 'all' ? 'All teams' : isLive ? v : v == 'api' ? 'API' : '${v[0].toUpperCase()}${v.substring(1)}';
  String get sourcesChip {
    final List<Source> sources = EstateData.sources;
    final int connected = sources.where((s) => s.connected).length;
    return 'SOURCES $connected/${sources.length}';
  }

  void _tick(Timer _) {
    // The board's simulated day; the live estate animates on the map's own clock instead.
    if (paused || isLive) return;
    frame += 1;
    t = (t + speed) % 240;
    notifyListeners();
  }

  // ---- derived words ----

  bool get isEstate => view == ConsoleView.estate;

  /// The selected map node; the first node while a cluster node is selected (the panels that
  /// read it are not shown then).
  ServiceNode get selected => EstateData.node(sel);

  /// The selected map node, or null when the selection is a cluster node.
  ServiceNode? get selectedNode => EstateData.nodeOrNull(sel);

  /// The selected cluster node (`sel = 'node:<name>'`), or null.
  K8sNode? get selectedK8sNode => EstateData.k8sNode(sel);

  List<ServiceNode> get alertingNodes => [for (final n in EstateData.nodes) if (n.alerting && !silenced.contains(n.id)) n];

  /// Cluster nodes with an alert of their own (`alerts[].node = "node:<name>"`).
  List<K8sNode> get alertingK8sNodes => [for (final n in EstateData.k8sNodes) if (n.alerting && !silenced.contains(n.id)) n];
  int get alertCount => alertingNodes.length + alertingK8sNodes.length;
  String get alertChip => alertCount == 0 ? 'NO ALERTS' : alertCount == 1 ? '1 ALERT' : '$alertCount ALERTS';

  /// The brief's "Needs you" rows: live, the service's (pending asks, PRs awaiting review,
  /// Kustomizations not ready) minus the asks decided here; on the fixtures, the board's rows
  /// minus what was decided or stopped, plus the pull requests waiting for review.
  List<BriefRow> get needsRows {
    // a visitor has no asks or pull requests: what needs attention is what the headline counts, the
    // alerts on the estate right now, each opening its service
    if (visitor) {
      return [
        for (final n in alertingNodes) BriefRow(n.name, n.alerts.firstOrNull?.$2 ?? n.status.toLowerCase(), accentTitle: true, go: 'estate:${n.id}'),
        for (final k in alertingK8sNodes) BriefRow(k.name, k.alerts.firstOrNull?.$2 ?? 'needs attention', accentTitle: true, go: 'estate:${k.id}'),
      ];
    }
    if (isLive) {
      final Set<String> decidedRequests = {for (final a in decidedAsks.values) a.request};
      return [for (final r in EstateData.needsYou) if (!(r.go == 'agents:watcher' && decidedRequests.contains(r.title))) r];
    }
    return [
      for (final r in EstateData.needsYou)
        if (!(r.go == 'agents:release-bot' && decided.containsKey('ask-release')) && !(r.go == 'agents:support-agent' && decided.containsKey('ask-support')) && !(r.go == 'agents:finops-agent' && stopped.contains('finops-agent'))) r,
      for (final c in changes) if (c.status == ChangeStatus.awaiting) BriefRow('PR #${c.pr} is waiting for review', c.title, go: 'tray'),
    ];
  }

  int get needsCount => isLive ? needsRows.length : EstateData.asks.where((a) => !decided.containsKey(a.id)).length + (EstateData.agents.any((a) => (a.status == 'LOOPING' || a.status == 'NEEDS YOU') && !stopped.contains(a.id)) ? 1 : 0);
  String get briefingChip => 'BRIEFING · $needsCount';

  /// Live: the pull requests on GitHub, DEPLOYING while a Flux Kustomization reconciles.
  String get trayLabel => 'CHANGES ${isLive ? EstateData.prs.length : changes.length}${deploying ? ' · DEPLOYING' : ''}';
  bool get deploying => isLive ? EstateData.current.deploying : changes.any((c) => c.status.deploying);

  String get timeLabel => 'T+${t.toString().padLeft(3, '0')}';

  String get summary {
    if (whatIf) return 'What-if: ${scenario.label.toLowerCase()}. Nothing here is live.';
    final AlertLead? lead = leadAlert;
    if (lead == null) return 'All services within their objectives.';
    final int more = alertCount - 1;
    return '${lead.name}: ${lead.sentence}.${more > 0 ? ' $more more alert${more == 1 ? '' : 's'}.' : ''}';
  }


  /// The alert the summary and the chip lead with: the service's first alerted node (a map node
  /// or a cluster node, `node:<name>`) when it sends a list, else the board's order (api, then
  /// db, then the first).
  AlertLead? get leadAlert {
    final List<ServiceNode> alerting = alertingNodes;
    final List<K8sNode> nodes = alertingK8sNodes;
    if (alerting.isEmpty && nodes.isEmpty) return null;
    AlertLead of(ServiceNode n) => (id: n.id, name: n.name, sentence: n.alerts.first.$2);
    AlertLead ofNode(K8sNode n) => (id: n.id, name: n.name, sentence: n.alerts.first.$2);
    final List<EstateAlert>? server = EstateData.alerts;
    if (server != null) {
      for (final a in server) {
        final ServiceNode? n = alerting.where((n) => n.id == a.node).firstOrNull;
        if (n != null) return of(n);
        final K8sNode? k = nodes.where((n) => n.id == a.node).firstOrNull;
        if (k != null) return ofNode(k);
      }
      return alerting.isNotEmpty ? of(alerting.first) : ofNode(nodes.first);
    }
    if (alerting.isEmpty) return ofNode(nodes.first);
    return of(alerting.firstWhere((n) => n.id == 'api', orElse: () => alerting.firstWhere((n) => n.id == 'db', orElse: () => alerting.first)));
  }

  String get briefHeadline {
    if (visitor) {
      // the estate in the third person, for a visitor: no "you"
      return alertCount == 0 ? 'All quiet on the estate.' : '$alertCount alert${alertCount == 1 ? '' : 's'} on the estate right now.';
    }
    if (!isLive) return needsCount == 0 ? 'Nothing needs you' : 'Busy night: 2 incidents, both resolved. $needsCount things need you. 1 change made by hand.';
    final int needs = needsCount;
    if (needs == 0 && alertCount == 0) return 'Nothing needs you';
    return [
      if (needs > 0) '$needs thing${needs == 1 ? '' : 's'} need${needs == 1 ? 's' : ''} you',
      if (alertCount > 0) '$alertCount alert${alertCount == 1 ? '' : 's'} on the estate right now',
    ].join(' · ');
  }

  /// `estate://org/<scope>?t=T+092&mode=live&layers=…&lens=latency&sel=api-svc`
  String get permalink {
    final String mode = whatIf ? 'whatif:${scenario.value.replaceFirst(' ', '-').toLowerCase()}' : 'live';
    final String on = MapLayer.all.where((l) => layers.contains(l.id)).map((l) => l.id).join(',');
    return 'estate://org/${scope.link}?t=$timeLabel&mode=$mode&layers=$on&lens=${lens.label.toLowerCase()}&sel=${selectedK8sNode?.id ?? selected.name}';
  }

  // ---- header ----

  void pickView(ConsoleView v) {
    // Work again from its rail item: back to the overview from an issue's page
    if (v == ConsoleView.work && view == ConsoleView.work) workIssue = null;
    view = v;
    logs = false;
    _syncFollow();
    notifyListeners();
    if (v == ConsoleView.work) unawaited(loadWork());
    if (v == ConsoleView.schedules) unawaited(loadSchedules());
  }

  void setSearch(String text) => _set(() => search = text);

  void toggleNewMenu() => _set(() {
        newMenuOpen = !newMenuOpen;
        trayOpen = false;
      });

  void toggleTray() => _set(() {
        trayOpen = !trayOpen;
        newMenuOpen = false;
      });

  void toggleBriefing() => _set(() {
        briefing = !briefing;
        newMenuOpen = false;
        trayOpen = false;
        if (!briefing && isLive) _openAnalystOnAlerts();
      });

  void toggleSources() => _set(() {
        sourcesOpen = !sourcesOpen;
        shareOpen = false;
        newMenuOpen = false;
        trayOpen = false;
      });

  void toggleShare() => _set(() {
        shareOpen = !shareOpen;
        sourcesOpen = false;
      });

  void jumpAlert() {
    final AlertLead? lead = leadAlert;
    if (lead != null) select(lead.id);
  }

  // ---- the analyst ----

  void openAnalyst(String id, {Rect? from}) => _set(() {
        analystFor = id;
        analystFrom = from;
      });

  /// The alert chip: select the lead alert's node and open the analyst on it.
  void openLeadAnalyst() {
    final AlertLead? lead = leadAlert;
    if (lead == null) return;
    select(lead.id);
    openAnalyst(lead.id);
  }

  void closeAnalyst() => _set(() {
        if (analystFor != null) _analystDismissed.add(analystFor!);
        analystFor = null;
      });

  /// A new alert on a service opens the analyst on it, unless the sheet is already open or that
  /// alert was closed; an alert that clears is forgotten, so its return opens it again.
  void _openAnalystOnAlerts() {
    final Set<String> now = {for (final n in alertingNodes) n.id};
    _alertsSeen.removeWhere((id) => !now.contains(id));
    _analystDismissed.removeWhere((id) => !now.contains(id));
    // the brief speaks first; its alerts wait until it closes
    if (briefing) return;
    for (final id in now) {
      if (_alertsSeen.add(id) && analystFor == null && !_analystDismissed.contains(id)) {
        analystFor = id;
        analystFrom = null;
      }
    }
  }

  // ---- estate ----

  /// Select a service (a map tap, a table row, a chip, the composer, the analyst) and show it in
  /// the supporting pane, opening the pane if it was closed.
  void select(String id) => _set(() {
        final bool changed = sel != id;
        sel = id;
        pendingAction = null;
        hover = null;
        nodePane = true;
        paneOpen = true;
        // the analyst covers the pane: choosing another node means the reader has moved on
        if (analystFor != null && analystFor != id) {
          _analystDismissed.add(analystFor!);
          analystFor = null;
        }
        if (isLive && changed) _selectionChanged();
      });

  void setHover(String? id) => _set(() => hover = id);

  /// A tap on the live map: the same as [select].
  void selectOnMap(String id) => select(id);

  void closeNodePane() => _set(() => nodePane = false);
  void togglePane() => _set(() => paneOpen = !paneOpen);
  void openPane() => _set(() => paneOpen = true);
  void closePane() => _set(() => paneOpen = false);
  void toggleFlow(String kind) => _set(() => flowsOff.contains(kind) ? flowsOff.remove(kind) : flowsOff.add(kind));

  /// Drill into one namespace.
  void openNamespace(String ns) => _set(() {
        zoom = EstateZoom.namespace;
        zoomNs = ns;
        zoomNode = null;
        hover = null;
      });

  /// Drill into one service's pod view.
  void openPod(String nodeId) => _set(() {
        final ServiceNode? n = EstateData.nodeOrNull(nodeId);
        final bool changed = sel != nodeId;
        zoom = EstateZoom.pod;
        zoomNode = nodeId;
        zoomNs = n?.namespace ?? zoomNs;
        sel = nodeId;
        nodePane = true;
        hover = null;
        if (isLive && changed) _selectionChanged();
      });

  /// The zoom control: back out to the cluster, or in to the selection's namespace or pod.
  void zoomTo(EstateZoom z) => _set(() {
        hover = null;
        switch (z) {
          case EstateZoom.cluster:
            zoom = EstateZoom.cluster;
          case EstateZoom.namespace:
            final String? ns = zoomNs ?? EstateData.nodeOrNull(sel)?.namespace;
            if (ns == null) return;
            zoom = EstateZoom.namespace;
            zoomNs = ns;
          case EstateZoom.pod:
            final String id = zoomNode ?? sel;
            if (EstateData.nodeOrNull(id) == null) return;
            zoom = EstateZoom.pod;
            zoomNode = id;
            zoomNs = EstateData.nodeOrNull(id)?.namespace ?? zoomNs;
            nodePane = true;
        }
      });
  void toggleLayer(String id) => _set(() => layers.contains(id) ? layers.remove(id) : layers.add(id));
  void setEnv(String e) => _set(() => env = e);
  void setTeam(String o) => _set(() => team = o);

  /// What-if replays the simulated estate; live readings cannot be rewound, so it is ignored live.
  void setWhatIf(bool on) {
    if (isLive && on) return;
    _set(() {
      whatIf = on;
      pendingAction = null;
    });
  }
  void setScenario(Scenario s) => _set(() => scenario = s);
  void setTab(EstateTab tab) => _set(() => etab = tab);
  void setReachTo(String id) => _set(() => reachTo = id);
  void setPrincipal(int i) => _set(() => principal = i);
  void setShowAs(ShowAs s) => _set(() => showAs = s);
  /// The fleet table for a node: its workload's pods, with [runs] the ML workspace's Dagster runs,
  /// with [prefixes] the data lake's prefixes; null = every service.
  void showFleet(String? id, {bool runs = false, bool prefixes = false}) => _set(() {
        fleet = id;
        fleetRuns = id != null && runs;
        fleetPrefixes = id != null && prefixes && !runs;
        showAs = ShowAs.list;
      });

  /// A pod row of a cluster node's table: open its workload on the map.
  void openWorkload(String id) => _set(() {
        fleet = null;
        fleetRuns = false;
        fleetPrefixes = false;
        showAs = ShowAs.map;
        final bool changed = sel != id;
        sel = id;
        pendingAction = null;
        hover = null;
        nodePane = true;
        paneOpen = true;
        if (isLive && changed) _selectionChanged();
      });
  void sortBy(String col) => _set(() {
        if (sortCol == col) {
          sortDesc = !sortDesc;
        } else {
          sortCol = col;
          sortDesc = true;
        }
      });

  void toggleLogs() => _set(() {
        logs = !logs;
        if (logs && isLive) unawaited(loadLogs());
      });

  // ---- the Logs editor (live) ----

  /// The pod the editor reads: the one picked, else the first the detail lists (worst first).
  String? get logsPodName {
    final List<PodRow> pods = detail?.pods ?? const [];
    if (logsPod != null && pods.any((p) => p.name == logsPod)) return logsPod;
    return logsPod ?? pods.firstOrNull?.name;
  }

  PodRow? get logsPodRow => detail?.pods.where((p) => p.name == logsPodName).firstOrNull;

  /// The container the editor reads: the one picked, else the node's own, else the pod's first.
  String? get logsContainerName {
    final List<String> names = logsPodRow?.containerNames ?? const [];
    if (logsContainer != null && (names.isEmpty || names.contains(logsContainer))) return logsContainer;
    final String? own = selected.workload?.container;
    if (own != null && (names.isEmpty || names.contains(own))) return own;
    return names.firstOrNull;
  }

  /// A row of the pods table: open the editor on that pod.
  void openPodLogs(String pod) => _set(() {
        logs = true;
        logsPod = pod;
        logsContainer = null;
        logLines = const [];
        logsError = null;
        unawaited(loadLogs());
      });

  void setLogsPod(String pod) => _set(() {
        logsPod = pod;
        logsContainer = null;
        unawaited(loadLogs());
      });
  void setLogsContainer(String container) => _set(() {
        logsContainer = container;
        unawaited(loadLogs());
      });
  void setLogsPrevious(bool on) => _set(() {
        logsPrevious = on;
        unawaited(loadLogs());
      });
  void setLogsTail(int lines) => _set(() {
        logsTail = lines;
        unawaited(loadLogs());
      });
  void setLogsTimestamps(bool on) => _set(() {
        logsTimestamps = on;
        unawaited(loadLogs());
      });
  void setLogsFollow(bool on) => _set(() {
        logsFollow = on;
        if (on) unawaited(loadLogs());
      });

  /// The 5 s follow timer runs exactly while the editor is open, following and live.
  void _syncFollow() {
    final bool want = logs && logsFollow && isLive && api != null;
    if (want == (_followTimer != null)) return;
    _followTimer?.cancel();
    _followTimer = want ? Timer.periodic(const Duration(seconds: 5), (_) => loadLogs()) : null;
  }

  /// The detail arrived while the editor is open with no pod picked yet: read the first pod.
  void _logsFollowDetail(WorkloadDetail d) {
    if (!logs || d.pods.isEmpty) return;
    if (logsPod == null || !d.pods.any((p) => p.name == logsPod)) {
      logsPod = null;
      unawaited(loadLogs());
    }
  }

  /// `GET /k8s/logs` for the editor's pod and container with its tail, previous and
  /// timestamps; the lines replace the last read, errors show inline.
  Future<void> loadLogs() async {
    final OpsApi? a = api;
    final Workload? w = selected.workload;
    if (a == null || w == null || !logs) return;
    final String? pod = logsPodName;
    if (pod == null) {
      logsError = detail == null ? null : 'No pods behind ${w.name}';
      _notify();
      return;
    }
    if (_logsInFlight) {
      // A pod, container or flag changed mid-read: read again once this one lands.
      _logsDirty = true;
      return;
    }
    _logsInFlight = true;
    logsLoading = true;
    _notify();
    try {
      final Map<String, dynamic> out = await a.logs(w.namespace, pod, container: logsContainerName, tailLines: logsTail, previous: logsPrevious, timestamps: logsTimestamps);
      final String text = out['log']?.toString() ?? '';
      final List<String> lines = text.split('\n');
      if (lines.isNotEmpty && lines.last.isEmpty) lines.removeLast();
      logLines = lines;
      logsBytes = (out['bytes'] as num?)?.round() ?? utf8.encode(text).length;
      logsTruncated = out['truncated'] == true;
      logsReadAt = DateTime.now();
      logsError = null;
    } catch (error) {
      logsError = errorWords(error);
    } finally {
      _logsInFlight = false;
      logsLoading = false;
      _notify();
      if (_logsDirty) {
        _logsDirty = false;
        unawaited(loadLogs());
      }
    }
  }

  // ---- actions ----

  /// The words for the operator's action kinds.
  static const Map<String, String> actionLabels = {'restart': 'Restart', 'scale': 'Scale', 'rollback': 'Roll back'};

  /// Live: the action kinds the node's runbook names (restart through the operator, scale and
  /// roll back as pull requests), in the runbook's order; on the fixtures, the board's words.
  List<String> get actionKinds {
    if (!isLive) return selected.actions;
    final List<String> out = [];
    for (final s in selected.runbook) {
      final String? k = s.action;
      if (k != null && actionLabels.containsKey(k) && !out.contains(k)) out.add(k);
    }
    return out;
  }

  /// The replicas the workload wants now: the node's instances, else the detail's.
  int get currentReplicas => selected.instances ?? detail?.wanted ?? 1;

  void pickAction(String action) => _set(() {
        pendingAction = action;
        ticket = '';
        actionReason = '';
        actionError = null;
        pendingAsk = null;
        actionReplicas = action == 'scale' ? (currentReplicas + 1).clamp(0, 20) : null;
        actionRevision = action == 'rollback' ? detail?.earlierRevisions.firstOrNull?.revision : null;
      });
  void setTicket(String text) => _set(() => ticket = text);
  void setActionReason(String text) => _set(() => actionReason = text);
  void setActionReplicas(int n) => _set(() => actionReplicas = n.clamp(0, 20));
  void setActionRevision(int? revision) => _set(() => actionRevision = revision);

  /// Live, the service's rule (`^CHG-\d+$`); the board accepts a prefix.
  bool get ticketValid => isLive ? RegExp(r'^CHG-\d+$').hasMatch(ticket.trim().toUpperCase()) : RegExp(r'^CHG-\d+', caseSensitive: false).hasMatch(ticket);

  /// Everything the dry run needs: a reason, a ticket, replicas for a scale, a revision for a
  /// roll back.
  bool get actionReady =>
      pendingAction != null && ticketValid && actionReason.trim().length >= 3 && (pendingAction != 'scale' || actionReplicas != null) && (pendingAction != 'rollback' || actionRevision != null);

  /// Dry run: `POST /ops/actions`; the service answers with the ask and what it would do.
  Future<void> proposeAction() async {
    final OpsApi? a = api;
    final Workload? w = selected.workload;
    final String? kind = pendingAction;
    if (a == null || w == null || kind == null || !actionReady || actionBusy) return;
    actionBusy = true;
    actionError = null;
    _notify();
    try {
      final Map<String, dynamic> body = {
        'kind': kind,
        'target': {'kind': w.kind, 'namespace': w.namespace, 'name': w.name},
        'params': {if (kind == 'scale') 'replicas': actionReplicas, if (kind == 'rollback') 'toRevision': actionRevision},
        'reason': actionReason.trim(),
        'ticket': ticket.trim().toUpperCase(),
      };
      pendingAsk = Ask.fromJson(await a.proposeAction(body));
    } catch (error) {
      actionError = errorWords(error);
    } finally {
      actionBusy = false;
      _notify();
    }
  }

  /// Confirm: `POST /ops/asks/{id}/approve`. The operator executes a restart and answers with a
  /// receipt; a scale or roll back opens a pull request (the tray opens on it).
  Future<void> approveAsk(String id) async {
    final OpsApi? a = api;
    if (a == null || actionBusy) return;
    actionBusy = true;
    actionError = null;
    askErrors.remove(id);
    _notify();
    try {
      final Ask ask = Ask.fromJson(await a.approveAsk(id));
      decidedAsks[id] = ask;
      decided[id] = true;
      if (pendingAsk?.id == id) _clearAction();
      if (ask.prOpened) {
        trayOpen = true;
        newMenuOpen = false;
      }
      if (ask.failed) {
        actionError = ask.error;
        askErrors[id] = ask.error ?? 'failed';
      }
      _toast(ask.decidedWords ?? 'Approved · ${ask.request}');
      unawaited(live?.poll());
      unawaited(_loadDetail(sel));
      unawaited(_loadAudit(sel));
    } catch (error) {
      actionError = errorWords(error);
      askErrors[id] = errorWords(error);
    } finally {
      actionBusy = false;
      _notify();
    }
  }

  /// `POST /ops/asks/{id}/reject` with a reason; quiet when cancelling a dry run of one's own.
  Future<void> rejectAsk(String id, String reason, {bool quiet = false}) async {
    final OpsApi? a = api;
    if (a == null) return;
    askErrors.remove(id);
    try {
      final Ask ask = Ask.fromJson(await a.rejectAsk(id, reason));
      decidedAsks[id] = ask;
      decided[id] = false;
      if (pendingAsk?.id == id) _clearAction();
      if (!quiet) _toast('Rejected · ${ask.request}');
      unawaited(live?.poll());
      unawaited(_loadAudit(sel));
    } catch (error) {
      askErrors[id] = errorWords(error);
      if (!quiet) _toast('Not rejected: ${errorWords(error)}');
    }
    _notify();
  }

  /// Open the deploy form, empty or prefilled (chat's draft), and read what it offers.
  void openDeployForm({DeployDraft? draft}) {
    deployDraft = draft ?? DeployDraft();
    deployPlan = null;
    deployError = null;
    deployFile = null;
    deployOpen = true;
    newMenuOpen = false;
    trayOpen = false;
    _notify();
    final OpsApi? a = api;
    if (a == null) return;
    unawaited(() async {
      try {
        deployOptions = DeployOptions.fromJson(await a.deployOptions());
      } catch (error) {
        deployError = errorWords(error);
      }
      _notify();
    }());
  }

  void closeDeployForm() => _set(() {
        deployOpen = false;
        deployPlan = null;
        deployFile = null;
      });

  /// A change to the draft: a preview no longer describes it, so it goes. The reason and the
  /// ticket are not in the blueprint, so writing them keeps the preview ([keepsPlan]).
  void editDeploy(void Function(DeployDraft draft) change, {bool keepsPlan = false}) => _set(() {
        change(deployDraft);
        if (!keepsPlan) {
          deployPlan = null;
          deployFile = null;
        }
        deployError = null;
      });

  void showDeployFile(String? path) => _set(() => deployFile = path);

  /// Preview: `POST /ops/deploy/preview`. The refusals in words, or every file of the PR. No ask.
  Future<void> previewDeploy() async {
    final OpsApi? a = api;
    final DeployDraft d = deployDraft;
    if (a == null || !d.previewable || deployBusy) return;
    deployBusy = true;
    deployError = null;
    _notify();
    try {
      final DeployPlan plan = DeployPlan.fromJson(await a.deployPreview(d.toBlueprint(),
          reason: d.reasonValid ? d.reason.trim() : 'preview', ticket: d.ticketValid ? d.ticket.trim().toUpperCase() : 'CHG-0'));
      deployPlan = plan;
      deployFile = plan.files.keys.firstOrNull;
    } catch (error) {
      deployError = errorWords(error);
    } finally {
      deployBusy = false;
      _notify();
    }
  }

  /// Open the pull request: the deploy is proposed as an ask and approved, and the ops service
  /// commits exactly the previewed files in one PR. The PR is followed from then on (awaiting the
  /// merge, Flux, the rollout).
  Future<void> openDeployPr() async {
    final OpsApi? a = api;
    final DeployDraft d = deployDraft;
    final DeployPlan? plan = deployPlan;
    if (a == null || writerEmail == null || !d.submittable || deployBusy || plan == null || plan.refused) return;
    deployBusy = true;
    deployError = null;
    _notify();
    try {
      final Ask proposed = Ask.fromJson(await a.proposeAction({
        'kind': 'deploy_service',
        'target': {'kind': 'service', 'namespace': d.namespace, 'name': d.name},
        'params': d.toBlueprint(),
        'reason': d.reason.trim(),
        'ticket': d.ticket.trim().toUpperCase(),
      }));
      final Ask ask = Ask.fromJson(await a.approveAsk(proposed.id));
      decidedAsks[ask.id] = ask;
      if (ask.failed) {
        deployError = ask.error ?? 'the pull request was not opened';
        return;
      }
      final AskPr? pr = ask.pr;
      if (pr != null) {
        final DeployWatch w = DeployWatch.forPr(repo: pr.repo, number: pr.number,
            target: DeployTarget(env: 'shared', namespace: d.namespace, workload: d.name, kustomization: d.name), seenAt: DateTime.now());
        deploys[w.run.key] = w;
      }
      deployOpen = false;
      deployPlan = null;
      trayOpen = true;
      _toast('PR #${pr?.number ?? '?'} opened · deploy ${d.name} into ${d.namespace} · merge it to deploy', action: ('View', () => _set(() => trayOpen = true)));
      unawaited(live?.poll());
    } catch (error) {
      deployError = errorWords(error);
    } finally {
      deployBusy = false;
      _notify();
    }
  }

  /// Chat drafts a deploy: the words go to the ops service, which fills the same blueprint the form
  /// fills and dry-runs it. Nothing is proposed; the card's "Open in form" takes it from there.
  ChatDeployDraft draftDeploy(String text) {
    final ChatDeployDraft d = ChatDeployDraft(text);
    chatDrafts.add(d);
    final OpsApi? a = api;
    if (a == null) {
      d.error = 'Not connected to the ops service';
      _notify();
      return d;
    }
    _notify();
    unawaited(() async {
      try {
        d.read(await a.draftDeploy(text));
      } catch (error) {
        d.error = errorWords(error);
      }
      _notify();
    }());
    return d;
  }

  /// The form, filled with chat's draft; the owner previews and opens the PR there.
  void openChatDraft(ChatDeployDraft d) {
    final Map<String, dynamic>? bp = d.blueprint;
    if (bp == null) return;
    composer = false;
    openDeployForm(draft: DeployDraft.fromBlueprint(bp));
  }

  /// A deploy PR in conflict with main (another merged first): re-rendered on main, same PR.
  Future<void> rerenderAsk(String id) async {
    final OpsApi? a = api;
    if (a == null || rerendering.contains(id)) return;
    rerendering.add(id);
    _notify();
    try {
      final Ask ask = Ask.fromJson(await a.rerenderAsk(id));
      decidedAsks[id] = ask;
      _toast('Re-rendered on main · PR #${ask.pr?.number ?? '?'}');
      unawaited(live?.poll());
    } catch (error) {
      _toast('Not re-rendered: ${errorWords(error)}');
    } finally {
      rerendering.remove(id);
      _notify();
    }
  }

  void _clearAction() {
    pendingAsk = null;
    pendingAction = null;
    ticket = '';
    actionReason = '';
    actionReplicas = null;
    actionRevision = null;
  }
  void confirmAction() {
    if (pendingAction == null || !ticketValid) return;
    _set(() {
      audit.insert(0, '$timeLabel ${pendingAction!.toUpperCase()} ${selected.name} · ${ticket.toUpperCase()} · queued, audit logged (simulated)');
      if (audit.length > 2) audit.removeRange(2, audit.length);
      pendingAction = null;
      ticket = '';
    });
  }

  /// Cancel: a dry run the service already holds is rejected (quietly), so nothing waits.
  void cancelAction() => _set(() {
        final Ask? ask = pendingAsk;
        if (ask != null && ask.pending && api != null) unawaited(rejectAsk(ask.id, 'cancelled from the console', quiet: true));
        _clearAction();
      });

  void acknowledge() => _set(() => acked.add(sel));

  /// Silence the selection's alerts for an hour.
  void silence() => _set(() {
        final String id = sel;
        silenced.add(id);
        _silenceTimers[id]?.cancel();
        _silenceTimers[id] = Timer(const Duration(hours: 1), () {
          silenced.remove(id);
          _silenceTimers.remove(id);
          notifyListeners();
        });
      });
  void assign() => _set(() => assigned.add(sel));
  void declareIncident() => _set(() => incident ??= 231);

  /// A toast stays 6 s (10 s with an action), or until its ✕.
  void showToast(String text) => _set(() => _toast(text));
  void dismissToast() => _set(() {
        toast = null;
        toastAction = null;
        _toastTimer?.cancel();
        _toastTimer = null;
      });

  void _toast(String text, {(String, VoidCallback)? action}) {
    toast = text;
    toastAction = action;
    _toastTimer?.cancel();
    _toastTimer = Timer(Duration(seconds: action == null ? 6 : 10), () {
      toast = null;
      toastAction = null;
      _toastTimer = null;
      notifyListeners();
    });
  }

  // ---- deploys ----

  /// The deploys still moving, newest first.
  List<DeployWatch> get activeDeploys => [for (final w in deploys.values) if (w.active) w]..sort((a, b) => b.seenAt.compareTo(a.seenAt));

  /// What the top bar shows: the newest live deploy, else one that ended in the last five minutes.
  DeployWatch? get leadDeploy {
    final List<DeployWatch> live = activeDeploys;
    if (live.isNotEmpty) return live.first;
    final DateTime now = DateTime.now();
    final List<DeployWatch> recent = [for (final w in deploys.values) if (w.endedAt != null && now.difference(w.endedAt!) < const Duration(minutes: 5)) w]..sort((a, b) => b.endedAt!.compareTo(a.endedAt!));
    return recent.firstOrNull;
  }

  /// Show a deploy on the Delivery page.
  void openDeploy(String runKey) {
    if (deploys[runKey]?.viaPr ?? false) {
      // a console deploy's story is its pull request and Flux: the tray
      trayOpen = true;
      toast = null;
      toastAction = null;
      notifyListeners();
      return;
    }
    view = ConsoleView.delivery;
    deliveryRun = runKey;
    logs = false;
    toast = null;
    toastAction = null;
    _syncFollow();
    notifyListeners();
  }

  /// Back to the live deploy (or the empty state).
  void clearDeliveryRun() => _set(() => deliveryRun = null);

  /// A new pipeline that ships something, seen in flight, is followed (and announced); each one
  /// followed advances with the read; the one that lands or fails is announced too.
  void _followDeploys(Estate estate) {
    final DateTime now = DateTime.now();
    for (final run in estate.ci) {
      final DeployTarget? target = DeployTarget.of(run);
      if (target == null || !run.inFlight || deploys.containsKey(run.key)) continue;
      final DeployWatch w = DeployWatch(run: run, target: target, seenAt: now, imageAtStart: target.service(estate)?.image);
      w.advance(estate, now);
      deploys[run.key] = w;
      _toast('Deploying ${w.title} · ${w.phase.label.toLowerCase()}', action: ('View', () => openDeploy(run.key)));
    }
    for (final w in deploys.values) {
      final DeployPhase before = w.phase;
      w.advance(estate, now);
      if (before == w.phase) continue;
      if (w.phase == DeployPhase.done) {
        _toast('Deployed ${w.title}${w.note == null ? '' : ' · ${w.note}'}', action: ('View', () => openDeploy(w.run.key)));
      } else if (w.phase == DeployPhase.failed) {
        _toast('Deploy failed · ${w.title} · ${w.note ?? 'CI failed'}', action: ('View', () => openDeploy(w.run.key)));
      }
    }
    deploys.removeWhere((_, w) => w.endedAt != null && now.difference(w.endedAt!) > const Duration(minutes: 10));
  }

  /// Read a run's jobs and steps (the Delivery page polls this while the run moves).
  Future<void> loadRunJobs(CiRun run) async {
    final OpsApi? a = api;
    final int? id = run.id;
    if (a == null || id == null) return;
    try {
      final Map<String, dynamic> out = await a.runJobs(run.repo, id);
      runJobs[run.key] = [for (final j in (out['jobs'] as List? ?? const [])) if (j is Map) RunJob.fromJson(j.cast<String, dynamic>())];
      notifyListeners();
    } catch (_) {
      // the next poll tries again; the page says what it has
    }
  }
  void openPostmortem() => _set(() {
        postmortem = true;
        composer = false;
      });
  void closePostmortem() => _set(() => postmortem = false);

  // ---- changes ----

  void openForm(QuickChange q) => _set(() {
        form = q;
        newMenuOpen = false;
      });
  void closeForm() => _set(() => form = null);
  void openComposer() => _set(() {
        composer = true;
        newMenuOpen = false;
        form = null;
      });
  void closeComposer() => _set(() => composer = false);
  void viewCode(Change? c) => _set(() {
        codeFor = c;
        if (c != null) codeForPr = null;
      });

  /// View code on a pull request: the real diff from GitHub, read once per PR.
  void viewPrCode(DeliveryPr? pr) {
    codeForPr = pr;
    prDiffError = null;
    if (pr != null) {
      // The card travels with the diff; the tray would cover the view's corner.
      codeFor = null;
      trayOpen = false;
    }
    notifyListeners();
    if (pr == null || prDiffs.containsKey(pr.id)) return;
    final OpsApi? a = api;
    if (a == null) return;
    unawaited(() async {
      try {
        final Map<String, dynamic> out = await a.prDiff(pr.repo, pr.number);
        prDiffs[pr.id] = out['diff']?.toString() ?? '';
      } catch (error) {
        prDiffError = errorWords(error);
      }
      _notify();
    }());
  }

  /// `POST /delivery/promote`: open `development → main` on the infra repo; the tray opens on it.
  Future<void> promote({String? repo, String? head, String? base}) async {
    final OpsApi? a = api;
    if (a == null || promoting) return;
    promoting = true;
    _notify();
    try {
      final Map<String, dynamic> out = await a.promote(repo: repo, head: head, base: base);
      trayOpen = true;
      newMenuOpen = false;
      _toast('PR #${out['number']} opened · promote ${head ?? 'development'} → ${base ?? 'main'}');
      unawaited(live?.poll());
    } catch (error) {
      _toast('Not promoted: ${errorWords(error)}');
    } finally {
      promoting = false;
      _notify();
    }
  }

  /// Every write path ends here: a pull request, the tray, a toast.
  void addChange(Change c) => _set(() {
        changes.insert(0, c);
        trayOpen = true;
        newMenuOpen = false;
        form = null;
        _toast('PR #${c.pr} opened · ${c.title}');
      });

  int get nextPr => changes.isEmpty ? 412 : changes.map((c) => c.pr).reduce((a, b) => a > b ? a : b) + 1;

  // ---- time ----

  void now() => _set(() {
        t = 92;
        whatIf = false;
        paused = false;
      });

  // ---- other views ----

  void selectAgent(String id) => _set(() => asel = id);
  void stopAgent(String id) => _set(() => stopped.contains(id) ? stopped.remove(id) : stopped.add(id));
  void selectModel(String id) => _set(() => msel = id);
  void selectPlatformService(String id) => _set(() {
        psel = id;
        pteam = null;
      });
  void selectTeam(String? name) => _set(() => pteam = name);

  /// Back to the platform as a whole: no team, no service.
  void clearPlatformSelection() => _set(() {
        pteam = null;
        psel = '';
      });
  void openPolicy(Policy? p) => _set(() => policy = p);

  /// A "Since you left" row: close the brief, apply the patch, maybe seek.
  void go(String? target) {
    briefing = false;
    logs = false;
    newMenuOpen = false;
    trayOpen = false;
    // "Got it" lets the waiting alerts open the analyst; a row that goes somewhere is the
    // reader's choice, so its alerts stay on the chip
    if (isLive && target == null) _openAnalystOnAlerts();
    if (target != null) _alertsSeen.addAll([for (final n in alertingNodes) n.id]);
    if (target == null) return _set(() {});
    final List<String> parts = target.split(':');
    switch (parts.first) {
      case 'tray':
        trayOpen = true;
      case 'schedules':
        view = ConsoleView.schedules;
        scheduleSel = parts.length > 1 ? parts.sublist(1).join(':') : scheduleSel;
        unawaited(loadSchedules());
      case 'work':
        // `work`, `work:portfolio`, `work:board:<project>[:<epic>]`, `work:issue:<id>`
        view = ConsoleView.work;
        workIssue = null;
        if (parts.length > 2 && parts[1] == 'issue' && work.issue(int.tryParse(parts[2]) ?? -1) != null) {
          workIssue = int.parse(parts[2]);
        } else if (parts.length > 2 && parts[1] == 'board' && work.project(parts[2]) != null) {
          workTab = WorkTab.board;
          workProject = parts[2];
          workEpic = parts.length > 3 && work.epic(parts[3]) != null ? parts[3] : 'all';
        } else if (parts.length > 1 && parts[1] == 'portfolio') {
          workTab = WorkTab.portfolio;
        }
      case 'agents':
        view = ConsoleView.agents;
        if (parts.length > 1 && EstateData.agents.any((a) => a.id == parts[1])) asel = parts[1];
      case 'platform':
        view = ConsoleView.platform;
        if (parts.length > 1 && parts[1] == 'team') {
          pteam = parts.length > 2 ? parts[2] : null;
        } else if (parts.length > 1 && EstateData.platformServices.any((s) => s.id == parts[1])) {
          psel = parts[1];
          pteam = null;
          if (parts.length > 2 && parts[2] == 'cost') plens = PlatformLens.cost;
        }
      case 'estate':
        view = ConsoleView.estate;
        // `estate:<id>[:<tab|step>]`. Ids may carry colons (`node:spark1`, `k8s:ml/dagster-daemon`),
        // so the id is the longest run of parts that names something on the map; what follows it is
        // the tab or the timeline step.
        final bool nodeRow = parts.length > 2 && parts[1] == 'node';
        String? id = nodeRow ? 'node:${parts[2]}' : parts.length > 1 ? parts[1] : null;
        int next = nodeRow ? 3 : 2;
        if (!nodeRow) {
          for (int k = parts.length; k > 2; k--) {
            final String candidate = parts.sublist(1, k).join(':');
            if (EstateData.has(candidate)) {
              id = candidate;
              next = k;
              break;
            }
          }
        }
        if (id != null && EstateData.has(id) && sel != id) {
          sel = id;
          if (isLive) _selectionChanged();
        }
        // a row that names a node opens it in the pane
        if (id != null && EstateData.has(id)) {
          nodePane = true;
          paneOpen = true;
        }
        etab = EstateTab.now;
        if (parts.length > next && !nodeRow) {
          switch (parts[next]) {
            case 'logs':
              logs = true;
            case 'slo':
              etab = EstateTab.slo;
            default:
              final int? step = int.tryParse(parts[next]);
              if (step != null) {
                t = step;
                paused = true;
              }
          }
        }
    }
    _syncFollow();
    if (logs && isLive) unawaited(loadLogs());
    notifyListeners();
  }

  void replayNight() => _set(() {
        briefing = false;
        t = 60;
        view = ConsoleView.estate;
        sel = 'api';
        paused = false;
        speed = 4;
        logs = false;
      });

  // ---- work ----

  /// The Work board: the canvas's sample until a service sends a board, so every change here is
  /// this tab's own and says so (the SAMPLE chip).
  WorkBoard work = WorkFixtures.board;
  WorkTab workTab = WorkTab.portfolio;

  /// The overview's team filter: a team key, or all.
  String workTeam = 'all';

  /// The Board view's project and epic (an epic key, or all).
  String workProject = 'QL';
  String workEpic = 'all';

  /// The portfolio's open epic rows.
  final Set<String> workExpanded = {'QL-E1', 'ES-E2'};

  /// The board's thread, oldest first; it outlives a trip to another tab.
  final List<BoardMessage> workThread = [WorkFixtures.greeting];

  void pickWorkTab(WorkTab t) => _set(() {
        workTab = t;
        workIssue = null;
      });
  void setWorkTeam(String key) => _set(() => workTeam = key);
  void setWorkEpic(String key) => _set(() => workEpic = key);
  void setWorkProject(String key) => _set(() {
        workProject = key;
        workEpic = 'all';
      });
  void toggleWorkEpic(String key) => _set(() => workExpanded.contains(key) ? workExpanded.remove(key) : workExpanded.add(key));

  /// A project (or one of its epics) as a board.
  void openWorkBoard(String project, {String epic = 'all'}) => _set(() {
        workIssue = null;
        workTab = WorkTab.board;
        workProject = project;
        workEpic = epic;
      });

  // ---- schedules ----

  /// Everything that runs on a clock: the service's answer, or the sample off the live service.
  ScheduleBoard? scheduleBoard;

  /// Why the service gave no schedules (an older service, a failed read), or null.
  String? schedulesError;

  /// The Schedules filter: all, kubernetes, dagster, soon (the next 24 h), suspended, failing.
  String schedulesFilter = 'all';

  /// The schedule open in the pane.
  String? scheduleSel;
  Timer? _schedulesTimer;

  ScheduleBoard get schedules => scheduleBoard ?? ScheduleBoard.sampleAt(DateTime.now().toUtc());

  void setSchedulesFilter(String f) => _set(() => schedulesFilter = f);
  void openSchedule(String? id) => _set(() {
        scheduleSel = id;
        if (id != null) paneOpen = true;
      });

  /// `GET /schedules`, now and every 30 s while the page is open.
  Future<void> loadSchedules() async {
    final OpsApi? a = api;
    if (a == null) return;
    try {
      final ScheduleBoard? b = ScheduleBoard.fromJson(await a.schedules());
      if (b == null) throw StateError('the answer is not a ${ScheduleBoard.contract}');
      scheduleBoard = b;
      schedulesError = null;
    } catch (error) {
      schedulesError = errorWords(error);
    }
    _notify();
    _schedulesTimer ??= Timer.periodic(const Duration(seconds: 30), (_) {
      if (view == ConsoleView.schedules && !_disposed) unawaited(loadSchedules());
    });
  }

  /// A CronJob's node on the map, when the estate draws one.
  String? scheduleNode(ScheduleRow r) => r.dagster
      ? null
      : EstateData.nodes.where((n) => n.workload != null && n.workload!.kind == 'cronjob' && n.workload!.namespace == r.namespace && n.workload!.name == r.name).firstOrNull?.id;

  /// The issue whose page is open (board 15), or null for the overview.
  int? workIssue;

  /// The board is the ops service's (`GET /work`): every change goes to it, and the board it
  /// stores comes back. False while the page shows the sample.
  bool workLive = false;

  /// Why a live console still shows the sample (the service has no work store yet), or null.
  String? workWhy;

  int _workInFlight = 0;
  WorkBoard? _workLatest;
  Timer? _workTimer;

  /// Open an issue's page; the pane beside it (as the reader left it) is the issue's thread.
  void openWorkIssue(int id) => _set(() {
        view = ConsoleView.work;
        workIssue = id;
      });

  void closeWorkIssue() => _set(() => workIssue = null);

  /// A thread's turn is yours: the sample signs it "you", the service with your email.
  bool workMine(String who) => who == 'you' || (writerEmail != null && who == writerEmail);

  /// Tell the board: your words and its reply land in the thread, and the page follows the reply.
  WorkOutcome tellBoard(String text) {
    final WorkBoard before = work;
    final WorkOutcome o = boardTurn(work, text, at: _now());
    _set(() => _takeWork(o, said: text));
    _sendIfLive(o, before);
    return o;
  }

  /// Answer an agent's question from its card: the thread reads it as "#49: Next kickoff".
  void answerWorkAsk(int id, int option) => workDo(AnswerAsk(id, option), thread: true);

  /// File an inbox arrival where triage suggests.
  void fileWorkIssue(int id) => workDo(FileIssue(id), thread: true);

  /// Comment on an issue from its thread.
  void commentWorkIssue(int id, String text) => workDo(CommentIssue(id, text), quiet: true);

  /// A change from a button, a menu or a form: applied at once, its reply a toast (with [thread],
  /// a turn in the board's thread instead); on the service's board, sent to the service too.
  WorkOutcome workDo(WorkIntent intent, {bool thread = false, bool quiet = false}) {
    final WorkBoard before = work;
    final WorkOutcome o = work.apply(intent, at: _now());
    _set(() {
      _takeWork(o, toThread: thread);
      // a change that could not apply says why even when it would be quiet
      final int? made = o.intent is AddIssue && !identical(o.board, before) ? o.issue : null;
      if (!thread && (!quiet || identical(o.board, before))) _toast(o.reply, action: made == null ? null : ('Open', () => openWorkIssue(made)));
    });
    _sendIfLive(o, before);
    return o;
  }

  static String _now() => DateTime.now().toUtc().toIso8601String();

  void _takeWork(WorkOutcome o, {String? said, bool toThread = true}) {
    work = o.board;
    if (toThread) {
      final String? you = o.echo ?? said;
      if (you != null) workThread.add(BoardMessage('you', you));
      workThread.add(BoardMessage('board', o.reply, card: o.card));
    }
    if (o.expand != null) workExpanded.add(o.expand!);
    if (o.team != null) workTeam = o.team!;
    if (o.openProject != null) {
      workProject = o.openProject!;
      workEpic = o.openEpic ?? 'all';
    }
    if (o.showBoard) {
      workTab = WorkTab.board;
      workIssue = null;
    }
    if (o.portfolio) {
      workTab = WorkTab.portfolio;
      workIssue = null;
    }
    if (o.openIssue && o.issue != null) workIssue = o.issue;
  }

  void _sendIfLive(WorkOutcome o, WorkBoard before) {
    final WorkIntent? intent = o.intent;
    if (workLive && intent != null && !identical(o.board, before)) unawaited(_sendWork(intent));
  }

  /// `POST /work/intents`: the service applies the same change to the stored board and answers
  /// with it; the last answer, once nothing else is in flight, replaces the board. A refusal is
  /// said, and the stored board is read again so the page shows what was kept.
  Future<void> _sendWork(WorkIntent intent) async {
    final OpsApi? a = api;
    if (a == null) return;
    _workInFlight++;
    bool failed = false;
    try {
      final WorkBoard? b = WorkBoard.fromJson((await a.workIntent(intent.toJson()))['board']);
      if (b != null) _workLatest = b;
    } catch (error) {
      failed = true;
      if (!_disposed) showToast('Not saved · ${errorWords(error)}');
    } finally {
      _workInFlight--;
    }
    if (_disposed || _workInFlight > 0) return;
    final WorkBoard? latest = _workLatest;
    _workLatest = null;
    if (failed) return loadWork();
    if (latest != null) _set(() => _takeServiceBoard(latest));
  }

  /// `GET /work`: the stored board replaces the sample (or the last read), keeping what the page
  /// shows valid. A service with no work store keeps the sample, and [workWhy] says why.
  Future<void> loadWork() async {
    final OpsApi? a = api;
    if (a == null || _workInFlight > 0) return;
    try {
      final WorkBoard? b = WorkBoard.fromJson(await a.work());
      if (b == null) throw StateError('the answer is not a ${WorkBoard.contract} board');
      if (_disposed || _workInFlight > 0) return;
      _set(() => _takeServiceBoard(b));
    } catch (error) {
      if (_disposed || workLive) return;
      workWhy = errorWords(error);
      _notify();
    }
  }

  void _takeServiceBoard(WorkBoard b) {
    final bool first = !workLive;
    work = b;
    workLive = true;
    workWhy = null;
    if (first) {
      // the sample's thread and open rows were the sample's
      final int open = b.issues.where((i) => i.status != WorkStatus.done).length;
      workThread
        ..clear()
        ..add(BoardMessage('board', 'This is the stored board: ${b.projects.length} project${b.projects.length == 1 ? '' : 's'}, ${b.epics.length} epic${b.epics.length == 1 ? '' : 's'}, $open open issue${open == 1 ? '' : 's'}. What you add here is kept.'));
      workExpanded.clear();
    }
    if (b.project(workProject) == null) workProject = b.projects.firstOrNull?.key ?? '';
    if (workEpic != 'all' && b.epic(workEpic) == null) workEpic = 'all';
    if (workIssue != null && b.issue(workIssue!) == null) workIssue = null;
  }

  // ---- the visitor view ----

  /// The page is the visitor view (`/visit/`, the live résumé's embed): the estate only, read-only,
  /// every read with the visitor's token; the ops service reads it as estate-visitor.
  bool visitor = false;

  /// No console chrome (`embed=1`): the résumé's stage. No tour either.
  bool embed = false;

  /// The visit's token ran out or was refused: the résumé mints a fresh one with its next page.
  bool visitEnded = false;

  String? _visitToken;
  String? _visitSel;

  /// The guided tour's entry (`demo=tour&from=resume&return=…`), and the step it stands on (null:
  /// not running).
  TourEntry? tourEntry;
  int? tourStep;

  /// The deploy the tour replays on the map (its phases are the tour's, never the estate's).
  DeployWatch? replay;
  Timer? _replayTimer;

  /// Read the estate as a visitor: [baseUrl] is the visitor API (`/visit/api`), every read carries
  /// the token the address gave. The reads begin with the token ([applyVisit]), or with none at all
  /// ([startVisitReads]: the owner's preview behind Access, where the sign-in stands in for it).
  void connectVisitor(String baseUrl, {http.Client? client}) {
    visitor = true;
    briefing = false;
    api = OpsApi(baseUrl, client: client, headers: _visitHeaders);
    live = LiveEstate(baseUrl, client: client, headers: _visitHeaders, onEstate: applyLive, onError: _visitFailed);
  }

  /// Begin the visitor's reads if no token began them.
  void startVisitReads() => live?.start();

  Map<String, String> _visitHeaders() => _visitToken == null ? const {} : {'Authorization': 'Bearer $_visitToken'};

  void _visitFailed(String error) {
    if (error.contains('VISITOR_TOKEN') || error.startsWith('HTTP 401')) visitEnded = true;
    _liveFailed(error);
  }

  /// What the address says (on arrival, and every time the résumé moves the fragment): a fresh
  /// token, chrome or none, the tour's entry, and the route — the map, a service's sheet, or the
  /// briefing.
  void applyVisit(VisitLink link) => _set(() {
        if (link.token != null && link.token != _visitToken) {
          _visitToken = link.token;
          visitEnded = false;
          final LiveEstate? l = live;
          if (l != null && !l.started) {
            l.start();
          } else {
            unawaited(l?.poll());
          }
        }
        embed = link.embed;
        if (link.tour != null && tourEntry == null) {
          tourEntry = link.tour;
          final int at = tourSteps.indexWhere((t) => t.id == link.tour!.step);
          if (link.tour!.step != null && !embed) _enterStep(at < 0 ? 0 : at);
        }
        view = ConsoleView.estate;
        switch (link.route) {
          case VisitRoute.since:
            briefing = true;
          case VisitRoute.estate:
            briefing = false;
            _visitSel = link.sel;
            if (link.sel == null) nodePane = false;
            _selectVisit();
          case null:
            if (link.sel != null) {
              _visitSel = link.sel;
              _selectVisit();
            }
        }
      });

  /// The node `sel` names (by id or name), once the estate has it.
  void _selectVisit() {
    final String? want = _visitSel;
    if (want == null) return;
    final String? id = EstateData.nodeOrNull(want)?.id ?? EstateData.nodes.where((n) => n.name == want).firstOrNull?.id;
    if (id == null) return;
    _visitSel = null;
    sel = id;
    nodePane = true;
    // the stage asked for this service's sheet: show it
    paneOpen = true;
    if (isLive) _selectionChanged();
  }

  // ---- the tour ----

  void startTour([int at = 0]) => _set(() => _enterStep(at));
  void tourNext() => _set(() => _enterStep((tourStep ?? -1) + 1));
  void tourBack() => _set(() => _enterStep(((tourStep ?? 1) - 1).clamp(0, tourSteps.length - 1)));
  void endTour() => _set(() {
        tourStep = null;
        _stopReplay();
      });

  void _enterStep(int i) {
    if (i < 0 || i >= tourSteps.length) {
      tourStep = null;
      _stopReplay();
      return;
    }
    tourStep = i;
    final TourStep step = tourSteps[i];
    if (step.id != 'deploy') _stopReplay();
    step.enter(this);
  }

  /// A service to open on the tour: a healthy managed workload, the product's first.
  String? get tourService {
    const List<String> first = ['quantlay', 'axis-learning', 'llm', 'quantlay-lab', 'axis-learning-lab'];
    final List<ServiceNode> ok = [for (final n in EstateData.nodes) if (n.workload != null && n.status.toUpperCase() == 'OK') n];
    for (final ns in first) {
      final ServiceNode? n = ok.where((x) => x.workload!.namespace == ns).firstOrNull;
      if (n != null) return n.id;
    }
    return ok.firstOrNull?.id;
  }

  /// Open a node's sheet from the tour (the pane opens with it).
  void tourSelect(String? id) {
    if (id == null) return;
    sel = id;
    nodePane = true;
    paneOpen = true;
    briefing = false;
    if (isLive) _selectionChanged();
  }

  /// Replay a deploy on the map: a real workload wears the halo, phase by phase, the way the
  /// console follows every deploy (CI on the cluster's runners, the digest pinned in
  /// quantlay-infra, Flux, the rollout). Nothing is deployed.
  void startReplay() {
    _stopReplay();
    const List<String> prefer = ['axis-learning-lab', 'quantlay-lab', 'axis-learning', 'quantlay'];
    final List<ServiceNode> candidates = [for (final n in EstateData.nodes) if (n.workload != null && n.workload!.kind == 'deployment') n];
    ServiceNode? node;
    for (final ns in prefer) {
      node ??= candidates.where((n) => n.workload!.namespace == ns).firstOrNull;
    }
    node ??= candidates.firstOrNull;
    if (node == null) return;
    final Workload w = node.workload!;
    final DeployWatch watch = DeployWatch(
      run: CiRun(repo: 'replay', name: w.name, title: 'Replay · ${w.name}', branch: 'main', event: 'push', status: 'queued'),
      target: DeployTarget(env: w.namespace.endsWith('-lab') ? 'lab' : 'prod', namespace: w.namespace, workload: w.name, kustomization: w.name),
      seenAt: DateTime.now(),
      replay: true,
    );
    replay = watch;
    deploys['replay'] = watch;
    const List<DeployPhase> phases = [DeployPhase.queued, DeployPhase.building, DeployPhase.promoting, DeployPhase.reconciling, DeployPhase.rolling, DeployPhase.done];
    int at = 0;
    _replayTimer = Timer.periodic(const Duration(milliseconds: 2600), (t) {
      at += 1;
      if (at >= phases.length) {
        t.cancel();
        return;
      }
      _set(() {
        watch.phase = phases[at];
        if (watch.phase == DeployPhase.done) {
          watch.endedAt = DateTime.now();
          watch.note = 'Ready';
        }
      });
    });
  }

  void _stopReplay() {
    _replayTimer?.cancel();
    _replayTimer = null;
    deploys.remove('replay');
    replay = null;
  }

  void _set(void Function() change) {
    change();
    _syncFollow();
    notifyListeners();
  }
}

/// The alert the summary and the chip lead with: what to select, its name, the sentence.
typedef AlertLead = ({String id, String name, String sentence});

/// Inherited access to the state.
class ConsoleScope2 extends InheritedNotifier<ConsoleState> {
  const ConsoleScope2({super.key, required ConsoleState state, required super.child}) : super(notifier: state);

  static ConsoleState of(BuildContext context) {
    final ConsoleScope2? scope = context.dependOnInheritedWidgetOfExactType<ConsoleScope2>();
    assert(scope != null, 'No ConsoleScope2 above this widget');
    return scope!.notifier!;
  }
}

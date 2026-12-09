/// Deploying a service from the console: the form's draft (one typed blueprint, the same the ops
/// service checks), what the form offers (namespaces, nodes and their architecture, services to
/// talk to, host ports in use), and the dry run (refusals in words, or the exact files of the PR).
library;

/// One port: its name, the container port, and (LAN reach) the port on the node's LAN address.
class DraftPort {
  DraftPort({this.name = 'http', this.port = 8080, this.protocol = 'TCP', this.hostPort});
  String name;
  int port;
  String protocol;
  int? hostPort;

  Map<String, dynamic> toJson() => {'name': name, 'port': port, 'protocol': protocol, if (hostPort != null) 'host_port': hostPort};
}

class DraftVolume {
  DraftVolume({this.name = 'data', this.mountPath = '/data', this.sizeGi = 1});
  String name;
  String mountPath;
  int sizeGi;

  Map<String, dynamic> toJson() => {'name': name, 'mount_path': mountPath, 'size_gi': sizeGi};
}

class DraftTalk {
  DraftTalk({required this.namespace, required this.service, required this.port});
  final String namespace;
  final String service;
  final int port;

  Map<String, dynamic> toJson() => {'namespace': namespace, 'service': service, 'port': port};
}

/// The deploy form's state: everything the blueprint holds, plus the reason and change ticket.
class DeployDraft {
  bool newNamespace = true;
  String namespace = '';
  String name = '';
  String image = '';
  final List<DraftPort> ports = [DraftPort()];
  final Map<String, String> env = {};
  final List<String> secrets = [];
  final List<DraftVolume> volumes = [];
  String size = 'S';
  int replicas = 1;
  String? node;
  String health = '';
  int runAs = 1000;

  /// The node's network (Roon's discovery needs it): no NetworkPolicy can isolate it, so the
  /// service refuses it; the form can still say it, so the refusal is in words.
  bool hostNetwork = false;
  String tier = 'app';
  bool lan = false;
  bool internet = false;
  final List<DraftTalk> talksTo = [];
  String reason = '';
  String ticket = '';

  static final RegExp dns1123 = RegExp(r'^[a-z0-9]([-a-z0-9]*[a-z0-9])?$');
  static final RegExp ticketRule = RegExp(r'^CHG-\d+$');

  bool get namespaceValid => namespace.isNotEmpty && namespace.length <= 40 && dns1123.hasMatch(namespace);
  bool get nameValid => name.isNotEmpty && name.length <= 40 && dns1123.hasMatch(name);
  bool get imageValid => image.trim().length >= 3 && !image.trim().contains(' ');
  bool get ticketValid => ticketRule.hasMatch(ticket.trim().toUpperCase());
  bool get reasonValid => reason.trim().length >= 3;

  /// Enough to ask the service for a preview (the service checks everything again).
  bool get previewable => namespaceValid && nameValid && imageValid && (!lan || ports.isNotEmpty);

  /// Enough to open the pull request.
  bool get submittable => previewable && ticketValid && reasonValid;

  /// The `ServiceBlueprint` the ops service validates and renders.
  Map<String, dynamic> toBlueprint() => {
        'namespace': {'name': namespace, 'create': newNamespace, 'tier': tier},
        'service': {
          'name': name,
          'image': image.trim(),
          'ports': [for (final p in ports) p.toJson()],
          'env': env,
          'secrets': secrets,
          'volumes': [for (final v in volumes) v.toJson()],
          'size': size,
          'replicas': replicas,
          if (node != null) 'node': node,
          if (health.trim().isNotEmpty) 'health': health.trim(),
          'run_as': runAs,
          'host_network': hostNetwork,
        },
        'reach': {'kind': lan ? 'lan' : 'cluster'},
        'isolation': {'internet': internet, 'talks_to': [for (final t in talksTo) t.toJson()]},
      };

  /// A draft from a blueprint (chat's draft, or an ask's params), for "Open in form".
  static DeployDraft fromBlueprint(Map<String, dynamic> bp) {
    final DeployDraft d = DeployDraft();
    final Map<String, dynamic> ns = (bp['namespace'] as Map?)?.cast<String, dynamic>() ?? const {};
    final Map<String, dynamic> s = (bp['service'] as Map?)?.cast<String, dynamic>() ?? const {};
    final Map<String, dynamic> reach = (bp['reach'] as Map?)?.cast<String, dynamic>() ?? const {};
    final Map<String, dynamic> iso = (bp['isolation'] as Map?)?.cast<String, dynamic>() ?? const {};
    d.newNamespace = ns['create'] == true;
    d.tier = ns['tier']?.toString() ?? 'app';
    d.namespace = ns['name']?.toString() ?? '';
    d.name = s['name']?.toString() ?? '';
    d.image = s['image']?.toString() ?? '';
    d.ports
      ..clear()
      ..addAll([
        for (final p in (s['ports'] as List? ?? const []))
          if (p is Map) DraftPort(name: p['name']?.toString() ?? 'http', port: (p['port'] as num?)?.toInt() ?? 8080, protocol: p['protocol']?.toString() ?? 'TCP', hostPort: (p['host_port'] as num?)?.toInt()),
      ]);
    d.env.addAll({for (final e in ((s['env'] as Map?) ?? const {}).entries) e.key.toString(): e.value.toString()});
    d.secrets.addAll([for (final k in (s['secrets'] as List? ?? const [])) k.toString()]);
    d.volumes.addAll([
      for (final v in (s['volumes'] as List? ?? const []))
        if (v is Map) DraftVolume(name: v['name']?.toString() ?? 'data', mountPath: v['mount_path']?.toString() ?? '/data', sizeGi: (v['size_gi'] as num?)?.toInt() ?? 1),
    ]);
    d.size = s['size']?.toString() ?? 'S';
    d.replicas = (s['replicas'] as num?)?.toInt() ?? 1;
    d.node = s['node']?.toString();
    d.health = s['health']?.toString() ?? '';
    d.runAs = (s['run_as'] as num?)?.toInt() ?? 1000;
    d.hostNetwork = s['host_network'] == true;
    d.lan = reach['kind'] == 'lan';
    d.internet = iso['internet'] == true;
    d.talksTo.addAll([
      for (final t in (iso['talks_to'] as List? ?? const []))
        if (t is Map) DraftTalk(namespace: t['namespace']?.toString() ?? '', service: t['service']?.toString() ?? '', port: (t['port'] as num?)?.toInt() ?? 80),
    ]);
    return d;
  }
}

class DeployNode {
  const DeployNode({required this.name, this.arch, this.schedulable = false, this.lanIp});
  final String name;
  final String? arch;
  final bool schedulable;
  final String? lanIp;

  factory DeployNode.fromJson(Map<String, dynamic> j) =>
      DeployNode(name: j['name']?.toString() ?? '', arch: j['arch']?.toString(), schedulable: j['schedulable'] == true, lanIp: j['lanIp']?.toString());
}

/// `GET /ops/deploy/options`.
class DeployOptions {
  const DeployOptions({this.namespaces = const [], this.nodes = const [], this.services = const [], this.hostPorts = const [], this.lanCidr = ''});
  final List<String> namespaces;
  final List<DeployNode> nodes;

  /// `namespace/service` the new one may talk to.
  final List<String> services;
  final List<String> hostPorts;
  final String lanCidr;

  factory DeployOptions.fromJson(Map<String, dynamic> j) => DeployOptions(
        namespaces: [for (final n in (j['namespaces'] as List? ?? const [])) n.toString()],
        nodes: [for (final n in (j['nodes'] as List? ?? const [])) if (n is Map) DeployNode.fromJson(n.cast<String, dynamic>())],
        services: [for (final s in (j['services'] as List? ?? const [])) s.toString()],
        hostPorts: [for (final h in (j['hostPorts'] as List? ?? const [])) h.toString()],
        lanCidr: j['lanCidr']?.toString() ?? '',
      );
}

class DeployRefusal {
  const DeployRefusal(this.code, this.detail);
  final String code;
  final String detail;
}

/// A deploy's dry run (`POST /ops/deploy/preview`, or an ask's stored dryRun).
class DeployPlan {
  const DeployPlan({required this.summary, this.risk = 'low', this.refusals = const [], this.warnings = const [], this.lines = const [], this.files = const {}, this.edited = const {}, this.deletes = const [], this.node, this.lanIp, this.image, this.platform, this.flux});
  final String summary;
  final String risk;
  final List<DeployRefusal> refusals;
  final List<String> warnings;
  final List<String> lines;

  /// Every file the PR writes, as it will be committed.
  final Map<String, String> files;

  /// The files that exist on main and are edited (the rest are new).
  final Set<String> edited;
  final List<String> deletes;
  final String? node;
  final String? lanIp;
  final String? image;
  final String? platform;
  final String? flux;

  bool get refused => refusals.isNotEmpty;

  factory DeployPlan.fromJson(Map<String, dynamic> j) {
    final Map<String, dynamic> base = (j['base'] as Map?)?.cast<String, dynamic>() ?? const {};
    final Map<String, dynamic> image = (j['image'] as Map?)?.cast<String, dynamic>() ?? const {};
    return DeployPlan(
      summary: j['summary']?.toString() ?? '',
      risk: j['risk']?.toString() ?? 'low',
      refusals: [for (final r in (j['refusals'] as List? ?? const [])) if (r is Map) DeployRefusal(r['code']?.toString() ?? '', r['detail']?.toString() ?? '')],
      warnings: [for (final w in (j['warnings'] as List? ?? const [])) w.toString()],
      lines: [for (final l in (j['lines'] as List? ?? const [])) l.toString()],
      files: {for (final e in ((j['files'] as Map?) ?? const {}).entries) e.key.toString(): e.value.toString()},
      edited: {for (final e in base.entries) if (e.value != null) e.key},
      deletes: [for (final d in (j['deletes'] as List? ?? const [])) d.toString()],
      node: j['node']?.toString(),
      lanIp: j['lanIp']?.toString(),
      image: image['name'] == null ? null : '${image['name']}@${image['digest']}',
      platform: image['platform']?.toString(),
      flux: j['flux']?.toString(),
    );
  }
}

/// One deploy chat drafted (`POST /ops/drafts/deploy`): the words, then the blueprint, what the
/// model assumed, and the dry run; or why there is none. No ask is made: "Open in form" fills the
/// form with it, and the owner previews and opens the pull request there.
class ChatDeployDraft {
  ChatDeployDraft(this.text);
  final String text;
  Map<String, dynamic>? blueprint;
  List<String> assumptions = const [];
  List<String> notes = const [];
  DeployPlan? plan;
  String? error;

  bool get pending => blueprint == null && error == null;

  /// `sandbox/whoami`.
  String get ref {
    final Map? ns = blueprint?['namespace'] as Map?, s = blueprint?['service'] as Map?;
    return '${ns?['name'] ?? '?'}/${s?['name'] ?? '?'}';
  }

  void read(Map<String, dynamic> j) {
    blueprint = (j['blueprint'] as Map?)?.cast<String, dynamic>();
    assumptions = [for (final a in (j['assumptions'] as List? ?? const [])) a.toString()];
    notes = [for (final n in (j['notes'] as List? ?? const [])) n.toString()];
    plan = j['dryRun'] is Map ? DeployPlan.fromJson((j['dryRun'] as Map).cast<String, dynamic>()) : null;
    if (blueprint == null) error = 'the service sent no blueprint';
  }
}

import 'estate_data.dart';

/// Where a pipeline lands, by repository and workflow (the ones that ship; a pull-request run, or a
/// workflow that ships nothing, is a pipeline but not a deploy):
///
/// * quantlay `web` / `data`: `development` to lab, `main` to prod; `sources`, the lake's pollers,
///   from `main` only;
/// * axis-study `axis`, Axis Learning's web app: `development` to axis-learning-lab, `main` to
///   axis-learning (Flux axis-web-lab / axis-web-prod);
/// * estate-dashboard `console` (from `main`) and quantlay-agent `ops` (from `development`): the
///   console and the ops service, one instance in quantlay-ops, applied by Flux's `platform`.
class DeployTarget {
  const DeployTarget({required this.env, required this.namespace, required this.workload, required this.kustomization, this.kind = 'deployment'});

  /// `lab`, `prod`, or `shared` (one instance for both).
  final String env;
  final String namespace;
  final String workload;
  final String kustomization;
  final String kind;

  static DeployTarget? of(CiRun run) {
    if (run.event != 'push' && run.event != 'workflow_dispatch') return null;
    final bool prod = run.branch == 'main', lab = run.branch == 'development';
    if (!prod && !lab) return null;
    switch ((run.repo.split('/').last, run.name)) {
      case ('quantlay', 'web' || 'data'):
        final String workload = run.name == 'web' ? 'quantlay-web' : 'quantlay-data';
        return prod
            ? DeployTarget(env: 'prod', namespace: 'quantlay', workload: workload, kustomization: 'quantlay-prod')
            : DeployTarget(env: 'lab', namespace: 'quantlay-lab', workload: workload, kustomization: 'quantlay-lab');
      case ('quantlay', 'sources'):
        return prod ? const DeployTarget(env: 'shared', namespace: 'datalake', workload: 'odds-poller', kustomization: 'sources', kind: 'cronjob') : null;
      case ('axis-study', 'axis'):
        return prod
            ? const DeployTarget(env: 'prod', namespace: 'axis-learning', workload: 'axis-web', kustomization: 'axis-web-prod')
            : const DeployTarget(env: 'lab', namespace: 'axis-learning-lab', workload: 'axis-web', kustomization: 'axis-web-lab');
      case ('estate-dashboard', 'console'):
        return prod ? const DeployTarget(env: 'shared', namespace: 'quantlay-ops', workload: 'estate-console', kustomization: 'platform') : null;
      case ('quantlay-agent', 'ops'):
        return lab ? const DeployTarget(env: 'shared', namespace: 'quantlay-ops', workload: 'quantlay-ops', kustomization: 'platform') : null;
    }
    return null;
  }

  /// `prod`, `lab`, or the namespace for a shared one.
  String get where => env == 'shared' ? namespace : env;

  /// The map's node for the workload, when it is on the map.
  ServiceNode? node(Estate estate) =>
      estate.nodes.where((n) => n.workload?.namespace == namespace && n.workload?.name == workload).firstOrNull ??
      estate.nodes.where((n) => n.namespace == namespace && n.name == workload).firstOrNull;

  PlatformService? service(Estate estate) => estate.platformServices.where((s) => s.id == '$namespace/$workload').firstOrNull;
  Kustomization? flux(Estate estate) => estate.kustomizations.where((k) => k.name == kustomization).firstOrNull;
}

/// Where a deploy stands.
enum DeployPhase {
  queued('Queued'),
  merging('Awaiting merge'),
  building('Building'),
  promoting('Promoting'),
  reconciling('Reconciling'),
  rolling('Rolling out'),
  done('Deployed'),
  failed('Failed');

  const DeployPhase(this.label);
  final String label;
}

/// One deploy the console is following, from the moment its pipeline was seen in flight until
/// its rollout settles (or it fails).
class DeployWatch {
  DeployWatch({required this.run, required this.target, required this.seenAt, this.imageAtStart, this.phase = DeployPhase.queued, this.pr, this.replay = false});

  /// A service deployed from the console: its pull request to quantlay-infra is followed (awaiting
  /// the owner's merge, then Flux, then the rollout) instead of a CI run.
  DeployWatch.forPr({required String repo, required int number, required this.target, required this.seenAt})
      : run = CiRun(repo: repo, id: number, name: target.workload, title: 'Deploy ${target.workload}', branch: 'console', event: 'console', status: 'completed', conclusion: 'success'),
        imageAtStart = null,
        phase = DeployPhase.merging,
        pr = number,
        replay = false;

  /// The visitor tour's replay of a deploy: its phase is the tour's to move, never the estate's.
  final bool replay;

  /// The pull request number when this follows a console deploy.
  final int? pr;
  bool get viaPr => pr != null;

  CiRun run;
  final DeployTarget target;
  final DateTime seenAt;

  /// The workload's image when the deploy began: a different one, Ready, is the deploy landed.
  final String? imageAtStart;
  DeployPhase phase;
  DateTime? ciDoneAt;
  DateTime? endedAt;
  String? note;

  bool get active => phase != DeployPhase.done && phase != DeployPhase.failed;

  /// How long CI may sit finished with no new image rolled before the deploy counts as done
  /// (the tree did not change, so the digest did not either).
  static const Duration settle = Duration(minutes: 10);

  /// `web 61b51c1 → prod`.
  String get title => viaPr ? '${target.workload} → ${target.where}' : '${run.name} ${run.sha7} → ${target.where}';

  /// Advance with the newest estate: the run first, then Flux and the rollout.
  void advance(Estate estate, DateTime now) {
    if (replay) return;
    if (viaPr) {
      if (!active) return;
      // its Flux Kustomization appears once the PR is merged; then it reconciles, then the pods roll
      final Kustomization? k = target.flux(estate);
      final ServiceNode? n = target.node(estate);
      if (k == null) {
        phase = DeployPhase.merging;
      } else if (k.deploying || !k.ready) {
        phase = DeployPhase.reconciling;
      } else if (n == null || n.status.toUpperCase() != 'OK') {
        phase = DeployPhase.rolling;
      } else {
        phase = DeployPhase.done;
        endedAt = now;
        note = 'Ready';
      }
      return;
    }
    final CiRun? fresh = estate.ci.where((r) => r.key == run.key).firstOrNull;
    if (fresh != null) run = fresh;
    if (!active) return;
    if (run.inFlight) {
      phase = run.status == 'in_progress' ? DeployPhase.building : DeployPhase.queued;
      return;
    }
    if (run.bad) {
      phase = DeployPhase.failed;
      endedAt = now;
      note = run.conclusion;
      return;
    }
    ciDoneAt ??= now;
    final Kustomization? k = target.flux(estate);
    final PlatformService? s = target.service(estate);
    final bool rolling = s != null && s.ready != null && s.wanted != null && s.ready! < s.wanted!;
    final String? image = s?.image;
    if (k != null && k.deploying) {
      phase = DeployPhase.reconciling;
    } else if (rolling) {
      phase = DeployPhase.rolling;
    } else if (image != null && imageAtStart != null && image != imageAtStart) {
      phase = DeployPhase.done;
      endedAt = now;
      note = s?.revisions == null ? 'new image Ready' : 'rev ${s!.revisions} Ready';
    } else if (s == null && now.difference(ciDoneAt!) > const Duration(minutes: 2)) {
      // nothing on the map to watch roll (a CronJob): Flux applied it, the next run uses it
      phase = DeployPhase.done;
      endedAt = now;
      note = 'applied; the next run uses it';
    } else if (now.difference(ciDoneAt!) > settle) {
      phase = DeployPhase.done;
      endedAt = now;
      note = 'CI passed; no new image rolled out';
    } else {
      phase = DeployPhase.promoting;
    }
  }
}

/// A step of a CI job, as GitHub reports it.
class RunStep {
  const RunStep({required this.number, required this.name, this.status, this.conclusion, this.startedAt, this.completedAt});
  final int number;
  final String name;
  final String? status;
  final String? conclusion;
  final DateTime? startedAt;
  final DateTime? completedAt;

  factory RunStep.fromJson(Map<String, dynamic> j) => RunStep(
        number: (j['number'] as num?)?.toInt() ?? 0,
        name: j['name']?.toString() ?? '',
        status: j['status']?.toString(),
        conclusion: j['conclusion']?.toString(),
        startedAt: DateTime.tryParse(j['startedAt']?.toString() ?? ''),
        completedAt: DateTime.tryParse(j['completedAt']?.toString() ?? ''),
      );

  bool get running => status == 'in_progress';
  bool get done => status == 'completed';
  bool get bad => conclusion == 'failure' || conclusion == 'cancelled' || conclusion == 'timed_out';
  bool get skipped => conclusion == 'skipped';

  /// The Delivery stage this step belongs to.
  DeployStage get stage => DeployStage.ofStep(name);
}

/// A job of a CI run, with its steps.
class RunJob {
  const RunJob({required this.id, required this.name, this.status, this.conclusion, this.startedAt, this.completedAt, this.runner, this.url, this.steps = const []});
  final int id;
  final String name;
  final String? status;
  final String? conclusion;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final String? runner;
  final String? url;
  final List<RunStep> steps;

  factory RunJob.fromJson(Map<String, dynamic> j) => RunJob(
        id: (j['id'] as num?)?.toInt() ?? 0,
        name: j['name']?.toString() ?? '',
        status: j['status']?.toString(),
        conclusion: j['conclusion']?.toString(),
        startedAt: DateTime.tryParse(j['startedAt']?.toString() ?? ''),
        completedAt: DateTime.tryParse(j['completedAt']?.toString() ?? ''),
        runner: j['runner']?.toString(),
        url: j['url']?.toString(),
        steps: [for (final s in (j['steps'] as List? ?? const [])) if (s is Map) RunStep.fromJson(s.cast<String, dynamic>())],
      );

  bool get done => status == 'completed';
  bool get skipped => conclusion == 'skipped';
}

/// The stages a deploy passes, left to right on the Delivery page.
enum DeployStage {
  merge('Merge'),
  runner('Runner'),
  build('Build'),
  registry('Registry'),
  promote('Promote'),
  reconcile('Reconcile'),
  rollout('Rollout');

  const DeployStage(this.label);
  final String label;

  /// A CI step's stage, by its name: checks and tests belong to the merge, the runner's setup
  /// to the runner, the site and image builds to the build, the digest commits to the promote.
  static DeployStage ofStep(String name) {
    final String n = name.toLowerCase();
    if (n.contains('promote') || n.contains('take the digest')) return DeployStage.promote;
    if (n.contains('image') || n.startsWith('build')) return DeployStage.build;
    if (n.contains('set up job') || n.contains('checkout') || n.contains('complete job') || n.startsWith('post ')) return DeployStage.runner;
    return DeployStage.merge;
  }

  /// Read from GitHub (the CI's steps) or from the cluster (registry, Flux, the rollout).
  bool get fromCi => this == merge || this == runner || this == build || this == promote;
}

/// The lines of a job's log inside one step's time window (GitHub stamps every line).
List<String> stepLines(String log, RunStep step) {
  final DateTime? from = step.startedAt, to = step.completedAt;
  final List<String> out = [];
  for (final line in log.split('\n')) {
    if (line.isEmpty) continue;
    final int sp = line.indexOf(' ');
    final DateTime? at = sp > 0 ? DateTime.tryParse(line.substring(0, sp)) : null;
    if (at == null) {
      if (out.isNotEmpty) out.add(line);
      continue;
    }
    // GitHub's step times are whole seconds: a line belongs to the step from its start second
    // up to the end of its last second
    if (from != null && at.isBefore(from)) continue;
    if (to != null && at.isAfter(to.add(const Duration(seconds: 1)))) continue;
    out.add(line);
  }
  return out;
}

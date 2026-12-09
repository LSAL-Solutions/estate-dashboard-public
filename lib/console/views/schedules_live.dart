import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../frame/live_frame.dart';
import '../live/palette.dart';
import '../model/schedules.dart';
import '../work/work_palette.dart';
import '../work/work_widgets.dart';

/// Schedules: everything in the estate that runs on a clock. The day in readings, the next 24
/// hours as a timeline (each schedule's next run), then every schedule with its cadence, its next
/// run and its last runs; the pane beside it holds the one chosen, its run history and where it
/// lives. Off the live service the page shows a sample and says so.
class SchedulesLive extends StatelessWidget {
  const SchedulesLive({super.key, required this.supportingWidth});
  final double supportingWidth;

  static const List<(String, String)> filters = [('all', 'All'), ('soon', 'Next 24 h'), ('kubernetes', 'CronJobs'), ('dagster', 'Dagster'), ('failing', 'Failed last time'), ('suspended', 'Suspended')];

  static bool keep(String f, ScheduleRow r, DateTime now) => switch (f) {
        'soon' => r.nextAt != null && r.nextAt!.difference(now) <= const Duration(hours: 24),
        'kubernetes' => !r.dagster,
        'dagster' => r.dagster,
        'failing' => r.failing,
        'suspended' => r.suspended,
        _ => true,
      };

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ScheduleBoard b = state.schedules;
    final DateTime now = DateTime.now().toUtc();
    final List<ScheduleRow> rows = [for (final r in b.rows) if (keep(state.schedulesFilter, r, now)) r];
    final ScheduleRow? chosen = b.rows.where((r) => r.id == state.scheduleSel).firstOrNull;
    return TwoPanes(
      primary: Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(board: b, now: now, error: state.schedulesError),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (key, label) in filters) WorkFilterChip(label: label, on: state.schedulesFilter == key, onTap: () => state.setSchedulesFilter(key)),
              ],
            ),
            const SizedBox(height: 14),
            _Timeline(rows: [for (final r in b.rows) if (!r.suspended && r.nextAt != null) r], now: now),
            const SizedBox(height: 10),
            Expanded(
              child: rows.isEmpty
                  ? Padding(padding: const EdgeInsets.only(top: 24), child: Text('Nothing here.', style: workSans(14, color: LivePalette.muted)))
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: rows.length,
                      separatorBuilder: (_, _) => const Divider(height: 1, color: LivePalette.quiet),
                      itemBuilder: (context, i) => _Row(row: rows[i], now: now, on: rows[i].id == state.scheduleSel),
                    ),
            ),
          ],
        ),
      ),
      supporting: chosen == null ? const _Nothing() : _Detail(row: chosen, now: now),
      supportingWidth: supportingWidth,
      open: state.paneOpen,
    );
  }
}

/// "in 4 min", "in 3 h", "Tue 01:00".
String whenNext(DateTime? at, DateTime now) {
  if (at == null) return '—';
  final Duration d = at.difference(now);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return 'in ${d.inMinutes} min';
  if (d.inHours < 12) return 'in ${d.inHours} h ${d.inMinutes % 60} min';
  final DateTime l = at.toLocal();
  const List<String> days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return '${days[l.weekday - 1]} ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// "6 min ago", "4 h ago", "2 d ago".
String agoWords(DateTime? at, DateTime now) {
  if (at == null) return '—';
  final Duration d = now.difference(at);
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 48) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

(Color, Color) _tone(ScheduleRun r) => r.failed
    ? (WorkPalette.askInk, WorkPalette.askSoft)
    : r.running
        ? (WorkPalette.runInk, WorkPalette.runSoft)
        : (WorkPalette.passInk, WorkPalette.passSoft);

class _Header extends StatelessWidget {
  const _Header({required this.board, required this.now, this.error});
  final ScheduleBoard board;
  final DateTime now;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final List<Widget> readings = [
      Text('${board.rows.length} on a clock', style: workMono(12, color: LivePalette.inkSoft)),
      Text('${board.nextDay(now)} in the next 24 h', style: workMono(12, color: LivePalette.inkSoft)),
      Text('${board.suspended} suspended', style: workMono(12, color: LivePalette.inkSoft)),
      if (board.failing > 0)
        Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
          const Dot(WorkPalette.askDot),
          Text('${board.failing} failed last time', style: workMono(12, color: WorkPalette.askInk, weight: FontWeight.w500)),
        ]),
    ];
    return Wrap(
      spacing: 14,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Schedules', style: workSerif(28, height: 1.2)),
        if (board.sample)
          Tooltip(
            message: error == null ? 'A sample shaped like the estate’s schedules: the console is not on the live service.' : 'A sample: the ops service gave no schedules ($error).',
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: LivePalette.quiet, borderRadius: BorderRadius.circular(EstateShape.tag)),
              child: Text('SAMPLE', style: workMono(11, color: LivePalette.inkSoft, spacing: 0.8)),
            ),
          ),
        ...readings,
        if (!state.paneOpen) const PaneButton(),
      ],
    );
  }
}

/// The next 24 hours: each running schedule's next run as a mark on the day, the hours under it.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.rows, required this.now});
  final List<ScheduleRow> rows;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final List<ScheduleRow> soon = [for (final r in rows) if (r.nextAt!.difference(now) <= const Duration(hours: 24)) r];
    return Container(
      height: 84,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      decoration: BoxDecoration(color: LivePalette.low, borderRadius: BorderRadius.circular(EstateShape.card)),
      child: LayoutBuilder(builder: (context, c) {
        final double w = c.maxWidth;
        double x(DateTime t) => (t.difference(now).inSeconds / 86400).clamp(0, 1) * w;
        final DateTime local = now.toLocal();
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(left: 0, right: 0, top: 30, child: Container(height: 1.5, color: LivePalette.border)),
            for (int h = 0; h <= 24; h += 6)
              Positioned(
                left: (h / 24 * w - 20).clamp(0, w - 40),
                top: 44,
                width: 40,
                child: Text(h == 0 ? 'now' : '${((local.hour + h) % 24).toString().padLeft(2, '0')}:00', textAlign: h == 0 ? TextAlign.left : h == 24 ? TextAlign.right : TextAlign.center, style: workMono(10.5)),
              ),
            for (final (i, r) in soon.indexed)
              Positioned(
                left: x(r.nextAt!) - 7,
                top: 23 - (i % 3) * 7,
                child: Tooltip(
                  message: '${r.name} · ${whenNext(r.nextAt, now)}',
                  child: InkWell(
                    onTap: () => state.openSchedule(r.id),
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: r.id == state.scheduleSel ? LivePalette.ink : (r.dagster ? WorkPalette.hex('#7a4e9b') : WorkPalette.runDot),
                        border: Border.all(color: LivePalette.white, width: 2),
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(right: 0, top: -2, child: Text('${soon.length} in the next 24 h', style: workMono(10.5))),
          ],
        );
      }),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.row, required this.now, required this.on});
  final ScheduleRow row;
  final DateTime now;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ScheduleRun? last = row.runs.firstOrNull;
    return Material(
      key: ValueKey('schedule-${row.id}'),
      color: on ? LivePalette.low : Colors.transparent,
      borderRadius: BorderRadius.circular(EstateShape.card),
      child: InkWell(
        borderRadius: BorderRadius.circular(EstateShape.card),
        onTap: () => state.openSchedule(row.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: LayoutBuilder(builder: (context, c) {
            final bool narrow = c.maxWidth < 640;
            final Widget name = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Row(spacing: 8, children: [
                  Flexible(child: Text(row.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: workSans(14, weight: FontWeight.w600))),
                  if (row.suspended) const StatePill('SUSPENDED', fg: LivePalette.inkSoft, bg: LivePalette.quiet),
                  if (row.active > 0) const StatePill('RUNNING', fg: WorkPalette.runInk, bg: WorkPalette.runSoft, dot: WorkPalette.runDot, pulse: true),
                ]),
                Text('${row.where} · ${row.cadence}${row.timezone != 'UTC' && !row.cadence.contains(row.timezone) ? ' · ${row.timezone}' : ''}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: workMono(11.5)),
              ],
            );
            final Widget next = SizedBox(
              width: narrow ? null : 120,
              child: Text(row.suspended ? 'suspended' : whenNext(row.nextAt, now), style: workMono(12, color: row.suspended ? LivePalette.muted : LivePalette.ink, weight: FontWeight.w500)),
            );
            final Widget history = Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                for (final r in row.runs.take(5).toList().reversed)
                  Tooltip(message: '${r.status.toLowerCase()} · ${agoWords(r.startedAt, now)}', child: Dot(_tone(r).$1, size: 8)),
                if (row.runs.isEmpty) Text('no runs kept', style: workMono(11)),
              ],
            );
            final Widget lastWords = last == null
                ? const SizedBox.shrink()
                : StatePill(last.status, fg: _tone(last).$1, bg: _tone(last).$2);
            if (narrow) {
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 6, children: [
                name,
                Row(spacing: 10, children: [next, history, const Spacer(), lastWords]),
              ]);
            }
            return Row(spacing: 16, children: [
              Expanded(child: name),
              next,
              SizedBox(width: 80, child: Align(alignment: Alignment.centerLeft, child: history)),
              SizedBox(width: 110, child: Align(alignment: Alignment.centerLeft, child: lastWords)),
              SizedBox(width: 70, child: Text(agoWords(last?.startedAt, now), style: workMono(11.5))),
            ]);
          }),
        ),
      ),
    );
  }
}

class _Nothing extends StatelessWidget {
  const _Nothing();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            const Overline('A schedule'),
            Text('Choose one to see its runs.', style: workSerif(26, height: 1.2)),
            Text('Every CronJob in the cluster and every Dagster schedule: what runs when, what ran, and how it ended.', style: workSans(14, color: LivePalette.inkSoft, height: 1.5)),
          ],
        ),
      );
}

class _Detail extends StatelessWidget {
  const _Detail({required this.row, required this.now});
  final ScheduleRow row;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final String? node = state.scheduleNode(row);
    Widget prop(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 96, child: Text(k, style: workSans(12.5, color: LivePalette.muted))),
            Expanded(child: SelectableText(v, style: workMono(12.5, color: LivePalette.ink))),
          ]),
        );
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 20, 20, 24),
        children: [
          Row(children: [
            Expanded(child: Overline(row.dagster ? 'Dagster schedule' : 'CronJob')),
            IconButton(tooltip: 'Close', visualDensity: VisualDensity.compact, onPressed: () => state.openSchedule(null), icon: const Icon(Icons.close, size: 18)),
          ]),
          Text(row.name, style: workSerif(28, height: 1.2)),
          const SizedBox(height: 6),
          Text(row.suspended ? 'Suspended: it will not run until it is resumed in quantlay-infra.' : 'Next: ${whenNext(row.nextAt, now)}', style: workSans(14, color: LivePalette.inkSoft)),
          const SizedBox(height: 14),
          prop('Where', row.where),
          prop('Schedule', row.schedule),
          if (row.words.isNotEmpty) prop('In words', row.words),
          prop('Time zone', row.timezone),
          if (row.concurrency != null) prop('Overlap', row.concurrency!),
          if (row.image != null) prop('Image', row.image!.split('@').first),
          if (!row.dagster) prop('Managed', row.managed ? 'quantlay-infra (Flux)' : 'not in quantlay-infra'),
          if (row.lastSuccessAt != null) prop('Last success', agoWords(row.lastSuccessAt, now)),
          const SizedBox(height: 16),
          const Overline('Runs kept'),
          const SizedBox(height: 8),
          if (row.runs.isEmpty) Text('The cluster keeps none right now.', style: workSans(13, color: LivePalette.muted)),
          for (final r in row.runs)
            InkWell(
              borderRadius: BorderRadius.circular(EstateShape.card),
              onTap: r.url == null ? null : () => state.openUrl(r.url, what: 'the run'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
                child: Row(spacing: 10, children: [
                  StatePill(r.status, fg: _tone(r).$1, bg: _tone(r).$2),
                  Expanded(child: Text(r.job, maxLines: 1, overflow: TextOverflow.ellipsis, style: workMono(12, color: LivePalette.ink))),
                  Text(agoWords(r.startedAt, now), style: workMono(11.5)),
                  if (r.took != null) Text(r.took!.inMinutes >= 1 ? '${r.took!.inMinutes} min' : '${r.took!.inSeconds} s', style: workMono(11.5)),
                ]),
              ),
            ),
          if (node != null) ...[
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: PillButton(label: 'Open on the map', leading: const Icon(Icons.hub_outlined, size: 16), onTap: () {
                state.pickView(ConsoleView.estate);
                state.select(node);
              }),
            ),
          ],
        ],
      ),
    );
  }
}

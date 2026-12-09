import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../frame/live_frame.dart';
import '../live/palette.dart';
import '../model/work.dart';
import 'board_chat.dart';
import 'issue_page.dart';
import 'new_work.dart';
import 'overview.dart';
import 'work_palette.dart';
import 'work_widgets.dart';

/// The Work destination (board 12): the portfolio of projects or one project's board, run from
/// the chat beside it; New makes an issue, an epic or a project; a card opens its issue's page
/// (board 15) with the issue's thread beside it. The header says what is running, what waits on
/// you and what it cost today; the team filter narrows both views. Until the ops service sends a
/// board, the page shows the canvas's sample and wears a SAMPLE chip: what you change here stays
/// in this tab.
class WorkLive extends StatelessWidget {
  const WorkLive({super.key, required this.supportingWidth});
  final double supportingWidth;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final WorkIssue? issue = state.workIssue == null ? null : state.work.issue(state.workIssue!);
    if (issue != null) {
      return TwoPanes(
        primary: Padding(padding: const EdgeInsets.fromLTRB(20, 14, 24, 0), child: IssuePage(key: ValueKey('issue-${issue.id}'), issue: issue)),
        supporting: issueThread(state, issue),
        supportingWidth: supportingWidth,
        open: state.paneOpen,
      );
    }
    return TwoPanes(
      primary: Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Header(),
            const SizedBox(height: 14),
            const TeamFilter(),
            const SizedBox(height: 16),
            Expanded(child: state.workTab == WorkTab.portfolio ? const Portfolio() : const Padding(padding: EdgeInsets.only(bottom: 16), child: WorkKanban())),
          ],
        ),
      ),
      supporting: BoardChat(
        overline: 'Tell the board · steward on lightning',
        title: 'Say it. The board files it.',
        placeholder: 'add issue “…” to QL-E1 p1',
        suggestions: const ['add bug “Retry on 429” to QL-E1 p1', 'open #41', 'move #48 to done', 'what waits on me?'],
        messages: state.workThread,
        speaker: 'board',
        onSend: state.tellBoard,
        onClose: state.togglePane,
      ),
      supportingWidth: supportingWidth,
      open: state.paneOpen,
    );
  }
}

/// Portfolio | Board, the sample's word, then the day in three readings.
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final WorkBoard b = state.work;
    final int running = b.running.length, waiting = b.asks.length;
    final Widget tabs = SegmentedButton<WorkTab>(
      segments: [for (final t in WorkTab.values) ButtonSegment(value: t, label: Text(t.label))],
      selected: {state.workTab},
      showSelectedIcon: false,
      onSelectionChanged: (s) => state.pickWorkTab(s.first),
    );
    // the top bar's New makes work on a window wide enough to show it; narrower, the header does
    final bool ownNew = MediaQuery.sizeOf(context).width < 840;
    final Widget create = MenuAnchor(
      menuChildren: workNewItems(context, state),
      builder: (context, controller, _) => FilledButton.icon(
        key: const ValueKey('work-new'),
        style: FilledButton.styleFrom(backgroundColor: LivePalette.ink, foregroundColor: LivePalette.white, minimumSize: const Size(0, 40)),
        onPressed: () => controller.isOpen ? controller.close() : controller.open(),
        icon: const Icon(Icons.add, size: 18),
        label: const Text('New'),
      ),
    );
    final Widget sample = Tooltip(
      message: state.workWhy == null
          ? 'The design’s sample board. What you change here stays in this tab until a work service is connected.'
          : 'The design’s sample board: the ops service has no work store yet (${state.workWhy}). What you change here stays in this tab.',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: LivePalette.quiet, borderRadius: BorderRadius.circular(EstateShape.tag)),
        child: Text('SAMPLE', style: workMono(11, color: LivePalette.inkSoft, spacing: 0.8)),
      ),
    );
    final List<Widget> readings = [
      Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [if (running > 0) const PulseDot() else const Dot(WorkPalette.backlog), Text('$running running', style: workMono(12, color: LivePalette.inkSoft))]),
      Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
        Dot(waiting > 0 ? WorkPalette.askDot : WorkPalette.backlog),
        Text('$waiting wait${waiting == 1 ? 's' : ''} on you', style: workMono(12, color: waiting > 0 ? WorkPalette.askInk : LivePalette.inkSoft, weight: FontWeight.w500)),
      ]),
      Text('${dollars(b.costToday)} today', style: workMono(12, color: LivePalette.inkSoft)),
    ];
    return LayoutBuilder(builder: (context, c) {
      // roomy: one line; narrow: the tabs and the pane's button, then the sample and the readings
      if (c.maxWidth >= 720) {
        return Row(spacing: 14, children: [tabs, if (b.sample) sample, const Spacer(), ...readings, if (ownNew) create, if (!state.paneOpen) const PaneButton()]);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(spacing: 8, children: [tabs, const Spacer(), if (ownNew) create]),
          Wrap(spacing: 14, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [if (b.sample) sample, ...readings, if (!state.paneOpen) const PaneButton()]),
        ],
      );
    });
  }
}

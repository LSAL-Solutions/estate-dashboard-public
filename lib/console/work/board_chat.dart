import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../live/palette.dart';
import '../model/work.dart';
import 'work_palette.dart';
import 'work_widgets.dart';

/// "Tell the board": the Work pages' chat, beside each page as its supporting pane (boards
/// 12–18). An overline says who answers and where; a serif line says what you can do; the thread
/// reads newest at the foot; a suggestion fills the draft (it never sends); Enter or the arrow
/// sends. Every page passes its own words and what to do with yours.
class BoardChat extends StatefulWidget {
  const BoardChat({
    super.key,
    required this.overline,
    required this.title,
    required this.placeholder,
    required this.suggestions,
    required this.messages,
    required this.onSend,
    this.onClose,
    this.inputLabel = 'Tell the board',
    this.speaker,
    this.isMine,
    this.empty,
  });

  final String overline;
  final String title;
  final String placeholder;
  final List<String> suggestions;
  final List<BoardMessage> messages;
  final void Function(String text) onSend;
  final VoidCallback? onClose;
  final String inputLabel;

  /// The name every answer is signed with (the overview's board answers as BOARD whoever acted);
  /// null signs each with its own sender.
  final String? speaker;

  /// Whether a turn is yours, by who wrote it; null reads only "you" as yours.
  final bool Function(String who)? isMine;

  /// What an empty thread says.
  final String? empty;

  @override
  State<BoardChat> createState() => _BoardChatState();
}

class _BoardChatState extends State<BoardChat> {
  final TextEditingController _draft = TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _draft.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send() {
    final String text = _draft.text.trim();
    if (text.isEmpty) return;
    _draft.clear();
    widget.onSend(text);
  }

  @override
  Widget build(BuildContext context) {
    final List<BoardMessage> thread = widget.messages.reversed.toList();
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Overline(widget.overline)),
                if (widget.onClose != null)
                  IconButton(tooltip: 'Close the pane', visualDensity: VisualDensity.compact, onPressed: widget.onClose, icon: const Icon(Icons.keyboard_double_arrow_right, size: 20)),
              ],
            ),
            const SizedBox(height: 6),
            Text(widget.title, style: workSerif(30, height: 1.2)),
            const SizedBox(height: 14),
            Expanded(
              child: thread.isEmpty && widget.empty != null
                  ? Align(alignment: Alignment.bottomLeft, child: Padding(padding: const EdgeInsets.all(4), child: Text(widget.empty!, style: workSans(13, color: LivePalette.muted))))
                  : ListView.separated(
                      reverse: true,
                      padding: const EdgeInsets.all(4),
                      itemCount: thread.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, i) => Semantics(
                        liveRegion: i == 0,
                        child: _Turn(message: thread[i], speaker: widget.speaker, mine: widget.isMine?.call(thread[i].who) ?? thread[i].mine),
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 10),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in widget.suggestions)
                    Material(
                      color: LivePalette.paper,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.control), side: const BorderSide(color: LivePalette.border)),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(EstateShape.control),
                        onTap: () {
                          _draft.text = s;
                          _draft.selection = TextSelection.collapsed(offset: s.length);
                          _focus.requestFocus();
                        },
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 32),
                          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: Text(s, style: workSans(12))),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Container(
              height: 52,
              padding: const EdgeInsets.only(left: 18, right: 6),
              decoration: BoxDecoration(color: LivePalette.white, borderRadius: BorderRadius.circular(EstateShape.control), border: Border.all(color: LivePalette.border)),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _draft,
                      focusNode: _focus,
                      onSubmitted: (_) {
                        _send();
                        _focus.requestFocus();
                      },
                      textInputAction: TextInputAction.send,
                      style: workSans(14),
                      decoration: InputDecoration(
                        isCollapsed: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        hintText: widget.placeholder,
                        hintStyle: workSans(14, color: LivePalette.muted),
                        semanticCounterText: '',
                        labelText: null,
                      ),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Send',
                    child: IconButton(
                      tooltip: 'Send',
                      style: IconButton.styleFrom(backgroundColor: LivePalette.ink, foregroundColor: LivePalette.white, fixedSize: const Size(40, 40)),
                      onPressed: _send,
                      icon: const Icon(Icons.arrow_upward, size: 18),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One turn: yours on the right in a tonal bubble; the board's (or an agent's) on the left,
/// signed, with its card when it did something.
class _Turn extends StatelessWidget {
  const _Turn({required this.message, this.speaker, required this.mine});
  final BoardMessage message;
  final String? speaker;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    if (mine) {
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: LivePalette.tonal,
              borderRadius: BorderRadius.only(topLeft: Radius.circular(EstateShape.card), topRight: Radius.circular(EstateShape.card), bottomLeft: Radius.circular(EstateShape.card), bottomRight: Radius.circular(EstateShape.tag)),
            ),
            child: Text(message.text, style: workSans(13.5, height: 1.4)),
          ),
        ),
      );
    }
    final BoardCard? card = message.card;
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text([(speaker ?? whoName(message.who)).toUpperCase(), ?whenShort(message.at)].join(' · '), style: workMono(10.5, spacing: 0.8)),
            Text(message.text, style: workSans(13.5, height: 1.48)),
            if (card != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(color: LivePalette.white, borderRadius: BorderRadius.circular(EstateShape.card), border: Border.all(color: LivePalette.hair)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(card.label, style: workMono(10.5, color: WorkPalette.passInk, spacing: 0.8)),
                    Text(card.title, style: workSans(14, weight: FontWeight.w600)),
                    Text(card.meta, style: workSans(12, color: LivePalette.muted)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Who wrote a turn, as the thread signs it: an email's name, else the name.
String whoName(String who) => who.contains('@') ? who.split('@').first : who;

/// When a turn was written, short: the time today, else the day ("Oct 4"); null when unknown.
String? whenShort(String? at, {DateTime? now}) {
  final DateTime? t = at == null ? null : DateTime.tryParse(at)?.toLocal();
  if (t == null) return null;
  final DateTime n = now ?? DateTime.now();
  if (t.year == n.year && t.month == n.month && t.day == n.day) return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  const List<String> months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${months[t.month - 1]} ${t.day}';
}

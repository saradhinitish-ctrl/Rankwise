import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' show Icons, TextField, InputDecoration, InputBorder, Material, MaterialType, TextInputAction;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design/tokens.g.dart';
import '../../margin/text_shape.dart';
import '../../margin/thread.dart';
import '../../margin/words.g.dart';
import '../theme.dart';
import '../widgets/bubble.dart' show Ticks, TickState;
import '../widgets/dots.dart';
import '../widgets/paper.dart';

const reactionChoices = ['❤️', '😂', '😮', '😢', '🙏', '👍'];

/// The two-person conversation (section 11, 12): header, list, composer. Lives inside the Practice window (12.4).
class ThreadView extends StatefulWidget {
  const ThreadView({
    super.key,
    required this.thread,
    required this.name,
    this.subtitle,
    this.theirTyping,
    this.onLock,
    this.clock,
    this.safetySeed = 'rankwise',
  });
  final Thread thread;
  final String name;

  /// Presence line from the signals layer ("online", "last seen …", "Connecting…").
  final ValueListenable<String>? subtitle;
  final ValueListenable<bool>? theirTyping;
  final VoidCallback? onLock;
  final DateTime Function()? clock;

  /// Picks the avatar gradient (12.1: chosen from the safety code).
  final String safetySeed;

  @override
  State<ThreadView> createState() => ThreadViewState();
}

class ThreadViewState extends State<ThreadView> {
  final scroll = ScrollController();
  final field = TextEditingController();
  final fieldFocus = FocusNode();
  final searchField = TextEditingController();
  final Map<String, GlobalKey> _keys = {};

  Line? replyTo, editing;
  String? highlightId, firstUnreadId, menuFor;
  int unreadAtOpen = 0, newWhileUp = 0;
  bool searching = false, showJump = false, heartDot = false;
  List<String> hits = const [];
  int hitIndex = 0;
  ({String id, Timer timer})? undo;
  Timer? _seenTimer, _highlightTimer;
  int _lastCount = 0;

  Thread get t => widget.thread;
  DateTime get now => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    final unread = t.unread();
    unreadAtOpen = unread.length;
    firstUnreadId = unread.isEmpty ? null : unread.first.id;
    field.text = t.draft;
    _lastCount = t.lines.length;
    t.addListener(_changed);
    scroll.addListener(_scrolled);
    widget.theirTyping?.addListener(_rebuild);
    widget.subtitle?.addListener(_rebuild);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (firstUnreadId != null) _scrollTo(firstUnreadId!, highlight: false, alignment: 0.3);
      _scheduleSeen();
    });
  }

  @override
  void dispose() {
    t.removeListener(_changed);
    widget.theirTyping?.removeListener(_rebuild);
    widget.subtitle?.removeListener(_rebuild);
    _seenTimer?.cancel();
    _highlightTimer?.cancel();
    undo?.timer.cancel();
    scroll.dispose();
    field.dispose();
    fieldFocus.dispose();
    searchField.dispose();
    super.dispose();
  }

  void _rebuild() => setState(() {});

  bool get atBottom => !scroll.hasClients || scroll.offset <= 48;

  void _changed() {
    final n = t.lines.length;
    final arrived = n - _lastCount;
    _lastCount = n;
    if (t.reactionNotice != null && !atBottom) heartDot = true;
    // New arrivals while scrolled up never move the list; they count on the jump button (11.7).
    if (arrived > 0 && !atBottom) {
      newWhileUp += arrived;
      _holdAnchor();
    }
    setState(() {});
    _scheduleSeen();
  }

  /// Keeps whatever is on screen exactly where it is while lines are added below it.
  bool _anchorPending = false;

  void _holdAnchor() {
    if (!scroll.hasClients || _anchorPending) return;
    final box = context.findRenderObject() as RenderBox?;
    String? id;
    double? y;
    for (final e in _keys.entries) {
      final r = e.value.currentContext?.findRenderObject() as RenderBox?;
      if (r == null || !r.attached || box == null) continue;
      final dy = r.localToGlobal(Offset.zero, ancestor: box).dy;
      if (dy >= 0 && dy < box.size.height) {
        id = e.key;
        y = dy;
        break;
      }
    }
    if (id == null) return;
    _anchorPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _anchorPending = false;
      final r = _keys[id]?.currentContext?.findRenderObject() as RenderBox?;
      if (r == null || !r.attached || !scroll.hasClients || box == null || !box.attached) return;
      final moved = y! - r.localToGlobal(Offset.zero, ancestor: box).dy;
      if (moved != 0) scroll.jumpTo((scroll.offset + moved).clamp(0.0, scroll.position.maxScrollExtent));
    });
  }

  void _scrolled() {
    final h = scroll.position.viewportDimension;
    final show = scroll.offset > h;
    if (show != showJump) setState(() => showJump = show);
    if (atBottom && (newWhileUp > 0 || heartDot)) {
      setState(() {
        newWhileUp = 0;
        heartDot = false;
      });
    }
    _scheduleSeen();
  }

  /// Lines on screen for 500 ms count as seen (11.5). The reversed list starts at the newest line.
  void _scheduleSeen() {
    _seenTimer?.cancel();
    _seenTimer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      if (box == null) return;
      final view = Offset.zero & box.size;
      for (final l in t.lines.reversed) {
        if (l.mine) continue;
        final k = _keys[l.id]?.currentContext?.findRenderObject() as RenderBox?;
        if (k == null || !k.attached) continue;
        final r = k.localToGlobal(Offset.zero, ancestor: box) & k.size;
        final visible = r.intersect(view);
        if (visible.height >= r.height * 0.5 && visible.width > 0) {
          t.seen(l.id);
          break; // seen up to the newest visible one
        }
      }
    });
  }

  // ---------------------------------------------------------------- actions

  void send() {
    final text = field.text;
    if (text.trim().isEmpty) return;
    if (editing != null) {
      t.edit(editing!.id, text.trim());
      setState(() => editing = null);
    } else {
      t.send(text.trimRight(), replyTo: replyTo?.id);
      setState(() => replyTo = null);
    }
    field.clear();
    // Your own sent line always brings you to the bottom (11.7).
    jumpToLatest();
  }

  void startReply(Line l) {
    if (l.gone) return;
    setState(() {
      replyTo = l;
      editing = null;
      menuFor = null;
    });
    fieldFocus.requestFocus();
  }

  void startEdit(Line l) {
    if (!t.canEdit(l)) return;
    setState(() {
      editing = l;
      replyTo = null;
      menuFor = null;
      field.text = l.text;
      field.selection = TextSelection.collapsed(offset: l.text.length);
    });
    fieldFocus.requestFocus();
  }

  void cancelBars() {
    if (editing != null) field.clear();
    setState(() {
      replyTo = null;
      editing = null;
      menuFor = null;
      if (searching) {
        searching = false;
        searchField.clear();
        hits = const [];
        highlightId = null;
      }
    });
  }

  void deleteForMe(Line l) {
    undo?.timer.cancel();
    t.hide(l.id);
    setState(() {
      menuFor = null;
      undo = (id: l.id, timer: Timer(const Duration(seconds: 5), () => setState(() => undo = null)));
    });
  }

  void undoDelete() {
    final u = undo;
    if (u == null) return;
    u.timer.cancel();
    t.unhide(u.id);
    setState(() => undo = null);
  }

  void jumpToLatest() {
    if (!scroll.hasClients) return;
    final h = scroll.position.viewportDimension;
    // More than three screens away: jump close instantly, then animate the last screen (11.7).
    if (scroll.offset > 3 * h) scroll.jumpTo(h);
    scroll.animateTo(0, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    setState(() {
      newWhileUp = 0;
      final r = t.takeReactionNotice();
      heartDot = false;
      if (r != null) _scrollTo(r);
    });
  }

  /// Scrolls to a line and pulses it (reply quotes, search hits; 11.10, 11.18).
  void _scrollTo(String id, {bool highlight = true, double alignment = 0.5}) {
    final ls = t.lines;
    final i = ls.indexWhere((l) => l.id == id);
    if (i < 0) return;
    void reveal() {
      final c = _keys[id]?.currentContext;
      if (c != null) Scrollable.ensureVisible(c, alignment: alignment, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
    }

    if (_keys[id]?.currentContext == null && scroll.hasClients) {
      // Not built yet: walk towards it a screen at a time (the list is lazy), then settle on its real position.
      var tries = 0;
      void step() {
        if (!mounted || !scroll.hasClients) return;
        if (_keys[id]?.currentContext != null || tries++ > 60) {
          reveal();
          return;
        }
        final built = [
          for (var j = 0; j < ls.length; j++)
            if (_keys[ls[j].id]?.currentContext != null) j,
        ];
        final h = scroll.position.viewportDimension * 0.8;
        // The list is reversed: older lines (smaller index) are further up, at larger offsets.
        final up = built.isEmpty ? true : built.first > i;
        final to = (scroll.offset + (up ? h : -h)).clamp(0.0, scroll.position.maxScrollExtent);
        if (to == scroll.offset) {
          reveal();
          return;
        }
        scroll.jumpTo(to);
        WidgetsBinding.instance.addPostFrameCallback((_) => step());
      }

      step();
    } else {
      reveal();
    }
    if (highlight) {
      _highlightTimer?.cancel();
      setState(() => highlightId = id);
      _highlightTimer = Timer(const Duration(milliseconds: 900), () {
        if (mounted) setState(() => highlightId = null);
      });
    }
  }

  void runSearch(String q) {
    setState(() {
      hits = t.search(q);
      hitIndex = 0;
    });
    if (hits.isNotEmpty) _scrollTo(hits.first);
  }

  void stepSearch(int d) {
    if (hits.isEmpty) return;
    setState(() => hitIndex = (hitIndex + d) % hits.length);
    _scrollTo(hits[hitIndex]);
  }

  KeyEventResult _onComposerKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = HardwareKeyboard.instance;
    if (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) {
      if (k.isShiftPressed || k.isAltPressed) {
        final v = field.value;
        final s = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
        field.value = TextEditingValue(text: v.text.replaceRange(s.start, s.end, '\n'), selection: TextSelection.collapsed(offset: s.start + 1));
        return KeyEventResult.handled;
      }
      send();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.arrowUp && field.text.isEmpty && editing == null) {
      final l = t.lastEditable();
      if (l != null) {
        startEdit(l);
        return KeyEventResult.handled;
      }
    }
    if (e.logicalKey == LogicalKeyboardKey.escape && (replyTo != null || editing != null)) {
      cancelBars();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    final ls = t.lines;
    final typing = widget.theirTyping?.value ?? false;

    // Rows from newest to oldest for the reversed list: each line, a date pill above the first of each day,
    // and the unread divider above the first unread.
    final rows = <Widget>[];
    for (var i = ls.length - 1; i >= 0; i--) {
      final l = ls[i];
      rows.add(_row(context, ls, i));
      if (l.id == firstUnreadId && unreadAtOpen > 0) rows.add(_UnreadDivider(count: unreadAtOpen));
      if (startsDay(ls, i)) rows.add(_DatePill(label: dayLabel(l.at, now)));
    }

    final list = ListView.builder(
      key: const ValueKey('thread-list'),
      controller: scroll,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      itemCount: rows.length + 1,
      itemBuilder: (c, i) {
        if (i == 0) {
          // Reserved footer: the typing bubble appears here without moving anything above it (11.12).
          return SizedBox(
            height: 40,
            child: Align(
              alignment: Alignment.centerLeft,
              child: AnimatedOpacity(
                opacity: typing && atBottom ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: _TypingBubble(key: const ValueKey('typing-bubble'), visible: typing),
              ),
            ),
          );
        }
        return rows[i - 1];
      },
    );

    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.keyF, meta: true): _SearchIntent(),
        SingleActivator(LogicalKeyboardKey.keyF, control: true): _SearchIntent(),
        SingleActivator(LogicalKeyboardKey.keyJ, meta: true): _JumpIntent(),
        SingleActivator(LogicalKeyboardKey.keyJ, control: true): _JumpIntent(),
        SingleActivator(LogicalKeyboardKey.keyL, meta: true): _LockIntent(),
        SingleActivator(LogicalKeyboardKey.keyL, control: true): _LockIntent(),
        SingleActivator(LogicalKeyboardKey.escape): _CancelIntent(),
      },
      child: Actions(
        actions: {
          _SearchIntent: CallbackAction<_SearchIntent>(onInvoke: (_) => setState(() => searching = true)),
          _JumpIntent: CallbackAction<_JumpIntent>(onInvoke: (_) => jumpToLatest()),
          _LockIntent: CallbackAction<_LockIntent>(onInvoke: (_) => widget.onLock?.call()),
          _CancelIntent: CallbackAction<_CancelIntent>(onInvoke: (_) => cancelBars()),
        },
        child: Focus(
          autofocus: true,
          child: ColoredBox(
            color: p.roomBg,
            child: Column(children: [
              _header(context),
              Expanded(
                child: Stack(children: [
                  const Positioned.fill(child: _Doodles()),
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: menuFor == null ? null : () => setState(() => menuFor = null),
                      child: list,
                    ),
                  ),
                  Positioned(
                    right: 16,
                    bottom: 12,
                    child: _JumpButton(visible: showJump || newWhileUp > 0, count: newWhileUp, heart: heartDot, onTap: jumpToLatest),
                  ),
                  if (undo != null)
                    Positioned(left: 0, right: 0, bottom: 12, child: Center(child: _UndoBar(onUndo: undoDelete))),
                ]),
              ),
              _composer(context),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    final typing = widget.theirTyping?.value ?? false;
    final sub = typing ? 'typing…' : (widget.subtitle?.value ?? '');
    final seed = widget.safetySeed.codeUnits.fold<int>(7, (a, c) => (a * 31 + c) & 0x7fffffff);
    final hues = [p.sky500, p.mint500, p.marigold500, p.coral500, p.grape500, p.bubblegum500];
    final g = [hues[seed % hues.length], hues[(seed ~/ 7 + 1) % hues.length]];
    final initials = widget.name.trim().isEmpty ? '·' : widget.name.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0].toUpperCase()).join();
    return DecoratedBox(
      decoration: BoxDecoration(color: p.paper, border: Border(bottom: BorderSide(color: p.rule))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
        child: searching
            ? Row(children: [
                Icon(Icons.search_rounded, size: 18, color: p.inkSoft),
                const SizedBox(width: 8),
                Expanded(
                  child: Material(
                    type: MaterialType.transparency,
                    child: TextField(
                      key: const ValueKey('search-field'),
                      controller: searchField,
                      autofocus: true,
                      style: rw.type.body,
                      enableSuggestions: false,
                      autocorrect: false,
                      enableIMEPersonalizedLearning: false,
                      decoration: InputDecoration(isDense: true, border: InputBorder.none, hintText: W.searchHint, hintStyle: rw.type.body.copyWith(color: p.inkSoft)),
                      onChanged: runSearch,
                      onSubmitted: (_) => stepSearch(1),
                    ),
                  ),
                ),
                Text(hits.isEmpty ? (searchField.text.isEmpty ? '' : 'No results') : '${hitIndex + 1} of ${hits.length}',
                    key: const ValueKey('search-count'), style: rw.type.caption),
                _IconTap(icon: Icons.keyboard_arrow_up_rounded, label: 'Older', onTap: () => stepSearch(1)),
                _IconTap(icon: Icons.keyboard_arrow_down_rounded, label: 'Newer', onTap: () => stepSearch(-1)),
                _IconTap(icon: Icons.close_rounded, label: 'Close search', onTap: cancelBars),
              ])
            : Row(children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(gradient: LinearGradient(colors: g, begin: Alignment.topLeft, end: Alignment.bottomRight), shape: const CircleBorder()),
                  child: Text(initials, style: rw.type.bodyEmph.copyWith(color: const Color(0xFFFFFFFF))),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(widget.name, style: rw.type.title2, maxLines: 1, overflow: TextOverflow.ellipsis),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: Text(sub, key: ValueKey(sub), style: rw.type.caption.copyWith(color: typing ? p.mintText : p.inkSoft)),
                    ),
                  ]),
                ),
                _IconTap(key: const ValueKey('open-search'), icon: Icons.search_rounded, label: 'Search', onTap: () => setState(() => searching = true)),
                _IconTap(key: const ValueKey('lock'), icon: Icons.lock_outline_rounded, label: 'Lock', onTap: widget.onLock),
              ]),
      ),
    );
  }

  Widget _row(BuildContext context, List<Line> ls, int i) {
    final l = ls[i];
    final key = _keys.putIfAbsent(l.id, () => GlobalKey());
    final pos = groupPos(ls, i);
    final quoted = l.replyTo == null ? null : t.byId(l.replyTo!);
    final hlQuery = searching && hits.isNotEmpty ? searchField.text : null;
    return Padding(
      key: ValueKey('row-${l.id}'),
      padding: EdgeInsets.only(top: pos == GroupPos.top || pos == GroupPos.single ? 10 : 2),
      child: _SwipeToReply(
        enabled: !l.gone,
        onReply: () => startReply(l),
        child: _LineRow(
          key: key,
          line: l,
          pos: pos,
          quoted: quoted,
          hasQuote: l.replyTo != null,
          highlight: highlightId == l.id,
          query: hlQuery,
          menuOpen: menuFor == l.id,
          onQuoteTap: quoted == null || quoted.gone ? null : () => _scrollTo(quoted.id),
          onDoubleTap: () => t.react(l.id, '❤️'),
          onMenu: () => setState(() => menuFor = menuFor == l.id ? null : l.id),
          onRetry: () => t.retry(l.id),
          menu: menuFor == l.id
              ? _Menu(
                  line: l,
                  canEdit: t.canEdit(l),
                  canUnsend: t.canUnsend(l),
                  onReact: (e) {
                    t.react(l.id, e);
                    setState(() => menuFor = null);
                  },
                  onReply: () => startReply(l),
                  onCopy: () {
                    Clipboard.setData(ClipboardData(text: l.text));
                    setState(() => menuFor = null);
                  },
                  onEdit: () => startEdit(l),
                  onDeleteForMe: () => deleteForMe(l),
                  onUnsend: () {
                    t.unsend(l.id);
                    setState(() => menuFor = null);
                  },
                )
              : null,
        ),
      ),
    );
  }

  Widget _composer(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    final hasText = field.text.trim().isNotEmpty;
    final colon = RegExp(r'(?:^|\s):([a-z_]{2,})$').firstMatch(field.text);
    final suggestions = colon == null ? const <MapEntry<String, String>>[] : emojiSuggestions(colon.group(1)!);
    final len = field.text.length;
    return DecoratedBox(
      decoration: BoxDecoration(color: p.paper, border: Border(top: BorderSide(color: p.rule))),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (suggestions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(children: [
                for (final s in suggestions)
                  GestureDetector(
                    key: ValueKey('emoji-${s.key}'),
                    onTap: () {
                      final text = field.text.replaceRange(colon!.start + (colon.group(0)!.startsWith(':') ? 0 : 1), field.text.length, s.value);
                      field.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
                      setState(() {});
                    },
                    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text(s.value, style: const TextStyle(fontSize: 22, fontFamilyFallback: ['Apple Color Emoji', 'Noto Color Emoji']))),
                  ),
              ]),
            ),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            child: replyTo != null || editing != null
                ? _ReplyBar(
                    key: const ValueKey('reply-bar'),
                    title: editing != null ? 'Editing' : (replyTo!.mine ? 'You' : widget.name),
                    text: preview((editing ?? replyTo)!.text),
                    edit: editing != null,
                    onClose: cancelBars,
                  )
                : const SizedBox(width: double.infinity),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                  decoration: ShapeDecoration(
                    color: p.card,
                    shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(Radii.composer), side: BorderSide(color: p.rule)),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Focus(
                      onKeyEvent: _onComposerKey,
                      child: TextField(
                        key: const ValueKey('composer'),
                        controller: field,
                        focusNode: fieldFocus,
                        minLines: 1,
                        maxLines: 8,
                        maxLength: ThreadRules.maxLength,
                        buildCounter: (c, {required currentLength, required isFocused, maxLength}) => null,
                        textInputAction: TextInputAction.newline,
                        style: rw.type.body,
                        cursorColor: p.skyText,
                        enableIMEPersonalizedLearning: false,
                        decoration: InputDecoration(border: InputBorder.none, hintText: W.placeholder, hintStyle: rw.type.body.copyWith(color: p.inkSoft)),
                        onChanged: (v) {
                          t.setDraft(v);
                          setState(() {});
                        },
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (len >= ThreadRules.counterFrom)
                Padding(padding: const EdgeInsets.only(right: 8, bottom: 12), child: Text('${ThreadRules.maxLength - len}', style: rw.type.caption)),
              GestureDetector(
                key: const ValueKey('send'),
                onTap: hasText ? send : null,
                child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(color: hasText ? p.primary : p.paperSunken, shape: const CircleBorder()),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    transitionBuilder: (c, a) => RotationTransition(turns: Tween(begin: 0.85, end: 1.0).animate(a), child: ScaleTransition(scale: a, child: c)),
                    child: Icon(hasText ? Icons.arrow_upward_rounded : Icons.mic_none_rounded,
                        key: ValueKey(hasText), size: 20, color: hasText ? const Color(0xFFFFFFFF) : p.inkSoft,
                        semanticLabel: hasText ? 'Send' : 'Voice note'),
                  ),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _SearchIntent extends Intent {
  const _SearchIntent();
}

class _JumpIntent extends Intent {
  const _JumpIntent();
}

class _LockIntent extends Intent {
  const _LockIntent();
}

class _CancelIntent extends Intent {
  const _CancelIntent();
}

class _IconTap extends StatelessWidget {
  const _IconTap({super.key, required this.icon, required this.label, this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Padding(padding: const EdgeInsets.all(8), child: Icon(icon, size: 20, color: context.pal.inkSoft)),
        ),
      );
}

/// One line: bubble, optional quote, reactions, time and ticks; context menu above it when open.
class _LineRow extends StatelessWidget {
  const _LineRow({
    super.key,
    required this.line,
    required this.pos,
    required this.quoted,
    required this.hasQuote,
    required this.highlight,
    required this.menuOpen,
    required this.onDoubleTap,
    required this.onMenu,
    required this.onRetry,
    this.onQuoteTap,
    this.query,
    this.menu,
  });
  final Line line;
  final GroupPos pos;
  final Line? quoted;
  final bool hasQuote, highlight, menuOpen;
  final String? query;
  final VoidCallback onDoubleTap, onMenu, onRetry;
  final VoidCallback? onQuoteTap;
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    final l = line;
    final out = l.mine;
    final fg = out && !l.gone ? const Color(0xFFFFFFFF) : p.ink;
    final meta = out && !l.gone ? const Color(0xB8FFFFFF) : p.inkSoft;
    final jumbo = l.gone ? 0 : jumboCount(l.text);
    final tail = pos == GroupPos.bottom || pos == GroupPos.single;

    final metaRow = Row(mainAxisSize: MainAxisSize.min, children: [
      if (l.editedAt != null && !l.gone) Text('edited ', style: rw.type.caption.copyWith(color: jumbo > 0 ? p.inkSoft : meta)),
      Text(clockLabel(l.at), style: rw.type.caption.copyWith(color: jumbo > 0 ? p.inkSoft : meta)),
      if (out && !l.gone) ...[
        const SizedBox(width: 4),
        if (l.state == LineState.failed)
          Icon(Icons.error_rounded, size: 14, color: p.coral500, semanticLabel: 'Not sent')
        else
          Ticks(
            state: switch (l.state) {
              LineState.pending => TickState.pending,
              LineState.sent => TickState.sent,
              LineState.delivered => TickState.delivered,
              _ => TickState.read,
            },
            color: jumbo > 0 ? p.inkSoft : meta,
            readColor: jumbo > 0 ? p.tickRead : const Color(0xFFBFE3FF),
          ),
      ],
    ]);

    Widget content;
    if (l.gone) {
      content = Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 12, 6),
        child: Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.end, spacing: 8, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.block_rounded, size: 14, color: p.inkSoft),
            const SizedBox(width: 6),
            Text(W.gone, style: rw.type.body.copyWith(color: p.inkSoft, fontStyle: FontStyle.italic)),
          ]),
          metaRow,
        ]),
      );
    } else if (jumbo > 0) {
      content = Column(crossAxisAlignment: out ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
        Text(l.text.trim(), style: TextStyle(fontSize: const [0.0, 48.0, 40.0, 32.0][jumbo], height: 1.15, fontFamilyFallback: const ['Apple Color Emoji', 'Noto Color Emoji'])),
        metaRow,
      ]);
    } else {
      final spans = styledSpans(l.text, rw.type.body.copyWith(color: fg),
          link: out ? const Color(0xFFFFFFFF) : p.skyText,
          mono: rw.type.mono.copyWith(color: fg),
          highlight: query,
          mark: p.marigold100.withValues(alpha: 0.85));
      content = Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 12, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (l.forwarded)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text('Forwarded', style: rw.type.caption.copyWith(color: meta, fontStyle: FontStyle.italic)),
            ),
          if (hasQuote) _Quote(line: quoted, mineBubble: out, onTap: onQuoteTap),
          // Time and ticks float on the last line when it has room, else wrap to their own line (11.2).
          Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.end, spacing: 8, children: [
            Text.rich(TextSpan(children: spans)),
            metaRow,
          ]),
        ]),
      );
    }

    Widget bubble = jumbo > 0
        ? content
        : CustomPaint(
            painter: _BubblePainter(
              mine: out && !l.gone,
              pos: pos,
              tail: tail,
              face: l.gone ? p.paperSunken : p.bubbleIn,
              border: p.rule,
              from: p.bubbleOutFrom,
              to: p.bubbleOutTo,
            ),
            child: content,
          );

    bubble = AnimatedContainer(
      duration: const Duration(milliseconds: 450),
      decoration: ShapeDecoration(
        color: highlight ? p.marigold100.withValues(alpha: 0.6) : const Color(0x00000000),
        shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(Radii.lg + 4)),
      ),
      padding: const EdgeInsets.all(2),
      child: bubble,
    );

    final reactions = [if (l.myReaction != null) l.myReaction!, if (l.theirReaction != null) l.theirReaction!];

    final body = LayoutBuilder(builder: (context, box) {
      final maxW = math.min(560.0, box.maxWidth * 0.66);
      return Align(
        alignment: out ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxW),
          child: Column(crossAxisAlignment: out ? CrossAxisAlignment.end : CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            ?menu,
            GestureDetector(
              onDoubleTap: l.gone ? null : onDoubleTap,
              onSecondaryTap: onMenu,
              onLongPress: onMenu,
              onTap: l.state == LineState.failed ? onRetry : null,
              child: Stack(clipBehavior: Clip.none, children: [
                Padding(padding: EdgeInsets.only(bottom: reactions.isEmpty ? 0 : 14), child: bubble),
                if (reactions.isNotEmpty)
                  Positioned(
                    bottom: 0,
                    left: out ? null : 12,
                    right: out ? 12 : null,
                    child: _ReactionChip(key: ValueKey('reactions-${l.id}'), emoji: reactions),
                  ),
              ]),
            ),
          ]),
        ),
      );
    });
    return Semantics(
      label: l.gone ? W.gone : null,
      child: body,
    );
  }
}

/// Bubble shape (11.2): radius lg, 6 pt where bubbles of one group meet, a soft tail on the last of a group.
/// Outgoing faces show the window-anchored gradient (5.2.1).
class _BubblePainter extends CustomPainter {
  _BubblePainter({required this.mine, required this.pos, required this.tail, required this.face, required this.border, required this.from, required this.to});
  final bool mine, tail;
  final GroupPos pos;
  final Color face, border, from, to;

  Path shape(Size s) {
    const r = Radii.lg, tight = 6.0;
    final topSide = pos == GroupPos.middle || pos == GroupPos.bottom ? tight : r;
    final bottomSide = pos == GroupPos.top || pos == GroupPos.middle ? tight : (tail ? 4.0 : r);
    final rr = RRect.fromRectAndCorners(
      Offset.zero & s,
      topLeft: Radius.circular(mine ? r : topSide),
      topRight: Radius.circular(mine ? topSide : r),
      bottomLeft: Radius.circular(mine ? r : bottomSide),
      bottomRight: Radius.circular(mine ? bottomSide : r),
    );
    final path = Path()..addRRect(rr);
    if (tail) {
      // A small continuous curve leaving the bottom corner, part of the same path.
      final t = Path();
      if (mine) {
        t
          ..moveTo(s.width - 14, s.height)
          ..quadraticBezierTo(s.width, s.height, s.width + 5, s.height + 1)
          ..quadraticBezierTo(s.width, s.height - 4, s.width, s.height - 14)
          ..close();
      } else {
        t
          ..moveTo(14, s.height)
          ..quadraticBezierTo(0, s.height, -5, s.height + 1)
          ..quadraticBezierTo(0, s.height - 4, 0, s.height - 14)
          ..close();
      }
      return Path.combine(PathOperation.union, path, t);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = shape(size);
    if (mine) {
      final m = Matrix4.fromFloat64List(canvas.getTransform());
      final inv = Matrix4.tryInvert(m) ?? Matrix4.identity();
      final view = WidgetsBinding.instance.platformDispatcher.views.first;
      final top = MatrixUtils.transformPoint(inv, Offset.zero);
      final bottom = MatrixUtils.transformPoint(inv, Offset(0, view.physicalSize.height));
      canvas.drawPath(path, Paint()
        ..shader = LinearGradient(colors: [from, to], begin: Alignment.topCenter, end: Alignment.bottomCenter)
            .createShader(Rect.fromPoints(Offset(0, top.dy), Offset(size.width, math.max(bottom.dy, top.dy + 1)))));
      if (Grain.image != null) {
        canvas.save();
        canvas.clipPath(path);
        canvas.drawRect(Offset.zero & size, Paint()
          ..shader = ImageShader(Grain.image!, TileMode.repeated, TileMode.repeated, Matrix4.identity().storage)
          ..blendMode = BlendMode.overlay
          ..color = const Color.fromRGBO(0, 0, 0, 0.02));
        canvas.restore();
      }
    } else {
      canvas.drawPath(path.shift(const Offset(0, 1)), Paint()..color = border);
      canvas.drawPath(path, Paint()..color = face);
      canvas.drawPath(path, Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1);
    }
  }

  @override
  bool shouldRepaint(_BubblePainter o) => true; // the gradient depends on where the bubble is in the window
}

class _Quote extends StatelessWidget {
  const _Quote({required this.line, required this.mineBubble, this.onTap});
  final Line? line;
  final bool mineBubble;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    final gone = line == null || line!.gone;
    final fg = mineBubble ? const Color(0xFFFFFFFF) : p.ink;
    return GestureDetector(
      key: ValueKey('quote-${line?.id}'),
      onTap: gone ? null : onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        decoration: ShapeDecoration(
          color: mineBubble ? const Color(0x33FFFFFF) : p.sky50,
          shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: IntrinsicHeight(
          child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 3, decoration: ShapeDecoration(color: mineBubble ? const Color(0xFFFFFFFF) : p.sky500, shape: const StadiumBorder())),
            const SizedBox(width: 8),
            Flexible(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                if (!gone) Text(line!.mine ? 'You' : 'Them', style: rw.type.caption.copyWith(color: fg, fontWeight: FontWeight.w700)),
                Text(gone ? W.goneQuote : preview(line!.text), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: rw.type.callout.copyWith(color: fg.withValues(alpha: 0.85), fontStyle: gone ? FontStyle.italic : null)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ReactionChip extends StatelessWidget {
  const _ReactionChip({super.key, required this.emoji});
  final List<String> emoji;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.6, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.elasticOut,
      builder: (c, s, child) => Transform.scale(scale: s, child: child),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: ShapeDecoration(
          color: p.card,
          shape: StadiumBorder(side: BorderSide(color: p.rule)),
          shadows: [BoxShadow(color: p.ink.withValues(alpha: 0.08), blurRadius: 4, offset: const Offset(0, 1))],
        ),
        child: Text(emoji.join(' '), style: const TextStyle(fontSize: 13, fontFamilyFallback: ['Apple Color Emoji', 'Noto Color Emoji'])),
      ),
    );
  }
}

/// Reaction bar and actions (11.11, 11.23).
class _Menu extends StatelessWidget {
  const _Menu({
    required this.line,
    required this.canEdit,
    required this.canUnsend,
    required this.onReact,
    required this.onReply,
    required this.onCopy,
    required this.onEdit,
    required this.onDeleteForMe,
    required this.onUnsend,
  });
  final Line line;
  final bool canEdit, canUnsend;
  final ValueChanged<String> onReact;
  final VoidCallback onReply, onCopy, onEdit, onDeleteForMe, onUnsend;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    Widget item(String key, IconData icon, String label, VoidCallback onTap, {bool danger = false}) => GestureDetector(
          key: ValueKey('menu-$key'),
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 16, color: danger ? p.coralText : p.inkSoft),
              const SizedBox(width: 8),
              Text(label, style: rw.type.body.copyWith(color: danger ? p.coralText : p.ink)),
            ]),
          ),
        );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.92, end: 1),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutBack,
      builder: (c, s, child) => Transform.scale(scale: s, alignment: line.mine ? Alignment.bottomRight : Alignment.bottomLeft, child: child),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Container(
          decoration: ShapeDecoration(
            color: p.card,
            shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(Radii.md), side: BorderSide(color: p.rule)),
            shadows: [BoxShadow(color: p.ink.withValues(alpha: 0.12), blurRadius: 16, offset: const Offset(0, 6))],
          ),
          child: IntrinsicWidth(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              if (!line.gone)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    for (final e in reactionChoices)
                      GestureDetector(
                        key: ValueKey('react-$e'),
                        onTap: () => onReact(e),
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: line.myReaction == e ? ShapeDecoration(color: p.sky100, shape: const CircleBorder()) : null,
                          child: Text(e, style: const TextStyle(fontSize: 22, fontFamilyFallback: ['Apple Color Emoji', 'Noto Color Emoji'])),
                        ),
                      ),
                  ]),
                ),
              if (!line.gone) item('reply', Icons.reply_rounded, 'Reply', onReply),
              if (!line.gone) item('copy', Icons.copy_rounded, 'Copy', onCopy),
              if (canEdit) item('edit', Icons.edit_rounded, 'Edit', onEdit),
              item('delete-me', Icons.delete_outline_rounded, 'Delete for me', onDeleteForMe, danger: true),
              if (canUnsend) item('delete-all', Icons.delete_forever_rounded, 'Delete for everyone', onUnsend, danger: true),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Swipe right to reply (11.10): follows at 0.55× to 56 pt, then 0.2× to 80; past 56 the arrow pops and release replies.
class _SwipeToReply extends StatefulWidget {
  const _SwipeToReply({required this.child, required this.onReply, this.enabled = true});
  final Widget child;
  final VoidCallback onReply;
  final bool enabled;
  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply> with SingleTickerProviderStateMixin {
  double raw = 0;
  bool armed = false;
  late final AnimationController back = AnimationController(vsync: this, duration: const Duration(milliseconds: 300))
    ..addListener(() => setState(() => raw = raw * (1 - back.value)));

  static double follow(double d) => d <= 56 / 0.55 ? d * 0.55 : math.min(80, 56 + (d - 56 / 0.55) * 0.2);

  @override
  void dispose() {
    back.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final dx = follow(raw);
    final progress = (dx / 56).clamp(0.0, 1.0);
    return GestureDetector(
      onHorizontalDragUpdate: (d) {
        back.stop();
        setState(() {
          raw = math.max(0, raw + d.delta.dx);
          final now = follow(raw) >= 56;
          if (now && !armed) HapticFeedback.selectionClick();
          armed = now;
        });
      },
      onHorizontalDragEnd: (_) {
        if (armed) widget.onReply();
        armed = false;
        back.forward(from: 0);
      },
      child: Stack(alignment: Alignment.centerLeft, children: [
        Opacity(
          opacity: progress,
          child: Transform.scale(
            scale: 0.6 + 0.4 * progress + (armed ? 0.15 : 0),
            child: Icon(Icons.reply_rounded, size: 20, color: armed ? context.pal.skyText : context.pal.inkSoft),
          ),
        ),
        Transform.translate(offset: Offset(dx, 0), child: widget.child),
      ]),
    );
  }
}

class _ReplyBar extends StatelessWidget {
  const _ReplyBar({super.key, required this.title, required this.text, required this.edit, required this.onClose});
  final String title, text;
  final bool edit;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Row(children: [
        Container(width: 3, height: 34, decoration: ShapeDecoration(color: edit ? p.marigold500 : p.sky500, shape: const StadiumBorder())),
        const SizedBox(width: 10),
        Icon(edit ? Icons.edit_rounded : Icons.reply_rounded, size: 16, color: p.inkSoft),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: rw.type.caption.copyWith(color: edit ? p.marigoldText : p.skyText, fontWeight: FontWeight.w700)),
            Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: rw.type.callout),
          ]),
        ),
        _IconTap(key: const ValueKey('close-bar'), icon: Icons.close_rounded, label: 'Cancel', onTap: onClose),
      ]),
    );
  }
}

class _DatePill extends StatelessWidget {
  const _DatePill({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: ShapeDecoration(color: rw.p.card.withValues(alpha: 0.9), shape: StadiumBorder(side: BorderSide(color: rw.p.rule))),
          child: Text(label, style: rw.type.caption.copyWith(color: rw.p.ink)),
        ),
      ),
    );
  }
}

class _UnreadDivider extends StatelessWidget {
  const _UnreadDivider({required this.count});
  final int count;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    return Padding(
      key: const ValueKey('unread-divider'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 5),
        color: rw.p.sky50.withValues(alpha: 0.9),
        alignment: Alignment.center,
        child: Text('$count ${count == 1 ? W.unreadOne : W.unreadMany}', style: rw.type.caption.copyWith(color: paletteLight.skyText, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble({super.key, required this.visible});
  final bool visible;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: ShapeDecoration(color: p.bubbleIn, shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(Radii.lg), side: BorderSide(color: p.rule))),
      child: TypingDots(color: p.inkSoft, animate: visible),
    );
  }
}

class _JumpButton extends StatelessWidget {
  const _JumpButton({required this.visible, required this.count, required this.heart, required this.onTap});
  final bool visible, heart;
  final int count;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    return AnimatedScale(
      scale: visible ? 1 : 0.6,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutBack,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        child: IgnorePointer(
          ignoring: !visible,
          child: GestureDetector(
            key: const ValueKey('jump-latest'),
            onTap: onTap,
            child: Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 36,
                height: 36,
                decoration: ShapeDecoration(
                  color: p.card,
                  shape: CircleBorder(side: BorderSide(color: p.rule)),
                  shadows: [BoxShadow(color: p.ink.withValues(alpha: 0.12), blurRadius: 10, offset: const Offset(0, 3))],
                ),
                child: Icon(Icons.keyboard_arrow_down_rounded, color: p.ink, semanticLabel: 'Jump to latest'),
              ),
              if (count > 0)
                Positioned(
                  top: -6,
                  right: -6,
                  child: Container(
                    key: const ValueKey('jump-count'),
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: ShapeDecoration(color: p.primary, shape: const StadiumBorder()),
                    child: Text('$count', style: rw.type.caption.copyWith(color: const Color(0xFFFFFFFF), fontWeight: FontWeight.w700)),
                  ),
                ),
              if (heart && count == 0)
                Positioned(top: -3, right: -3, child: Container(width: 10, height: 10, decoration: ShapeDecoration(color: p.bubblegum500, shape: const CircleBorder()))),
            ]),
          ),
        ),
      ),
    );
  }
}

class _UndoBar extends StatelessWidget {
  const _UndoBar({required this.onUndo});
  final VoidCallback onUndo;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: ShapeDecoration(color: paletteDark.card, shape: const StadiumBorder()),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text('Deleted', style: rw.type.body.copyWith(color: paletteDark.ink)),
        const SizedBox(width: 12),
        GestureDetector(
          key: const ValueKey('undo'),
          onTap: onUndo,
          child: Padding(padding: const EdgeInsets.all(4), child: Text('Undo', style: rw.type.bodyEmph.copyWith(color: paletteDark.skyText))),
        ),
      ]),
    );
  }
}

/// The default wallpaper (12.3): a faint doodle pattern of study things (stars, paper planes, tiny formulas).
class _Doodles extends StatelessWidget {
  const _Doodles();
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _DoodlePainter(context.pal.ink.withValues(alpha: 0.05)));
}

class _DoodlePainter extends CustomPainter {
  _DoodlePainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const tile = 140.0;
    for (var y = 0.0; y < size.height + tile; y += tile) {
      for (var x = 0.0; x < size.width + tile; x += tile) {
        final odd = ((x + y) / tile).round().isOdd;
        canvas.save();
        canvas.translate(x, y);
        // Star.
        final star = Path();
        for (var k = 0; k < 10; k++) {
          final r = k.isEven ? 9.0 : 4.0;
          final a = -math.pi / 2 + k * math.pi / 5;
          final pt = Offset(24 + r * math.cos(a), 26 + r * math.sin(a));
          k == 0 ? star.moveTo(pt.dx, pt.dy) : star.lineTo(pt.dx, pt.dy);
        }
        canvas.drawPath(star..close(), paint);
        // Paper plane.
        canvas.drawPath(Path()
          ..moveTo(78, 30)
          ..lineTo(104, 20)
          ..lineTo(90, 44)
          ..lineTo(86, 34)
          ..close(), paint);
        // Little wave and a circle, alternating with a squiggly integral sign.
        if (odd) {
          canvas.drawPath(Path()
            ..moveTo(20, 96)
            ..cubicTo(30, 84, 40, 108, 50, 96)
            ..cubicTo(60, 84, 70, 108, 80, 96), paint);
        } else {
          canvas.drawPath(Path()
            ..moveTo(36, 112)
            ..cubicTo(30, 116, 28, 108, 34, 100)
            ..cubicTo(40, 90, 36, 80, 42, 76)
            ..cubicTo(48, 72, 50, 78, 46, 80), paint);
        }
        canvas.drawCircle(const Offset(112, 96), 6, paint);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_DoodlePainter o) => o.color != color;
}

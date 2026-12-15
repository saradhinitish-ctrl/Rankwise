import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' show Icons, TextField, InputDecoration, InputBorder, Material, MaterialType, TextInputAction;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design/tokens.g.dart';
import '../../margin/text_shape.dart';
import '../../margin/media_kit.dart';
import '../../margin/link_preview.dart';
import '../../margin/thread.dart';
import '../../margin/words.g.dart';
import '../theme.dart';
import '../widgets/bubble.dart' show Ticks, TickState;
import 'together_view.dart';
import '../widgets/page_turn.dart' show SettleIn;
import 'desk_art.dart';
import 'doodle_pad.dart';
import 'looks.dart';
import 'media_view.dart';

const reactionChoices = ['👍', '😂', '😮', '😢', '🙏', '❤️'];

/// One extra entry in a line's menu.
class LineAction {
  const LineAction({required this.key, required this.icon, required this.label, required this.onTap});
  final String key, label;
  final IconData icon;
  final VoidCallback onTap;
}

/// The two-person conversation (section 11, 12): header, list, composer. Lives inside the Practice window (12.4).
class ThreadView extends StatefulWidget {
  const ThreadView({
    super.key,
    required this.thread,
    required this.name,
    this.subtitle,
    this.theirTyping,
    this.onLock,
    this.onDevices,
    this.onDesk,
    this.clock,
    this.safetySeed = 'rankwise',
    this.onCall,
    this.linkPreviews,
    this.headerExtras,
    this.lineActions,
  });
  final Thread thread;

  /// Small cues beside the title (the lamp, the study pulse, the countdown), and the keepsakes button.
  final Widget? headerExtras;

  /// More entries for a line's menu (Highlight), given the line.
  final List<LineAction> Function(Line line)? lineActions;
  final String name;

  /// Presence line from the signals layer ("online", "last seen …", "Connecting…").
  final ValueListenable<String>? subtitle;
  final ValueListenable<bool>? theirTyping;
  final VoidCallback? onLock;

  /// Opens the device list (10.2); hidden when null.
  final VoidCallback? onDevices;

  /// Opens the shared desk: rough work, study music and targets.
  final VoidCallback? onDesk;
  final DateTime Function()? clock;

  /// Picks the avatar gradient (12.1: chosen from the safety code).
  final String safetySeed;

  /// Starts a voice (false) or video (true) call (15); the call buttons are hidden when null.
  final void Function(bool video)? onCall;

  /// Makes link previews on this device (11.17); null turns them off.
  final Future<LinkPreview?> Function(String url)? linkPreviews;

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

  /// Which pin the pinned strip shows (11.19); a tap jumps to it and moves on to the next.
  int pinIndex = 0;

  /// Link preview for the composer (11.17): fetched by this device after typing pauses; a dismissed link stays off.
  LinkPreview? draftPreview;
  String? _previewFor, _previewOff;
  bool previewLoading = false;
  Timer? _previewTimer;

  /// Fetches previews; replaceable in tests. Null turns previews off.
  Future<LinkPreview?> Function(String url)? get previewFetcher => widget.linkPreviews;

  void _watchLink(String text) {
    final url = previewFetcher == null ? null : firstLink(text);
    if (url == _previewFor || (url != null && url == _previewOff)) return;
    _previewTimer?.cancel();
    if (url == null) {
      if (draftPreview != null || previewLoading) {
        setState(() {
          draftPreview = null;
          previewLoading = false;
          _previewFor = null;
        });
      }
      return;
    }
    _previewTimer = Timer(const Duration(milliseconds: 600), () async {
      setState(() {
        _previewFor = url;
        previewLoading = true;
        draftPreview = null;
      });
      final pv = await previewFetcher!(url);
      if (!mounted || _previewFor != url) return;
      setState(() {
        previewLoading = false;
        draftPreview = pv;
      });
    });
  }

  void _dropPreview() {
    setState(() {
      _previewOff = _previewFor;
      _previewFor = null;
      draftPreview = null;
      previewLoading = false;
    });
  }

  /// The scheduled list above the composer is open (11.27).
  bool scheduledOpen = false;

  /// Right-click or long-press the stamp: "Send later" with quick picks (11.27).
  Future<void> _sendLater() async {
    HapticFeedback.mediumImpact();
    final now = (widget.clock ?? DateTime.now)();
    final at = await showSendLater(context, now);
    if (at == null || !mounted) return;
    final text = field.text.trimRight();
    if (text.trim().isEmpty) return;
    t.schedule(text, at, replyTo: replyTo?.id);
    field.clear();
    t.setDraft('');
    setState(() {
      replyTo = null;
      draftPreview = null;
      _previewFor = null;
    });
  }

  /// The line whose Info card is open (own lines: sent, delivered, read times).
  String? infoFor;

  /// Search shows only starred lines (11.19: the starred list).
  bool starredOnly = false;
  String? highlightId, firstUnreadId, menuFor;
  int unreadAtOpen = 0, newWhileUp = 0;
  bool searching = false, showJump = false, heartDot = false;
  List<String> hits = const [];
  int hitIndex = 0;
  ({String id, Timer timer})? undo;
  Timer? _seenTimer, _highlightTimer;
  int _lastCount = 0;

  /// Lines that arrived while the view is open: they play their entrance once (5.8 send / receive).
  final Set<String> _fresh = {};
  final Set<String> _known = {};

  /// Her lines that arrived while "writing" was showing: the pencil hands over to the note (5.8 typing).
  final Set<String> _fromPencil = {};
  bool _pencilShown = false;
  String? _newestMineId;

  /// The day of the topmost note, floating at the top while scrolling (5.8 date chip).
  final ValueNotifier<String?> _floatDate = ValueNotifier(null);
  final ValueNotifier<bool> _floatShown = ValueNotifier(false);
  Timer? _floatTimer;

  /// The unread divider fades away 2 s after you reach the bottom (5.8).
  bool _dividerGone = false;
  Timer? _dividerTimer;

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
    _known.addAll(t.lines.map((l) => l.id));
    t.addListener(_changed);
    scroll.addListener(_scrolled);
    widget.theirTyping?.addListener(_rebuild);
    widget.subtitle?.addListener(_rebuild);
    WidgetsBinding.instance.addPostFrameCallback((_) => _settled = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (firstUnreadId != null) _scrollTo(firstUnreadId!, highlight: false, alignment: 0.3);
      _scheduleSeen();
      _scheduleDividerFade();
    });
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    t.removeListener(_changed);
    widget.theirTyping?.removeListener(_rebuild);
    widget.subtitle?.removeListener(_rebuild);
    _seenTimer?.cancel();
    _highlightTimer?.cancel();
    _floatTimer?.cancel();
    _dividerTimer?.cancel();
    _floatDate.dispose();
    _floatShown.dispose();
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
    // Whatever was not on the page before plays its entrance: new lines, and a line brought back by Undo.
    for (final l in t.lines) {
      // Off screen (scrolled up), a line just takes its place: its entrance would play later, out of context.
      if (_known.add(l.id) && atBottom) {
        _fresh.add(l.id);
        if (!l.mine && _pencilShown) _fromPencil.add(l.id);
      }
    }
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
    _scheduleDividerFade();
    _floatTopDate();
  }

  void _scheduleDividerFade() {
    if (_dividerGone || unreadAtOpen == 0 || !atBottom || _dividerTimer != null) return;
    _dividerTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _dividerGone = true);
    });
  }

  /// Shows the day of the topmost note on screen while the list moves, and fades it 1.2 s after it stops.
  void _floatTopDate() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || atBottom) {
      _floatShown.value = false;
      return;
    }
    String? topId;
    var topY = double.infinity;
    for (final e in _keys.entries) {
      final r = e.value.currentContext?.findRenderObject() as RenderBox?;
      if (r == null || !r.attached) continue;
      final y = r.localToGlobal(Offset.zero, ancestor: box).dy;
      final bottom = y + r.size.height;
      if (bottom > 80 && y < topY) {
        topY = y;
        topId = e.key;
      }
    }
    final l = topId == null ? null : t.byId(topId);
    if (l == null) return;
    _floatDate.value = dayLabel(l.at, now);
    _floatShown.value = true;
    _floatTimer?.cancel();
    _floatTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) _floatShown.value = false;
    });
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
      final pv = draftPreview != null && text.contains(draftPreview!.url.replaceFirst('https://', '')) ? draftPreview : null;
      t.send(text.trimRight(), replyTo: replyTo?.id, preview: pv);
      _previewTimer?.cancel();
      draftPreview = null;
      previewLoading = false;
      _previewFor = null;
      HapticFeedback.lightImpact(); // the stamp coming down (5.11)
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
      infoFor = null;
      if (searching) {
        searching = false;
        starredOnly = false;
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

  /// Lines being erased for everyone: the note folds away, then it is gone on every device with no trace.
  final Set<String> _erasing = {};
  static const eraseTime = Duration(milliseconds: 340);

  void eraseForAll(Line l) {
    HapticFeedback.mediumImpact();
    setState(() {
      menuFor = null;
      _erasing.add(l.id);
    });
    Timer(eraseTime, () {
      _erasing.remove(l.id);
      t.unsend(l.id);
      if (mounted) setState(() {});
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
      final s = q.trim().toLowerCase();
      hits = starredOnly
          ? [for (final l in t.starred.reversed) if (s.isEmpty || l.text.toLowerCase().contains(s)) l.id]
          : t.search(q);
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
        field.value = TextEditingValue(
          text: v.text.replaceRange(s.start, s.end, '\n'),
          selection: TextSelection.collapsed(offset: s.start + 1),
        );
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
  //
  // The look (REPORT.md, Room redesign): notes on a kraft board. Hers are cream laid paper, mine dark card,
  // each torn a little differently, tilted a degree or so, some taped down; times are date-stamped; the
  // composer is a slip of paper and sending is a rubber stamp.

  @override
  Widget build(BuildContext context) {
    final ls = t.lines;
    final typing = widget.theirTyping?.value ?? false;
    _pencilShown = typing && atBottom;
    _newestMineId = null;
    for (var i = ls.length - 1; i >= 0; i--) {
      if (ls[i].mine) {
        _newestMineId = ls[i].id;
        break;
      }
    }

    // Only the plan of the list is made here (cheap); each note is built when it scrolls into view, so a long
    // history and a typing signal don't rebuild every note on every change.
    final rows = <Widget Function()>[];
    for (var i = ls.length - 1; i >= 0; i--) {
      final l = ls[i];
      final at = i;
      rows.add(() => _row(context, ls, at));
      if (l.id == firstUnreadId && unreadAtOpen > 0) rows.add(() => _UnreadDivider(count: unreadAtOpen, gone: _dividerGone));
      if (startsDay(ls, i)) rows.add(() => _DateTape(label: dayLabel(l.at, now)));
    }

    final list = ListView.builder(
      key: const ValueKey('thread-list'),
      controller: scroll,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
      itemCount: rows.length + 1,
      itemBuilder: (c, i) {
        if (i == 0) {
          // Reserved footer: "writing" appears here without moving anything above it (11.12).
          return SizedBox(
            height: 40,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: _Writing(key: const ValueKey('typing-bubble'), visible: typing && atBottom, handedOver: _fromPencil.isNotEmpty),
            ),
          );
        }
        return rows[i - 1]();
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
        SingleActivator(LogicalKeyboardKey.keyV, meta: true, shift: true): _RecordIntent(),
        SingleActivator(LogicalKeyboardKey.keyC, meta: true, shift: true): _CallIntent(false),
        SingleActivator(LogicalKeyboardKey.keyX, meta: true, shift: true): _CallIntent(true),
      },
      child: Actions(
        actions: {
          _SearchIntent: CallbackAction<_SearchIntent>(onInvoke: (_) => setState(() => searching = true)),
          _JumpIntent: CallbackAction<_JumpIntent>(onInvoke: (_) => jumpToLatest()),
          _LockIntent: CallbackAction<_LockIntent>(onInvoke: (_) => widget.onLock?.call()),
          _CancelIntent: CallbackAction<_CancelIntent>(onInvoke: (_) => cancelBars()),
          _RecordIntent: CallbackAction<_RecordIntent>(onInvoke: (_) {
            final kit = MediaScope.of(context);
            if (kit?.recorder != null && !recording) setState(() => recording = true);
            return null;
          }),
          _CallIntent: CallbackAction<_CallIntent>(onInvoke: (i) => widget.onCall?.call(i.video)),
        },
        child: Focus(
          autofocus: true,
          child: LayoutBuilder(builder: (context, box) {
          // A wide window stages the notes inside the look's set (a doorway, a window, a centred stage).
          final stage = context.desk.paper ? EdgeInsets.zero : Looks.stage(context.desk.look, box.biggest);
          return Stack(
            children: [
              const Positioned.fill(child: DeskBoard()),
              Padding(
                padding: stage,
                child: Column(
                children: [
                  const SizedBox(height: 72),
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onTap: menuFor == null ? null : () => setState(() => menuFor = null),
                            child: list,
                          ),
                        ),
                        Positioned(
                          left: 14,
                          right: 14,
                          top: 4,
                          child: AnimatedSize(
                            duration: const Duration(milliseconds: 260),
                            curve: SpringCurve(Motion.layout),
                            alignment: Alignment.topCenter,
                            child: t.pinned.isEmpty || searching
                                ? const SizedBox(width: double.infinity)
                                : _PinStrip(
                                    lines: t.pinned,
                                    index: pinIndex,
                                    otherName: widget.name,
                                    onTap: () {
                                      final ps = t.pinned;
                                      _scrollTo(ps[pinIndex % ps.length].id);
                                      setState(() => pinIndex = (pinIndex + 1) % ps.length);
                                    },
                                    onUnpin: () {
                                      final ps = t.pinned;
                                      t.pin(ps[pinIndex % ps.length].id, false);
                                      setState(() => pinIndex = 0);
                                    },
                                  ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 6,
                          child: IgnorePointer(child: _FloatingDate(date: _floatDate, shown: _floatShown)),
                        ),
                        Positioned(
                          right: 18,
                          bottom: 8,
                          child: _JumpButton(visible: showJump || newWhileUp > 0, count: newWhileUp, dot: heartDot, onTap: jumpToLatest),
                        ),
                        if (undo != null)
                          Positioned(left: 0, right: 0, bottom: 10, child: Center(child: _UndoBar(onUndo: undoDelete))),
                        if (infoFor != null && t.byId(infoFor!) != null)
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => setState(() => infoFor = null),
                              child: Center(child: _InfoCard(line: t.byId(infoFor!)!, onClose: () => setState(() => infoFor = null))),
                            ),
                          ),
                      ],
                    ),
                  ),
                  // Pointer moves reach here even after the held mic gives way to the recorder bar.
                  Listener(onPointerMove: _holdMove, onPointerUp: _holdEnd, onPointerCancel: _holdEnd, child: _composer(context)),
                ],
              ),
              ),
              Positioned(left: stage.left, right: stage.right, top: 0, child: _header(context)),
              // The look's lens: grain, vignette and the scene fading up on opening. Nothing on the paper desk.
              const Positioned.fill(child: LookVeil()),
            ],
          );
          }),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final typing = widget.theirTyping?.value ?? false;
    final sub = typing ? 'typing…' : (widget.subtitle?.value ?? '');
    final initial = widget.name.trim().isEmpty ? '·' : widget.name.trim().characters.first.toUpperCase();

    final Widget content = searching
        ? Row(
            children: [
              Icon(Icons.search_rounded, size: 20, color: p.icon),
              const SizedBox(width: 10),
              Expanded(
                child: Material(
                  type: MaterialType.transparency,
                  child: TextField(
                    key: const ValueKey('search-field'),
                    controller: searchField,
                    autofocus: true,
                    style: type.small.copyWith(fontSize: 17),
                    cursorColor: p.rust,
                    enableSuggestions: false,
                    autocorrect: false,
                    enableIMEPersonalizedLearning: false,
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: W.searchHint,
                      hintStyle: type.italic.copyWith(color: p.pencil),
                    ),
                    onChanged: runSearch,
                    onSubmitted: (_) => stepSearch(1),
                  ),
                ),
              ),
              Text(
                hits.isEmpty ? (searchField.text.isEmpty && !starredOnly ? '' : (starredOnly ? 'None starred' : 'No results')) : '${hitIndex + 1} of ${hits.length}',
                key: const ValueKey('search-count'),
                style: type.script.copyWith(fontSize: type.penAt(19)),
              ),
              _IconTap(
                key: const ValueKey('starred-only'),
                icon: starredOnly ? Icons.star_rounded : Icons.star_outline_rounded,
                label: starredOnly ? 'All' : 'Starred',
                onTap: () {
                  starredOnly = !starredOnly;
                  runSearch(searchField.text);
                },
              ),
              _IconTap(icon: Icons.keyboard_arrow_up_rounded, label: 'Older', onTap: () => stepSearch(1)),
              _IconTap(icon: Icons.keyboard_arrow_down_rounded, label: 'Newer', onTap: () => stepSearch(-1)),
              _IconTap(icon: Icons.close_rounded, label: 'Close search', onTap: cancelBars),
            ],
          )
        : p.look == 5
            ? _parlourHeader(context, sub, typing)
            : Row(
            children: [
              Polaroid(initial: initial),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(widget.name, style: type.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
                      layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, ?cur]),
                      child: Text(sub, key: ValueKey(sub), style: type.script.copyWith(fontFamily: p.labelFont, fontSize: p.labelFont != null ? 11 : type.penAt(20), color: typing ? p.pencil : p.script)),
                    ),
                  ],
                ),
              ),
              ?widget.headerExtras,
              if (widget.onCall != null) ...[
                _IconTap(key: const ValueKey('voice-call'), icon: Icons.headphones_outlined, label: 'Voice session', onTap: () => widget.onCall!(false)),
                _IconTap(key: const ValueKey('video-call'), icon: Icons.videocam_outlined, label: 'Video session', onTap: () => widget.onCall!(true)),
              ],
              if (widget.onDesk != null) _IconTap(key: const ValueKey('desk'), icon: Icons.auto_stories_outlined, label: 'Desk', onTap: widget.onDesk),
              _IconTap(key: const ValueKey('looks'), icon: Icons.auto_awesome_outlined, label: 'Looks', onTap: () => showLooks(context)),
              if (widget.onDevices != null) _IconTap(key: const ValueKey('devices'), icon: Icons.devices_rounded, label: 'Devices', onTap: widget.onDevices),
              _IconTap(key: const ValueKey('open-search'), icon: Icons.search_rounded, label: 'Search', onTap: () => setState(() => searching = true)),
              const SizedBox(width: 2),
              _IconTap(key: const ValueKey('lock'), icon: Icons.lock_outline_rounded, label: 'Lock', onTap: widget.onLock),
            ],
          );

    return TornStrip(
      child: SizedBox(
        height: 80,
        // Opening and closing search swaps the header's contents with a short settle, not a cut.
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 10, 12),
          child: SettleIn(key: ValueKey('header-$searching'), play: _settled, from: Offset(0, searching ? -6 : 6), duration: const Duration(milliseconds: 220), child: content),
        ),
      ),
    );
  }

  /// True after the first frame: things that appear later settle in; what is there when the chat opens just shows.
  bool _settled = false;

  /// Sugar Parlour's header, shot square-on: the title centred in spaced capitals under the awning, the chooser and
  /// search on the left, everything else on the right.
  Widget _parlourHeader(BuildContext context, String sub, bool typing) {
    final p = context.desk;
    final type = context.deskType;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        children: [
          _IconTap(key: const ValueKey('looks'), icon: Icons.auto_awesome_outlined, label: 'Looks', onTap: () => showLooks(context)),
          _IconTap(key: const ValueKey('open-search'), icon: Icons.search_rounded, label: 'Search', onTap: () => setState(() => searching = true)),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.name.toUpperCase(), style: type.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
                const SizedBox(height: 3),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
                  child: Text(sub, key: ValueKey(sub), style: type.script.copyWith(fontSize: type.penAt(17), color: typing ? p.pencil : p.script)),
                ),
              ],
            ),
          ),
          ?widget.headerExtras,
          if (widget.onCall != null) ...[
            _IconTap(key: const ValueKey('voice-call'), icon: Icons.headphones_outlined, label: 'Voice session', onTap: () => widget.onCall!(false)),
            _IconTap(key: const ValueKey('video-call'), icon: Icons.videocam_outlined, label: 'Video session', onTap: () => widget.onCall!(true)),
          ],
          if (widget.onDesk != null) _IconTap(key: const ValueKey('desk'), icon: Icons.auto_stories_outlined, label: 'Desk', onTap: widget.onDesk),
          if (widget.onDevices != null) _IconTap(key: const ValueKey('devices'), icon: Icons.devices_rounded, label: 'Devices', onTap: widget.onDevices),
          _IconTap(key: const ValueKey('lock'), icon: Icons.lock_outline_rounded, label: 'Lock', onTap: widget.onLock),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, List<Line> ls, int i) {
    final l = ls[i];
    if (l.isNote) {
      return Padding(
        key: ValueKey('row-${l.id}'),
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Center(child: switch (l.call!['k']) { 'dm' => _TimerNote(line: l), 'ss' => CaptureNote(line: l), _ => _CallNote(line: l, onCall: widget.onCall) }),
      );
    }
    final key = _keys.putIfAbsent(l.id, () => GlobalKey());
    final pos = groupPos(ls, i);
    final quoted = l.replyTo == null ? null : t.byId(l.replyTo!);
    final hlQuery = searching && hits.isNotEmpty ? searchField.text : null;
    final fresh = _fresh.remove(l.id);
    final starts = pos == GroupPos.top || pos == GroupPos.single;
    return Padding(
      key: ValueKey('row-${l.id}'),
      padding: EdgeInsets.only(top: starts ? 16 : 6),
      child: _Erase(
        on: _erasing.contains(l.id),
        mine: l.mine,
        child: _Arrive(
        fresh: fresh,
        mine: l.mine,
        fromPencil: _fromPencil.remove(l.id),
        child: _SwipeToReply(
          enabled: !l.gone,
          onReply: () => startReply(l),
          child: _LineRow(
            key: key,
            line: l,
            pos: pos,
            quoted: quoted,
            otherName: widget.name,
            hasQuote: l.replyTo != null && !t.wasErased(l.replyTo!),
            newestMine: l.id == _newestMineId,
            highlight: highlightId == l.id,
            query: hlQuery,
            menuOpen: menuFor == l.id,
            onQuoteTap: quoted == null || quoted.gone ? null : () => _scrollTo(quoted.id),
            onDoubleTap: () {
              HapticFeedback.selectionClick();
              t.react(l.id, quickReaction);
            },
            onMenu: () {
              if (menuFor != l.id) HapticFeedback.mediumImpact(); // the note lifts off the board (5.11)
              setState(() => menuFor = menuFor == l.id ? null : l.id);
            },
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
                    onUnsend: () => eraseForAll(l),
                    pinned: t.isPinned(l.id),
                    onPin: () {
                      HapticFeedback.selectionClick();
                      t.pin(l.id, !t.isPinned(l.id));
                      setState(() => menuFor = null);
                    },
                    onStar: () {
                      HapticFeedback.selectionClick();
                      t.star(l.id, !l.starred);
                      setState(() => menuFor = null);
                    },
                    onForward: () {
                      HapticFeedback.lightImpact();
                      t.forward(l.id);
                      setState(() => menuFor = null);
                      jumpToLatest();
                    },
                    onInfo: () {
                      setState(() {
                        menuFor = null;
                        infoFor = l.id;
                      });
                    },
                    extra: [
                      for (final a in widget.lineActions?.call(l) ?? const <LineAction>[])
                        LineAction(key: a.key, icon: a.icon, label: a.label, onTap: () {
                          HapticFeedback.selectionClick();
                          a.onTap();
                          setState(() => menuFor = null);
                        }),
                    ],
                  )
                : null,
          ),
        ),
      ),
      ),
    );
  }

  bool recording = false;

  /// Hold-to-record (5.8): the mic is held down; where the finger went down, and how far it has moved since.
  bool held = false;
  Offset _holdFrom = Offset.zero, _holdDrag = Offset.zero;
  final _recorder = GlobalKey<RecorderBarState>();

  void holdStart(Offset at) {
    HapticFeedback.mediumImpact();
    setState(() {
      recording = true;
      held = true;
      _holdFrom = at;
      _holdDrag = Offset.zero;
    });
  }

  void _holdMove(PointerMoveEvent e) {
    if (!held) return;
    final d = e.position - _holdFrom;
    if (d.dx <= -RecorderBar.cancelAt) {
      HapticFeedback.heavyImpact();
      setState(() => held = false);
      unawaited(_recorder.currentState?.cancel().catchError((_) {}));
      return;
    }
    if (d.dy <= -RecorderBar.lockAt) {
      HapticFeedback.selectionClick(); // the padlock clicks shut: recording carries on hands-free
      setState(() => held = false);
      return;
    }
    setState(() => _holdDrag = d);
  }

  void _holdEnd(PointerEvent e) {
    if (!held) return;
    setState(() => held = false);
    unawaited(_recorder.currentState?.stopAndSend().catchError((_) {}));
  }

  Future<void> attach(MediaKit kit) async {
    final pick = kit.pick;
    if (pick == null) return;
    final items = await pick();
    if (!mounted) return;
    await showAttach(context, kit, items);
  }

  Widget _composer(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final hasText = field.text.trim().isNotEmpty;
    final colon = RegExp(r'(?:^|\s):([a-z_]{2,})$').firstMatch(field.text);
    final suggestions = colon == null ? const <MapEntry<String, String>>[] : emojiSuggestions(colon.group(1)!);
    final len = field.text.length;
    final bar = replyTo != null || editing != null;
    final kit = MediaScope.of(context);
    if (kit != null && recording) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: SettleIn(
            key: const ValueKey('recorder-in'),
            from: const Offset(0, 10),
            duration: const Duration(milliseconds: 220),
            child: RecorderBar(
            key: _recorder,
            kit: kit,
            held: held,
            drag: _holdDrag,
            onClose: () => setState(() {
              recording = false;
              held = false;
            }),
          ),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (suggestions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 10, bottom: 10),
                child: Wrap(
                  spacing: 12,
                  children: [
                    for (final (i, s) in suggestions.indexed)
                      GestureDetector(
                        key: ValueKey('emoji-${s.key}'),
                        onTap: () {
                          final text = field.text.replaceRange(colon!.start + (colon.group(0)!.startsWith(':') ? 0 : 1), field.text.length, s.value);
                          field.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
                          setState(() {});
                        },
                        child: _PopIn(
                          delay: Duration(milliseconds: 18 * i),
                          rise: 6,
                          child: DieCut(
                            angle: tiltOf(s.key) * 3,
                            child: Text(s.value, style: type.emoji.copyWith(fontSize: 24)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (kit != null && editing == null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6, right: 4),
                    child: _IconTap(key: const ValueKey('attach'), icon: Icons.attach_file_rounded, label: 'Attach', onTap: () => attach(kit)),
                  ),
                if (kit != null && editing == null && !hasText)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6, right: 4),
                    child: _IconTap(key: const ValueKey('doodle'), icon: Icons.gesture_rounded, label: 'Doodle', onTap: () => showDoodle(context, kit)),
                  ),
                Expanded(
                  child: Transform.rotate(
                    angle: p.paper ? -0.5 * math.pi / 180 : 0,
                    child: PaperSlip(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedSize(
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.bottomCenter,
                            child: bar
                                ? _ReplyBar(
                                    key: const ValueKey('reply-bar'),
                                    title: editing != null ? 'Editing' : (replyTo!.mine ? 'You' : widget.name),
                                    text: preview((editing ?? replyTo)!.text),
                                    edit: editing != null,
                                    onClose: cancelBars,
                                  )
                                : const SizedBox(width: double.infinity),
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.bottomCenter,
                            child: t.scheduled.isEmpty
                                ? const SizedBox(width: double.infinity)
                                : _ScheduledBar(
                                    key: const ValueKey('scheduled-bar'),
                                    items: t.scheduled,
                                    open: scheduledOpen,
                                    onToggle: () => setState(() => scheduledOpen = !scheduledOpen),
                                    onSendNow: (id) => t.sendScheduledNow(id),
                                    onDelete: (id) => t.unschedule(id),
                                  ),
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.bottomCenter,
                            child: editing == null && (previewLoading || draftPreview != null)
                                ? Padding(
                                    padding: const EdgeInsets.fromLTRB(12, 8, 8, 0),
                                    child: _PreviewCard(
                                      key: const ValueKey('draft-preview'),
                                      preview: draftPreview,
                                      loading: previewLoading,
                                      color: p.ink,
                                      onClose: _dropPreview,
                                    ),
                                  )
                                : const SizedBox(width: double.infinity),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 2, 10, 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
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
                                        style: type.text.copyWith(color: p.night ? p.mineInk : p.herInk),
                                        cursorColor: p.rust,
                                        cursorWidth: 1.6,
                                        enableIMEPersonalizedLearning: false,
                                        decoration: InputDecoration(
                                          border: InputBorder.none,
                                          contentPadding: const EdgeInsets.symmetric(vertical: 12),
                                          isDense: true,
                                          hintText: W.placeholder,
                                          hintStyle: type.italic.copyWith(color: p.pencil.withValues(alpha: 0.85)),
                                        ),
                                        onChanged: (v) {
                                          t.setDraft(v);
                                          _watchLink(v);
                                          setState(() {});
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                                if (len >= ThreadRules.counterFrom)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 8, bottom: 12),
                                    child: StampText('${ThreadRules.maxLength - len}', color: len > ThreadRules.maxLength - 50 ? p.rust : p.pencil, seed: len),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                if (kit != null && kit.recorder != null && !hasText && editing == null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6, right: 6),
                    // Tap to record hands-free (review before sending), or hold to talk and let go to send.
                    child: GestureDetector(
                      onLongPressStart: (d) => holdStart(d.globalPosition),
                      child: _IconTap(key: const ValueKey('mic'), icon: Icons.mic_none_rounded, label: 'Record a voice note', onTap: () => setState(() => recording = true)),
                    ),
                  ),
                // The rubber stamp: inked when there is something to send, resting and faded otherwise.
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: GestureDetector(
                    onLongPress: hasText && editing == null ? _sendLater : null,
                    onSecondaryTap: hasText && editing == null ? _sendLater : null,
                    child: RubberStamp(
                    key: ValueKey(hasText ? 'send' : 'send-idle'),
                    icon: editing != null && hasText ? Icons.check_rounded : Icons.arrow_upward_rounded,
                    inked: hasText,
                    onPressed: hasText ? send : fieldFocus.requestFocus,
                    semanticLabel: hasText ? 'Send' : 'Write',
                  ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The reaction a double tap leaves (11.11). A plain thumbs-up: the Room stays neutral at a glance.
const quickReaction = '👍';

class _SearchIntent extends Intent {
  const _SearchIntent();
}

class _JumpIntent extends Intent {
  const _JumpIntent();
}

class _LockIntent extends Intent {
  const _LockIntent();
}

class _RecordIntent extends Intent {
  const _RecordIntent();
}

class _CallIntent extends Intent {
  const _CallIntent(this.video);
  final bool video;
}

class _CancelIntent extends Intent {
  const _CancelIntent();
}

bool _still(BuildContext context) => context.rw.access.reduceMotion;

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
      child: Padding(padding: const EdgeInsets.all(8), child: Icon(icon, size: 22, color: context.desk.icon)),
    ),
  );
}

/// Delete for everyone (5.8): the note folds up and fades as it lifts away, and the rows below close the gap.
class _Erase extends StatelessWidget {
  const _Erase({required this.on, required this.mine, required this.child});
  final bool on, mine;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!on) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: ThreadViewState.eraseTime,
      curve: Curves.easeInCubic,
      child: child,
      builder: (c, v, child) => ClipRect(
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: 1 - v,
          child: Opacity(
            opacity: (1 - v * 1.4).clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset((mine ? 1 : -1) * 18 * v, -10 * v),
              child: Transform.rotate(angle: (mine ? 1 : -1) * 0.08 * v, child: Transform.scale(scale: 1 - 0.18 * v, child: child)),
            ),
          ),
        ),
      ),
    );
  }
}

/// A note that arrived while the view is open is laid on the page (5.8): hers drops from a little above, turned a
/// few degrees more, and settles on `receive`; mine slides up out of the slip on `send` and settles to its tilt.
/// Under Reduce Motion both only fade.
class _Arrive extends StatefulWidget {
  const _Arrive({required this.fresh, required this.mine, required this.child, this.fromPencil = false});
  final bool fresh, mine, fromPencil;
  final Widget child;
  @override
  State<_Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<_Arrive> with SingleTickerProviderStateMixin {
  late final SpringCurve curve = SpringCurve(widget.mine ? Motion.send : Motion.receive);
  late final AnimationController c = AnimationController(vsync: this, duration: curve.duration, value: widget.fresh ? 0 : 1);
  // Set once, when the row first appears: a rebuild mid-entrance (a tick changing, a typing signal) must not cut it short.
  late bool _playing = widget.fresh;

  @override
  void initState() {
    super.initState();
    if (_playing) {
      // Several lines landing at once come in one after another, 30 ms apart (5.8).
      final delay = widget.mine ? Duration.zero : Duration(milliseconds: 30 * _ArriveState._burst++);
      _burstReset ??= Timer(const Duration(milliseconds: 120), () {
        _ArriveState._burst = 0;
        _burstReset = null;
      });
      if (delay == Duration.zero) {
        c.forward();
      } else {
        _wait = Timer(delay, () {
          if (mounted) c.forward();
        });
      }
      c.addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) setState(() => _playing = false);
      });
    }
  }

  static int _burst = 0;
  static Timer? _burstReset;
  Timer? _wait;

  @override
  void dispose() {
    _wait?.cancel();
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_playing) return widget.child;
    final still = _still(context);
    return AnimatedBuilder(
      animation: c,
      child: widget.child,
      builder: (context, child) {
        final v = c.value;
        final s = curve.transform(v);
        final fade = (v / 0.3).clamp(0.0, 1.0);
        if (still) return Opacity(opacity: fade, child: child);
        final rest = 1 - s;
        if (widget.fromPencil) {
          // The pencilled "writing" grows into her note from its bottom-left corner, where the pencil was.
          return Opacity(
            opacity: (v / 0.15).clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, 10 * rest),
              child: Transform.scale(scale: 0.5 + 0.5 * s, alignment: Alignment.bottomLeft, child: child),
            ),
          );
        }
        final dy = widget.mine ? 40 * rest : -16 * rest;
        final turn = (widget.mine ? -3.0 : 3.5) * rest * math.pi / 180;
        final scale = widget.mine ? 0.9 + 0.1 * s : 1.05 - 0.05 * s;
        return Opacity(
          opacity: fade,
          child: Transform.translate(
            offset: Offset(0, dy),
            child: Transform.rotate(
              angle: turn,
              alignment: widget.mine ? Alignment.bottomRight : Alignment.topLeft,
              child: Transform.scale(scale: scale, alignment: widget.mine ? Alignment.bottomRight : Alignment.bottomLeft, child: child),
            ),
          ),
        );
      },
    );
  }
}

/// Pops a small thing in on the `reactionPop` spring after a delay (stagger).
class _PopIn extends StatefulWidget {
  const _PopIn({required this.child, this.delay = Duration.zero, this.rise = 0});
  final Widget child;
  final Duration delay;
  final double rise;
  @override
  State<_PopIn> createState() => _PopInState();
}

class _PopInState extends State<_PopIn> with SingleTickerProviderStateMixin {
  final curve = SpringCurve(Motion.reactionPop);
  late final AnimationController c = AnimationController(vsync: this, duration: curve.duration);
  Timer? _t;

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      c.forward();
    } else {
      _t = Timer(widget.delay, () {
        if (mounted) c.forward();
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_still(context)) return widget.child;
    return AnimatedBuilder(
      animation: c,
      child: widget.child,
      builder: (context, child) {
        final s = curve.transform(c.value);
        return Opacity(
          opacity: (c.value / 0.25).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, widget.rise * (1 - s)),
            child: Transform.scale(scale: widget.rise > 0 ? 0.7 + 0.3 * s : 0.4 + 0.6 * s, child: child),
          ),
        );
      },
    );
  }
}

/// Presses a note into the board while a finger is on it, and lifts it a little while its menu is open,
/// then lets go on the `release` spring.
class _Press extends StatefulWidget {
  const _Press({required this.child, required this.held, required this.alignment});
  final Widget child;
  final bool held;
  final Alignment alignment;
  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool down = false;
  @override
  Widget build(BuildContext context) {
    final target = widget.held ? 1.02 : (down ? 0.98 : 1.0);
    final release = SpringCurve(Motion.release);
    return Listener(
      onPointerDown: (_) => setState(() => down = true),
      onPointerUp: (_) => setState(() => down = false),
      onPointerCancel: (_) => setState(() => down = false),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: _still(context) ? 1 : target),
        duration: down && !widget.held ? const Duration(milliseconds: 90) : release.duration,
        curve: down && !widget.held ? Curves.easeOut : release,
        builder: (c, s, child) => Transform.scale(scale: s, alignment: widget.alignment, child: child),
        child: widget.child,
      ),
    );
  }
}

/// One line as a note: torn paper (hers) or dark card (mine), tilted by its id, sometimes taped down, with a
/// quote, the stamped time and ticks, and any reactions as die-cut stickers on its corner.
class _LineRow extends StatelessWidget {
  const _LineRow({
    super.key,
    required this.line,
    required this.pos,
    required this.quoted,
    required this.otherName,
    required this.hasQuote,
    required this.highlight,
    required this.menuOpen,
    required this.onDoubleTap,
    required this.onMenu,
    required this.onRetry,
    this.onQuoteTap,
    this.query,
    this.menu,
    this.newestMine = false,
  });
  final Line line;
  final GroupPos pos;
  final Line? quoted;
  final String otherName;
  final bool hasQuote, highlight, menuOpen, newestMine;
  final String? query;
  final VoidCallback onDoubleTap, onMenu, onRetry;
  final VoidCallback? onQuoteTap;
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final p = context.desk;
    final type = context.deskType;
    final l = line;
    final out = l.mine;
    final dark = out && !l.gone;
    final fg = dark ? p.mineInk : p.herInk;
    final stamp = dark ? p.stampOnMine : p.stampOnHer;
    final jumbo = l.gone || l.att.isNotEmpty ? 0 : jumboCount(l.text);
    final failed = l.state == LineState.failed;
    // Each note's tear, tilt and tape come from when it was written, so they never change for that note.
    final look = '${l.at.microsecondsSinceEpoch}${l.mine ? 'm' : 't'}';
    final seed = seedOf(look);
    final starts = pos == GroupPos.top || pos == GroupPos.single;
    final taped = starts && seed % 3 != 1 && !l.gone && jumbo == 0;
    final tilt = l.gone || !p.paper ? 0.0 : tiltOf(look);

    final metaRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (l.ttl > 0 && !l.gone)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Icon(Icons.timer_outlined, key: const ValueKey('disappears'), size: 12.5, color: jumbo > 0 ? p.pencil : stamp, semanticLabel: 'Disappears'),
          ),
        if (l.starred && !l.gone)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Icon(Icons.star_rounded, key: const ValueKey('starred'), size: 13, color: jumbo > 0 ? p.pencil : stamp, semanticLabel: 'Starred'),
          ),
        if (l.editedAt != null && !l.gone) Text('edited ', style: type.script.copyWith(fontSize: type.penAt(17), color: (jumbo > 0 ? p.pencil : stamp))),
        StampText(clockLabel(l.at).toUpperCase(), color: jumbo > 0 || l.gone ? p.pencil : stamp, seed: seed),
        if (out && !l.gone) ...[
          const SizedBox(width: 5),
          if (failed)
            Icon(Icons.error_outline_rounded, size: 14, color: jumbo > 0 ? p.rust : const Color(0xFFF0B9A6), semanticLabel: 'Not sent')
          else
            Ticks(
              state: switch (l.state) {
                LineState.pending => TickState.pending,
                LineState.sent => TickState.sent,
                LineState.delivered => TickState.delivered,
                _ => TickState.read,
              },
              color: (jumbo > 0 ? p.pencil : stamp).withValues(alpha: 0.75),
              readColor: jumbo > 0 ? p.rust : p.readTick,
              shimmer: newestMine,
            ),
        ],
      ],
    );

    Widget content;
    if (l.gone) {
      content = Padding(
        key: const ValueKey('gone'),
        padding: const EdgeInsets.fromLTRB(14, 9, 12, 8),
        child: Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 10,
          children: [
            Text(W.gone, style: type.italic.copyWith(color: p.pencil)),
            metaRow,
          ],
        ),
      );
    } else if (l.att.isNotEmpty) {
      content = Padding(
        key: const ValueKey('media'),
        padding: const EdgeInsets.fromLTRB(7, 7, 7, 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (l.place != null) PlaceSeal(line: l, child: MediaBlock(line: l, fg: fg)) else MediaBlock(line: l, fg: fg),
            if (l.text.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 4, 0),
                child: SizedBox(width: 290, child: Text(l.text, style: type.text.copyWith(color: fg))),
              ),
            Padding(padding: const EdgeInsets.fromLTRB(0, 4, 4, 0), child: metaRow),
          ],
        ),
      );
    } else if (jumbo > 0) {
      content = Column(
        key: const ValueKey('jumbo'),
        crossAxisAlignment: out ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(6),
            child: DieCut(
              edge: 3,
              angle: (out ? -6 : 5) * math.pi / 180,
              child: Text(l.text.trim(), style: type.emoji.copyWith(fontSize: const [0.0, 48.0, 40.0, 32.0][jumbo], height: 1.15)),
            ),
          ),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: metaRow),
        ],
      );
    } else {
      final spans = styledSpans(
        l.text,
        type.text.copyWith(color: fg),
        link: dark ? p.linkOnMine : p.link,
        mono: rw.type.mono.copyWith(color: fg, fontSize: 14),
        highlight: query,
        mark: p.mark,
      );
      content = Padding(
        key: const ValueKey('text'),
        padding: EdgeInsets.fromLTRB(14, taped ? 12 : 10, 13, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (l.forwarded)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text('Forwarded', style: type.script.copyWith(fontSize: type.penAt(18), color: fg.withValues(alpha: 0.7))),
              ),
            if (hasQuote) _Quote(line: quoted, otherName: otherName, color: fg, onTap: onQuoteTap),
            if (l.preview != null)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 6),
                child: _PreviewCard(preview: l.preview, color: fg),
              ),
            // The stamped time sits on the last line when it has room, else on its own line (11.2).
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 10,
              children: [
                // An edit crossfades the words in 0.15 s while the note's size follows (5.8 edit).
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 150),
                  layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topLeft, children: [...prev, ?cur]),
                  child: Text.rich(key: ValueKey(l.editedAt), TextSpan(children: colourEmoji(spans, type.emoji))),
                ),
                Padding(padding: const EdgeInsets.only(bottom: 2), child: metaRow),
              ],
            ),
          ],
        ),
      );
    }

    Widget note = jumbo > 0
        ? content
        : CustomPaint(
            painter: NotePainter(
              face: l.gone ? p.board : (dark ? p.mine : p.her),
              seed: seed,
              p: p,
              dark: dark,
              ghost: l.gone,
              lift: menuOpen ? 1.8 : 1,
              plain: rw.access.increaseContrast,
            ),
            child: content,
          );

    // A note that changes size (an edit, a quote loading) follows on the layout spring instead of jumping.
    note = AnimatedSize(duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic, alignment: out ? Alignment.topRight : Alignment.topLeft, child: note);

    // Unsend: the note shrinks and fades while the pencilled outline fades in (5.8).
    note = AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: 0.92, end: 1.0).animate(a), child: c)),
      layoutBuilder: (cur, prev) => Stack(alignment: out ? Alignment.bottomRight : Alignment.bottomLeft, children: [...prev, ?cur]),
      child: KeyedSubtree(key: ValueKey(l.gone), child: note),
    );

    // Search hits and jumped-to replies get a swipe of highlighter behind the note.
    note = AnimatedContainer(
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: highlight ? p.mark : p.mark.withValues(alpha: 0),
        borderRadius: BorderRadius.circular(4),
      ),
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 5),
      child: note,
    );

    final reactions = [if (l.myReaction != null) l.myReaction!, if (l.theirReaction != null) l.theirReaction!];

    final stack = Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(padding: EdgeInsets.only(bottom: reactions.isEmpty ? 0 : 14, top: taped ? 4 : 0), child: note),
        if (taped)
          Positioned(
            top: -2,
            left: out ? null : 18 + (seed % 23).toDouble(),
            right: out ? 18 + (seed % 19).toDouble() : null,
            child: Tape(
              angle: ((seed % 7) - 3) * 2.2 * math.pi / 180,
              seed: seed,
              color: dark ? p.tapeOnDark : p.tape,
              multiply: !dark && !p.night,
            ),
          ),
        // Always mounted, so a removed sticker can shrink away instead of vanishing.
        Positioned(
          bottom: 0,
          right: out ? null : 6,
          left: out ? 6 : null,
          child: _Reaction(key: ValueKey('reactions-${l.id}'), emoji: reactions, seed: seed),
        ),
      ],
    );

    final body = LayoutBuilder(
      builder: (context, box) {
        final maxW = math.min(520.0, box.maxWidth * (box.maxWidth < 600 ? 0.8 : 0.62));
        return Align(
          alignment: out ? Alignment.centerRight : Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxW),
            child: Column(
              crossAxisAlignment: out ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ?menu,
                GestureDetector(
                  onDoubleTap: l.gone ? null : onDoubleTap,
                  onSecondaryTap: onMenu,
                  onLongPress: onMenu,
                  onTap: failed ? onRetry : null,
                  child: _Press(
                    held: menuOpen,
                    alignment: out ? Alignment.centerRight : Alignment.centerLeft,
                    child: Transform.rotate(angle: tilt, child: stack),
                  ),
                ),
                if (failed)
                  Padding(
                    padding: const EdgeInsets.only(top: 3, right: 6),
                    child: Text('Not sent · tap to retry', style: type.script.copyWith(fontSize: type.penAt(18), color: p.rust)),
                  ),
              ],
            ),
          ),
        );
      },
    );
    return Semantics(label: l.gone ? W.gone : null, child: body);
  }
}

/// A quoted line, as a margin note: the name and a few words in the pen hand, behind a thin ruled line.
class _Quote extends StatelessWidget {
  const _Quote({required this.line, required this.otherName, required this.color, this.onTap});
  final Line? line;
  final String otherName;
  final Color color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final type = context.deskType;
    final gone = line == null || line!.gone;
    final who = gone ? '' : (line!.mine ? 'You' : otherName);
    return GestureDetector(
      key: ValueKey('quote-${line?.id}'),
      onTap: gone ? null : onTap,
      child: Opacity(
        opacity: 0.74,
        child: Container(
          margin: const EdgeInsets.only(bottom: 6, top: 1),
          padding: const EdgeInsets.only(left: 9, top: 1, bottom: 1),
          decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 1.5))),
          child: Text.rich(
            TextSpan(children: [
              if (who.isNotEmpty) TextSpan(text: '$who: '),
              TextSpan(text: gone ? W.goneQuote : preview(line!.text)),
            ]),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: type.script.copyWith(fontSize: type.penAt(19) * context.rw.textScale, height: 1.05, color: color),
          ),
        ),
      ),
    );
  }
}

/// Reactions sit on the note's corner as die-cut stickers. A new one is pressed on: it pops 0 → 1.15 → 1 and then
/// does its own thing (5.8): ❤️ bursts eight bubblegum flecks, 👍 tilts in with a wobble, 😂 shakes, 😮 swells,
/// 🔥 flickers. A removed one shrinks to nothing in 0.16 s. What was there when the view opened just shows.
class _Reaction extends StatefulWidget {
  const _Reaction({super.key, required this.emoji, required this.seed});
  final List<String> emoji;
  final int seed;
  @override
  State<_Reaction> createState() => _ReactionState();
}

class _ReactionState extends State<_Reaction> {
  // What is on the note now, including stickers on their way out.
  late List<({String e, bool fresh, bool leaving})> shown = [for (final e in widget.emoji) (e: e, fresh: false, leaving: false)];

  @override
  void didUpdateWidget(_Reaction old) {
    super.didUpdateWidget(old);
    final now = widget.emoji;
    final next = <({String e, bool fresh, bool leaving})>[];
    for (final s in shown) {
      if (now.contains(s.e) && !s.leaving) {
        next.add(s);
      } else if (!_still(context)) {
        next.add((e: s.e, fresh: false, leaving: true));
      }
    }
    for (final e in now) {
      if (!next.any((s) => s.e == e && !s.leaving)) next.add((e: e, fresh: !_still(context), leaving: false));
    }
    shown = next;
  }

  void _gone(String e) {
    if (!mounted) return;
    setState(() => shown = [for (final s in shown) if (!(s.e == e && s.leaving)) s]);
  }

  @override
  Widget build(BuildContext context) {
    if (shown.isEmpty) return const SizedBox.shrink();
    final type = context.deskType;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, s) in shown.indexed)
          Padding(
            key: ValueKey('${s.e}-${s.leaving}'),
            padding: EdgeInsets.only(left: i == 0 ? 0 : 2),
            child: _Sticker(
              emoji: s.e,
              fresh: s.fresh,
              leaving: s.leaving,
              onGone: () => _gone(s.e),
              child: DieCut(
                edge: 2,
                angle: (i == 0 ? 8 : -6) * math.pi / 180,
                child: Text(s.e, style: type.emoji.copyWith(fontSize: 17)),
              ),
            ),
          ),
      ],
    );
  }
}

class _Sticker extends StatefulWidget {
  const _Sticker({required this.emoji, required this.fresh, required this.leaving, required this.onGone, required this.child});
  final String emoji;
  final bool fresh, leaving;
  final VoidCallback onGone;
  final Widget child;
  @override
  State<_Sticker> createState() => _StickerState();
}

class _StickerState extends State<_Sticker> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(
    vsync: this,
    duration: widget.leaving ? const Duration(milliseconds: 160) : const Duration(milliseconds: 700),
    value: widget.fresh || widget.leaving ? 0 : 1,
  );

  @override
  void initState() {
    super.initState();
    if (widget.leaving) {
      c.forward().whenComplete(widget.onGone);
    } else if (widget.fresh) {
      c.forward();
    }
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  // 0 → 1.15 → 1 over the first 40% of the run.
  static double _pop(double v) {
    final t = (v / 0.4).clamp(0.0, 1.0);
    return t < 0.6 ? 1.15 * Curves.easeOut.transform(t / 0.6) : 1.15 - 0.15 * Curves.easeInOut.transform((t - 0.6) / 0.4);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: c,
      child: widget.child,
      builder: (context, child) {
        final v = c.value;
        if (widget.leaving) return Transform.scale(scale: 1 - Curves.easeIn.transform(v), child: child);
        if (v >= 1) return child!;
        var scale = _pop(v);
        var angle = 0.0;
        var opacity = 1.0;
        final after = ((v - 0.3) / 0.7).clamp(0.0, 1.0); // the emoji's own move, once it has landed
        switch (widget.emoji) {
          case '👍':
            angle = -12 * math.pi / 180 * (1 - Curves.elasticOut.transform((v / 0.8).clamp(0.0, 1.0)));
          case '😂':
            final t = (after / 0.5).clamp(0.0, 1.0); // ±4° three times in 0.35 s
            angle = 4 * math.pi / 180 * math.sin(t * 3 * 2 * math.pi) * (1 - t);
          case '😮':
            scale *= 1 + 0.25 * math.sin(math.pi * (after / 0.5).clamp(0.0, 1.0));
          case '🔥':
            final t = (after / 0.5).clamp(0.0, 1.0);
            opacity = 1 - 0.45 * math.sin(t * 2 * 2 * math.pi).abs();
        }
        Widget out = Opacity(
          opacity: opacity,
          child: Transform.rotate(angle: angle, child: Transform.scale(scale: scale, child: child)),
        );
        if (widget.emoji == '❤️' || widget.emoji == '❤') {
          out = CustomPaint(foregroundPainter: _Burst(((v - 0.15) / 0.7).clamp(0.0, 1.0)), child: out);
        }
        return out;
      },
    );
  }
}

/// Eight bubblegum flecks flying out of a heart and fading (5.8).
class _Burst extends CustomPainter {
  _Burst(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final c = size.center(Offset.zero);
    final paint = Paint()..color = const Color(0xFFFF85B8).withValues(alpha: 1 - t);
    final reach = size.shortestSide * 0.5 + 14 * Curves.easeOutCubic.transform(t);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + math.pi / 8;
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * reach, 2.2 * (1 - t * 0.6), paint);
    }
  }

  @override
  bool shouldRepaint(_Burst o) => o.t != t;
}

/// Reactions and actions (11.11, 11.23), on two slips of paper that lift off the board on `menuOpen`; the
/// emojis rise in with an 18 ms stagger (5.8).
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
    this.pinned = false,
    this.onPin,
    this.onStar,
    this.onForward,
    this.onInfo,
    this.extra = const [],
  });
  final Line line;
  final List<LineAction> extra;
  final bool canEdit, canUnsend, pinned;
  final ValueChanged<String> onReact;
  final VoidCallback onReply, onCopy, onEdit, onDeleteForMe, onUnsend;
  final VoidCallback? onPin, onStar, onForward, onInfo;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final anchor = line.mine ? Alignment.bottomRight : Alignment.bottomLeft;
    final open = SpringCurve(Motion.menuOpen);
    final ink = p.night ? p.mineInk : p.herInk;
    Widget slip(Widget child, int seed) => CustomPaint(painter: NotePainter(face: p.strip, seed: seed, p: p, lift: 1.8), child: child);
    Widget item(String key, IconData icon, String label, VoidCallback onTap, {bool danger = false}) => GestureDetector(
      key: ValueKey('menu-$key'),
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: danger ? p.rust : p.icon),
            const SizedBox(width: 11),
            Text(label, style: type.small.copyWith(fontSize: 16, color: danger ? p.rust : ink)),
          ],
        ),
      ),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: _still(context) ? 1 : 0, end: 1),
      duration: open.duration,
      curve: open,
      builder: (c, s, child) => Opacity(
        opacity: s.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - s)),
          child: Transform.scale(scale: 0.8 + 0.2 * s, alignment: anchor, child: child),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: line.mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!line.gone)
              Transform.rotate(
                angle: (line.mine ? 0.8 : -0.8) * math.pi / 180,
                child: slip(
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final (i, e) in reactionChoices.indexed)
                          GestureDetector(
                            key: ValueKey('react-$e'),
                            onTap: () => onReact(e),
                            child: _PopIn(
                              delay: Duration(milliseconds: 18 * i),
                              rise: 6,
                              child: Container(
                                padding: const EdgeInsets.all(5),
                                decoration: line.myReaction == e
                                    ? BoxDecoration(border: Border(bottom: BorderSide(color: p.rust, width: 1.6)))
                                    : null,
                                child: Text(e, style: type.emoji.copyWith(fontSize: 23, height: 1.15)),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  seedOf('${line.text}r'),
                ),
              ),
            const SizedBox(height: 7),
            slip(
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: IntrinsicWidth(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!line.gone) item('reply', Icons.reply_rounded, 'Reply', onReply),
                      if (!line.gone) item('copy', Icons.copy_rounded, 'Copy', onCopy),
                      if (canEdit) item('edit', Icons.edit_outlined, 'Edit', onEdit),
                      if (!line.gone && onPin != null) item('pin', pinned ? Icons.push_pin : Icons.push_pin_outlined, pinned ? 'Unpin' : 'Pin', onPin!),
                      if (!line.gone && !line.once && onForward != null) item('forward', Icons.shortcut_rounded, 'Forward', onForward!),
                      if (line.mine && !line.gone && onInfo != null) item('info', Icons.info_outline_rounded, 'Info', onInfo!),
                      if (!line.gone && onStar != null)
                        item('star', line.starred ? Icons.star_rounded : Icons.star_outline_rounded, line.starred ? 'Unstar' : 'Star', onStar!),
                      if (!line.gone)
                        for (final a in extra) item(a.key, a.icon, a.label, a.onTap),
                      if (!line.gone)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                          child: PencilRule(color: p.pencil.withValues(alpha: 0.35), seed: seedOf(line.text)),
                        ),
                      item('delete-me', Icons.delete_outline_rounded, 'Delete for me', onDeleteForMe, danger: true),
                      if (canUnsend) item('delete-all', Icons.delete_forever_outlined, 'Delete for everyone', onUnsend, danger: true),
                    ],
                  ),
                ),
              ),
              seedOf('${line.text}m'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A call in the timeline (11.25): small centred pencil text on a strip of tape; a missed call offers to call back.
class _CallNote extends StatelessWidget {
  const _CallNote({required this.line, this.onCall});
  final Line line;
  final void Function(bool video)? onCall;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final c = line.call!;
    final video = c['v'] == true;
    final how = c['h'] as String? ?? 'done';
    final ms = c['ms'] as int?;
    final kind = video ? 'Video session' : 'Voice session';
    final missed = how == 'missed' && !line.mine;
    String mins(int ms) {
      final m = (ms / 60000).round();
      if (m >= 60) return '${m ~/ 60} h ${m % 60} min';
      return m < 1 ? '${(ms / 1000).round()} s' : '$m min';
    }
    final text = switch (how) {
      'missed' => line.mine ? '$kind · no answer' : 'Missed ${kind.toLowerCase()}',
      'declined' => '$kind · declined',
      'busy' => '$kind · busy',
      'failed' => "$kind · couldn't connect",
      _ => ms == null ? kind : '$kind · ${mins(ms)}',
    };
    return Tape(
      color: missed ? p.rust.withValues(alpha: 0.22) : null,
      seed: seedOf(line.id),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(video ? Icons.videocam_outlined : (missed ? Icons.history_rounded : Icons.headphones_outlined), size: 15, color: missed ? p.rust : p.pencil),
          const SizedBox(width: 7),
          Text(text, key: ValueKey('note-${line.id}'), style: type.small.copyWith(fontSize: 13.5, color: missed ? p.rust : p.ink)),
          const SizedBox(width: 6),
          Text(clockLabel(line.at), style: type.small.copyWith(fontSize: 12, color: p.pencil)),
          if (missed && onCall != null) ...[
            const SizedBox(width: 6),
            GestureDetector(
              key: const ValueKey('call-back'),
              onTap: () => onCall!(video),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text('Start again', style: type.small.copyWith(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.rust)),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

/// A link preview (11.17): a small clipped card with the site, title, two lines of description and the picture.
/// In the composer it shows a pencil-grey skeleton while loading, with a close button.
class _PreviewCard extends StatelessWidget {
  const _PreviewCard({super.key, required this.preview, required this.color, this.loading = false, this.onClose});
  final LinkPreview? preview;
  final Color color;
  final bool loading;
  final VoidCallback? onClose;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final pv = preview;
    final Widget body = pv == null
        ? Row(key: const ValueKey('skeleton'), children: [
            for (final w in [120.0, 70.0])
              Container(width: w, height: 9, margin: const EdgeInsets.only(right: 8), decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4))),
          ])
        : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (pv.image != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: Image.memory(pv.image!, width: 54, height: 54, fit: BoxFit.cover, gaplessPlayback: true),
              ),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                if (pv.site != null)
                  Text(pv.site!.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: type.stampT.copyWith(fontSize: 10.5, color: color.withValues(alpha: 0.65))),
                if (pv.title != null)
                  Text(pv.title!, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: type.small.copyWith(fontSize: 14.5, fontWeight: FontWeight.w600, color: color)),
                if (pv.desc != null)
                  Text(pv.desc!, maxLines: 2, overflow: TextOverflow.ellipsis, style: type.small.copyWith(fontSize: 13, color: color.withValues(alpha: 0.75))),
              ]),
            ),
          ]);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.06),
          border: Border(left: BorderSide(color: p.rust.withValues(alpha: 0.7), width: 2.5)),
        ),
        child: Row(children: [
          Expanded(child: AnimatedSwitcher(duration: const Duration(milliseconds: 200), child: body)),
          if (onClose != null) _IconTap(key: const ValueKey('drop-preview'), icon: Icons.close_rounded, label: 'Remove preview', onTap: onClose),
        ]),
      ),
    );
  }
}

/// Quick picks for "Send later" (11.27): in 1 hour, tonight 10 pm, tomorrow 8 am, plus a day and time picker.
Future<DateTime?> showSendLater(BuildContext context, DateTime now) {
  final tonight = DateTime(now.year, now.month, now.day, 22);
  final tomorrow = DateTime(now.year, now.month, now.day + 1, 8);
  final picks = <(String, DateTime)>[
    ('In 1 hour', now.add(const Duration(hours: 1))),
    if (tonight.isAfter(now.add(const Duration(minutes: 10)))) ('Tonight, 10:00 pm', tonight),
    ('Tomorrow, 8:00 am', tomorrow),
  ];
  return showGeneralDialog<DateTime>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: const Color(0x55000000),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (c, a, b) => _SendLaterSheet(now: now, picks: picks),
    transitionBuilder: (c, a, b, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: a, curve: SpringCurve(Motion.sheet))), child: child),
    ),
  );
}

class _SendLaterSheet extends StatefulWidget {
  const _SendLaterSheet({required this.now, required this.picks});
  final DateTime now;
  final List<(String, DateTime)> picks;
  @override
  State<_SendLaterSheet> createState() => _SendLaterSheetState();
}

class _SendLaterSheetState extends State<_SendLaterSheet> {
  late DateTime custom = DateTime(widget.now.year, widget.now.month, widget.now.day, widget.now.hour + 2);

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    Widget pick(String key, String label, DateTime at) => GestureDetector(
          key: ValueKey('later-$key'),
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).pop(at),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(children: [
              Icon(Icons.schedule_rounded, size: 18, color: p.icon),
              const SizedBox(width: 10),
              Flexible(child: Text(label, style: type.small.copyWith(fontSize: 16))),
            ]),
          ),
        );
    Widget step(String key, IconData icon, Duration d) => _IconTap(
        key: ValueKey('later-$key'),
        icon: icon,
        label: key,
        onTap: () => setState(() {
              final n = custom.add(d);
              if (n.isAfter(widget.now)) custom = n;
            }));
    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: CustomPaint(
            painter: NotePainter(face: p.strip, seed: 31, p: p, lift: 2.4),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('Send later', style: type.name.copyWith(fontSize: 22)),
                const SizedBox(height: 6),
                for (final (i, x) in widget.picks.indexed) pick('$i', x.$1, x.$2),
                const SizedBox(height: 6),
                PencilRule(color: p.pencil.withValues(alpha: 0.35), seed: 4),
                const SizedBox(height: 6),
                Row(children: [
                  step('day-back', Icons.chevron_left_rounded, const Duration(days: -1)),
                  Expanded(
                    child: Text('${dayLabel(custom, widget.now)}, ${clockLabel(custom)}',
                        key: const ValueKey('later-custom-label'), textAlign: TextAlign.center, style: type.small.copyWith(fontSize: 15)),
                  ),
                  step('day-on', Icons.chevron_right_rounded, const Duration(days: 1)),
                ]),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  step('hour-back', Icons.remove_rounded, const Duration(minutes: -30)),
                  Text('time', style: type.script.copyWith(fontSize: type.penAt(18))),
                  step('hour-on', Icons.add_rounded, const Duration(minutes: 30)),
                ]),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: GestureDetector(
                    key: const ValueKey('later-custom'),
                    onTap: () => Navigator.of(context).pop(custom),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      child: Text('Schedule', style: type.small.copyWith(fontSize: 16, fontWeight: FontWeight.w600, color: p.rust)),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Scheduled (2)" above the composer (11.27); opens to each line with its time, Send now and Delete.
class _ScheduledBar extends StatelessWidget {
  const _ScheduledBar({super.key, required this.items, required this.open, required this.onToggle, required this.onSendNow, required this.onDelete});
  final List<({String id, String text, DateTime at, String? replyTo})> items;
  final bool open;
  final VoidCallback onToggle;
  final ValueChanged<String> onSendNow, onDelete;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final now = DateTime.now();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        GestureDetector(
          key: const ValueKey('scheduled-toggle'),
          behavior: HitTestBehavior.opaque,
          onTap: onToggle,
          child: Row(children: [
            Icon(Icons.schedule_send_outlined, size: 17, color: p.rust),
            const SizedBox(width: 8),
            Text('Scheduled (${items.length})', style: type.small.copyWith(fontSize: 14.5, fontWeight: FontWeight.w600, color: p.rust)),
            const Spacer(),
            AnimatedRotation(turns: open ? 0.5 : 0, duration: const Duration(milliseconds: 200), child: Icon(Icons.expand_less_rounded, size: 20, color: p.icon)),
          ]),
        ),
        if (open)
          for (final x in items)
            Padding(
              key: ValueKey('scheduled-${x.id}'),
              padding: const EdgeInsets.only(top: 6),
              child: Row(children: [
                SizedBox(
                  width: 112,
                  child: Text('${dayLabel(x.at, now)} ${clockLabel(x.at)}', style: type.small.copyWith(fontSize: 12.5, color: p.pencil)),
                ),
                Expanded(child: Text(preview(x.text), maxLines: 1, overflow: TextOverflow.ellipsis, style: type.small.copyWith(fontSize: 14))),
                _IconTap(key: ValueKey('send-now-${x.id}'), icon: Icons.send_rounded, label: 'Send now', onTap: () => onSendNow(x.id)),
                _IconTap(key: ValueKey('unschedule-${x.id}'), icon: Icons.delete_outline_rounded, label: 'Delete', onTap: () => onDelete(x.id)),
              ]),
            ),
      ]),
    );
  }
}

/// Info for one of my lines (11.23): when it was sent, delivered and read.
class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.line, required this.onClose});
  final Line line;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    String when(DateTime? t) {
      if (t == null) return '—';
      final now = DateTime.now();
      final day = dayLabel(t, now);
      return '$day, ${clockLabel(t)}';
    }

    Widget row(String label, DateTime? t, IconData icon) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 17, color: t == null ? p.pencil : p.ink),
            const SizedBox(width: 10),
            SizedBox(width: 82, child: Text(label, style: type.small.copyWith(fontWeight: FontWeight.w600))),
            Text(when(t), key: ValueKey('info-$label'), style: type.small.copyWith(color: t == null ? p.pencil : p.ink)),
          ]),
        );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.9, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: SpringCurve(Motion.sheet),
      builder: (c, v, child) => Transform.scale(scale: v, child: Opacity(opacity: ((v - 0.9) * 10).clamp(0.0, 1.0), child: child)),
      child: GestureDetector(
        onTap: () {},
        child: Transform.rotate(
          angle: -0.8 * math.pi / 180,
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
            CustomPaint(
              key: const ValueKey('info-card'),
              painter: NotePainter(face: p.strip, seed: seedOf(line.id), p: p, lift: 2.4),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 14, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('Info', style: type.name.copyWith(fontSize: 22)),
                    const SizedBox(width: 60),
                    _IconTap(icon: Icons.close_rounded, label: 'Close', onTap: onClose),
                  ]),
                  const SizedBox(height: 6),
                  row('Sent', line.sentAt, Icons.done_rounded),
                  row('Delivered', line.deliveredAt, Icons.done_all_rounded),
                  row('Read', line.readAt, Icons.visibility_outlined),
                  if (line.editedAt != null) row('Edited', line.editedAt, Icons.edit_outlined),
                ]),
              ),
            ),
            const Positioned(top: -8, child: Tape(width: 52, height: 14, angle: 0.04, seed: 21)),
          ]),
        ),
      ),
    );
  }
}

/// "You set disappearing notes to 7 days" (11.25): a system notice when the timer changes.
class _TimerNote extends StatelessWidget {
  const _TimerNote({required this.line});
  final Line line;
  static String label(int secs) => switch (secs) {
        0 => 'off',
        86400 => '24 hours',
        604800 => '7 days',
        7776000 => '90 days',
        _ => '${(secs / 86400).round()} days',
      };
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final secs = (line.call!['s'] as int?) ?? 0;
    final who = line.mine ? 'You' : 'They';
    final text = secs == 0 ? '$who turned off disappearing notes' : '$who set disappearing notes to ${label(secs)}';
    return Tape(
      seed: seedOf(line.id),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.timer_outlined, size: 15, color: p.pencil),
          const SizedBox(width: 7),
          Flexible(child: Text(text, key: ValueKey('note-${line.id}'), style: type.small.copyWith(fontSize: 13.5, color: p.ink))),
        ]),
      ),
    );
  }
}

/// The pinned strip under the header (11.19): the newest pin; a tap scrolls to it and moves to the next pin.
class _PinStrip extends StatelessWidget {
  const _PinStrip({required this.lines, required this.index, required this.onTap, required this.onUnpin, required this.otherName});
  final List<Line> lines;
  final int index;
  final VoidCallback onTap, onUnpin;
  final String otherName;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final l = lines[index % lines.length];
    final what = l.text.isNotEmpty
        ? l.text.replaceAll('\n', ' ')
        : (l.att.isEmpty ? '' : switch (l.att.first.kind.name) { 'voice' => 'Voice note', 'photo' => 'Photo', _ => 'File' });
    return GestureDetector(
      key: const ValueKey('pin-strip'),
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: PaperSlip(
        seed: 11,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 7, 6, 7),
          child: Row(children: [
            Transform.rotate(angle: 0.5, child: Icon(Icons.push_pin, size: 16, color: p.rust)),
            const SizedBox(width: 10),
            if (lines.length > 1) ...[
              Column(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < lines.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 2.5,
                    height: 7,
                    margin: const EdgeInsets.symmetric(vertical: 1),
                    color: i == index % lines.length ? p.rust : p.pencil.withValues(alpha: 0.35),
                  ),
              ]),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (c, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(a), child: c),
                ),
                child: Column(
                  key: ValueKey(l.id),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l.mine ? 'You' : otherName, style: type.small.copyWith(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.rust)),
                    Text(what, maxLines: 1, overflow: TextOverflow.ellipsis, style: type.small.copyWith(fontSize: 14)),
                  ],
                ),
              ),
            ),
            _IconTap(key: const ValueKey('unpin'), icon: Icons.close_rounded, label: 'Unpin', onTap: onUnpin),
          ]),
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
  double raw = 0, _from = 0;
  bool armed = false;
  final _ret = SpringCurve(Motion.swipeReturn);
  late final AnimationController back = AnimationController(vsync: this, duration: _ret.duration)
    ..addListener(() => setState(() => raw = _from * (1 - _ret.transform(back.value))));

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
    final p = context.desk;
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
        _from = raw;
        back.forward(from: 0);
      },
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          Opacity(
            opacity: progress,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: armed ? 1.2 : 1),
              duration: const Duration(milliseconds: 260),
              curve: Curves.elasticOut,
              builder: (c, pop, child) => Transform.scale(scale: (0.6 + 0.4 * progress) * pop, child: child),
              child: Icon(Icons.reply_rounded, size: 22, color: armed ? p.rust : p.pencil),
            ),
          ),
          Transform.translate(offset: Offset(dx, 0), child: widget.child),
        ],
      ),
    );
  }
}

/// What you're answering or changing, pencilled at the top of the slip.
class _ReplyBar extends StatelessWidget {
  const _ReplyBar({super.key, required this.title, required this.text, required this.edit, required this.onClose});
  final String title, text;
  final bool edit;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final ink = p.night ? p.mineInk : p.herInk;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 4, 0),
      child: Row(
        children: [
          Icon(edit ? Icons.edit_outlined : Icons.reply_rounded, size: 17, color: p.rust),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.only(left: 9),
              decoration: BoxDecoration(border: Border(left: BorderSide(color: p.rust.withValues(alpha: 0.7), width: 1.5))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: type.script.copyWith(fontSize: type.penAt(19), color: p.rust, height: 1.05)),
                  Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: type.small.copyWith(color: ink.withValues(alpha: 0.75))),
                ],
              ),
            ),
          ),
          _IconTap(key: const ValueKey('close-bar'), icon: Icons.close_rounded, label: 'Cancel', onTap: onClose),
        ],
      ),
    );
  }
}

/// The day, written on a strip of washi tape across the page.
class _DateTape extends StatelessWidget {
  const _DateTape({required this.label, this.floating = false});
  final String label;
  final bool floating;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    return Padding(
      padding: floating ? EdgeInsets.zero : const EdgeInsets.only(top: 22, bottom: 6),
      child: Center(
        child: Tape(
          angle: -2.2 * math.pi / 180,
          seed: seedOf(label),
          color: p.dateTape,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 3, 18, 1),
            child: Text(p.dateCaps ? label.toUpperCase() : label,
                style: type.script.copyWith(
                    fontFamily: p.labelFont, fontStyle: p.labelFont != null ? FontStyle.normal : null, fontSize: p.labelFont != null ? 10.5 : type.penAt(21), letterSpacing: p.dateCaps ? 2 : null, color: p.dateInk ?? (p.night ? const Color(0xFFE8DCC4) : const Color(0xFF5E4A33)))),
          ),
        ),
      ),
    );
  }
}

/// The day of the topmost note, on a strip of tape at the top while the list moves (5.8 date chip).
class _FloatingDate extends StatelessWidget {
  const _FloatingDate({required this.date, required this.shown});
  final ValueListenable<String?> date;
  final ValueListenable<bool> shown;
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: shown,
      builder: (context, on, _) => AnimatedOpacity(
        opacity: on ? 1 : 0,
        duration: Duration(milliseconds: on ? 120 : 300),
        child: ValueListenableBuilder<String?>(
          valueListenable: date,
          builder: (context, d, _) => d == null
              ? const SizedBox.shrink()
              : KeyedSubtree(key: const ValueKey('floating-date'), child: _DateTape(label: d, floating: true)),
        ),
      ),
    );
  }
}

/// Where you left off: a pencilled rule across the page with "3 unread …" written in the gap.
class _UnreadDivider extends StatelessWidget {
  const _UnreadDivider({required this.count, this.gone = false});
  final int count;
  final bool gone;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final rule = p.rust.withValues(alpha: 0.55);
    // Fades, then the gap closes, 2 s after you reach the bottom (5.8).
    return AnimatedSize(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedOpacity(
        opacity: gone ? 0 : 1,
        duration: const Duration(milliseconds: 400),
        child: gone ? const SizedBox(width: double.infinity) : _rule(p, type, rule),
      ),
    );
  }

  Widget _rule(DeskPalette p, DeskType type, Color rule) {
    return Padding(
      key: const ValueKey('unread-divider'),
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Expanded(child: PencilRule(color: rule, seed: 41)),
          const SizedBox(width: 10),
          Text('$count ${count == 1 ? W.unreadOne : W.unreadMany}', style: type.script.copyWith(fontSize: type.penAt(20), color: p.rust)),
          const SizedBox(width: 10),
          Expanded(child: PencilRule(color: rule, seed: 43)),
        ],
      ),
    );
  }
}

/// "writing", in pencil, while they type (5.8). Comes in on `receive` and leaves faster than it came.
class _Writing extends StatelessWidget {
  const _Writing({super.key, required this.visible, this.handedOver = false});
  final bool visible;

  /// Her note just arrived and grows out of where the pencil was, so the pencil goes at once: never two at a time.
  final bool handedOver;
  @override
  Widget build(BuildContext context) {
    final curve = SpringCurve(Motion.receive);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: visible ? 1 : 0),
      duration: visible ? curve.duration : (handedOver ? const Duration(milliseconds: 60) : const Duration(milliseconds: 160)),
      curve: visible ? curve : Curves.easeIn,
      builder: (c, v, child) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, _still(context) ? 0 : 6 * (1 - v)), child: child),
      ),
      child: Padding(padding: const EdgeInsets.only(left: 6, bottom: 4), child: visible ? const PencilWriting() : const SizedBox(height: 21)),
    );
  }
}

/// Jump to latest (11.7, 5.8): a small torn square of paper with an arrow; the count of new lines is stamped on
/// its corner. Appears and leaves on `jumpButton`.
class _JumpButton extends StatefulWidget {
  const _JumpButton({required this.visible, required this.count, required this.dot, required this.onTap});
  final bool visible, dot;
  final int count;
  final VoidCallback onTap;
  @override
  State<_JumpButton> createState() => _JumpButtonState();
}

class _JumpButtonState extends State<_JumpButton> with SingleTickerProviderStateMixin {
  // One 4 pt hop each time the count goes up (5.8 receive while scrolled up).
  late final AnimationController hop = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));

  @override
  void didUpdateWidget(_JumpButton old) {
    super.didUpdateWidget(old);
    if (widget.count > old.count && !_still(context)) hop.forward(from: 0);
  }

  @override
  void dispose() {
    hop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final curve = SpringCurve(Motion.jumpButton);
    final visible = widget.visible, count = widget.count, dot = widget.dot, onTap = widget.onTap;
    return AnimatedBuilder(
      animation: hop,
      builder: (c, child) => Transform.translate(offset: Offset(0, -4 * math.sin(math.pi * hop.value)), child: child),
      child: TweenAnimationBuilder<double>(
      tween: Tween(end: visible ? 1 : 0),
      duration: visible ? curve.duration : const Duration(milliseconds: 150),
      curve: visible ? curve : Curves.easeIn,
      builder: (c, v, child) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, 12 * (1 - v)), child: Transform.scale(scale: 0.6 + 0.4 * v, child: child)),
      ),
      child: IgnorePointer(
        ignoring: !visible,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Semantics(
              button: true,
              label: 'Jump to latest',
              child: GestureDetector(
                key: const ValueKey('jump-latest'),
                onTap: onTap,
                child: Transform.rotate(
                  angle: 3 * math.pi / 180,
                  child: CustomPaint(
                    painter: NotePainter(face: p.strip, seed: 77, p: p, lift: 1.4),
                    child: SizedBox.square(dimension: 44, child: Icon(Icons.keyboard_arrow_down_rounded, size: 26, color: p.icon)),
                  ),
                ),
              ),
            ),
            if (count > 0)
              Positioned(
                top: -9,
                right: -9,
                child: _PopIn(
                  child: Container(
                    key: const ValueKey('jump-count'),
                    constraints: const BoxConstraints(minWidth: 22),
                    height: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    clipBehavior: Clip.hardEdge,
                    decoration: ShapeDecoration(color: p.rust, shape: const StadiumBorder()),
                    // The number rolls up: the old one leaves upwards as the new one comes up from below.
                    child: AnimatedSwitcher(
                      duration: _still(context) ? Duration.zero : const Duration(milliseconds: 220),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, a) {
                        final incoming = child.key == ValueKey(count);
                        return ClipRect(
                          child: SlideTransition(
                            position: Tween(begin: Offset(0, incoming ? 1 : -1), end: Offset.zero).animate(a),
                            child: FadeTransition(opacity: a, child: child),
                          ),
                        );
                      },
                      child: Text('$count', key: ValueKey(count), style: type.stampT.copyWith(color: const Color(0xFFF6ECDC), fontSize: 12)),
                    ),
                  ),
                ),
              ),
            if (dot && count == 0)
              Positioned(
                top: -3,
                right: -3,
                child: Container(width: 10, height: 10, decoration: ShapeDecoration(color: p.rust, shape: const CircleBorder())),
              ),
          ],
        ),
      ),
      ),
    );
  }
}

/// "Deleted · Undo" on a scrap of dark card.
class _UndoBar extends StatelessWidget {
  const _UndoBar({required this.onUndo});
  final VoidCallback onUndo;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    return _PopIn(
      child: CustomPaint(
        painter: NotePainter(face: DeskPalette.day.mine, seed: 13, p: p, dark: true, lift: 1.6),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 7, 8, 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Deleted', style: type.small.copyWith(color: DeskPalette.day.mineInk)),
              const SizedBox(width: 12),
              GestureDetector(
                key: const ValueKey('undo'),
                onTap: onUndo,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  child: Text(
                    'Undo',
                    style: type.script.copyWith(
                      fontSize: 21,
                      color: DeskPalette.day.stampOnMine,
                      decoration: TextDecoration.underline,
                      decorationColor: DeskPalette.day.stampOnMine.withValues(alpha: 0.6),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../theme/app_theme.dart';
import 'chrome.dart' show AppTabItem;

/// A tab root's scroll view with a large title that scrolls away entirely,
/// as in Instagram (spec addendum 2026-12-05).
///
/// At rest: a row of round actions over the bare background ([leading] on
/// the left, [actions] on the right), then the optional [meta] line and the
/// [title] in `largeTitle`. All of it scrolls with the content; once content
/// passes under the status bar, a strip of frosted glass keeps the status
/// icons readable.
///
/// A bar stays at the top only when it has a job. Wrap the screen's one
/// primary button in a [MorphingAction]: when the button scrolls up to the
/// top it morphs into a compact pill ("Start") in a glass bar that grows
/// out from under the status bar, with [MorphingAction.barTitle] beside it,
/// as Hue keeps its whole-home switch in view. Scrolling back reverses it;
/// a scroll that stops halfway through the morph snaps to the nearer end.
/// [MorphingAction.avatar] flies a round avatar to the bar's top right the
/// same way (Hub's profile).
///
/// For a screen of several swipeable pages under one title (Progress), use
/// [LargeTitleTabView] instead.
class LargeTitleScrollView extends StatefulWidget {
  const LargeTitleScrollView({
    super.key,
    required this.title,
    this.meta,
    this.leading,
    this.actions = const [],
    this.background,
    required this.slivers,
  });

  final String title;

  /// Art painted behind the header that scrolls away with it (the
  /// [AccentBackdrop] on the black background). It gets a box twice as
  /// tall as the status bar plus the top row.
  final Widget? background;

  /// One optional `meta` line above the large title.
  final String? meta;

  /// A round [IconAction] at the start of the top row.
  final Widget? leading;

  /// Round [IconAction]s at the end of the top row.
  final List<Widget> actions;

  final List<Widget> slivers;

  /// Height of the top row, and of the bar a [MorphingAction] brings back.
  static const double barHeight = 56;

  /// The scroll distance over which a [MorphingAction] flies into the bar.
  static const double morphTravel = 72;

  @override
  State<LargeTitleScrollView> createState() => _LargeTitleScrollViewState();
}

/// What a [MorphingAction] hands its [LargeTitleScrollView].
class _MorphData {
  const _MorphData({
    required this.label,
    required this.compactLabel,
    required this.icon,
    required this.barTitle,
    required this.onPressed,
    this.flyer,
  });

  final String label;
  final String compactLabel;
  final IconData icon;
  final String? barTitle;
  final VoidCallback onPressed;

  /// For [MorphingAction.avatar]: the avatar, which flies to the end of
  /// the bar unchanged instead of turning into a pill.
  final Widget? flyer;
}

class _LargeTitleScrollViewState extends State<LargeTitleScrollView> {
  final _controller = ScrollController();
  final _stackKey = GlobalKey();

  /// The scroll offset, which drives the glass and the morph.
  final _offset = ValueNotifier<double>(0);

  /// Bumped when the registered action or its measured place changes.
  final _actionTick = ValueNotifier<int>(0);

  _MorphingActionState? _action;

  /// The action's rect in scroll-content coordinates (top includes the
  /// scroll offset at the time it was measured).
  Rect? _actionRect;
  bool _measureScheduled = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
  }

  @override
  void dispose() {
    _controller.dispose();
    _offset.dispose();
    _actionTick.dispose();
    super.dispose();
  }

  void _onScroll() {
    _offset.value = _controller.offset;
    _syncHidden();
  }

  // ── The registered action ──────────────────────────────────────────────

  /// Called from the action's build-phase hooks, so the overlay hears of
  /// it after the frame (via [_measure]), never during the build.
  void _register(_MorphingActionState action) {
    if (_action != action) _actionRect = null;
    _action = action;
    _scheduleMeasure();
  }

  void _unregister(_MorphingActionState action) {
    if (_action != action) return;
    _action = null;
    _actionRect = null;
    // May run while the tree is being torn down: notify after the frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _actionTick.value++;
    });
  }

  void _scheduleMeasure() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted) return;
      _measure();
    });
  }

  /// Records where the action sits in the content, after layout. Skipped
  /// while it is far off screen (kept alive but not laid out).
  void _measure() {
    final action = _action;
    if (action == null || !mounted || !action.mounted) return;
    final box = action.context.findRenderObject();
    final stack = _stackKey.currentContext?.findRenderObject();
    if (box is! RenderBox || stack is! RenderBox) return;
    if (!box.attached || !box.hasSize) return;
    final offset = _controller.hasClients ? _controller.offset : 0.0;
    final known = _actionRect;
    if (known != null && known.top - offset < -box.size.height * 4) {
      _actionTick.value++; // keep the last place, show the new label
      return;
    }
    final at = box.localToGlobal(Offset.zero, ancestor: stack);
    _actionRect = Offset(at.dx, at.dy + offset) & box.size;
    // Always notify: the label or callback may have changed too.
    _actionTick.value++;
    _syncHidden();
  }

  double get _barBottom =>
      MediaQuery.paddingOf(context).top + LargeTitleScrollView.barHeight;

  /// How far the action has flown into the bar: 0 (in its card) to 1.
  double _morph(double offset) {
    final rect = _actionRect;
    if (_action == null || rect == null) return 0;
    final travelled = _barBottom - (rect.top - offset);
    return (travelled / LargeTitleScrollView.morphTravel).clamp(0.0, 1.0);
  }

  void _syncHidden() {
    final action = _action;
    if (action == null || !mounted) return;
    action.hidden.value = _morph(_offset.value) > 0;
  }

  bool _onScrollEnd(ScrollEndNotification n) {
    if (n.depth != 0 || !_controller.hasClients) return false;
    final rect = _actionRect;
    final p = _morph(_controller.offset);
    if (rect == null || p <= 0 || p >= 1) return false;
    final start = rect.top - _barBottom;
    final target = p < 0.5 ? start : start + LargeTitleScrollView.morphTravel;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_controller.hasClients) return;
      _controller.animateTo(
        target.clamp(0.0, _controller.position.maxScrollExtent),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;

    final header = _LargeTitleHeader(
      title: widget.title,
      topInset: top,
      meta: widget.meta,
      leading: widget.leading,
      actions: widget.actions,
      background: widget.background,
    );

    return _MorphScope(
      state: this,
      child: NotificationListener<ScrollEndNotification>(
        onNotification: _onScrollEnd,
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (_) {
            _scheduleMeasure();
            return false;
          },
          child: Stack(
            key: _stackKey,
            children: [
              MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: CustomScrollView(
                  controller: _controller,
                  slivers: [
                    SliverToBoxAdapter(child: header),
                    ...widget.slivers,
                  ],
                ),
              ),
              Positioned.fill(
                child: ListenableBuilder(
                  listenable: Listenable.merge([_offset, _actionTick]),
                  builder: (context, _) => _overlay(context, top),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The status-bar glass, the bar and the morphing pill.
  Widget _overlay(BuildContext context, double top) {
    final t = context.type;
    final offset = _offset.value;
    final width = MediaQuery.sizeOf(context).width;
    final action = _action?._data;
    final actionRect = _actionRect;
    final p = action == null ? 0.0 : _morph(offset);
    final e = Curves.easeInOutCubic.transform(p);

    // Glass behind the status bar as soon as content passes under it;
    // with an action, the bar grows out of it.
    final glass = (offset / AppSpace.lg).clamp(0.0, 1.0);
    final glassHeight = top + LargeTitleScrollView.barHeight * e;

    final children = <Widget>[
      if (glass > 0 && glassHeight > 0)
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: glassHeight,
          child: AbsorbPointer(
            absorbing: p > 0.5,
            child: _Glass(amount: glass),
          ),
        ),
    ];

    if (action != null && actionRect != null && p > 0) {
      // Where it lands: the end of the bar, centred. An avatar keeps its
      // size; a button becomes a compact pill.
      final Size landed;
      if (action.flyer != null) {
        landed = actionRect.size;
      } else {
        final compact = TextPainter(
          text: TextSpan(text: action.compactLabel, style: t.button),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        landed = Size(
          AppSpace.lg + _iconSize + AppSpace.xs + compact.width + AppSpace.lg,
          _pillHeight,
        );
        compact.dispose();
      }
      final target = Rect.fromLTWH(
        width - AppSpace.gutter - landed.width,
        top + (LargeTitleScrollView.barHeight - landed.height) / 2,
        landed.width,
        landed.height,
      );
      final rect = Rect.lerp(actionRect.shift(Offset(0, -offset)), target, e)!;
      final titleShown = ((p - 0.5) * 2).clamp(0.0, 1.0);

      children
        ..add(
          Positioned(
            left: AppSpace.gutter + AppSpace.xs,
            right: width - target.left + AppSpace.md,
            top: top,
            height: LargeTitleScrollView.barHeight * e,
            child: IgnorePointer(
              child: ClipRect(
                child: Opacity(
                  opacity: titleShown,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      action.barTitle ?? widget.title,
                      style: t.headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ),
          ),
        )
        ..add(
          Positioned.fromRect(
            rect: rect,
            child: action.flyer != null
                ? _MorphAvatar(data: action)
                : _MorphPill(data: action, morph: e),
          ),
        );
    }

    return Stack(children: children);
  }
}

const double _iconSize = 20;
const double _pillHeight = 40;

/// The primary button on its way into the bar: the full label fades into
/// an icon and a short label as it shrinks and rounds into a pill.
class _MorphPill extends StatelessWidget {
  const _MorphPill({required this.data, required this.morph});

  final _MorphData data;

  /// 0 (the button in its card) to 1 (the pill in the bar), eased.
  final double morph;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final style = t.button.copyWith(color: c.onCta);
    // One label at a time: the full one is gone before the short one
    // shows, so the two never overlap.
    final fullShown = (1 - morph / 0.35).clamp(0.0, 1.0);
    final compactShown = ((morph - 0.45) / 0.35).clamp(0.0, 1.0);

    return Semantics(
      button: true,
      label: data.compactLabel,
      excludeSemantics: true,
      child: Material(
        color: c.cta,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(
          lerpDouble(AppRadius.button, _pillHeight / 2, morph)!,
        ),
        child: InkWell(
          onTap: data.onPressed,
          highlightColor: c.pressedOverlay,
          splashColor: c.pressedOverlay,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Opacity(
                opacity: fullShown,
                child: Text(
                  data.label,
                  style: style,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                ),
              ),
              Opacity(
                opacity: compactShown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(data.icon, size: _iconSize, color: c.onCta),
                    const SizedBox(width: AppSpace.xs),
                    Text(
                      data.compactLabel,
                      style: style,
                      maxLines: 1,
                      softWrap: false,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// An avatar on its way to the end of the bar: itself, tappable.
class _MorphAvatar extends StatelessWidget {
  const _MorphAvatar({required this.data});

  final _MorphData data;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: data.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: data.onPressed,
        child: FittedBox(child: data.flyer),
      ),
    );
  }
}

class _MorphScope extends InheritedWidget {
  const _MorphScope({required this.state, required super.child});

  final _LargeTitleScrollViewState state;

  @override
  bool updateShouldNotify(_MorphScope old) => old.state != state;
}

/// The screen's primary button, which flies into the top bar of the
/// enclosing [LargeTitleScrollView] as a compact pill when it scrolls up
/// to the top (the Today screen's "Start workout" becomes "▶ Start").
/// Outside a [LargeTitleScrollView] it is just [child].
///
/// [child] is the button as it sits in its card (a [PrimaryButton]); give
/// the same [onPressed] here, which the pill calls. [label] must match the
/// button's label so the hand-over is seamless.
///
/// [MorphingAction.avatar] instead flies a round avatar, unchanged, to the
/// end of the bar (Hub's profile). One morphing action per screen.
class MorphingAction extends StatefulWidget {
  const MorphingAction({
    super.key,
    required this.label,
    required this.compactLabel,
    this.icon = Icons.play_arrow_rounded,
    this.barTitle,
    required this.onPressed,
    required this.child,
  }) : avatar = false;

  /// A round avatar ([child], an [IconTile] or a photo) that flies to the
  /// top right of the bar as it scrolls up, and back. [label] is what
  /// screen readers say for it there ("Profile"); [onPressed] is what a
  /// tap on it does in the bar.
  const MorphingAction.avatar({
    super.key,
    required this.label,
    this.barTitle,
    required this.onPressed,
    required this.child,
  }) : compactLabel = label,
       icon = Icons.person_rounded,
       avatar = true;

  /// Flies [child] itself rather than turning into a pill.
  final bool avatar;

  /// The full button's label ("Start workout").
  final String label;

  /// The pill's label in the bar ("Start").
  final String compactLabel;
  final IconData icon;

  /// Shown at the start of the bar beside the pill ("Pull Day A"); the
  /// screen's title when null.
  final String? barTitle;
  final VoidCallback onPressed;
  final Widget child;

  @override
  State<MorphingAction> createState() => _MorphingActionState();
}

class _MorphingActionState extends State<MorphingAction>
    with AutomaticKeepAliveClientMixin {
  /// True while the pill stands in for the button.
  final hidden = ValueNotifier<bool>(false);
  _LargeTitleScrollViewState? _host;

  _MorphData get _data => _MorphData(
    label: widget.label,
    compactLabel: widget.compactLabel,
    icon: widget.icon,
    barTitle: widget.barTitle,
    onPressed: widget.onPressed,
    flyer: widget.avatar ? widget.child : null,
  );

  // Stay alive while scrolled far away, so the pill keeps working.
  @override
  bool get wantKeepAlive => _host != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final host = context
        .dependOnInheritedWidgetOfExactType<_MorphScope>()
        ?.state;
    if (host != _host) {
      _host?._unregister(this);
      _host = host;
      _host?._register(this);
      updateKeepAlive();
    }
  }

  @override
  void didUpdateWidget(MorphingAction oldWidget) {
    super.didUpdateWidget(oldWidget);
    _host?._register(this);
  }

  @override
  void dispose() {
    _host?._unregister(this);
    hidden.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ValueListenableBuilder<bool>(
      valueListenable: hidden,
      builder: (context, isHidden, child) => IgnorePointer(
        ignoring: isHidden,
        child: Opacity(opacity: isHidden ? 0 : 1, child: child),
      ),
      child: widget.child,
    );
  }
}

/// The scrolling header of [LargeTitleScrollView] and [LargeTitleTabView]:
/// the row of round actions, then the meta line and the large title, with
/// optional art behind it.
class _LargeTitleHeader extends StatelessWidget {
  const _LargeTitleHeader({
    required this.title,
    required this.topInset,
    this.meta,
    this.leading,
    this.actions = const [],
    this.background,
    this.bottom = AppSpace.sm,
  });

  final String title;

  /// The status bar's height, read before the scroll view removes it.
  final double topInset;
  final String? meta;
  final Widget? leading;
  final List<Widget> actions;
  final Widget? background;

  /// Space under the title.
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final Widget header = Padding(
      padding: EdgeInsets.only(top: topInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: LargeTitleScrollView.barHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
              child: Row(
                children: [
                  ?leading,
                  const Spacer(),
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0) const SizedBox(width: AppSpace.sm),
                    actions[i],
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpace.gutter + AppSpace.xs,
              AppSpace.xs,
              AppSpace.gutter,
              bottom,
            ),
            child: Semantics(
              header: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (meta != null) Text(meta!, style: t.meta),
                  Text(
                    title,
                    style: t.largeTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    final art = background;
    if (art == null) return header;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 2 * (topInset + LargeTitleScrollView.barHeight),
          child: art,
        ),
        header,
      ],
    );
  }
}

/// Frosted glass ([AppColors.headerGlass] over an [AppBlur.chrome] blur),
/// faded in by [amount] (0–1). Fades by scaling the blur and the tint, not
/// with an Opacity: a backdrop filter under an opacity layer blurs nothing.
class _Glass extends StatelessWidget {
  const _Glass({required this.amount});

  final double amount;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (amount <= 0) return const SizedBox.expand();
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: AppBlur.chrome * amount,
          sigmaY: AppBlur.chrome * amount,
        ),
        child: ColoredBox(
          color: c.headerGlass.withValues(alpha: c.headerGlass.a * amount),
        ),
      ),
    );
  }
}

// ─── Several pages under one title (Progress) ───────────────────────────────

/// Pages under one large title, switched with Instagram-style icon tabs
/// ([IconTabBar]) or by swiping left and right (spec addendum 2026-12-05).
///
/// The header (actions row, meta, large title) scrolls away; the tabs then
/// stick under the status bar on frosted glass, as on an Instagram profile.
/// Each page scrolls on its own and keeps its place when you swipe away
/// and back.
class LargeTitleTabView extends StatefulWidget {
  const LargeTitleTabView({
    super.key,
    required this.title,
    this.meta,
    this.leading,
    this.actions = const [],
    required this.tabs,
    required this.pages,
    this.initialIndex = 0,
    this.controller,
  }) : assert(tabs.length == pages.length),
       assert(controller == null || controller.length == tabs.length);

  final String title;
  final String? meta;
  final Widget? leading;
  final List<Widget> actions;

  /// One per page: its icon (outlined) and filled `selectedIcon`, and a
  /// label for screen readers and the long-press tooltip.
  final List<AppTabItem> tabs;

  /// Each page's slivers, in tab order. Give them the screen gutters; the
  /// view adds the room under the tab bar.
  final List<List<Widget>> pages;
  final int initialIndex;

  /// Drives the pages from outside (Progress opens on a page asked for
  /// elsewhere). Owned by the caller; [initialIndex] is then ignored.
  final TabController? controller;

  @override
  State<LargeTitleTabView> createState() => _LargeTitleTabViewState();
}

class _LargeTitleTabViewState extends State<LargeTitleTabView>
    with SingleTickerProviderStateMixin {
  /// Space between the large title and the top of the tab strip.
  static const _titleGap = AppSpace.lg;

  TabController? _own;
  TabController get _tabs => widget.controller ?? _own!;
  final _outer = ScrollController();

  /// The header's scroll offset, and whether the tabs are stuck at the top.
  final _offset = ValueNotifier<double>(0);
  final _stuck = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _own = TabController(
        length: widget.tabs.length,
        vsync: this,
        initialIndex: widget.initialIndex,
      );
    }
    _outer.addListener(() {
      _offset.value = _outer.offset;
      _stuck.value = _outer.offset >= _outer.position.maxScrollExtent - 0.5;
    });
  }

  @override
  void dispose() {
    _own?.dispose();
    _outer.dispose();
    _offset.dispose();
    _stuck.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom + AppSpace.xl;

    return Stack(
      children: [
        MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: NestedScrollView(
            controller: _outer,
            headerSliverBuilder: (context, _) => [
              // The tab strip carries the status bar's height above it
              // (where it sticks). Under the title that would be a loose
              // gap, so the header gives back what exceeds [_titleGap] and
              // paints its last bit into the strip's clear top.
              SliverToBoxAdapter(
                child: _TrimBottom(
                  trim: math.max(0, top - _titleGap),
                  child: _LargeTitleHeader(
                    title: widget.title,
                    topInset: top,
                    meta: widget.meta,
                    leading: widget.leading,
                    actions: widget.actions,
                    bottom: math.max(0, _titleGap - top),
                  ),
                ),
              ),
              SliverOverlapAbsorber(
                handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                  context,
                ),
                sliver: SliverPersistentHeader(
                  pinned: true,
                  delegate: _TabStripDelegate(
                    top: top,
                    controller: _tabs,
                    items: widget.tabs,
                    stuck: _stuck,
                  ),
                ),
              ),
            ],
            body: TabBarView(
              controller: _tabs,
              children: [
                for (var i = 0; i < widget.pages.length; i++)
                  Builder(
                    builder: (context) => CustomScrollView(
                      key: PageStorageKey<String>('page-$i'),
                      slivers: [
                        SliverOverlapInjector(
                          handle:
                              NestedScrollView.sliverOverlapAbsorberHandleFor(
                                context,
                              ),
                        ),
                        ...widget.pages[i],
                        SliverToBoxAdapter(child: SizedBox(height: bottom)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        // Glass behind the status bar while the title passes under it;
        // once the tabs stick, their strip carries the glass.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: top,
          child: IgnorePointer(
            child: ListenableBuilder(
              listenable: Listenable.merge([_offset, _stuck]),
              builder: (context, _) => _Glass(
                amount: _stuck.value
                    ? 0
                    : (_offset.value / AppSpace.lg).clamp(0.0, 1.0),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TabStripDelegate extends SliverPersistentHeaderDelegate {
  _TabStripDelegate({
    required this.top,
    required this.controller,
    required this.items,
    required this.stuck,
  });

  final double top;
  final TabController controller;
  final List<AppTabItem> items;
  final ValueListenable<bool> stuck;

  @override
  double get minExtent => top + IconTabBar.height;

  @override
  double get maxExtent => minExtent;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    return ValueListenableBuilder<bool>(
      valueListenable: stuck,
      builder: (context, isStuck, child) => Stack(
        fit: StackFit.expand,
        children: [if (isStuck) const _Glass(amount: 1), child!],
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: IconTabBar(controller: controller, items: items),
      ),
    );
  }

  @override
  bool shouldRebuild(_TabStripDelegate old) =>
      old.top != top ||
      old.controller != controller ||
      old.items != items ||
      old.stuck != stuck;
}

/// Instagram's profile tabs: a full-width row of icons with no track. The
/// selected icon is `text` and filled, the others `textMuted` and
/// outlined; a short `text` underline sits under the selected one and
/// follows the finger while the pages swipe. Each icon's label is read out
/// and shown on long press.
class IconTabBar extends StatelessWidget {
  const IconTabBar({super.key, required this.controller, required this.items});

  final TabController controller;
  final List<AppTabItem> items;

  static const double height = 48;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final animation = controller.animation!;
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, box) {
          final cell = box.maxWidth / items.length;
          return AnimatedBuilder(
            animation: animation,
            builder: (context, _) {
              final at = animation.value;
              final current = at.round();
              return Stack(
                children: [
                  Row(
                    children: [
                      for (var i = 0; i < items.length; i++)
                        SizedBox(
                          width: cell,
                          child: Semantics(
                            button: true,
                            selected: i == current,
                            label: items[i].label,
                            child: Tooltip(
                              message: items[i].label,
                              excludeFromSemantics: true,
                              child: InkResponse(
                                onTap: () => controller.animateTo(i),
                                radius: 28,
                                highlightColor: c.pressedOverlay,
                                splashColor: c.pressedOverlay,
                                child: Center(
                                  child: Icon(
                                    i == current
                                        ? items[i].selectedIcon ?? items[i].icon
                                        : items[i].icon,
                                    size: 24,
                                    color: i == current ? c.text : c.textMuted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  Positioned(
                    left: at * cell + cell * 0.16,
                    width: cell * 0.68,
                    bottom: 0,
                    height: 2,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.text,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// Lays its child out at full height but reports [trim] less, so whatever
/// follows overlaps the child's bottom. Paints unclipped.
class _TrimBottom extends SingleChildRenderObjectWidget {
  const _TrimBottom({required this.trim, super.child});

  final double trim;

  @override
  _RenderTrimBottom createRenderObject(BuildContext context) =>
      _RenderTrimBottom(trim);

  @override
  void updateRenderObject(BuildContext context, _RenderTrimBottom r) =>
      r.trim = trim;
}

class _RenderTrimBottom extends RenderProxyBox {
  _RenderTrimBottom(this._trim);

  double _trim;
  set trim(double value) {
    if (value == _trim) return;
    _trim = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child!;
    child.layout(constraints, parentUsesSize: true);
    size = constraints.constrain(
      Size(child.size.width, math.max(0, child.size.height - _trim)),
    );
  }
}

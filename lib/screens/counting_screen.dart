import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mantra_japa_counter/theme/theme.dart';
import 'package:mantra_japa_counter/l10n/app_localizations.dart';
import 'package:mantra_japa_counter/models/meru_pause_mode.dart';
import 'package:mantra_japa_counter/providers/counting_provider.dart';
import 'package:mantra_japa_counter/providers/app_providers.dart';
import 'package:mantra_japa_counter/providers/settings_provider.dart';
import 'package:mantra_japa_counter/core/constants/app_constants.dart';
import 'package:mantra_japa_counter/core/utils/mala.dart';
import 'package:mantra_japa_counter/core/utils/mala_text.dart';
import 'package:mantra_japa_counter/services/dnd_service.dart';
import 'package:mantra_japa_counter/widgets/temple_decorations.dart';
import 'package:mantra_japa_counter/widgets/temple_mala_circle.dart';

/// Active counting screen — Temple variation.
///
/// Taps inside the bead circle increment the count; taps elsewhere are
/// inert. The mala (108 beads, drawn as 27 segments × 4 beads) is sized
/// responsively to the available space, with the live session count
/// displayed in EB Garamond italic at the centre.
class CountingScreen extends ConsumerStatefulWidget {
  final String counterId;
  const CountingScreen({super.key, required this.counterId});

  @override
  ConsumerState<CountingScreen> createState() => _CountingScreenState();
}

class _CountingScreenState extends ConsumerState<CountingScreen>
    with WidgetsBindingObserver {
  // Two-finger horizontal swipe across the medallion fires one decrement per
  // gesture sequence. Pointers are tracked manually via Listener so we can
  // distinguish a single-finger tap (count up) from a multi-finger swipe.
  final Map<int, Offset> _activePointers = {};
  bool _swipeDecrementFired = false;
  static const double _swipeThresholdPx = 40;

  /// Kept here so DND can be restored in [dispose], when `ref` can no longer
  /// be used.
  late final DndService _dndService;

  @override
  void initState() {
    super.initState();
    _dndService = ref.read(dndServiceProvider);
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() {
      ref.read(countingNotifierProvider(widget.counterId).notifier).init();
      final settings = ref.read(settingsNotifierProvider);
      if (settings.dndEnabled) {
        ref.read(dndServiceProvider).setDndEnabled(true);
      }
    });
  }

  @override
  void dispose() {
    _dndService.restoreDnd();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      ref.read(countingNotifierProvider(widget.counterId).notifier).onPause();
      ref.read(dndServiceProvider).restoreDnd();
    } else if (state == AppLifecycleState.resumed) {
      ref.read(countingNotifierProvider(widget.counterId).notifier).onResume();
      final settings = ref.read(settingsNotifierProvider);
      if (settings.dndEnabled) {
        ref.read(dndServiceProvider).setDndEnabled(true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final countingState = ref.watch(countingNotifierProvider(widget.counterId));
    final session = countingState.session;
    final settings = ref.watch(settingsNotifierProvider);
    final isDimmed = settings.dimmedChantingMode;

    if (session == null) {
      return Scaffold(
        backgroundColor: isDimmed ? const Color(0xFF0D0A07) : TempleColors.bg,
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final counterAsync = ref.watch(_counterProvider(widget.counterId));
    final counter = counterAsync.value;

    // Live totals: state.lifetimeTotal already includes initialCount + DB SUM
    // (which itself includes this session up to lastDbWrittenCount). Adding
    // unflushedCount picks up the taps that haven't been persisted yet.
    final lifetimeWithSession = countingState.liveLifetimeTotal;
    final todayWithSession = countingState.liveTodayTotal;
    final isLifetimeGoalReached =
        counter?.isLifetimeGoalAchieved(lifetimeWithSession) ?? false;
    final isDailyGoalReached =
        counter?.isDailyGoalAchieved(todayWithSession) ?? false;

    // The session keeps the mala count it started with. With no mala count
    // the centre shows the whole session and the ring shows goal progress.
    final malaSize = session.malaSize;
    final hasMala = session.hasMala;
    final sessionMalas = session.malas;
    final sessionInMala = session.chants;
    final beadsRemaining = hasMala ? malaSize - sessionInMala : 0;
    final ringFill = hasMala
        ? malaRingFill(sessionInMala, malaSize)
        : noMalaRingFill(
            todayCount: todayWithSession,
            dailyGoal: counter?.dailyGoal ?? 0,
            lifetimeCount: lifetimeWithSession,
            lifetimeGoal: counter?.goal ?? 0,
          );

    return PopScope(
      // System back (gesture or hardware) must flush pending taps before
      // popping — otherwise the counter card on the list screen reads a
      // stale total from the DB. See _saveAndExit / completeSession.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _saveAndExit(context);
      },
      child: Scaffold(
        backgroundColor: isDimmed ? const Color(0xFF0D0A07) : TempleColors.bg,
        body: SafeArea(
          child: Column(
            children: [
              _topBar(context, isDimmed: isDimmed),
              _mantraTitle(session.counterName, isDimmed: isDimmed),
              if (countingState.resumedFromEarlierDay)
                _UnfinishedMalaBanner(
                  chants: sessionInMala,
                  malaSize: malaSize,
                  malaFinished: countingState.earlierDayMalaFinished,
                  isDimmed: isDimmed,
                  onStartNew: () => ref
                      .read(countingNotifierProvider(widget.counterId).notifier)
                      .finishAndStartNew(),
                ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final available = math.min(
                      constraints.maxWidth,
                      constraints.maxHeight,
                    );
                    final medallion = (available * 0.98).clamp(240.0, 520.0);
                    final mala = medallion / 1.14;
                    final tapRadius = mala / 2;
                    final center = Offset(medallion / 2, medallion / 2);
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        Center(
                          child: SizedBox(
                            width: medallion,
                            height: medallion,
                            child: Listener(
                              behavior: HitTestBehavior.translucent,
                              onPointerDown: (event) {
                                _activePointers[event.pointer] = event.position;
                              },
                              onPointerMove: _onPointerMove,
                              onPointerUp: _onPointerEnd,
                              onPointerCancel: _onPointerEnd,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTapUp: (details) {
                                  if ((details.localPosition - center)
                                          .distance <=
                                      tapRadius) {
                                    ref
                                        .read(
                                          countingNotifierProvider(
                                            widget.counterId,
                                          ).notifier,
                                        )
                                        .tap();
                                  }
                                },
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    // A warm amber glow is the pacing hint.
                                    AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 600,
                                      ),
                                      curve: Curves.easeInOut,
                                      width: medallion,
                                      height: medallion,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: isDimmed
                                            ? const Color(0xFF14100B)
                                            : TempleColors.cardSoft,
                                        boxShadow: [
                                          BoxShadow(
                                            color: TempleColors.sandal
                                                .withValues(
                                                  alpha: countingState.isRushing
                                                      ? 0.55
                                                      : 0.0,
                                                ),
                                            blurRadius: 28,
                                            spreadRadius: 4,
                                          ),
                                        ],
                                      ),
                                    ),
                                    TempleMedallion(
                                      size: medallion,
                                      color: isDailyGoalReached
                                          ? TempleColors.vermillionDeep
                                          : (isDimmed
                                                ? TempleColors.sandal
                                                : TempleColors.vermillion),
                                      opacity: isDailyGoalReached
                                          ? 0.45
                                          : (isDimmed ? 0.20 : 0.28),
                                    ),
                                    TempleMalaCircle(
                                      count: ringFill.beads,
                                      goal: AppConstants.ringBeads,
                                      arcFraction:
                                          ringFill.mode == MalaRingMode.percent
                                          ? ringFill.fraction
                                          : null,
                                      diameter: medallion,
                                      goalReached: isDailyGoalReached,
                                      child: _centerNumber(
                                        sessionInMala: sessionInMala,
                                        sessionMalas: sessionMalas,
                                        malaSize: malaSize,
                                        beadsRemaining: beadsRemaining,
                                        isLifetimeGoalReached:
                                            isLifetimeGoalReached,
                                        isDailyGoalReached: isDailyGoalReached,
                                        isDimmed: isDimmed,
                                      ),
                                    ),
                                    if (countingState.isMeruPause)
                                      _MeruPauseOverlay(
                                        // New key per mala so the ring restarts.
                                        key: ValueKey(session.tapCount),
                                        diameter: mala * 0.78,
                                        seconds: countingState.meruPauseSeconds,
                                        byTaps:
                                            countingState.meruPauseMode ==
                                            MeruPauseMode.taps,
                                        tapsTotal:
                                            countingState.meruPauseTapsTotal,
                                        tapsLeft:
                                            countingState.meruPauseTapsLeft,
                                        isDimmed: isDimmed,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          child: _PacingHintPill(
                            visible: countingState.isRushing,
                            isDimmed: isDimmed,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              _footer(
                lifetimeTotal: lifetimeWithSession,
                todayTotal: todayWithSession,
                sessionTotal: session.tapCount,
                malaSize: malaSize,
                counterGoal: counter?.goal ?? 0,
                dailyGoal: counter?.dailyGoal ?? 0,
                isDailyGoalReached: isDailyGoalReached,
                isDimmed: isDimmed,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Top bar ───────────────────────────────────────────────────────────────
  Widget _topBar(BuildContext context, {required bool isDimmed}) {
    final l = AppLocalizations.of(context);
    final backBg = isDimmed ? const Color(0xFF1E1912) : TempleColors.card;
    final backBorder = isDimmed ? const Color(0xFF2E261C) : TempleColors.line;
    final iconColor = isDimmed ? TempleColors.sandal : TempleColors.ink;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Material(
            color: backBg,
            shape: StadiumBorder(side: BorderSide(color: backBorder)),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => _saveAndExit(context),
              child: SizedBox(
                width: 64,
                height: 44,
                child: Center(
                  child: Icon(Icons.arrow_back, size: 22, color: iconColor),
                ),
              ),
            ),
          ),
          // Flexible: the pill gets only the space left between the buttons
          // and shrinks its text instead of overflowing (long Malayalam
          // "paused" text on narrow phones).
          Flexible(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: _SessionDurationPill(
                counterId: widget.counterId,
                isDimmed: isDimmed,
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Material(
                color: backBg,
                shape: CircleBorder(side: BorderSide(color: backBorder)),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () {
                    ref
                        .read(settingsNotifierProvider.notifier)
                        .setDimmedChantingMode(!isDimmed);
                  },
                  child: SizedBox(
                    width: 38,
                    height: 38,
                    child: Center(
                      child: Icon(
                        isDimmed
                            ? Icons.nightlight_round
                            : Icons.nightlight_outlined,
                        size: 18,
                        color: iconColor,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                tooltip: l.more,
                onSelected: (v) => _onMenu(context, v),
                offset: const Offset(0, 44),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: backBg,
                    border: Border.fromBorderSide(
                      BorderSide(color: backBorder),
                    ),
                  ),
                  child: Center(
                    child: Icon(Icons.more_vert, size: 18, color: iconColor),
                  ),
                ),
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'history', child: Text(l.history)),
                  PopupMenuItem(value: 'about', child: Text(l.menuAbout)),
                  PopupMenuItem(value: 'settings', child: Text(l.menuSettings)),
                  if ((ref
                              .read(countingNotifierProvider(widget.counterId))
                              .session
                              ?.tapCount ??
                          0) >
                      0)
                    PopupMenuItem(
                      value: 'finish_start_new',
                      child: Text(l.finishAndStartNew),
                    ),
                  PopupMenuItem(
                    value: 'reset_session',
                    child: Text(l.resetSession),
                  ),
                  PopupMenuItem(
                    value: 'reset_counter',
                    child: Text(l.resetCounter),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _mantraTitle(String name, {required bool isDimmed}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
      child: Column(
        children: [
          SizedBox(
            height: 40,
            child: Center(
              child: TempleArch(
                width: 200,
                height: 36,
                opacity: isDimmed ? 0.35 : 0.25,
                color: isDimmed ? TempleColors.sandal : TempleColors.vermillion,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            name,
            textAlign: TextAlign.center,
            style: AppTheme.mal(
              fontSize: 22,
              height: 1.2,
              color: isDimmed ? const Color(0xFFF5E6CC) : TempleColors.ink,
            ),
          ),
        ],
      ),
    );
  }

  Widget _centerNumber({
    required int sessionInMala,
    required int sessionMalas,
    required int malaSize,
    required int beadsRemaining,
    required bool isLifetimeGoalReached,
    required bool isDailyGoalReached,
    required bool isDimmed,
  }) {
    final l = AppLocalizations.of(context);
    final countColor = isDimmed ? const Color(0xFFF5E6CC) : TempleColors.ink;
    final subColor = isDimmed ? TempleColors.sandal : TempleColors.ink;
    final hasMala = malaSize > 0;
    final goalReached = isLifetimeGoalReached || isDailyGoalReached;
    final subtitle = !hasMala
        ? null
        : malaSize == AppConstants.defaultMalaSize
        ? l.ofOneHundredEight
        : l.ofMalaCount(malaSize);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          sessionInMala.toString(),
          style: AppTheme.serif(
            fontSize: 96,
            height: 0.85,
            letterSpacing: -3,
            color: countColor,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(subtitle, style: AppTheme.serif(fontSize: 14, color: subColor)),
        ],
        // With no mala count there are no beads to count down; the row only
        // shows when a goal is reached.
        if (hasMala || goalReached) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (isLifetimeGoalReached || isDailyGoalReached)
                      ? TempleColors.vermillion
                      : TempleColors.tulsi,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                isLifetimeGoalReached
                    ? l.lifetimeGoalCaps
                    : isDailyGoalReached
                    ? l.dailyGoalCaps
                    : l.beadsRemainCaps(beadsRemaining),
                style: AppTheme.sans(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: (isLifetimeGoalReached || isDailyGoalReached)
                      ? TempleColors.vermillionDeep
                      : subColor,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ],
        if (sessionMalas > 0) ...[
          const SizedBox(height: 6),
          Text(
            l.malaThisSession(sessionMalas),
            style: AppTheme.serif(
              fontSize: 11,
              color: isDimmed
                  ? TempleColors.sandal
                  : TempleColors.vermillionDeep,
            ),
          ),
        ],
      ],
    );
  }

  // Two-finger horizontal swipe across the medallion = decrement once.
  // The Listener tracks pointers manually so a single-finger tap (handled by
  // the inner GestureDetector's onTapUp) can be cleanly distinguished from a
  // multi-finger swipe.
  void _onPointerMove(PointerMoveEvent event) {
    if (_swipeDecrementFired || _activePointers.length < 2) return;
    final start = _activePointers[event.pointer];
    if (start == null) return;
    if ((event.position.dx - start.dx).abs() < _swipeThresholdPx) return;

    _swipeDecrementFired = true;
    ref.read(countingNotifierProvider(widget.counterId).notifier).decrement();
    final settings = ref.read(settingsNotifierProvider);
    if (settings.vibrationEnabled) {
      unawaited(
        ref
            .read(hapticFeedbackServiceProvider)
            .undoPulse(strength: settings.vibrationStrengthPercent / 100),
      );
    }
  }

  void _onPointerEnd(PointerEvent event) {
    _activePointers.remove(event.pointer);
    if (_activePointers.isEmpty) {
      _swipeDecrementFired = false;
    }
  }

  Widget _footer({
    required int lifetimeTotal,
    required int todayTotal,
    required int sessionTotal,
    required int malaSize,
    required int counterGoal,
    required int dailyGoal,
    required bool isDailyGoalReached,
    required bool isDimmed,
  }) {
    final l = AppLocalizations.of(context);
    final hasMala = malaSize > 0;
    // Finished malas only (["0 malas"]); a goal shows ["0/10 malas"]. Parts,
    // so a long line (Sanskrit adds the unfinished mala) breaks only between them.
    List<String>? malas(int count, int goal) => !hasMala
        ? null
        : goal > 0
        ? [malaGoalText(l, count, goal, malaSize)]
        : malaDoneParts(l, count, malaSize);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
      child: Column(
        children: [
          _FooterStat(
            label: l.footerLifetime,
            chants: counterGoal > 0
                ? '$lifetimeTotal/$counterGoal'
                : '$lifetimeTotal',
            chantsUnit: l.unitChants,
            malas: malas(lifetimeTotal, counterGoal),
            isDimmed: isDimmed,
          ),
          const SizedBox(height: 6),
          _FooterStat(
            label: l.footerDaily,
            chants: dailyGoal > 0 ? '$todayTotal/$dailyGoal' : '$todayTotal',
            chantsUnit: l.unitChants,
            malas: malas(todayTotal, dailyGoal),
            highlighted: isDailyGoalReached,
            isDimmed: isDimmed,
          ),
          const SizedBox(height: 6),
          _FooterStat(
            label: l.footerSession,
            chants: '$sessionTotal',
            chantsUnit: l.unitChants,
            malas: malas(sessionTotal, 0),
            isDimmed: isDimmed,
          ),
        ],
      ),
    );
  }

  // ── Menu / dialogs ────────────────────────────────────────────────────────
  void _onMenu(BuildContext context, String action) {
    switch (action) {
      case 'history':
        context.push('/history?counterId=${widget.counterId}');
      case 'about':
        context.push('/counter/${widget.counterId}');
      case 'settings':
        context.push('/settings');
      case 'finish_start_new':
        ref
            .read(countingNotifierProvider(widget.counterId).notifier)
            .finishAndStartNew();
      case 'reset_session':
        _confirmResetSession(context);
      case 'reset_counter':
        _confirmResetCounter(context);
    }
  }

  Future<void> _saveAndExit(BuildContext context) async {
    ref.read(dndServiceProvider).restoreDnd();
    await ref
        .read(countingNotifierProvider(widget.counterId).notifier)
        .completeSession();
    if (context.mounted) context.pop();
  }

  void _confirmResetSession(BuildContext context) {
    final l = AppLocalizations.of(context);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l.resetSessionTitle),
        content: Text(l.resetSessionMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              ref
                  .read(countingNotifierProvider(widget.counterId).notifier)
                  .resetSession();
            },
            child: Text(
              l.reset,
              style: const TextStyle(color: TempleColors.vermillionDeep),
            ),
          ),
        ],
      ),
    );
  }

  void _confirmResetCounter(BuildContext context) {
    final l = AppLocalizations.of(context);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l.resetCounterTitle),
        content: Text(l.resetCounterMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await ref
                  .read(countingNotifierProvider(widget.counterId).notifier)
                  .resetCounter();
            },
            child: Text(
              l.resetAll,
              style: const TextStyle(color: TempleColors.vermillionDeep),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatTime(int ms) {
  final secs = ms ~/ 1000;
  final mins = secs ~/ 60;
  final hours = mins ~/ 60;
  if (hours > 0) {
    return '${hours.toString().padLeft(2, '0')}:${(mins % 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}';
  }
  return '${mins.toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}';
}

/// Isolated duration pill widget that ticks its own 1-second timer without
/// triggering a rebuild of the main counting screen.
class _SessionDurationPill extends ConsumerStatefulWidget {
  final String counterId;
  final bool isDimmed;

  const _SessionDurationPill({required this.counterId, required this.isDimmed});

  @override
  ConsumerState<_SessionDurationPill> createState() =>
      _SessionDurationPillState();
}

class _SessionDurationPillState extends ConsumerState<_SessionDurationPill>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startTimerIfNeeded();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _stopTimer();
    } else if (state == AppLifecycleState.resumed) {
      _startTimerIfNeeded();
    }
  }

  void _startTimerIfNeeded() {
    final session = ref
        .read(countingNotifierProvider(widget.counterId))
        .session;
    if (session != null && !session.isPaused) {
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(
      countingNotifierProvider(widget.counterId).select((s) => s.session),
    );
    final isPaused = session?.isPaused ?? false;
    final durationMs = session?.duration ?? 0;

    if (isPaused && _timer != null) {
      _stopTimer();
    } else if (!isPaused && _timer == null) {
      _startTimerIfNeeded();
    }

    final l = AppLocalizations.of(context);
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final timeStr = _formatTime(durationMs);

    final bgColor = widget.isDimmed
        ? const Color(0xFF1E1912)
        : TempleColors.cardSoft;
    final borderColor = widget.isDimmed
        ? const Color(0xFF2E261C)
        : TempleColors.sandal.withValues(alpha: 0.33);
    final textColor = widget.isDimmed
        ? TempleColors.sandal
        : TempleColors.vermillion;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isPaused)
            Icon(Icons.pause_circle_filled, size: 14, color: textColor)
          else
            TempleDiyaIcon(size: 14, color: textColor),
          const SizedBox(width: 6),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                isPaused ? l.pausedWithTime(timeStr) : timeStr,
                maxLines: 1,
                softWrap: false,
                style: AppTheme.sans(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                  // Wide spacing suits English capitals ("PAUSED") but
                  // pulls Malayalam and Sanskrit letters apart.
                  letterSpacing: isEnglish ? 1.5 : 0,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FooterStat extends StatelessWidget {
  final String label;
  final String chants;

  /// Unit word after [chants], e.g. "chants".
  final String chantsUnit;

  /// Mala text parts (["0 malas"], or two in Sanskrit), joined by "·". When
  /// they do not fit on one line, the line breaks at the "·" instead of the
  /// text shrinking. Null when the counter has no mala count; the malas
  /// column is hidden.
  final List<String>? malas;
  final bool highlighted;
  final bool isDimmed;

  const _FooterStat({
    required this.label,
    required this.chants,
    required this.chantsUnit,
    this.malas,
    this.highlighted = false,
    this.isDimmed = false,
  });

  @override
  Widget build(BuildContext context) {
    final cardColor = highlighted
        ? (isDimmed ? TempleColors.vermillionDeep : TempleColors.vermillion)
        : (isDimmed ? const Color(0xFF16120D) : TempleColors.card);
    final borderColor = highlighted
        ? TempleColors.vermillion
        : (isDimmed
              ? const Color(0xFF2E261C)
              : TempleColors.sandal.withValues(alpha: 0.45));
    final shadowColor = isDimmed
        ? Colors.transparent
        : (highlighted ? TempleColors.vermillionDeep : TempleColors.sandal);
    final textColor = highlighted
        ? TempleColors.bg
        : (isDimmed ? const Color(0xFFE8D9B8) : TempleColors.ink);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
        boxShadow: isDimmed
            ? null
            : [
                BoxShadow(
                  color: shadowColor.withValues(alpha: 0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
                BoxShadow(
                  color: shadowColor.withValues(alpha: 0.18),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label.toUpperCase(),
            style: AppTheme.eyebrow(
              fontSize: 9,
              color: textColor,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          // The chants side takes only the width it needs (at most 55%), so
          // the longer mala text gets the rest instead of a fixed half.
          LayoutBuilder(
            builder: (context, constraints) => Row(
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * 0.55,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: _row(
                      chants,
                      chantsUnit,
                      fontSize: 18,
                      valueColor: textColor,
                      suffixColor: textColor,
                    ),
                  ),
                ),
                if (malas != null) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final (i, part) in malas!.indexed)
                          Text(
                            // Later parts start with the "·" separator.
                            i == 0 ? part : '${labelSeparator.trim()} $part',
                            textAlign: TextAlign.end,
                            style: AppTheme.serif(
                              fontSize: 14,
                              color: textColor,
                              fontStyle: FontStyle.normal,
                              height: 1,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(
    String value,
    String suffix, {
    required double fontSize,
    required Color valueColor,
    required Color suffixColor,
  }) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: value,
            style: AppTheme.serif(
              fontSize: fontSize,
              color: valueColor,
              fontStyle: FontStyle.normal,
              height: 1,
            ),
          ),
          const WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: SizedBox(width: 3),
          ),
          TextSpan(
            text: suffix,
            style: AppTheme.serif(
              fontSize: fontSize * 0.78,
              color: suffixColor,
              fontStyle: FontStyle.normal,
              height: 1,
            ),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.fade,
      softWrap: false,
    );
  }
}

// Provider for a single counter (used in CountingScreen for goal info)
final _counterProvider = FutureProvider.autoDispose.family((
  ref,
  String counterId,
) async {
  final repo = ref.watch(japaCounterRepositoryProvider);
  return repo.getCounterById(counterId);
});

/// Soft overlay shown inside the mala during the Meru pause: a lotus, a
/// short line, and a ring. In a pause by time the ring runs down over the
/// pause time; in a pause by taps it steps down with each pause tap, and a
/// line shows how many pause taps are left.
class _MeruPauseOverlay extends StatelessWidget {
  final double diameter;
  final int seconds;
  final bool byTaps;
  final int tapsTotal;
  final int tapsLeft;
  final bool isDimmed;

  const _MeruPauseOverlay({
    super.key,
    required this.diameter,
    required this.seconds,
    required this.byTaps,
    required this.tapsTotal,
    required this.tapsLeft,
    required this.isDimmed,
  });

  Widget _ring(Color accent) {
    Widget indicator(double value) => CircularProgressIndicator(
      value: value,
      strokeWidth: 2,
      color: accent.withValues(alpha: 0.6),
      backgroundColor: Colors.transparent,
    );
    if (byTaps) {
      final fraction = tapsTotal > 0 ? tapsLeft / tapsTotal : 0.0;
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 1, end: fraction),
        duration: const Duration(milliseconds: 300),
        builder: (context, value, _) => indicator(value),
      );
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1, end: 0),
      duration: Duration(seconds: seconds),
      builder: (context, value, _) => indicator(value),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final bg = isDimmed ? const Color(0xF014100B) : const Color(0xF2F7EED8);
    final ink = isDimmed ? const Color(0xFFF5E6CC) : TempleColors.ink;
    final accent = isDimmed ? TempleColors.sandal : TempleColors.vermillion;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 500),
      builder: (context, fade, child) => Opacity(opacity: fade, child: child),
      child: Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: diameter - 12,
              height: diameter - 12,
              child: _ring(accent),
            ),
            Padding(
              padding: EdgeInsets.all(diameter * 0.14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TempleLotusIcon(size: 40, color: accent),
                  const SizedBox(height: 10),
                  Text(
                    l.meruPauseTitle,
                    textAlign: TextAlign.center,
                    style: AppTheme.serif(fontSize: 22, color: ink),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l.meruPauseMessage,
                    textAlign: TextAlign.center,
                    style: AppTheme.serif(
                      fontSize: 13,
                      color: isDimmed ? TempleColors.sandal : TempleColors.ink2,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  if (byTaps) ...[
                    const SizedBox(height: 8),
                    Text(
                      l.meruPauseTapsLeft(tapsLeft),
                      textAlign: TextAlign.center,
                      style: AppTheme.serif(fontSize: 14, color: accent),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Gentle pill shown when the user taps faster than a natural pace. It only
/// fades in and out; it never takes taps.
class _PacingHintPill extends StatelessWidget {
  final bool visible;
  final bool isDimmed;

  const _PacingHintPill({required this.visible, required this.isDimmed});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 600),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: isDimmed
                ? const Color(0xFF1E1912)
                : TempleColors.sandal.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: TempleColors.sandal.withValues(alpha: 0.5),
            ),
          ),
          child: Text(
            l.pacingHintMessage,
            textAlign: TextAlign.center,
            style: AppTheme.serif(
              fontSize: 13,
              color: isDimmed ? TempleColors.sandal : TempleColors.ink2,
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown when an unfinished mala from an earlier day is resumed. Not a
/// dialog — the user can just keep tapping to finish the mala, or press
/// "Start new" to keep those counts in history and begin again at 0.
class _UnfinishedMalaBanner extends StatelessWidget {
  final int chants;
  final int malaSize;

  /// The earlier-day mala is done; the user is counting a new mala in the
  /// same session, so the "N/mala" text no longer fits.
  final bool malaFinished;
  final bool isDimmed;
  final VoidCallback onStartNew;

  const _UnfinishedMalaBanner({
    required this.chants,
    required this.malaSize,
    required this.malaFinished,
    required this.isDimmed,
    required this.onStartNew,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final textColor = isDimmed ? TempleColors.sandal : TempleColors.ink2;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
        decoration: BoxDecoration(
          color: isDimmed
              ? const Color(0xFF1E1912)
              : TempleColors.sandal.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: TempleColors.sandal.withValues(alpha: 0.5)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                malaFinished
                    ? l.earlierDaySessionBanner
                    : l.unfinishedMalaBanner(chants, malaSize),
                style: AppTheme.serif(fontSize: 13, color: textColor),
              ),
            ),
            TextButton(
              onPressed: onStartNew,
              style: TextButton.styleFrom(
                foregroundColor: isDimmed
                    ? TempleColors.sandal
                    : TempleColors.vermillion,
              ),
              child: Text(l.startNewSession),
            ),
          ],
        ),
      ),
    );
  }
}

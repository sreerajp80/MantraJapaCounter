import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mantra_japa_counter/core/constants/app_constants.dart';
import 'package:mantra_japa_counter/core/utils/mala.dart';
import 'package:mantra_japa_counter/providers/app_providers.dart';
import 'package:mantra_japa_counter/providers/counters_provider.dart';
import 'package:mantra_japa_counter/providers/current_day_provider.dart';

class CounterStats {
  final int totalCount;
  final int todayCount;
  final int totalMalas;
  final int todayMalas;
  final double averageDaily;

  const CounterStats({
    required this.totalCount,
    required this.todayCount,
    required this.totalMalas,
    required this.todayMalas,
    required this.averageDaily,
  });
}

/// Per-counter statistics used by CounterListScreen cards and AboutCounterScreen.
///
/// Formula:
///   totalCount = counter.initialCount + SUM(session.count) for the counter
///   todayCount = SUM(session.count) for sessions since today's midnight
final counterStatsProvider = FutureProvider.autoDispose
    .family<CounterStats, String>((ref, counterId) async {
      // Re-run when the date changes so "today" numbers reset on a new day.
      ref.watch(currentDayProvider);
      final repo = ref.watch(japaCounterRepositoryProvider);
      // Watch the counters list so edits (e.g. changing initialCount) refresh stats
      // immediately without needing to leave and re-enter the screen.
      final counters = await ref.watch(countersNotifierProvider.future);
      final counter = counters.where((c) => c.id == counterId).firstOrNull;
      final dbTotal = await repo.getTotalCountForCounter(counterId);
      final today = await repo.getTodayCountForCounter(counterId);
      final initial = counter?.initialCount ?? 0;
      final total = initial + dbTotal;
      final malaSize = counter?.malaSize ?? AppConstants.defaultMalaSize;
      return CounterStats(
        totalCount: total,
        todayCount: today,
        // Finished malas only, so 15 chants is 0 malas, not 1.
        totalMalas: malasOf(total, malaSize),
        todayMalas: malasOf(today, malaSize),
        averageDaily: 0, // computed separately for the about screen
      );
    });

final counterAverageProvider = FutureProvider.autoDispose
    .family<double, ({String counterId, int startDateMs})>((ref, args) async {
      final repo = ref.watch(japaCounterRepositoryProvider);
      return repo.getAverageDailyCountForCounter(
        args.counterId,
        args.startDateMs,
      );
    });

/// Aggregate "today" stats across all active counters — drives the summary
/// pill at the top of CounterListScreen.
class TodayAggregate {
  final int chants;
  final int malas;
  final int counters;
  const TodayAggregate({
    required this.chants,
    required this.malas,
    required this.counters,
  });
}

final todayAggregateProvider = FutureProvider.autoDispose<TodayAggregate>((
  ref,
) async {
  // Re-run when the date changes so "today" numbers reset on a new day.
  ref.watch(currentDayProvider);
  final repo = ref.watch(japaCounterRepositoryProvider);
  final counters = await ref.watch(countersNotifierProvider.future);
  final active = counters.where((c) => c.isActive).toList();
  var totalChants = 0;
  var totalMalas = 0;
  var usedToday = 0;
  for (final c in active) {
    final today = await repo.getTodayCountForCounter(c.id);
    if (today > 0) usedToday++;
    totalChants += today;
    // Counters can have different mala counts, so add each one's own
    // finished malas.
    totalMalas += malasOf(today, c.malaSize);
  }
  return TodayAggregate(
    chants: totalChants,
    malas: totalMalas,
    counters: usedToday,
  );
});

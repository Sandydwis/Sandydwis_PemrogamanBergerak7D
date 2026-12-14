enum PeriodKind { week, month, year, custom }

class TransactionPeriod {
  TransactionPeriod._(this.kind, this.start, this.endExclusive);

  factory TransactionPeriod.week(DateTime day) {
    final monday = DateTime(day.year, day.month, day.day - day.weekday + 1);
    return TransactionPeriod._(
      PeriodKind.week,
      monday,
      DateTime(monday.year, monday.month, monday.day + 7),
    );
  }

  factory TransactionPeriod.month(DateTime day) => TransactionPeriod._(
    PeriodKind.month,
    DateTime(day.year, day.month),
    DateTime(day.year, day.month + 1),
  );

  factory TransactionPeriod.year(DateTime day) => TransactionPeriod._(
    PeriodKind.year,
    DateTime(day.year),
    DateTime(day.year + 1),
  );

  factory TransactionPeriod.custom(DateTime first, DateTime last) {
    final start = DateTime(first.year, first.month, first.day);
    final end = DateTime(last.year, last.month, last.day + 1);
    if (!start.isBefore(end)) throw ArgumentError('Invalid date range');
    return TransactionPeriod._(PeriodKind.custom, start, end);
  }

  factory TransactionPeriod.recentDays(DateTime last, int days) {
    if (days < 1) throw ArgumentError.value(days);
    return TransactionPeriod.custom(
      DateTime(last.year, last.month, last.day - days + 1), last,
    );
  }

  factory TransactionPeriod.recentMonth(DateTime last) {
    final previous = DateTime(last.year, last.month - 1);
    final lastOfPrevious = DateTime(last.year, last.month, 0).day;
    return TransactionPeriod.custom(
      DateTime(previous.year, previous.month,
        last.day <= lastOfPrevious ? last.day : lastOfPrevious),
      last,
    );
  }

  final PeriodKind kind;
  final DateTime start;
  final DateTime endExclusive;

  DateTime get lastDay =>
      DateTime(endExclusive.year, endExclusive.month, endExclusive.day - 1);

  bool contains(DateTime day) {
    final localDate = DateTime(day.year, day.month, day.day);
    return !localDate.isBefore(start) && localDate.isBefore(endExclusive);
  }

  TransactionPeriod shift(int step) => switch (kind) {
    PeriodKind.week => TransactionPeriod.week(
      DateTime(start.year, start.month, start.day + step * 7),
    ),
    PeriodKind.month => TransactionPeriod.month(
      DateTime(start.year, start.month + step),
    ),
    PeriodKind.year => TransactionPeriod.year(DateTime(start.year + step)),
    PeriodKind.custom => this,
  };
}

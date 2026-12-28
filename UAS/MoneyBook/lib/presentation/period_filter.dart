import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../domain/transaction_period.dart';
import '../l10n/language.dart';
import 'formatters.dart';

String transactionPeriodLabel(TransactionPeriod? period) {
  if (period == null) return tr("Semua tanggal");
  if (period.kind == PeriodKind.month) return monthLabel(period.start);
  if (period.kind == PeriodKind.year) return period.start.year.toString();
  final last = period.lastDay;
  if (last == period.start) return dateLabel(last);
  final local = DateFormat('d MMM', Language.dateLocale);
  final start = period.start.year == last.year
      ? local.format(period.start) : dateLabel(period.start);
  return '$start – ${dateLabel(last)}';
}

class PeriodFilter extends StatelessWidget {
  const PeriodFilter({super.key, required this.period, required this.onChanged});

  final TransactionPeriod? period;
  final ValueChanged<TransactionPeriod?> onChanged;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () async {
      final selection = await showDialog<({TransactionPeriod? period})>(
        context: context,
        builder: (_) => _PeriodCalendar(period: period),
      );
      if (context.mounted && selection != null) onChanged(selection.period);
    },
    icon: const Icon(Icons.calendar_month_outlined, size: 19),
    label: Text(transactionPeriodLabel(period), maxLines: 2),
    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
  );
}

class _PeriodCalendar extends StatefulWidget {
  const _PeriodCalendar({required this.period});
  final TransactionPeriod? period;

  @override
  State<_PeriodCalendar> createState() => _PeriodCalendarState();
}

class _PeriodCalendarState extends State<_PeriodCalendar> {
  static final _first = DateTime(2000);
  static final _last = DateTime(2100, 12, 31);
  late DateTime _month = DateUtils.dateOnly(widget.period?.lastDay ?? DateTime.now());
  DateTime? _start;

  void _finish(TransactionPeriod? period) {
    Navigator.pop(context, (period: period));
  }

  void _pick(DateTime day) {
    final start = _start;
    if (start == null) {
      setState(() => _start = day);
    } else {
      _finish(day.isBefore(start)
          ? TransactionPeriod.custom(day, start)
          : TransactionPeriod.custom(start, day));
    }
  }

  Future<void> _pickYear() async {
    final date = await showDialog<DateTime>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: SizedBox(
          width: 300,
          height: 260,
          child: YearPicker(
            firstDate: _first,
            lastDate: _last,
            selectedDate: _month,
            onChanged: (date) => Navigator.pop(dialogContext, date),
          ),
        ),
      ),
    );
    if (mounted && date != null) {
      setState(() => _month = DateTime(date.year, _month.month));
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final locale = MaterialLocalizations.of(context);
    final firstOffset = DateUtils.firstDayOffset(_month.year, _month.month, locale);
    final dayCount = DateUtils.getDaysInMonth(_month.year, _month.month);
    final previous = DateTime(_month.year, _month.month - 1);
    final next = DateTime(_month.year, _month.month + 1);
    final active = widget.period;
    return AlertDialog(
      contentPadding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      content: SizedBox(
        width: 350,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 4,
                children: [
                  TextButton(onPressed: () => _finish(null), child: Text(tr("Semua tanggal"))),
                  TextButton(
                    onPressed: () => _finish(TransactionPeriod.recentDays(today, 7)),
                    child: Text(tr("7 hari terakhir")),
                  ),
                  TextButton(
                    onPressed: () => _finish(TransactionPeriod.recentMonth(today)),
                    child: Text(tr("1 bulan terakhir")),
                  ),
                ],
              ),
              Row(
                children: [
                  IconButton(
                    tooltip: tr("Periode sebelumnya"),
                    onPressed: previous.isBefore(_first) ? null : () => setState(() => _month = previous),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: TextButton(
                      onPressed: _pickYear,
                      child: Text(monthLabel(_month), textAlign: TextAlign.center),
                    ),
                  ),
                  IconButton(
                    tooltip: tr("Periode berikutnya"),
                    onPressed: next.isAfter(_last) ? null : () => setState(() => _month = next),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              GridView.count(
                crossAxisCount: 7,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (var i = 0; i < 7; i++)
                    Center(child: Text(locale.narrowWeekdays[(locale.firstDayOfWeekIndex + i) % 7])),
                  for (var i = 0; i < firstOffset; i++) const SizedBox.shrink(),
                  for (var i = 1; i <= dayCount; i++)
                    _day(DateTime(_month.year, _month.month, i), active),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                _start == null
                    ? tr("Ketuk tanggal awal, lalu tanggal akhir.")
                    : tr("Awal {0}. Ketuk tanggal akhir.", [dateLabel(_start!)]),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr("Batal"))),
      ],
    );
  }

  Widget _day(DateTime date, TransactionPeriod? active) {
    final colors = Theme.of(context).colorScheme;
    final selected = _start == date;
    final inRange = _start == null && (active?.contains(date) ?? false);
    return Semantics(
      selected: selected || inRange,
      label: dateLabel(date),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => _pick(date),
        child: Ink(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected ? colors.primary : inRange ? colors.primaryContainer : null,
          ),
          child: Center(child: Text(
            date.day.toString(),
            style: selected ? TextStyle(color: colors.onPrimary) : null,
          )),
        ),
      ),
    );
  }
}

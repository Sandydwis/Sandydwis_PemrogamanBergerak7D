import '../l10n/language.dart';

import 'package:intl/intl.dart';

String money(int v) => NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp',
  decimalDigits: 0,
).format(v);
String dateLabel(DateTime d) =>
    DateFormat('d MMMM yyyy', Language.dateLocale).format(d);
String monthLabel(DateTime d) =>
    DateFormat('MMMM yyyy', Language.dateLocale).format(d);

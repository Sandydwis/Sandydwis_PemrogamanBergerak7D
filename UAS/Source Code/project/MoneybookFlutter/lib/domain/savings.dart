import 'ledger.dart';

const savingsCategories = [
  'Kendaraan',
  'Dana darurat',
  'Pendidikan',
  'Liburan',
  'Rumah',
  'Gawai',
  'Lainnya',
];

class SavingsGoal {
  const SavingsGoal(this.id, this.name, this.category, this.target, this.due);
  final String id, name, category;
  final int target;
  final DateTime? due;

  void validate() {
    if (name.trim().isEmpty ||
        name.length > 60 ||
        !savingsCategories.contains(category) ||
        target < 1 ||
        target > 9000000000000) {
      throw const FormatException(
        'Periksa nama, kategori, dan nominal target.',
      );
    }
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name.trim(),
    'category': category,
    'target': target,
    'due': due == null ? null : dayKey(due!),
  };

  factory SavingsGoal.fromMap(Map<String, Object?> row) => SavingsGoal(
    row['id'] as String,
    row['name'] as String,
    row['category'] as String,
    row['target'] as int,
    DateTime.tryParse(row['due'] as String? ?? ''),
  );
}

class SavingsDeposit {
  const SavingsDeposit(this.goalId, this.walletId, this.amount, this.date);
  final String goalId, walletId;
  final int amount;
  final DateTime date;

  void validate() {
    if (amount < 1 || amount > 9000000000000) {
      throw const FormatException('Masukkan nominal setoran yang valid.');
    }
  }

  Map<String, Object?> toMap() => {
    'goal_id': goalId,
    'wallet_id': walletId,
    'amount': amount,
    'date': dayKey(date),
  };

  factory SavingsDeposit.fromMap(Map<String, Object?> row) => SavingsDeposit(
    row['goal_id'] as String,
    row['wallet_id'] as String,
    row['amount'] as int,
    DateTime.parse(row['date'] as String),
  );
}

int reservedIn(Iterable<SavingsDeposit> deposits, String walletId) => deposits
    .where((d) => d.walletId == walletId)
    .fold(0, (sum, d) => sum + d.amount);

int availableIn(
  Iterable<LedgerEntry> entries,
  Iterable<SavingsDeposit> deposits,
  String walletId,
) =>
    LedgerSummary(entries.where((e) => e.wallet.id == walletId)).balance -
    reservedIn(deposits, walletId);

void checkReserved(int balance, int reserved) {
  if (reserved > 0 && balance < reserved) {
    throw const FormatException(
      'Saldo tersedia kurang. Kurangi alokasi target dari dompet ini terlebih dahulu.',
    );
  }
}

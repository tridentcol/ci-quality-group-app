import '../../../core/utils/text_match.dart';
import 'expense.dart';

enum PhotoFilter {
  all('Todos'),
  withPhoto('Con foto'),
  withoutPhoto('Sin foto');

  const PhotoFilter(this.label);
  final String label;

  bool matches(Expense e) => switch (this) {
        PhotoFilter.all => true,
        PhotoFilter.withPhoto => e.hasPhoto,
        PhotoFilter.withoutPhoto => !e.hasPhoto,
      };
}

/// Filtros del buscador de gastos. Inmutable; [matches] decide si pasa uno.
class ExpenseFilters {
  const ExpenseFilters({
    this.query = '',
    this.category,
    this.paidBy,
    this.photo = PhotoFilter.all,
    this.minAmount,
    this.maxAmount,
  });

  final String query;
  final String? category;
  final String? paidBy;
  final PhotoFilter photo;
  final num? minAmount;
  final num? maxAmount;

  ExpenseFilters copyWith({
    String? query,
    String? category,
    bool clearCategory = false,
    String? paidBy,
    bool clearPaidBy = false,
    PhotoFilter? photo,
    num? minAmount,
    bool clearMinAmount = false,
    num? maxAmount,
    bool clearMaxAmount = false,
  }) =>
      ExpenseFilters(
        query: query ?? this.query,
        category: clearCategory ? null : (category ?? this.category),
        paidBy: clearPaidBy ? null : (paidBy ?? this.paidBy),
        photo: photo ?? this.photo,
        minAmount: clearMinAmount ? null : (minAmount ?? this.minAmount),
        maxAmount: clearMaxAmount ? null : (maxAmount ?? this.maxAmount),
      );

  int get activeCount =>
      (category != null ? 1 : 0) +
      (paidBy != null ? 1 : 0) +
      (photo != PhotoFilter.all ? 1 : 0) +
      (minAmount != null || maxAmount != null ? 1 : 0);

  bool get isEmpty => activeCount == 0 && query.trim().isEmpty;

  bool matches(Expense e) {
    if (category != null && e.category != category) return false;
    if (paidBy != null && e.paidBy != paidBy) return false;
    if (!photo.matches(e)) return false;
    if (minAmount != null && e.amount < minAmount!) return false;
    if (maxAmount != null && e.amount > maxAmount!) return false;
    final q = normalizeForMatch(query);
    if (q.isNotEmpty) {
      final hay = normalizeForMatch(
        '${e.description} ${e.category ?? ''} ${e.paidBy} ${e.fundingSource ?? ''} ${e.notes ?? ''} '
        '${e.createdByName}',
      );
      if (!q.split(' ').every(hay.contains)) return false;
    }
    return true;
  }
}

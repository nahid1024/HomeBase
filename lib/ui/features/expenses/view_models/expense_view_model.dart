import 'package:flutter/foundation.dart';

import '../../../../data/repositories/homebase_seed_data.dart';
import '../../../../domain/models/expense_models.dart';

enum ExpenseFilter { all, expense, income, subscription }

class ExpenseViewModel extends ChangeNotifier {
  ExpenseViewModel()
    : _accounts = HomeBaseSeedData.accounts(),
      _budgets = HomeBaseSeedData.budgets(),
      _transactions = HomeBaseSeedData.transactions();

  List<Account> _accounts;
  List<Budget> _budgets;
  List<ExpenseTransaction> _transactions;
  String? _selectedAccountFilter;
  ExpenseFilter _typeFilter = ExpenseFilter.all;

  List<Account> get accounts => List.unmodifiable(_accounts);
  List<Budget> get budgets => List.unmodifiable(_budgets);
  String? get selectedAccountFilter => _selectedAccountFilter;
  ExpenseFilter get typeFilter => _typeFilter;

  double get netBalance =>
      _accounts.fold<double>(0, (sum, acc) => sum + acc.balance);

  Budget? get primaryBudget => _budgets.isNotEmpty ? _budgets.first : null;

  List<ExpenseTransaction> get filteredTransactions {
    return _transactions.where((tx) {
      if (_selectedAccountFilter != null &&
          tx.accountName != _selectedAccountFilter) {
        return false;
      }
      return switch (_typeFilter) {
        ExpenseFilter.all => true,
        ExpenseFilter.expense => tx.type == TransactionType.expense,
        ExpenseFilter.income => tx.type == TransactionType.income,
        ExpenseFilter.subscription => tx.type == TransactionType.subscription,
      };
    }).toList();
  }

  int get totalTransactionsCount => _transactions.length;

  void selectAccountFilter(String? accountName) {
    if (_selectedAccountFilter == accountName) {
      _selectedAccountFilter = null;
    } else {
      _selectedAccountFilter = accountName;
    }
    notifyListeners();
  }

  void selectTypeFilter(ExpenseFilter filter) {
    if (_typeFilter == filter) return;
    _typeFilter = filter;
    notifyListeners();
  }

  void addAccount({required String name, required double initialBalance}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    _accounts = [
      ..._accounts,
      Account(
        id: 'acc-${DateTime.now().microsecondsSinceEpoch}',
        name: trimmed,
        balance: initialBalance,
      ),
    ];
    notifyListeners();
  }

  void addBudget({
    required String name,
    required double limit,
    String? categoryFilter,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || limit <= 0) return;
    _budgets = [
      ..._budgets,
      Budget(
        id: 'bud-${DateTime.now().microsecondsSinceEpoch}',
        name: trimmed,
        subtitle: categoryFilter == null
            ? 'Monthly budget · Custom'
            : 'Category budget · $categoryFilter',
        limit: limit,
        spent: 0,
        categoryFilter: categoryFilter,
      ),
    ];
    notifyListeners();
  }

  void addTransaction({
    required String title,
    required double amount,
    required String category,
    required String accountName,
  }) {
    final trimmed = title.trim();
    if (trimmed.isEmpty || amount <= 0) return;

    final type = switch (category) {
      'Subscription' => TransactionType.subscription,
      'Income' => TransactionType.income,
      _ => TransactionType.expense,
    };

    final tx = ExpenseTransaction(
      id: 'tx-${DateTime.now().microsecondsSinceEpoch}',
      title: trimmed,
      category: category,
      accountName: accountName,
      amount: amount,
      type: type,
      iconKey: switch (category) {
        'Groceries' => 'shopping_bag',
        'Dining' => 'local_cafe',
        'Subscription' => 'autorenew',
        'Transport' => 'directions_car',
        'Income' => 'south_west',
        _ => 'receipt_long',
      },
    );

    _transactions = [tx, ..._transactions];

    _accounts = _accounts.map((acc) {
      if (acc.name != accountName) return acc;
      final delta = type == TransactionType.income ? amount : -amount;
      return acc.copyWith(balance: acc.balance + delta);
    }).toList();

    if (type != TransactionType.income) {
      _budgets = _budgets.map((b) {
        if (b.categoryFilter == null || b.categoryFilter == category) {
          return b.copyWith(spent: b.spent + amount);
        }
        return b;
      }).toList();
    }

    notifyListeners();
  }

  void reset() {
    _accounts = HomeBaseSeedData.accounts();
    _budgets = HomeBaseSeedData.budgets();
    _transactions = HomeBaseSeedData.transactions();
    _selectedAccountFilter = null;
    _typeFilter = ExpenseFilter.all;
    notifyListeners();
  }
}

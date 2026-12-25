import 'package:flutter/foundation.dart';

import '../../../../data/repositories/homebase_seed_data.dart';
import '../../../../domain/models/expense_models.dart';

enum ExpenseFilter { all, expense, income, transfer }

class ExpenseViewModel extends ChangeNotifier {
  ExpenseViewModel()
    : _accounts = HomeBaseSeedData.accounts(),
      _budgets = HomeBaseSeedData.budgets(),
      _transactions = HomeBaseSeedData.transactions();

  static const List<String> _defaultExpenseCategories = [
    'Groceries',
    'Dining',
    'Subscription',
    'Transport',
  ];

  static const List<String> _defaultIncomeCategories = [
    'Salary',
    'Freelance',
    'Gift',
    'Other',
  ];

  List<Account> _accounts;
  List<Budget> _budgets;
  List<ExpenseTransaction> _transactions;
  List<String> _expenseCategories = List<String>.from(
    _defaultExpenseCategories,
  );
  List<String> _incomeCategories = List<String>.from(_defaultIncomeCategories);
  String? _selectedAccountFilter;
  ExpenseFilter _typeFilter = ExpenseFilter.all;

  List<Account> get accounts => List.unmodifiable(_accounts);
  List<Budget> get budgets => List.unmodifiable(_budgets);
  List<String> get expenseCategories => List.unmodifiable(_expenseCategories);
  List<String> get incomeCategories => List.unmodifiable(_incomeCategories);
  String? get selectedAccountFilter => _selectedAccountFilter;
  ExpenseFilter get typeFilter => _typeFilter;

  double get netBalance =>
      _accounts.fold<double>(0, (sum, acc) => sum + acc.balance);

  Budget? get primaryBudget => _budgets.isNotEmpty ? _budgets.first : null;

  List<ExpenseTransaction> get filteredTransactions {
    return _transactions.where((tx) {
      if (_selectedAccountFilter != null &&
          tx.accountName != _selectedAccountFilter &&
          tx.toAccountName != _selectedAccountFilter) {
        return false;
      }
      return switch (_typeFilter) {
        ExpenseFilter.all => true,
        ExpenseFilter.expense => tx.type == TransactionType.expense,
        ExpenseFilter.income => tx.type == TransactionType.income,
        ExpenseFilter.transfer => tx.type == TransactionType.transfer,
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

  void addCategory({required bool isIncome, required String name}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final list = isIncome ? _incomeCategories : _expenseCategories;
    if (list.any((c) => c.toLowerCase() == trimmed.toLowerCase())) return;
    if (isIncome) {
      _incomeCategories = [..._incomeCategories, trimmed];
    } else {
      _expenseCategories = [..._expenseCategories, trimmed];
    }
    notifyListeners();
  }

  void deleteCategory({required bool isIncome, required String name}) {
    final list = isIncome ? _incomeCategories : _expenseCategories;
    if (list.length <= 1) return;
    final next = list.where((c) => c != name).toList();
    if (next.length == list.length) return;
    if (isIncome) {
      _incomeCategories = next;
    } else {
      _expenseCategories = next;
    }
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

  void updateAccount({
    required String accountId,
    required String name,
    required double balance,
  }) {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return;
    final idx = _accounts.indexWhere((a) => a.id == accountId);
    if (idx == -1) return;

    final oldName = _accounts[idx].name;
    final nextAccounts = [..._accounts];
    nextAccounts[idx] = _accounts[idx].copyWith(
      name: cleanName,
      balance: balance,
    );
    _accounts = nextAccounts;

    if (oldName != cleanName) {
      if (_selectedAccountFilter == oldName) {
        _selectedAccountFilter = cleanName;
      }
      _transactions = _transactions.map((tx) {
        final matchFrom = tx.accountName == oldName;
        final matchTo = tx.toAccountName == oldName;
        if (!matchFrom && !matchTo) return tx;
        return tx.copyWith(
          accountName: matchFrom ? cleanName : tx.accountName,
          toAccountName: matchTo ? cleanName : tx.toAccountName,
        );
      }).toList();
    }

    notifyListeners();
  }

  void deleteAccount(String accountId) {
    final idx = _accounts.indexWhere((a) => a.id == accountId);
    if (idx == -1) return;
    final removedName = _accounts[idx].name;
    _accounts = [..._accounts]..removeAt(idx);
    if (_selectedAccountFilter == removedName) {
      _selectedAccountFilter = null;
    }
    notifyListeners();
  }

  String? transferFunds({
    required String fromAccountId,
    required String toAccountId,
    required double amount,
  }) {
    if (amount <= 0) return 'Enter a valid transfer amount.';
    final fromIdx = _accounts.indexWhere((a) => a.id == fromAccountId);
    final toIdx = _accounts.indexWhere((a) => a.id == toAccountId);
    if (fromIdx == -1 || toIdx == -1 || fromIdx == toIdx) {
      return 'Select a destination account.';
    }

    final src = _accounts[fromIdx];
    final dest = _accounts[toIdx];
    if (amount > src.balance) {
      return 'Insufficient balance in ${src.name}.';
    }

    final nextAccounts = [..._accounts];
    nextAccounts[fromIdx] = src.copyWith(balance: src.balance - amount);
    nextAccounts[toIdx] = dest.copyWith(balance: dest.balance + amount);
    _accounts = nextAccounts;

    final tx = ExpenseTransaction(
      id: 'tx-${DateTime.now().microsecondsSinceEpoch}',
      title: 'Transfer to ${dest.name}',
      category: 'Transfer',
      accountName: src.name,
      toAccountName: dest.name,
      amount: amount,
      type: TransactionType.transfer,
      iconKey: 'swap_horiz',
    );
    _transactions = [tx, ..._transactions];

    notifyListeners();
    return null;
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
            ? 'All expenses'
            : 'Category budget · $categoryFilter',
        limit: limit,
        spent: 0,
        categoryFilter: categoryFilter,
      ),
    ];
    notifyListeners();
  }

  void updateBudget({
    required String budgetId,
    required String name,
    required double limit,
    String? categoryFilter,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || limit <= 0) return;
    final idx = _budgets.indexWhere((b) => b.id == budgetId);
    if (idx == -1) return;

    final next = [..._budgets];
    next[idx] = _budgets[idx].copyWith(
      name: trimmed,
      limit: limit,
      categoryFilter: categoryFilter,
      clearCategoryFilter: categoryFilter == null,
      subtitle: categoryFilter == null
          ? 'All expenses'
          : 'Category budget · $categoryFilter',
    );
    _budgets = next;
    notifyListeners();
  }

  void deleteBudget(String budgetId) {
    final next = _budgets.where((b) => b.id != budgetId).toList();
    if (next.length == _budgets.length) return;
    _budgets = next;
    notifyListeners();
  }

  void addTransaction({
    required String title,
    required double amount,
    required String category,
    required String accountName,
    bool isIncome = false,
  }) {
    final trimmed = title.trim();
    if (trimmed.isEmpty || amount <= 0) return;

    final cleanCat = category.trim().isEmpty
        ? (isIncome ? 'Salary' : 'Groceries')
        : category.trim();
    _ensureCategoryExists(isIncome: isIncome, category: cleanCat);

    final type = isIncome ? TransactionType.income : TransactionType.expense;
    final tx = ExpenseTransaction(
      id: 'tx-${DateTime.now().microsecondsSinceEpoch}',
      title: trimmed,
      category: cleanCat,
      accountName: accountName,
      amount: amount,
      type: type,
      iconKey: _iconKeyFor(type, cleanCat),
    );

    _transactions = [tx, ..._transactions];
    _adjustAccountBalance(accountName, isIncome ? amount : -amount);
    if (!isIncome) {
      _adjustBudgetsForExpense(cleanCat, amount);
    }

    notifyListeners();
  }

  void updateTransaction({
    required String txId,
    required String title,
    required double amount,
    required String category,
    required String accountName,
    required bool isIncome,
  }) {
    final trimmed = title.trim();
    if (trimmed.isEmpty || amount <= 0) return;
    final idx = _transactions.indexWhere((t) => t.id == txId);
    if (idx == -1) return;

    final old = _transactions[idx];
    if (old.type == TransactionType.transfer) return;

    final cleanCat = category.trim().isEmpty
        ? (isIncome ? 'Salary' : 'Groceries')
        : category.trim();
    _ensureCategoryExists(isIncome: isIncome, category: cleanCat);

    // Reverse old transaction impact
    final oldWasIncome = old.type == TransactionType.income;
    _adjustAccountBalance(old.accountName, oldWasIncome ? -old.amount : old.amount);
    if (!oldWasIncome) {
      _adjustBudgetsForExpense(old.category, -old.amount);
    }

    // Apply new transaction values and impact
    final nextType = isIncome ? TransactionType.income : TransactionType.expense;
    final nextList = [..._transactions];
    nextList[idx] = old.copyWith(
      title: trimmed,
      amount: amount,
      category: cleanCat,
      accountName: accountName,
      clearToAccountName: true,
      type: nextType,
      iconKey: _iconKeyFor(nextType, cleanCat),
    );
    _transactions = nextList;

    _adjustAccountBalance(accountName, isIncome ? amount : -amount);
    if (!isIncome) {
      _adjustBudgetsForExpense(cleanCat, amount);
    }

    notifyListeners();
  }

  void deleteTransaction(String txId) {
    final idx = _transactions.indexWhere((t) => t.id == txId);
    if (idx == -1) return;
    final tx = _transactions[idx];

    if (tx.type == TransactionType.transfer) {
      _adjustAccountBalance(tx.accountName, tx.amount);
      if (tx.toAccountName != null) {
        _adjustAccountBalance(tx.toAccountName!, -tx.amount);
      }
    } else {
      final wasIncome = tx.type == TransactionType.income;
      _adjustAccountBalance(tx.accountName, wasIncome ? -tx.amount : tx.amount);
      if (!wasIncome) {
        _adjustBudgetsForExpense(tx.category, -tx.amount);
      }
    }

    _transactions = [..._transactions]..removeAt(idx);
    notifyListeners();
  }

  void reset() {
    _accounts = HomeBaseSeedData.accounts();
    _budgets = HomeBaseSeedData.budgets();
    _transactions = HomeBaseSeedData.transactions();
    _expenseCategories = List<String>.from(_defaultExpenseCategories);
    _incomeCategories = List<String>.from(_defaultIncomeCategories);
    _selectedAccountFilter = null;
    _typeFilter = ExpenseFilter.all;
    notifyListeners();
  }

  void _ensureCategoryExists({
    required bool isIncome,
    required String category,
  }) {
    final list = isIncome ? _incomeCategories : _expenseCategories;
    if (!list.contains(category)) {
      if (isIncome) {
        _incomeCategories = [..._incomeCategories, category];
      } else {
        _expenseCategories = [..._expenseCategories, category];
      }
    }
  }

  void _adjustAccountBalance(String accountName, double delta) {
    _accounts = _accounts.map((acc) {
      if (acc.name != accountName) return acc;
      return acc.copyWith(balance: acc.balance + delta);
    }).toList();
  }

  void _adjustBudgetsForExpense(String category, double delta) {
    _budgets = _budgets.map((b) {
      if (b.categoryFilter == null || b.categoryFilter == category) {
        final nextSpent = (b.spent + delta).clamp(0.0, double.infinity);
        return b.copyWith(spent: nextSpent);
      }
      return b;
    }).toList();
  }

  String _iconKeyFor(TransactionType type, String category) {
    if (type == TransactionType.transfer) return 'swap_horiz';
    if (type == TransactionType.income) return 'south_west';
    return switch (category) {
      'Groceries' => 'shopping_bag',
      'Dining' => 'local_cafe',
      'Subscription' => 'autorenew',
      'Transport' => 'directions_car',
      _ => 'receipt_long',
    };
  }
}

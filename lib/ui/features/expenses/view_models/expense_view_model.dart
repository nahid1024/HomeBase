import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import '../../../../data/database/app_database.dart' show AppDatabase;
import '../../../../data/repositories/expense_repository.dart';
import '../../../../domain/models/expense_models.dart';

enum ExpenseFilter { all, expense, income, transfer }

class ExpenseViewModel extends ChangeNotifier {
  ExpenseViewModel({
    this._repository,
    DateTime Function()? nowProvider,
  }) : _now = nowProvider ?? clock.now,
       _accounts = const [],
       _budgets = const [],
       _transactions = const [],
       _expenseCategories = List<String>.from(
         AppDatabase.starterExpenseCategories,
       ),
       _incomeCategories = List<String>.from(
         AppDatabase.starterIncomeCategories,
       ) {
    final now = _now();
    _lastMonthKey = '${now.year}-${now.month}';
  }

  final ExpenseRepository? _repository;
  final DateTime Function() _now;
  Future<void> _pendingWrite = Future<void>.value();

  List<Account> _accounts;
  List<Budget> _budgets;
  List<ExpenseTransaction> _transactions;
  List<String> _expenseCategories;
  List<String> _incomeCategories;
  String? _selectedAccountFilter;
  ExpenseFilter _typeFilter = ExpenseFilter.all;
  late String _lastMonthKey;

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

  Future<void> init() async {
    await reload();
  }

  Future<void> reload() async {
    final repo = _repository;
    if (repo == null) return;
    final now = _now();
    final snapshot = await repo.loadSnapshot(now: now);
    _accounts = snapshot.accounts;
    _budgets = snapshot.budgets;
    _transactions = snapshot.transactions;
    _expenseCategories = snapshot.expenseCategories;
    _incomeCategories = snapshot.incomeCategories;
    _lastMonthKey = '${now.year}-${now.month}';
    if (_selectedAccountFilter != null &&
        !_accounts.any((a) => a.name == _selectedAccountFilter)) {
      _selectedAccountFilter = null;
    }
    notifyListeners();
  }

  Future<void> checkMonthRollover() async {
    final now = _now();
    final currentKey = '${now.year}-${now.month}';
    if (_lastMonthKey == currentKey) return;
    _lastMonthKey = currentKey;
    _recomputeBudgets();
    notifyListeners();
  }

  Future<void> flush() => _pendingWrite;

  void _enqueue(Future<void> Function() task) {
    if (_repository == null) return;
    _pendingWrite = _pendingWrite.then((_) => task()).catchError((_) {});
  }

  void _recomputeBudgets() {
    _budgets = ExpenseRepository.computeMonthlyBudgets(
      rawBudgets: _budgets,
      transactions: _transactions,
      now: _now(),
    );
  }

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
    _enqueue(
      () => _repository!.addCategory(isIncome: isIncome, name: trimmed),
    );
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
    _enqueue(
      () => _repository!.deleteCategory(isIncome: isIncome, name: name),
    );
    notifyListeners();
  }

  void addAccount({required String name, required double initialBalance}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final account = Account(
      id: 'acc-${DateTime.now().microsecondsSinceEpoch}',
      name: trimmed,
      balance: initialBalance,
    );
    final sortOrder = _accounts.length;
    _accounts = [..._accounts, account];
    _enqueue(() => _repository!.addAccount(account, sortOrder));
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
        final matchFrom = tx.accountId == accountId || tx.accountName == oldName;
        final matchTo =
            tx.toAccountId == accountId || tx.toAccountName == oldName;
        if (!matchFrom && !matchTo) return tx;
        return tx.copyWith(
          accountName: matchFrom ? cleanName : tx.accountName,
          toAccountName: matchTo ? cleanName : tx.toAccountName,
        );
      }).toList();
    }

    _enqueue(
      () => _repository!.updateAccount(
        accountId: accountId,
        name: cleanName,
        balance: balance,
        oldName: oldName,
      ),
    );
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
    _transactions = _transactions.map((tx) {
      if (tx.accountId != accountId && tx.toAccountId != accountId) return tx;
      return tx.copyWith(
        clearAccountId: tx.accountId == accountId,
        clearToAccountId: tx.toAccountId == accountId,
      );
    }).toList();
    _enqueue(() => _repository!.deleteAccount(accountId));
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
      accountId: src.id,
      accountName: src.name,
      toAccountId: dest.id,
      toAccountName: dest.name,
      amount: amount,
      type: TransactionType.transfer,
      iconKey: 'swap_horiz',
      createdAt: _now(),
    );
    _transactions = [tx, ..._transactions];

    _enqueue(
      () => _repository!.transferFunds(
        fromAccountId: fromAccountId,
        toAccountId: toAccountId,
        amount: amount,
        transaction: tx,
      ),
    );
    notifyListeners();
    return null;
  }

  void addBudget({
    required String name,
    required double limit,
    List<String> categories = const [],
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || limit <= 0) return;
    final cleanCategories = ExpenseRepository.normalizeCategories(categories);
    final budget = Budget(
      id: 'bud-${DateTime.now().microsecondsSinceEpoch}',
      name: trimmed,
      subtitle: ExpenseRepository.buildBudgetSubtitle(
        now: _now(),
        categories: cleanCategories,
      ),
      limit: limit,
      spent: 0,
      categories: cleanCategories,
    );
    final sortOrder = _budgets.length;
    _budgets = [..._budgets, budget];
    _recomputeBudgets();
    _enqueue(() => _repository!.addBudget(budget, sortOrder));
    notifyListeners();
  }

  void updateBudget({
    required String budgetId,
    required String name,
    required double limit,
    List<String> categories = const [],
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || limit <= 0) return;
    final idx = _budgets.indexWhere((b) => b.id == budgetId);
    if (idx == -1) return;

    final cleanCategories = ExpenseRepository.normalizeCategories(categories);
    final updated = _budgets[idx].copyWith(
      name: trimmed,
      limit: limit,
      categories: cleanCategories,
      subtitle: ExpenseRepository.buildBudgetSubtitle(
        now: _now(),
        categories: cleanCategories,
      ),
    );
    final next = [..._budgets];
    next[idx] = updated;
    _budgets = next;
    _recomputeBudgets();
    _enqueue(() => _repository!.updateBudget(updated));
    notifyListeners();
  }

  void deleteBudget(String budgetId) {
    final next = _budgets.where((b) => b.id != budgetId).toList();
    if (next.length == _budgets.length) return;
    _budgets = next;
    _enqueue(() => _repository!.deleteBudget(budgetId));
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

    final matchedAccount = _accounts
        .where((a) => a.name == accountName)
        .firstOrNull;
    final type = isIncome ? TransactionType.income : TransactionType.expense;
    final tx = ExpenseTransaction(
      id: 'tx-${DateTime.now().microsecondsSinceEpoch}',
      title: trimmed,
      category: cleanCat,
      accountId: matchedAccount?.id,
      accountName: matchedAccount?.name ?? accountName,
      amount: amount,
      type: type,
      iconKey: _iconKeyFor(type, cleanCat),
      createdAt: _now(),
    );

    _transactions = [tx, ..._transactions];
    _adjustAccountBalance(
      accountId: tx.accountId,
      accountName: tx.accountName,
      delta: isIncome ? amount : -amount,
    );
    if (!isIncome) {
      _recomputeBudgets();
    }

    _enqueue(() => _repository!.addTransaction(tx));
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

    // Reverse old transaction impact if the source account still exists.
    final oldWasIncome = old.type == TransactionType.income;
    if (old.accountId != null) {
      _adjustAccountBalance(
        accountId: old.accountId,
        accountName: old.accountName,
        delta: oldWasIncome ? -old.amount : old.amount,
      );
    }

    final matchedAccount = _accounts
        .where((a) => a.name == accountName)
        .firstOrNull;
    final nextType = isIncome ? TransactionType.income : TransactionType.expense;
    final updated = old.copyWith(
      title: trimmed,
      amount: amount,
      category: cleanCat,
      accountId: matchedAccount?.id,
      clearAccountId: matchedAccount == null,
      accountName: matchedAccount?.name ?? accountName,
      clearToAccountId: true,
      clearToAccountName: true,
      type: nextType,
      iconKey: _iconKeyFor(nextType, cleanCat),
    );
    final nextList = [..._transactions];
    nextList[idx] = updated;
    _transactions = nextList;

    _adjustAccountBalance(
      accountId: updated.accountId,
      accountName: updated.accountName,
      delta: isIncome ? amount : -amount,
    );
    _recomputeBudgets();

    _enqueue(() => _repository!.updateTransaction(updated));
    notifyListeners();
  }

  void deleteTransaction(String txId) {
    final idx = _transactions.indexWhere((t) => t.id == txId);
    if (idx == -1) return;
    final tx = _transactions[idx];

    if (tx.type == TransactionType.transfer) {
      if (tx.accountId != null) {
        _adjustAccountBalance(
          accountId: tx.accountId,
          accountName: tx.accountName,
          delta: tx.amount,
        );
      }
      if (tx.toAccountId != null) {
        _adjustAccountBalance(
          accountId: tx.toAccountId,
          accountName: tx.toAccountName ?? '',
          delta: -tx.amount,
        );
      }
    } else {
      final wasIncome = tx.type == TransactionType.income;
      if (tx.accountId != null) {
        _adjustAccountBalance(
          accountId: tx.accountId,
          accountName: tx.accountName,
          delta: wasIncome ? -tx.amount : tx.amount,
        );
      }
    }

    _transactions = [..._transactions]..removeAt(idx);
    _recomputeBudgets();
    _enqueue(() => _repository!.deleteTransaction(txId));
    notifyListeners();
  }

  Future<void> reset() async {
    _accounts = const [];
    _budgets = const [];
    _transactions = const [];
    _expenseCategories = List<String>.from(
      AppDatabase.starterExpenseCategories,
    );
    _incomeCategories = List<String>.from(AppDatabase.starterIncomeCategories);
    _selectedAccountFilter = null;
    _typeFilter = ExpenseFilter.all;
    final now = _now();
    _lastMonthKey = '${now.year}-${now.month}';
    if (_repository != null) {
      await flush();
      await reload();
    } else {
      notifyListeners();
    }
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

  void _adjustAccountBalance({
    String? accountId,
    required String accountName,
    required double delta,
  }) {
    _accounts = _accounts.map((acc) {
      final match = accountId != null
          ? acc.id == accountId
          : acc.name == accountName;
      if (!match) return acc;
      return acc.copyWith(balance: acc.balance + delta);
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

import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/models/expense_models.dart';
import '../database/app_database.dart' as db;

class ExpenseSnapshot {
  const ExpenseSnapshot({
    required this.accounts,
    required this.budgets,
    required this.transactions,
    required this.expenseCategories,
    required this.incomeCategories,
  });

  final List<Account> accounts;
  final List<Budget> budgets;
  final List<ExpenseTransaction> transactions;
  final List<String> expenseCategories;
  final List<String> incomeCategories;
}

class ExpenseRepository {
  ExpenseRepository(this._database);

  final db.AppDatabase _database;

  static List<String> normalizeCategories(Iterable<String> categories) {
    final seen = <String>{};
    final result = <String>[];
    for (final raw in categories) {
      final clean = raw.trim();
      if (clean.isEmpty) continue;
      if (seen.add(clean)) {
        result.add(clean);
      }
    }
    return List<String>.unmodifiable(result);
  }

  static String? encodeCategoryFilter(List<String> categories) {
    final cleaned = normalizeCategories(categories);
    if (cleaned.isEmpty) return null;
    return jsonEncode(cleaned);
  }

  static List<String> decodeCategoryFilter(String? raw) {
    if (raw == null) return const [];
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const [];
    if (trimmed.startsWith('[')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List) {
          return normalizeCategories([
            for (final item in decoded)
              if (item is String) item,
          ]);
        }
      } catch (_) {
        // Fall through to legacy single-category string handling.
      }
    }
    return normalizeCategories([trimmed]);
  }

  static String buildBudgetSubtitle({
    required DateTime now,
    List<String> categories = const [],
  }) {
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final daysLeft = (daysInMonth - now.day).clamp(0, daysInMonth);
    final dayLabel = daysLeft == 1 ? '1 day left' : '$daysLeft days left';
    final scope = switch (categories.length) {
      0 => 'All expenses',
      1 => 'Category · ${categories.first}',
      2 => 'Categories · ${categories.join(', ')}',
      _ => 'Categories · ${categories.take(2).join(', ')} +${categories.length - 2}',
    };
    return '$dayLabel · $scope';
  }

  static List<Budget> computeMonthlyBudgets({
    required List<Budget> rawBudgets,
    required List<ExpenseTransaction> transactions,
    required DateTime now,
  }) {
    final monthStart = DateTime(now.year, now.month, 1);
    final nextMonthStart = DateTime(now.year, now.month + 1, 1);

    final monthlyExpenses = transactions.where((tx) {
      if (tx.type != TransactionType.expense) return false;
      final local = tx.createdAt.toLocal();
      return !local.isBefore(monthStart) && local.isBefore(nextMonthStart);
    }).toList();

    return [
      for (final b in rawBudgets)
        b.copyWith(
          spent: monthlyExpenses
              .where(
                (tx) =>
                    b.categories.isEmpty || b.categories.contains(tx.category),
              )
              .fold<double>(0, (sum, tx) => sum + tx.amount),
          subtitle: buildBudgetSubtitle(
            now: now,
            categories: b.categories,
          ),
        ),
    ];
  }

  Future<ExpenseSnapshot> loadSnapshot({DateTime? now}) async {
    await _database.ensureMinimalDefaults();
    final current = now ?? DateTime.now();

    final accountRows = await (_database.select(_database.accounts)
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    final budgetRows = await (_database.select(_database.budgets)
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    final categoryRows = await (_database.select(_database.expenseCategories)
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    final txRows = await (_database.select(_database.expenseTransactions)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();

    final accounts = [
      for (final a in accountRows)
        Account(id: a.id, name: a.name, balance: a.balance),
    ];

    final transactions = [
      for (final tx in txRows)
        ExpenseTransaction(
          id: tx.id,
          title: tx.title,
          category: tx.category,
          accountId: tx.accountId,
          accountName: tx.accountName,
          toAccountId: tx.toAccountId,
          toAccountName: tx.toAccountName,
          amount: tx.amount,
          type: TransactionType.values.firstWhere(
            (e) => e.name == tx.type,
            orElse: () => TransactionType.expense,
          ),
          iconKey: tx.iconKey,
          createdAt: tx.createdAt,
        ),
    ];

    final rawBudgets = [
      for (final b in budgetRows)
        () {
          final categories = decodeCategoryFilter(b.categoryFilter);
          return Budget(
            id: b.id,
            name: b.name,
            subtitle: buildBudgetSubtitle(
              now: current,
              categories: categories,
            ),
            limit: b.limitAmount,
            spent: 0,
            categories: categories,
          );
        }(),
    ];

    final budgets = computeMonthlyBudgets(
      rawBudgets: rawBudgets,
      transactions: transactions,
      now: current,
    );

    final expenseCategories = [
      for (final c in categoryRows)
        if (!c.isIncome) c.name,
    ];
    final incomeCategories = [
      for (final c in categoryRows)
        if (c.isIncome) c.name,
    ];

    return ExpenseSnapshot(
      accounts: accounts,
      budgets: budgets,
      transactions: transactions,
      expenseCategories: expenseCategories,
      incomeCategories: incomeCategories,
    );
  }

  Future<void> addAccount(Account account, int sortOrder) async {
    await _database.into(_database.accounts).insert(
      db.AccountsCompanion.insert(
        id: account.id,
        name: account.name,
        balance: account.balance,
        sortOrder: sortOrder,
      ),
      mode: InsertMode.insertOrReplace,
    );
  }

  Future<void> updateAccount({
    required String accountId,
    required String name,
    required double balance,
    required String oldName,
  }) async {
    await _database.transaction(() async {
      await (_database.update(_database.accounts)
            ..where((t) => t.id.equals(accountId)))
          .write(
            db.AccountsCompanion(
              name: Value(name),
              balance: Value(balance),
            ),
          );

      if (oldName != name) {
        await (_database.update(_database.expenseTransactions)
              ..where((t) => t.accountId.equals(accountId)))
            .write(db.ExpenseTransactionsCompanion(accountName: Value(name)));
        await (_database.update(_database.expenseTransactions)
              ..where((t) => t.toAccountId.equals(accountId)))
            .write(
              db.ExpenseTransactionsCompanion(toAccountName: Value(name)),
            );
      }
    });
  }

  Future<void> deleteAccount(String accountId) async {
    await (_database.delete(_database.accounts)
          ..where((t) => t.id.equals(accountId)))
        .go();
  }

  Future<String?> transferFunds({
    required String fromAccountId,
    required String toAccountId,
    required double amount,
    required ExpenseTransaction transaction,
  }) async {
    if (amount <= 0) return 'Enter a valid transfer amount.';
    if (fromAccountId == toAccountId) {
      return 'Select a destination account.';
    }

    return _database.transaction(() async {
      final src = await (_database.select(_database.accounts)
            ..where((t) => t.id.equals(fromAccountId)))
          .getSingleOrNull();
      final dest = await (_database.select(_database.accounts)
            ..where((t) => t.id.equals(toAccountId)))
          .getSingleOrNull();
      if (src == null || dest == null) {
        return 'Select a destination account.';
      }
      if (amount > src.balance) {
        return 'Insufficient balance in ${src.name}.';
      }

      await (_database.update(_database.accounts)
            ..where((t) => t.id.equals(src.id)))
          .write(db.AccountsCompanion(balance: Value(src.balance - amount)));
      await (_database.update(_database.accounts)
            ..where((t) => t.id.equals(dest.id)))
          .write(db.AccountsCompanion(balance: Value(dest.balance + amount)));

      await _database.into(_database.expenseTransactions).insert(
        _txCompanion(transaction),
        mode: InsertMode.insertOrReplace,
      );
      return null;
    });
  }

  Future<void> addBudget(Budget budget, int sortOrder) async {
    await _database.transaction(() async {
      for (final cat in budget.categories) {
        await _ensureCategoryInDb(isIncome: false, category: cat);
      }
      await _database.into(_database.budgets).insert(
        db.BudgetsCompanion.insert(
          id: budget.id,
          name: budget.name,
          limitAmount: budget.limit,
          categoryFilter: Value(encodeCategoryFilter(budget.categories)),
          sortOrder: sortOrder,
        ),
        mode: InsertMode.insertOrReplace,
      );
    });
  }

  Future<void> updateBudget(Budget budget) async {
    await _database.transaction(() async {
      for (final cat in budget.categories) {
        await _ensureCategoryInDb(isIncome: false, category: cat);
      }
      await (_database.update(_database.budgets)
            ..where((t) => t.id.equals(budget.id)))
          .write(
            db.BudgetsCompanion(
              name: Value(budget.name),
              limitAmount: Value(budget.limit),
              categoryFilter: Value(encodeCategoryFilter(budget.categories)),
            ),
          );
    });
  }

  Future<void> deleteBudget(String budgetId) async {
    await (_database.delete(_database.budgets)
          ..where((t) => t.id.equals(budgetId)))
        .go();
  }

  Future<void> addTransaction(ExpenseTransaction tx) async {
    await _database.transaction(() async {
      await _ensureCategoryInDb(
        isIncome: tx.type == TransactionType.income,
        category: tx.category,
      );

      final account = await _findAccount(tx.accountId, tx.accountName);
      final normalizedTx = account != null
          ? tx.copyWith(accountId: account.id, accountName: account.name)
          : tx;

      await _database.into(_database.expenseTransactions).insert(
        _txCompanion(normalizedTx),
        mode: InsertMode.insertOrReplace,
      );

      if (account != null) {
        final delta = tx.type == TransactionType.income
            ? tx.amount
            : -tx.amount;
        await (_database.update(_database.accounts)
              ..where((t) => t.id.equals(account.id)))
            .write(db.AccountsCompanion(balance: Value(account.balance + delta)));
      }
    });
  }

  Future<void> updateTransaction(ExpenseTransaction nextTx) async {
    await _database.transaction(() async {
      final oldRow = await (_database.select(_database.expenseTransactions)
            ..where((t) => t.id.equals(nextTx.id)))
          .getSingleOrNull();
      if (oldRow == null) return;

      await _ensureCategoryInDb(
        isIncome: nextTx.type == TransactionType.income,
        category: nextTx.category,
      );

      // Reverse old account balance impact only if linked account still exists by ID.
      final oldAccount = await _findAccountById(oldRow.accountId);
      if (oldAccount != null) {
        final oldWasIncome = oldRow.type == TransactionType.income.name;
        final reverseDelta = oldWasIncome ? -oldRow.amount : oldRow.amount;
        await (_database.update(_database.accounts)
              ..where((t) => t.id.equals(oldAccount.id)))
            .write(
              db.AccountsCompanion(balance: Value(oldAccount.balance + reverseDelta)),
            );
      }

      // Apply new account balance impact.
      final targetAccount = await _findAccount(
        nextTx.accountId,
        nextTx.accountName,
      );
      if (targetAccount != null) {
        final newDelta = nextTx.type == TransactionType.income
            ? nextTx.amount
            : -nextTx.amount;
        await (_database.update(_database.accounts)
              ..where((t) => t.id.equals(targetAccount.id)))
            .write(
              db.AccountsCompanion(balance: Value(targetAccount.balance + newDelta)),
            );
      }

      final normalized = targetAccount != null
          ? nextTx.copyWith(
              accountId: targetAccount.id,
              accountName: targetAccount.name,
            )
          : nextTx;

      await (_database.update(_database.expenseTransactions)
            ..where((t) => t.id.equals(nextTx.id)))
          .write(_txCompanion(normalized));
    });
  }

  Future<void> deleteTransaction(String txId) async {
    await _database.transaction(() async {
      final oldRow = await (_database.select(_database.expenseTransactions)
            ..where((t) => t.id.equals(txId)))
          .getSingleOrNull();
      if (oldRow == null) return;

      if (oldRow.type == TransactionType.transfer.name) {
        final srcAcc = await _findAccountById(oldRow.accountId);
        if (srcAcc != null) {
          await (_database.update(_database.accounts)
                ..where((t) => t.id.equals(srcAcc.id)))
              .write(
                db.AccountsCompanion(balance: Value(srcAcc.balance + oldRow.amount)),
              );
        }
        final destAcc = await _findAccountById(oldRow.toAccountId);
        if (destAcc != null) {
          await (_database.update(_database.accounts)
                ..where((t) => t.id.equals(destAcc.id)))
              .write(
                db.AccountsCompanion(
                  balance: Value(destAcc.balance - oldRow.amount),
                ),
              );
        }
      } else {
        final acc = await _findAccountById(oldRow.accountId);
        if (acc != null) {
          final wasIncome = oldRow.type == TransactionType.income.name;
          final reverseDelta = wasIncome ? -oldRow.amount : oldRow.amount;
          await (_database.update(_database.accounts)
                ..where((t) => t.id.equals(acc.id)))
              .write(
                db.AccountsCompanion(balance: Value(acc.balance + reverseDelta)),
              );
        }
      }

      await (_database.delete(_database.expenseTransactions)
            ..where((t) => t.id.equals(txId)))
          .go();
    });
  }

  Future<void> addCategory({
    required bool isIncome,
    required String name,
  }) async {
    await _ensureCategoryInDb(isIncome: isIncome, category: name);
  }

  Future<void> deleteCategory({
    required bool isIncome,
    required String name,
  }) async {
    final rows = await (_database.select(_database.expenseCategories)
          ..where((t) => t.isIncome.equals(isIncome)))
        .get();
    if (rows.length <= 1) return;
    await (_database.delete(_database.expenseCategories)
          ..where((t) => t.isIncome.equals(isIncome) & t.name.equals(name)))
        .go();
  }

  Future<void> _ensureCategoryInDb({
    required bool isIncome,
    required String category,
  }) async {
    final existing = await (_database.select(_database.expenseCategories)
          ..where((t) => t.isIncome.equals(isIncome)))
        .get();
    final already = existing.any(
      (c) => c.name.toLowerCase() == category.toLowerCase(),
    );
    if (already) return;
    final maxSort = existing.fold<int>(
      -1,
      (maxVal, c) => c.sortOrder > maxVal ? c.sortOrder : maxVal,
    );
    await _database.into(_database.expenseCategories).insert(
      db.ExpenseCategoriesCompanion.insert(
        id: 'cat-${isIncome ? "inc" : "exp"}-${DateTime.now().microsecondsSinceEpoch}',
        name: category,
        isIncome: isIncome,
        sortOrder: maxSort + 1,
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  Future<db.Account?> _findAccountById(String? id) async {
    if (id == null) return null;
    return (_database.select(_database.accounts)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Future<db.Account?> _findAccount(String? id, String? name) async {
    if (id != null) {
      final byId = await (_database.select(_database.accounts)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      if (byId != null) return byId;
    }
    if (name != null) {
      return (_database.select(_database.accounts)
            ..where((t) => t.name.equals(name)))
          .getSingleOrNull();
    }
    return null;
  }

  db.ExpenseTransactionsCompanion _txCompanion(ExpenseTransaction tx) {
    return db.ExpenseTransactionsCompanion.insert(
      id: tx.id,
      title: tx.title,
      category: tx.category,
      accountId: Value(tx.accountId),
      accountName: tx.accountName,
      toAccountId: Value(tx.toAccountId),
      toAccountName: Value(tx.toAccountName),
      amount: tx.amount,
      type: tx.type.name,
      iconKey: tx.iconKey,
      createdAt: tx.createdAt,
    );
  }
}

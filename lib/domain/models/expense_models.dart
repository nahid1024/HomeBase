import 'package:flutter/foundation.dart';

@immutable
class Account {
  const Account({required this.id, required this.name, required this.balance});

  final String id;
  final String name;
  final double balance;

  Account copyWith({String? id, String? name, double? balance}) {
    return Account(
      id: id ?? this.id,
      name: name ?? this.name,
      balance: balance ?? this.balance,
    );
  }
}

@immutable
class Budget {
  const Budget({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.limit,
    required this.spent,
    this.categoryFilter,
  });

  final String id;
  final String name;
  final String subtitle;
  final double limit;
  final double spent;
  final String? categoryFilter;

  double get remaining => (limit - spent).clamp(0, double.infinity);

  double get signedRemaining => limit - spent;

  bool get isOverBudget => spent > limit;

  double get progress => limit <= 0 ? 0 : (spent / limit).clamp(0.0, 1.0);

  Budget copyWith({
    String? id,
    String? name,
    String? subtitle,
    double? limit,
    double? spent,
    String? categoryFilter,
    bool clearCategoryFilter = false,
  }) {
    return Budget(
      id: id ?? this.id,
      name: name ?? this.name,
      subtitle: subtitle ?? this.subtitle,
      limit: limit ?? this.limit,
      spent: spent ?? this.spent,
      categoryFilter: clearCategoryFilter
          ? null
          : (categoryFilter ?? this.categoryFilter),
    );
  }
}

enum TransactionType { expense, income, transfer }

@immutable
class ExpenseTransaction {
  const ExpenseTransaction({
    required this.id,
    required this.title,
    required this.category,
    required this.accountName,
    this.toAccountName,
    required this.amount,
    required this.type,
    required this.iconKey,
  });

  final String id;
  final String title;
  final String category;
  final String accountName;
  final String? toAccountName;
  final double amount;
  final TransactionType type;
  final String iconKey;

  ExpenseTransaction copyWith({
    String? id,
    String? title,
    String? category,
    String? accountName,
    String? toAccountName,
    bool clearToAccountName = false,
    double? amount,
    TransactionType? type,
    String? iconKey,
  }) {
    return ExpenseTransaction(
      id: id ?? this.id,
      title: title ?? this.title,
      category: category ?? this.category,
      accountName: accountName ?? this.accountName,
      toAccountName: clearToAccountName
          ? null
          : (toAccountName ?? this.toAccountName),
      amount: amount ?? this.amount,
      type: type ?? this.type,
      iconKey: iconKey ?? this.iconKey,
    );
  }
}

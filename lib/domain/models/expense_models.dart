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
    this.categories = const [],
  });

  final String id;
  final String name;
  final String subtitle;
  final double limit;
  final double spent;
  final List<String> categories;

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
    List<String>? categories,
  }) {
    return Budget(
      id: id ?? this.id,
      name: name ?? this.name,
      subtitle: subtitle ?? this.subtitle,
      limit: limit ?? this.limit,
      spent: spent ?? this.spent,
      categories: categories ?? this.categories,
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
    this.accountId,
    required this.accountName,
    this.toAccountId,
    this.toAccountName,
    required this.amount,
    required this.type,
    required this.iconKey,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String category;
  final String? accountId;
  final String accountName;
  final String? toAccountId;
  final String? toAccountName;
  final double amount;
  final TransactionType type;
  final String iconKey;
  final DateTime createdAt;

  ExpenseTransaction copyWith({
    String? id,
    String? title,
    String? category,
    String? accountId,
    bool clearAccountId = false,
    String? accountName,
    String? toAccountId,
    bool clearToAccountId = false,
    String? toAccountName,
    bool clearToAccountName = false,
    double? amount,
    TransactionType? type,
    String? iconKey,
    DateTime? createdAt,
  }) {
    return ExpenseTransaction(
      id: id ?? this.id,
      title: title ?? this.title,
      category: category ?? this.category,
      accountId: clearAccountId ? null : (accountId ?? this.accountId),
      accountName: accountName ?? this.accountName,
      toAccountId: clearToAccountId ? null : (toAccountId ?? this.toAccountId),
      toAccountName: clearToAccountName
          ? null
          : (toAccountName ?? this.toAccountName),
      amount: amount ?? this.amount,
      type: type ?? this.type,
      iconKey: iconKey ?? this.iconKey,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

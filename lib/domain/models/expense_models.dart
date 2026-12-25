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

  double get progress => limit <= 0 ? 0 : (spent / limit).clamp(0.0, 1.0);

  Budget copyWith({
    String? id,
    String? name,
    String? subtitle,
    double? limit,
    double? spent,
    String? categoryFilter,
  }) {
    return Budget(
      id: id ?? this.id,
      name: name ?? this.name,
      subtitle: subtitle ?? this.subtitle,
      limit: limit ?? this.limit,
      spent: spent ?? this.spent,
      categoryFilter: categoryFilter ?? this.categoryFilter,
    );
  }
}

enum TransactionType { expense, income, subscription }

@immutable
class ExpenseTransaction {
  const ExpenseTransaction({
    required this.id,
    required this.title,
    required this.category,
    required this.accountName,
    required this.amount,
    required this.type,
    required this.iconKey,
  });

  final String id;
  final String title;
  final String category;
  final String accountName;
  final double amount;
  final TransactionType type;
  final String iconKey;
}

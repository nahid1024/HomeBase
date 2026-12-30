import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/expense_models.dart';
import '../../../core/motion/app_motion.dart';
import '../../../core/theme/app_themes.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/homebase_app_bar.dart';
import '../../../core/widgets/homebase_card.dart';
import '../../../core/widgets/homebase_refreshable.dart';
import '../../settings/view_models/settings_view_model.dart';
import '../../sync/google_drive_sync_controller.dart';
import '../view_models/expense_view_model.dart';

class ExpenseTrackerView extends StatefulWidget {
  const ExpenseTrackerView({
    super.key,
    required this.viewModel,
    required this.settingsViewModel,
    this.syncController,
    this.entranceEpoch = 0,
  });

  final ExpenseViewModel viewModel;
  final SettingsViewModel settingsViewModel;
  final GoogleDriveSyncController? syncController;
  final int entranceEpoch;

  @override
  State<ExpenseTrackerView> createState() => _ExpenseTrackerViewState();
}

class _ExpenseTrackerViewState extends State<ExpenseTrackerView> {
  Future<void> _openAddAccountDialog() async {
    final currencyCode = widget.settingsViewModel.settings.currencyCode;
    final existingNames = widget.viewModel.accounts
        .map((a) => a.name.toLowerCase())
        .toSet();
    final created =
        await showHomeBaseDialog<({String name, double balance})>(
          context: context,
          builder: (_) => _AddAccountDialog(
            currencyCode: currencyCode,
            existingAccountNames: existingNames,
          ),
        );
    if (created != null && mounted) {
      widget.viewModel.addAccount(
        name: created.name,
        initialBalance: created.balance,
      );
    }
  }

  Future<void> _openAccountActionsDialog(Account acc) async {
    final sym = widget.settingsViewModel.settings.currencySymbol;
    final balStr = HomeBaseFormatters.formatCurrency(
      acc.balance,
      sym,
      showDecimals: false,
    );
    final action = await _showEntityActionsDialog(
      title: acc.name,
      subtitle: 'Balance: $balStr',
      editLabel: 'Edit Account',
      deleteLabel: 'Delete Account',
    );
    if (!mounted) return;
    if (action == 'edit') {
      await showHomeBaseDialog<void>(
        context: context,
        builder: (_) => _EditAccountDialog(
          account: acc,
          viewModel: widget.viewModel,
          currencyCode: widget.settingsViewModel.settings.currencyCode,
          currencySymbol: sym,
        ),
      );
    } else if (action == 'delete') {
      widget.viewModel.deleteAccount(acc.id);
    }
  }

  Future<void> _openNewBudgetDialog() async {
    final result =
        await showHomeBaseDialog<
          ({String name, double limit, List<String> categories})
        >(
          context: context,
          builder: (_) => _BudgetFormDialog(
            currencyCode: widget.settingsViewModel.settings.currencyCode,
            viewModel: widget.viewModel,
          ),
        );
    if (result != null && mounted) {
      widget.viewModel.addBudget(
        name: result.name,
        limit: result.limit,
        categories: result.categories,
      );
    }
  }

  Future<void> _openBudgetActionsDialog(Budget budget) async {
    final sym = widget.settingsViewModel.settings.currencySymbol;
    final limitStr = HomeBaseFormatters.formatCurrency(
      budget.limit,
      sym,
      showDecimals: false,
    );
    final action = await _showEntityActionsDialog(
      title: budget.name,
      subtitle: '$limitStr limit',
      editLabel: 'Edit Budget',
      deleteLabel: 'Delete Budget',
    );
    if (!mounted) return;
    if (action == 'edit') {
      final updated =
          await showHomeBaseDialog<
            ({String name, double limit, List<String> categories})
          >(
            context: context,
            builder: (_) => _BudgetFormDialog(
              initialBudget: budget,
              currencyCode: widget.settingsViewModel.settings.currencyCode,
              viewModel: widget.viewModel,
            ),
          );
      if (updated != null && mounted) {
        widget.viewModel.updateBudget(
          budgetId: budget.id,
          name: updated.name,
          limit: updated.limit,
          categories: updated.categories,
        );
      }
    } else if (action == 'delete') {
      widget.viewModel.deleteBudget(budget.id);
    }
  }

  Future<void> _openTransactionSheet({
    ExpenseTransaction? editingTx,
  }) async {
    if (editingTx == null && widget.viewModel.accounts.isEmpty) {
      final addNow = await showHomeBaseDialog<bool>(
        context: context,
        builder: (dialogContext) {
          final colors = dialogContext.colors;
          return AlertDialog(
            backgroundColor: colors.surfaceContainerLowest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTokens.radiusLg),
              side: BorderSide(color: colors.outlineVariant),
            ),
            title: Text(
              'Add an Account First',
              style: HomeBaseTypography.titleLg(color: colors.onSurface),
            ),
            content: Text(
              'Create at least one account (such as Cash or Checking) before logging transactions.',
              style: HomeBaseTypography.bodyMd(color: colors.onSurfaceVariant),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Add Account'),
              ),
            ],
          );
        },
      );
      if (addNow == true && mounted) {
        await _openAddAccountDialog();
      }
      return;
    }

    await showHomeBaseBottomSheet<void>(
      context: context,
      builder: (_) => _TransactionSheet(
        viewModel: widget.viewModel,
        currencySymbol: widget.settingsViewModel.settings.currencySymbol,
        editingTx: editingTx,
      ),
    );
  }

  Future<void> _openTransactionActionsDialog(ExpenseTransaction tx) async {
    final sym = widget.settingsViewModel.settings.currencySymbol;
    final isTransfer = tx.type == TransactionType.transfer;
    final isIncome = tx.type == TransactionType.income;
    final subtitle = isTransfer
        ? '${HomeBaseFormatters.formatCurrency(tx.amount, sym)} · ${tx.accountName} → ${tx.toAccountName ?? ''}'
        : '${HomeBaseFormatters.formatCurrency(isIncome ? tx.amount : -tx.amount, sym, signed: true)} · ${tx.accountName}';

    final action = await _showEntityActionsDialog(
      title: tx.title,
      subtitle: subtitle,
      editLabel: isTransfer ? null : 'Edit Transaction',
      deleteLabel: 'Delete Transaction',
    );
    if (!mounted) return;
    if (action == 'edit' && !isTransfer) {
      await _openTransactionSheet(editingTx: tx);
    } else if (action == 'delete') {
      widget.viewModel.deleteTransaction(tx.id);
    }
  }

  Future<String?> _showEntityActionsDialog({
    required String title,
    required String subtitle,
    required String? editLabel,
    required String deleteLabel,
  }) {
    return showHomeBaseDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        final colors = dialogContext.colors;
        return Dialog(
          backgroundColor: colors.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusXl),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: HomeBaseTypography.titleMd(
                    color: colors.onSurface,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: HomeBaseTypography.labelSm(
                    color: colors.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 14),
                if (editLabel != null) ...[
                  _DialogActionButton(
                    icon: Icons.edit_outlined,
                    label: editLabel,
                    backgroundColor: colors.surfaceContainerLow,
                    borderColor: colors.outlineVariant,
                    iconColor: colors.primary,
                    textColor: colors.onSurface,
                    onTap: () => Navigator.of(dialogContext).pop('edit'),
                  ),
                  const SizedBox(height: 8),
                ],
                _DialogActionButton(
                  icon: Icons.delete_outline,
                  label: deleteLabel,
                  backgroundColor: colors.errorContainer,
                  borderColor: colors.errorContainer,
                  iconColor: colors.onErrorContainer,
                  textColor: colors.onErrorContainer,
                  onTap: () => Navigator.of(dialogContext).pop('delete'),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;

    return Column(
      children: [
        const HomeBaseAppBar(title: 'Expense Tracker'),
        Expanded(
          child: ListenableBuilder(
            listenable: Listenable.merge([
              widget.viewModel,
              widget.settingsViewModel,
            ]),
            builder: (context, _) {
              final vm = widget.viewModel;
              final sym = widget.settingsViewModel.settings.currencySymbol;

              return HomeBaseRefreshable(
                syncController: widget.syncController,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.pageMargin,
                    vertical: 20,
                  ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Net Balance & Accounts
                    HomeBaseStaggeredEntrance(
                      index: 0,
                      epoch: widget.entranceEpoch,
                      child: HomeBaseCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'NET BALANCE',
                                        style: HomeBaseTypography.labelSm(
                                          color: colors.onSurfaceVariant,
                                        ).copyWith(letterSpacing: 0.7),
                                      ),
                                      const SizedBox(height: 2),
                                      HomeBaseAnimatedText(
                                        HomeBaseFormatters.formatCurrency(
                                          vm.netBalance,
                                          sym,
                                        ),
                                        style: HomeBaseTypography.monoLg(
                                          color: colors.onSurface,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Material(
                                  color: colors.surfaceContainerLow,
                                  shape: StadiumBorder(
                                    side: BorderSide(
                                      color: colors.outlineVariant,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    mouseCursor:
                                        WidgetStateMouseCursor.clickable,
                                    key: const Key('add-account-button'),
                                    onTap: _openAddAccountDialog,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 7,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.add,
                                            size: 16,
                                            color: colors.onSurface,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            'Account',
                                            style: HomeBaseTypography.labelMd(
                                              color: colors.onSurface,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (vm.accounts.isEmpty)
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: colors.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(
                                    AppTokens.radiusMd,
                                  ),
                                  border: Border.all(
                                    color: colors.outlineVariant,
                                  ),
                                ),
                                child: Text(
                                  'No accounts yet · Tap + Account to get started',
                                  style: HomeBaseTypography.bodyMd(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              )
                            else
                              GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: vm.accounts.length,
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 3,
                                    crossAxisSpacing: 8,
                                    mainAxisSpacing: 8,
                                    mainAxisExtent: 64,
                                  ),
                              itemBuilder: (context, index) {
                                final acc = vm.accounts[index];
                                final selected =
                                    vm.selectedAccountFilter == acc.name;
                                return AnimatedContainer(
                                  duration: AppMotion.resolveDuration(
                                    context,
                                    AppMotion.micro,
                                  ),
                                  curve: AppMotion.emphasizedDecelerate,
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? hb.surfaceVariantTint
                                        : colors.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(
                                      AppTokens.radiusMd,
                                    ),
                                    border: Border.all(
                                      color: selected
                                          ? colors.primary
                                          : colors.outlineVariant,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Material(
                                    type: MaterialType.transparency,
                                    child: InkWell(
                                      mouseCursor:
                                          WidgetStateMouseCursor.clickable,
                                      onTap: () =>
                                          vm.selectAccountFilter(acc.name),
                                      onLongPress: () =>
                                          _openAccountActionsDialog(acc),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 8,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              acc.name,
                                              style: HomeBaseTypography.labelSm(
                                                color: selected
                                                    ? colors.primary
                                                    : colors.onSurfaceVariant,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              HomeBaseFormatters.formatCurrency(
                                                acc.balance,
                                                sym,
                                                showDecimals: false,
                                              ),
                                              style: HomeBaseTypography.monoSm(
                                                color: colors.onSurface,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppTokens.sectionGap),

                    // Budgets Section
                    HomeBaseStaggeredEntrance(
                      index: 1,
                      epoch: widget.entranceEpoch,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'BUDGETS',
                                style: HomeBaseTypography.labelMd(
                                  color: colors.onSurfaceVariant,
                                ).copyWith(letterSpacing: 0.8),
                              ),
                              InkWell(
                                mouseCursor: WidgetStateMouseCursor.clickable,
                                onTap: _openNewBudgetDialog,
                                borderRadius: BorderRadius.circular(
                                  AppTokens.radiusFull,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 4,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.add,
                                        size: 16,
                                        color: colors.primary,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'New Budget',
                                        style: HomeBaseTypography.labelMd(
                                          color: colors.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (vm.budgets.isEmpty)
                            HomeBaseCard(
                              child: Text(
                                'No budgets yet · Tap + New Budget to track monthly spending',
                                style: HomeBaseTypography.bodyMd(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            )
                          else
                            for (int i = 0; i < vm.budgets.length; i++) ...[
                            if (i > 0)
                              const SizedBox(height: AppTokens.cardGap),
                            _BudgetCard(
                              budget: vm.budgets[i],
                              currencySymbol: sym,
                              onLongPress: () =>
                                  _openBudgetActionsDialog(vm.budgets[i]),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppTokens.sectionGap),

                    // Transactions Section
                    HomeBaseStaggeredEntrance(
                      index: 2,
                      epoch: widget.entranceEpoch,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  'TRANSACTIONS',
                                  style: HomeBaseTypography.labelMd(
                                    color: colors.onSurfaceVariant,
                                  ).copyWith(letterSpacing: 0.8),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.icon(
                                key: const Key('add-transaction-button'),
                                onPressed: () => _openTransactionSheet(),
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                icon: const Icon(Icons.add, size: 16),
                                label: Text(
                                  'Add Transaction',
                                  style: HomeBaseTypography.labelMd(
                                    color: colors.onPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // Filter Pills
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final filter in ExpenseFilter.values) ...[
                                  _FilterPill(
                                    label: switch (filter) {
                                      ExpenseFilter.all => 'All',
                                      ExpenseFilter.expense => 'Expenses',
                                      ExpenseFilter.income => 'Income',
                                      ExpenseFilter.transfer => 'Transfers',
                                    },
                                    selected: vm.typeFilter == filter,
                                    onTap: () => vm.selectTypeFilter(filter),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Transactions List
                          HomeBaseCard(
                            padding: EdgeInsets.zero,
                            child: AnimatedSize(
                              duration: AppMotion.resolveDuration(
                                context,
                                AppMotion.formExpand,
                              ),
                              curve: AppMotion.emphasizedDecelerate,
                              alignment: Alignment.topCenter,
                              child: AnimatedSwitcher(
                                duration: AppMotion.resolveDuration(
                                  context,
                                  AppMotion.micro,
                                ),
                                switchInCurve: AppMotion.emphasizedDecelerate,
                                switchOutCurve: AppMotion.emphasizedAccelerate,
                                child: KeyedSubtree(
                                  key: ValueKey<String>(
                                    '${vm.typeFilter.name}-${vm.selectedAccountFilter}-${vm.filteredTransactions.length}',
                                  ),
                                  child: vm.filteredTransactions.isEmpty
                                      ? Padding(
                                          padding: const EdgeInsets.all(16),
                                          child: Text(
                                            'No matching transactions.',
                                            style: HomeBaseTypography.bodyMd(
                                              color: colors.onSurfaceVariant,
                                            ),
                                          ),
                                        )
                                      : Column(
                                          children: [
                                            for (
                                              int i = 0;
                                              i <
                                                  vm
                                                      .filteredTransactions
                                                      .length;
                                              i++
                                            ) ...[
                                              if (i > 0)
                                                Divider(
                                                  color: colors.outlineVariant,
                                                  height: 1,
                                                ),
                                              _TransactionRow(
                                                tx: vm.filteredTransactions[i],
                                                currencySymbol: sym,
                                                onLongPress: () =>
                                                    _openTransactionActionsDialog(
                                                      vm.filteredTransactions[i],
                                                    ),
                                              ),
                                            ],
                                          ],
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({
    required this.budget,
    required this.currencySymbol,
    required this.onLongPress,
  });

  final Budget budget;
  final String currencySymbol;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final pct = (budget.progress * 100).round();
    final Color barColor;
    final Color remainingColor;

    if (budget.isOverBudget) {
      barColor = colors.error;
      remainingColor = colors.error;
    } else if (pct < 50) {
      barColor = colors.primary;
      remainingColor = hb.success;
    } else {
      barColor = colors.secondary;
      remainingColor = colors.secondary;
    }

    final remainingLabel = budget.isOverBudget
        ? '${HomeBaseFormatters.formatCurrency(budget.signedRemaining.abs(), currencySymbol, showDecimals: false)} over'
        : '${HomeBaseFormatters.formatCurrency(budget.signedRemaining, currencySymbol, showDecimals: false)} left';

    return HomeBaseCard(
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      budget.name,
                      style: HomeBaseTypography.titleMd(color: colors.onSurface),
                    ),
                    Text(
                      budget.subtitle,
                      style: HomeBaseTypography.labelSm(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              HomeBaseAnimatedText(
                remainingLabel,
                style: HomeBaseTypography.monoSm(color: remainingColor),
              ),
            ],
          ),
          const SizedBox(height: 10),
          HomeBaseProgressBar(
            value: budget.progress,
            minHeight: 10,
            backgroundColor: colors.surfaceContainer,
            color: barColor,
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              HomeBaseAnimatedText(
                '${HomeBaseFormatters.formatCurrency(budget.spent, currencySymbol, showDecimals: false)} spent',
                style: HomeBaseTypography.monoSm(
                  color: colors.onSurfaceVariant,
                ),
              ),
              Text(
                '${HomeBaseFormatters.formatCurrency(budget.limit, currencySymbol, showDecimals: false)} limit',
                style: HomeBaseTypography.monoSm(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnimatedContainer(
      duration: AppMotion.resolveDuration(context, AppMotion.micro),
      curve: AppMotion.emphasizedDecelerate,
      decoration: BoxDecoration(
        color: selected ? colors.primary : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTokens.radiusFull),
        border: Border.all(
          color: selected ? colors.primary : colors.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              label,
              style: HomeBaseTypography.labelSm(
                color: selected ? colors.onPrimary : colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({
    required this.tx,
    required this.currencySymbol,
    required this.onLongPress,
  });

  final ExpenseTransaction tx;
  final String currencySymbol;
  final VoidCallback onLongPress;

  IconData _resolveIcon(String key) {
    return switch (key) {
      'shopping_bag' => Icons.shopping_bag_outlined,
      'autorenew' => Icons.autorenew,
      'south_west' => Icons.south_west,
      'local_cafe' => Icons.local_cafe_outlined,
      'directions_car' => Icons.directions_car_outlined,
      'swap_horiz' => Icons.swap_horiz,
      _ => Icons.receipt_long_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final isIncome = tx.type == TransactionType.income;
    final isTransfer = tx.type == TransactionType.transfer;
    final isSub = tx.category == 'Subscription';

    final iconBg = isIncome
        ? hb.surfaceVariantTint
        : colors.surfaceContainerLow;
    final iconFg = isIncome
        ? hb.success
        : (isTransfer
              ? colors.primary
              : (isSub || tx.category == 'Dining'
                    ? colors.secondary
                    : colors.primary));

    final subtitle = isTransfer
        ? '${tx.accountName} → ${tx.toAccountName ?? ''}'
        : '${tx.category} · ${tx.accountName}';

    final amountText = isTransfer
        ? HomeBaseFormatters.formatCurrency(tx.amount, currencySymbol)
        : HomeBaseFormatters.formatCurrency(
            isIncome ? tx.amount : -tx.amount,
            currencySymbol,
            signed: true,
          );

    final amountColor = isIncome
        ? hb.success
        : (isTransfer ? colors.onSurfaceVariant : colors.onSurface);

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                ),
                child: Icon(_resolveIcon(tx.iconKey), size: 20, color: iconFg),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tx.title,
                      style: HomeBaseTypography.titleMd(
                        color: colors.onSurface,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: HomeBaseTypography.labelSm(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                amountText,
                style: HomeBaseTypography.monoSm(color: amountColor),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DialogActionButton extends StatelessWidget {
  const _DialogActionButton({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.borderColor,
    required this.iconColor,
    required this.textColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color borderColor;
  final Color iconColor;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: HomeBaseTypography.labelLg(color: textColor),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddAccountDialog extends StatefulWidget {
  const _AddAccountDialog({
    required this.currencyCode,
    this.existingAccountNames = const {},
  });

  final String currencyCode;
  final Set<String> existingAccountNames;

  @override
  State<_AddAccountDialog> createState() => _AddAccountDialogState();
}

class _AddAccountDialogState extends State<_AddAccountDialog> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _balanceCtrl = TextEditingController();
  String? _nameError;
  String? _balanceError;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _balanceCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    final rawBal = _balanceCtrl.text.trim();
    final parsedBal = rawBal.isEmpty ? 0.0 : double.tryParse(rawBal);

    String? nErr;
    String? bErr;
    if (name.isEmpty) {
      nErr = 'Enter an account name';
    } else if (widget.existingAccountNames.contains(name.toLowerCase())) {
      nErr = 'Account already exists';
    }
    if (parsedBal == null) {
      bErr = 'Enter a valid number';
    }
    if (nErr != null || bErr != null) {
      setState(() {
        _nameError = nErr;
        _balanceError = bErr;
      });
      return;
    }
    Navigator.of(context).pop((name: name, balance: parsedBal!));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Dialog(
      insetPadding: AppTokens.dialogInsetPaddingMedium,
      backgroundColor: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusXl),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppTokens.dialogMaxWidthMedium,
        ),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'New Account',
                    style: HomeBaseTypography.titleLg(color: colors.onSurface),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.close,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                  tooltip: 'Close new account',
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Account Name',
              style: HomeBaseTypography.labelMd(color: colors.onSurface),
            ),
            const SizedBox(height: 4),
            TextField(
              key: const Key('new-account-name-input'),
              controller: _nameCtrl,
              onChanged: (_) {
                if (_nameError != null) setState(() => _nameError = null);
              },
              decoration: InputDecoration(
                hintText: 'e.g., bKash, Nagad, City Bank',
                errorText: _nameError,
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Starting Balance (${widget.currencyCode})',
              style: HomeBaseTypography.labelMd(color: colors.onSurface),
            ),
            const SizedBox(height: 4),
            TextField(
              key: const Key('new-account-balance-input'),
              controller: _balanceCtrl,
              onChanged: (_) {
                if (_balanceError != null) setState(() => _balanceError = null);
              },
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: HomeBaseTypography.monoSm(color: colors.onSurface),
              decoration: InputDecoration(
                hintText: '5000',
                errorText: _balanceError,
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: _submit,
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  child: const Text('Add Account'),
                ),
              ],
            ),
          ],
        ),
      ),
      ),
      ),
    );
  }
}

class _EditAccountDialog extends StatefulWidget {
  const _EditAccountDialog({
    required this.account,
    required this.viewModel,
    required this.currencyCode,
    required this.currencySymbol,
  });

  final Account account;
  final ExpenseViewModel viewModel;
  final String currencyCode;
  final String currencySymbol;

  @override
  State<_EditAccountDialog> createState() => _EditAccountDialogState();
}

class _EditAccountDialogState extends State<_EditAccountDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _balanceCtrl;
  final TextEditingController _transferAmountCtrl = TextEditingController();
  String? _destAccountId;
  String? _transferError;
  String? _nameError;
  String? _balanceError;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.account.name);
    _balanceCtrl = TextEditingController(
      text: widget.account.balance.toStringAsFixed(
        widget.account.balance == widget.account.balance.roundToDouble()
            ? 0
            : 2,
      ),
    );
    final others = widget.viewModel.accounts
        .where((a) => a.id != widget.account.id)
        .toList();
    if (others.isNotEmpty) {
      _destAccountId = others.first.id;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _balanceCtrl.dispose();
    _transferAmountCtrl.dispose();
    super.dispose();
  }

  void _saveChanges() {
    final name = _nameCtrl.text.trim();
    final balance = double.tryParse(_balanceCtrl.text.trim());
    String? nErr;
    String? bErr;
    if (name.isEmpty) {
      nErr = 'Enter an account name';
    } else {
      final duplicate = widget.viewModel.accounts.any(
        (a) => a.id != widget.account.id && a.name.toLowerCase() == name.toLowerCase(),
      );
      if (duplicate) nErr = 'Account already exists';
    }
    if (balance == null) {
      bErr = 'Enter a valid number';
    }
    if (nErr != null || bErr != null) {
      setState(() {
        _nameError = nErr;
        _balanceError = bErr;
      });
      return;
    }
    widget.viewModel.updateAccount(
      accountId: widget.account.id,
      name: name,
      balance: balance!,
    );
    Navigator.of(context).pop();
  }

  void _transferFunds() {
    final destId = _destAccountId;
    final amt = double.tryParse(_transferAmountCtrl.text.trim()) ?? 0;
    if (destId == null || destId.isEmpty) {
      setState(() => _transferError = 'No other accounts available.');
      return;
    }
    final err = widget.viewModel.transferFunds(
      fromAccountId: widget.account.id,
      toAccountId: destId,
      amount: amt,
    );
    if (err != null) {
      setState(() => _transferError = err);
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final others = widget.viewModel.accounts
        .where((a) => a.id != widget.account.id)
        .toList();

    return Dialog(
      insetPadding: AppTokens.dialogInsetPaddingWide,
      backgroundColor: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusXl),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppTokens.dialogMaxWidthWide,
        ),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Edit Account',
                    style: HomeBaseTypography.titleLg(color: colors.onSurface),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.close,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                  tooltip: 'Close edit account',
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Account Name',
              style: HomeBaseTypography.labelMd(color: colors.onSurface),
            ),
            const SizedBox(height: 4),
            TextField(
              key: const Key('edit-account-name-input'),
              controller: _nameCtrl,
              onChanged: (_) {
                if (_nameError != null) setState(() => _nameError = null);
              },
              decoration: InputDecoration(
                errorText: _nameError,
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Balance (${widget.currencyCode})',
              style: HomeBaseTypography.labelMd(color: colors.onSurface),
            ),
            const SizedBox(height: 4),
            TextField(
              key: const Key('edit-account-balance-input'),
              controller: _balanceCtrl,
              onChanged: (_) {
                if (_balanceError != null) setState(() => _balanceError = null);
              },
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: HomeBaseTypography.monoSm(color: colors.onSurface),
              decoration: InputDecoration(
                errorText: _balanceError,
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: _saveChanges,
                style: FilledButton.styleFrom(shape: const StadiumBorder()),
                child: const Text('Save Changes'),
              ),
            ),
            const SizedBox(height: 14),
            Divider(color: colors.outlineVariant, height: 1),
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(Icons.swap_horiz, size: 18, color: colors.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Transfer to Another Account',
                    style: HomeBaseTypography.titleMd(color: colors.onSurface),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: others.isEmpty
                      ? InputDecorator(
                          decoration: const InputDecoration(
                            isDense: true,
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                          ),
                          child: Text(
                            'No other accounts',
                            style: HomeBaseTypography.bodyMd(
                              color: colors.onSurfaceVariant,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        )
                      : DropdownButtonFormField<String>(
                          key: const Key('transfer-dest-dropdown'),
                          mouseCursor: WidgetStateMouseCursor.clickable,
                          dropdownMenuItemMouseCursor:
                              WidgetStateMouseCursor.clickable,
                          initialValue: _destAccountId,
                          dropdownColor: colors.surfaceContainerLowest,
                          isExpanded: true,
                          isDense: true,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                          ),
                          items: [
                            for (final acc in others)
                              DropdownMenuItem<String>(
                                value: acc.id,
                                child: Text(acc.name),
                              ),
                          ],
                          onChanged: (val) =>
                              setState(() => _destAccountId = val),
                        ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const Key('transfer-amount-input'),
                    controller: _transferAmountCtrl,
                    enabled: others.isNotEmpty,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: HomeBaseTypography.monoSm(color: colors.onSurface),
                    decoration: InputDecoration(
                      hintText: '${widget.currencySymbol} Amount',
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            if (_transferError != null) ...[
              const SizedBox(height: 6),
              Text(
                _transferError!,
                style: HomeBaseTypography.labelSm(color: colors.error),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
                OutlinedButton(
                  key: const Key('transfer-funds-button'),
                  onPressed: others.isEmpty ? null : _transferFunds,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: hb.surfaceVariantTint,
                    side: BorderSide(color: colors.primary),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    'Transfer',
                    style: HomeBaseTypography.labelMd(color: colors.primary),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      ),
      ),
    );
  }
}

class _BudgetFormDialog extends StatefulWidget {
  const _BudgetFormDialog({
    this.initialBudget,
    required this.currencyCode,
    required this.viewModel,
  });

  final Budget? initialBudget;
  final String currencyCode;
  final ExpenseViewModel viewModel;

  @override
  State<_BudgetFormDialog> createState() => _BudgetFormDialogState();
}

class _BudgetFormDialogState extends State<_BudgetFormDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _limitCtrl;
  late final Set<String> _selectedCategories;

  bool get _isEditing => widget.initialBudget != null;

  @override
  void initState() {
    super.initState();
    final b = widget.initialBudget;
    _nameCtrl = TextEditingController(text: b?.name ?? '');
    _limitCtrl = TextEditingController(
      text: b == null
          ? ''
          : b.limit.toStringAsFixed(
              b.limit == b.limit.roundToDouble() ? 0 : 2,
            ),
    );
    _selectedCategories = Set<String>.from(b?.categories ?? const []);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _limitCtrl.dispose();
    super.dispose();
  }

  String? _nameError;
  String? _limitError;

  List<String> get _orderedCategoryItems {
    final expenseCategories = widget.viewModel.expenseCategories;
    return <String>[
      ...expenseCategories,
      for (final cat in _selectedCategories)
        if (!expenseCategories.contains(cat)) cat,
    ];
  }

  Future<void> _openAddCategoryDialog() async {
    final existing = widget.viewModel.expenseCategories
        .map((c) => c.toLowerCase())
        .toSet();
    final added = await showHomeBaseDialog<String>(
      context: context,
      builder: (_) => _AddCategoryDialog(existingCategories: existing),
    );
    if (added != null && added.trim().isNotEmpty && mounted) {
      final clean = added.trim();
      widget.viewModel.addCategory(isIncome: false, name: clean);
      setState(() => _selectedCategories.add(clean));
    }
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    final limit = double.tryParse(_limitCtrl.text.trim());
    String? nErr;
    String? lErr;
    if (name.isEmpty) {
      nErr = 'Enter a budget name';
    }
    if (limit == null || limit <= 0) {
      lErr = 'Enter > 0';
    }
    if (nErr != null || lErr != null) {
      setState(() {
        _nameError = nErr;
        _limitError = lErr;
      });
      return;
    }
    final categoryItems = _orderedCategoryItems;
    Navigator.of(context).pop((
      name: name,
      limit: limit!,
      categories: [
        for (final c in categoryItems)
          if (_selectedCategories.contains(c)) c,
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final categoryItems = _orderedCategoryItems;

        return Dialog(
          insetPadding: AppTokens.dialogInsetPaddingWide,
          backgroundColor: colors.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusXl),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppTokens.dialogMaxWidthWide,
            ),
            child: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _isEditing ? 'Edit Budget' : 'New Budget',
                            style: HomeBaseTypography.titleLg(
                              color: colors.onSurface,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.close,
                            size: 20,
                            color: colors.onSurfaceVariant,
                          ),
                          tooltip: 'Close budget dialog',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Budget Name',
                      style: HomeBaseTypography.labelMd(color: colors.onSurface),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      key: const Key('budget-name-input'),
                      controller: _nameCtrl,
                      onChanged: (_) {
                        if (_nameError != null) {
                          setState(() => _nameError = null);
                        }
                      },
                      decoration: InputDecoration(
                        hintText: 'e.g., Groceries, Transport',
                        errorText: _nameError,
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Limit (${widget.currencyCode})',
                      style: HomeBaseTypography.labelMd(color: colors.onSurface),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      key: const Key('budget-limit-input'),
                      controller: _limitCtrl,
                      onChanged: (_) {
                        if (_limitError != null) {
                          setState(() => _limitError = null);
                        }
                      },
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: HomeBaseTypography.monoSm(color: colors.onSurface),
                      decoration: InputDecoration(
                        hintText: '5000',
                        errorText: _limitError,
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Categories',
                          style: HomeBaseTypography.labelMd(
                            color: colors.onSurface,
                          ),
                        ),
                        Text(
                          _selectedCategories.isEmpty
                              ? 'All expenses'
                              : '${_selectedCategories.length} selected',
                          style: HomeBaseTypography.labelSm(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _CategoryChip(
                          key: const Key('budget-category-all-chip'),
                          label: 'All expenses',
                          selected: _selectedCategories.isEmpty,
                          showCheckmark: true,
                          onTap: () =>
                              setState(() => _selectedCategories.clear()),
                        ),
                        for (final cat in categoryItems)
                          _CategoryChip(
                            key: Key('budget-category-chip-$cat'),
                            label: cat,
                            selected: _selectedCategories.contains(cat),
                            showCheckmark: true,
                            onTap: () {
                              setState(() {
                                if (!_selectedCategories.remove(cat)) {
                                  _selectedCategories.add(cat);
                                }
                              });
                            },
                          ),
                        Material(
                          color: colors.surfaceContainerLowest,
                          shape: StadiumBorder(
                            side: BorderSide(color: colors.outlineVariant),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            mouseCursor: WidgetStateMouseCursor.clickable,
                            key: const Key('budget-add-category-chip'),
                            onTap: _openAddCategoryDialog,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.add,
                                    size: 16,
                                    color: colors.primary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Add category',
                                    style: HomeBaseTypography.labelMd(
                                      color: colors.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: _submit,
                          style: FilledButton.styleFrom(
                            shape: const StadiumBorder(),
                          ),
                          child: Text(
                            _isEditing ? 'Save Changes' : 'Create Budget',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TransactionSheet extends StatefulWidget {
  const _TransactionSheet({
    required this.viewModel,
    required this.currencySymbol,
    this.editingTx,
  });

  final ExpenseViewModel viewModel;
  final String currencySymbol;
  final ExpenseTransaction? editingTx;

  @override
  State<_TransactionSheet> createState() => _TransactionSheetState();
}

class _TransactionSheetState extends State<_TransactionSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _amountCtrl;
  late bool _isIncome;
  late String _selectedCategory;
  late String _selectedAccount;

  @override
  void initState() {
    super.initState();
    final tx = widget.editingTx;
    _isIncome = tx != null && tx.type == TransactionType.income;
    _titleCtrl = TextEditingController(text: tx?.title ?? '');
    _amountCtrl = TextEditingController(
      text: tx == null
          ? ''
          : tx.amount.toStringAsFixed(
              tx.amount == tx.amount.roundToDouble() ? 0 : 2,
            ),
    );

    final cats = _isIncome
        ? widget.viewModel.incomeCategories
        : widget.viewModel.expenseCategories;
    final desiredCategory = tx?.category;
    if (desiredCategory != null && desiredCategory.isNotEmpty) {
      if (!cats.contains(desiredCategory)) {
        widget.viewModel.addCategory(
          isIncome: _isIncome,
          name: desiredCategory,
        );
      }
      _selectedCategory = desiredCategory;
    } else {
      _selectedCategory = cats.isNotEmpty ? cats.first : 'Groceries';
    }

    final accountNames = widget.viewModel.accounts.map((a) => a.name).toList();
    final preferredAcc =
        tx?.accountName ?? widget.viewModel.selectedAccountFilter;
    if (preferredAcc != null && accountNames.contains(preferredAcc)) {
      _selectedAccount = preferredAcc;
    } else {
      _selectedAccount = accountNames.isNotEmpty
          ? accountNames.first
          : 'Checking';
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  void _setKind(bool isIncome) {
    if (_isIncome == isIncome) return;
    final nextCats = isIncome
        ? widget.viewModel.incomeCategories
        : widget.viewModel.expenseCategories;
    setState(() {
      _isIncome = isIncome;
      _selectedCategory = nextCats.isNotEmpty ? nextCats.first : '';
    });
  }

  Future<void> _openAddCategoryDialog() async {
    final existing = (_isIncome
            ? widget.viewModel.incomeCategories
            : widget.viewModel.expenseCategories)
        .map((c) => c.toLowerCase())
        .toSet();
    final added = await showHomeBaseDialog<String>(
      context: context,
      builder: (_) => _AddCategoryDialog(existingCategories: existing),
    );
    if (added != null && added.trim().isNotEmpty && mounted) {
      final clean = added.trim();
      widget.viewModel.addCategory(isIncome: _isIncome, name: clean);
      setState(() => _selectedCategory = clean);
    }
  }

  Future<void> _confirmDeleteCategory(String category) async {
    final cats = _isIncome
        ? widget.viewModel.incomeCategories
        : widget.viewModel.expenseCategories;
    if (cats.length <= 1) return;

    final kindWord = _isIncome ? 'income' : 'expense';
    final confirmed = await showHomeBaseDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colors = dialogContext.colors;
        return Dialog(
          insetPadding: AppTokens.dialogInsetPaddingCompact,
          backgroundColor: colors.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusXl),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppTokens.dialogMaxWidthCompact,
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Delete Category?',
                    style: HomeBaseTypography.titleMd(color: colors.onSurface),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Remove "$category" from your $kindWord categories?',
                    style: HomeBaseTypography.bodyMd(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(false),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () => Navigator.of(dialogContext).pop(true),
                        style: FilledButton.styleFrom(
                          backgroundColor: colors.errorContainer,
                          foregroundColor: colors.onErrorContainer,
                          shape: const StadiumBorder(),
                        ),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (confirmed == true && mounted) {
      widget.viewModel.deleteCategory(isIncome: _isIncome, name: category);
      final remaining = _isIncome
          ? widget.viewModel.incomeCategories
          : widget.viewModel.expenseCategories;
      if (!remaining.contains(_selectedCategory) && remaining.isNotEmpty) {
        setState(() => _selectedCategory = remaining.first);
      }
    }
  }

  String? _titleError;
  String? _amountError;

  void _submit() {
    final title = _titleCtrl.text.trim();
    final amount = double.tryParse(_amountCtrl.text.trim());
    String? tErr;
    String? aErr;
    if (title.isEmpty) {
      tErr = 'Enter a title';
    }
    if (amount == null || amount <= 0) {
      aErr = 'Enter > 0';
    }
    if (tErr != null || aErr != null) {
      setState(() {
        _titleError = tErr;
        _amountError = aErr;
      });
      return;
    }

    final editing = widget.editingTx;
    if (editing != null) {
      widget.viewModel.updateTransaction(
        txId: editing.id,
        title: title,
        amount: amount!,
        category: _selectedCategory,
        accountName: _selectedAccount,
        isIncome: _isIncome,
      );
    } else {
      widget.viewModel.addTransaction(
        title: title,
        amount: amount!,
        category: _selectedCategory,
        accountName: _selectedAccount,
        isIncome: _isIncome,
      );
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final maxHeight = screenHeight > 0 ? screenHeight * 0.85 : 560.0;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final headerTitle = widget.editingTx != null
        ? 'Edit Transaction'
        : 'Add Transaction';

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final categories = _isIncome
            ? vm.incomeCategories
            : vm.expenseCategories;
        if (!categories.contains(_selectedCategory) && categories.isNotEmpty) {
          _selectedCategory = categories.first;
        }
        final accountNames = vm.accounts.map((a) => a.name).toList();
        final resolvedAccount = accountNames.contains(_selectedAccount)
            ? _selectedAccount
            : (accountNames.isNotEmpty ? accountNames.first : 'Checking');

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              AppTokens.gutterMd,
              8,
              AppTokens.gutterMd,
              math.max(AppTokens.gutterMd, bottomInset + 16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        headerTitle,
                        style: HomeBaseTypography.titleLg(
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.close,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                      tooltip: 'Close transaction drawer',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _TxKindToggle(
                        label: 'Expense',
                        selected: !_isIncome,
                        onTap: () => _setKind(false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _TxKindToggle(
                        label: 'Income',
                        selected: _isIncome,
                        onTap: () => _setKind(true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Title',
                            style: HomeBaseTypography.labelSm(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          TextField(
                            key: const Key('tx-title-input'),
                            controller: _titleCtrl,
                            onChanged: (_) {
                              if (_titleError != null) {
                                setState(() => _titleError = null);
                              }
                            },
                            decoration: InputDecoration(
                              hintText: 'Merchant or title',
                              errorText: _titleError,
                              isDense: true,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Amount (${widget.currencySymbol})',
                            style: HomeBaseTypography.labelSm(
                              color: colors.onSurfaceVariant,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          TextField(
                            key: const Key('tx-amount-input'),
                            controller: _amountCtrl,
                            onChanged: (_) {
                              if (_amountError != null) {
                                setState(() => _amountError = null);
                              }
                            },
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            style: HomeBaseTypography.monoSm(
                              color: colors.onSurface,
                            ),
                            decoration: InputDecoration(
                              hintText: '450',
                              errorText: _amountError,
                              isDense: true,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Category',
                      style: HomeBaseTypography.labelSm(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      'Hold chip to delete',
                      style: HomeBaseTypography.labelSm(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final cat in categories)
                      _CategoryChip(
                        label: cat,
                        selected: cat == _selectedCategory,
                        onTap: () => setState(() => _selectedCategory = cat),
                        onLongPress: () => _confirmDeleteCategory(cat),
                      ),
                    Material(
                      color: colors.surfaceContainerLowest,
                      shape: StadiumBorder(
                        side: BorderSide(color: colors.outlineVariant),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        mouseCursor: WidgetStateMouseCursor.clickable,
                        key: const Key('add-category-chip'),
                        onTap: _openAddCategoryDialog,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.add, size: 16, color: colors.primary),
                              const SizedBox(width: 4),
                              Text(
                                'Add category',
                                style: HomeBaseTypography.labelMd(
                                  color: colors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Account',
                  style: HomeBaseTypography.labelSm(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  key: ValueKey<String>(resolvedAccount),
                  mouseCursor: WidgetStateMouseCursor.clickable,
                  dropdownMenuItemMouseCursor: WidgetStateMouseCursor.clickable,
                  initialValue: accountNames.contains(resolvedAccount)
                      ? resolvedAccount
                      : null,
                  dropdownColor: colors.surfaceContainerLowest,
                  isExpanded: true,
                  isDense: true,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                  ),
                  items: [
                    for (final name in accountNames)
                      DropdownMenuItem<String>(value: name, child: Text(name)),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _selectedAccount = v);
                    }
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: colors.onPrimary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      child: const Text('Save'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TxKindToggle extends StatelessWidget {
  const _TxKindToggle({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    return AnimatedContainer(
      duration: AppMotion.resolveDuration(context, AppMotion.micro),
      curve: AppMotion.emphasizedDecelerate,
      decoration: BoxDecoration(
        color: selected ? hb.surfaceVariantTint : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(
          color: selected ? colors.primary : colors.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Center(
              child: Text(
                label,
                style: HomeBaseTypography.labelMd(
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.onLongPress,
    this.showCheckmark = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool showCheckmark;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final foregroundColor =
        selected ? colors.onPrimary : colors.onSurfaceVariant;
    return AnimatedContainer(
      duration: AppMotion.resolveDuration(context, AppMotion.micro),
      curve: AppMotion.emphasizedDecelerate,
      decoration: BoxDecoration(
        color: selected ? colors.primary : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTokens.radiusFull),
        border: Border.all(
          color: selected ? colors.primary : colors.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showCheckmark && selected) ...[
                  Icon(Icons.check, size: 14, color: foregroundColor),
                  const SizedBox(width: 4),
                ],
                Text(
                  label,
                  style: HomeBaseTypography.labelMd(color: foregroundColor),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddCategoryDialog extends StatefulWidget {
  const _AddCategoryDialog({this.existingCategories = const {}});

  final Set<String> existingCategories;

  @override
  State<_AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<_AddCategoryDialog> {
  final TextEditingController _nameCtrl = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final clean = _nameCtrl.text.trim();
    if (clean.isEmpty) {
      setState(() => _errorText = 'Enter a category name');
      return;
    }
    if (widget.existingCategories.contains(clean.toLowerCase())) {
      setState(() => _errorText = 'Category already exists');
      return;
    }
    Navigator.of(context).pop(clean);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Dialog(
      insetPadding: AppTokens.dialogInsetPaddingCompact,
      backgroundColor: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusXl),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppTokens.dialogMaxWidthCompact,
        ),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'New Category',
                    style: HomeBaseTypography.titleMd(color: colors.onSurface),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.close,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                  tooltip: 'Close new category',
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Category Name',
              style: HomeBaseTypography.labelMd(color: colors.onSurface),
            ),
            const SizedBox(height: 4),
            TextField(
              key: const Key('new-category-name-input'),
              controller: _nameCtrl,
              onChanged: (_) {
                if (_errorText != null) setState(() => _errorText = null);
              },
              decoration: InputDecoration(
                hintText: 'e.g., Utilities, Shopping',
                errorText: _errorText,
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _submit,
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  child: const Text('Add'),
                ),
              ],
            ),
          ],
        ),
      ),
      ),
      ),
    );
  }
}

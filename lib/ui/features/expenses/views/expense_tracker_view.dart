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
import '../../settings/view_models/settings_view_model.dart';
import '../view_models/expense_view_model.dart';

class ExpenseTrackerView extends StatefulWidget {
  const ExpenseTrackerView({
    super.key,
    required this.viewModel,
    required this.settingsViewModel,
    this.entranceEpoch = 0,
  });

  final ExpenseViewModel viewModel;
  final SettingsViewModel settingsViewModel;
  final int entranceEpoch;

  @override
  State<ExpenseTrackerView> createState() => _ExpenseTrackerViewState();
}

class _ExpenseTrackerViewState extends State<ExpenseTrackerView> {
  bool _showAddTxForm = false;
  final TextEditingController _txTitleCtrl = TextEditingController();
  final TextEditingController _txAmountCtrl = TextEditingController();
  String _selectedCategory = 'Groceries';
  String _selectedAccount = 'Checking';

  @override
  void dispose() {
    _txTitleCtrl.dispose();
    _txAmountCtrl.dispose();
    super.dispose();
  }

  void _submitTransaction() {
    final title = _txTitleCtrl.text.trim();
    final amount = double.tryParse(_txAmountCtrl.text.trim());
    if (title.isEmpty || amount == null || amount <= 0) return;

    widget.viewModel.addTransaction(
      title: title,
      amount: amount,
      category: _selectedCategory,
      accountName: _selectedAccount,
    );
    _txTitleCtrl.clear();
    _txAmountCtrl.clear();
    setState(() => _showAddTxForm = false);
  }

  Future<void> _showAddAccountDialog() async {
    final nameCtrl = TextEditingController();
    final balanceCtrl = TextEditingController();
    final ok = await showHomeBaseDialog<bool>(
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
            'New Account',
            style: HomeBaseTypography.titleLg(color: colors.onSurface),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Account Name',
                  hintText: 'e.g., Travel Card',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: balanceCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Starting Balance',
                  hintText: '500.00',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
    if (ok == true) {
      final balance = double.tryParse(balanceCtrl.text.trim()) ?? 0;
      widget.viewModel.addAccount(
        name: nameCtrl.text,
        initialBalance: balance,
      );
    }
    nameCtrl.dispose();
    balanceCtrl.dispose();
  }

  Future<void> _showAddBudgetDialog() async {
    final nameCtrl = TextEditingController();
    final limitCtrl = TextEditingController();
    final ok = await showHomeBaseDialog<bool>(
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
            'New Budget',
            style: HomeBaseTypography.titleLg(color: colors.onSurface),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Budget Name',
                  hintText: 'e.g., Groceries',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: limitCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Monthly Limit',
                  hintText: '400',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Create'),
            ),
          ],
        );
      },
    );
    if (ok == true) {
      final limit = double.tryParse(limitCtrl.text.trim()) ?? 0;
      widget.viewModel.addBudget(name: nameCtrl.text, limit: limit);
    }
    nameCtrl.dispose();
    limitCtrl.dispose();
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
              final accountNames = vm.accounts.map((a) => a.name).toList();
              final activeDropdownAccount =
                  accountNames.contains(_selectedAccount)
                  ? _selectedAccount
                  : (accountNames.isNotEmpty ? accountNames.first : 'Checking');

              return SingleChildScrollView(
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
                                    onTap: _showAddAccountDialog,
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
                            GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: vm.accounts.length,
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 3,
                                    crossAxisSpacing: 8,
                                    mainAxisSpacing: 8,
                                    mainAxisExtent: 58,
                                  ),
                              itemBuilder: (context, index) {
                                final acc = vm.accounts[index];
                                final selected =
                                    vm.selectedAccountFilter == acc.name ||
                                    (vm.selectedAccountFilter == null &&
                                        index == 0);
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
                                      onTap: () =>
                                          vm.selectAccountFilter(acc.name),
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
                                onTap: _showAddBudgetDialog,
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
                          for (int i = 0; i < vm.budgets.length; i++) ...[
                            if (i > 0)
                              const SizedBox(height: AppTokens.cardGap),
                            _BudgetCard(
                              budget: vm.budgets[i],
                              currencySymbol: sym,
                              accentColor: i == 0
                                  ? colors.primary
                                  : colors.secondary,
                              remainingColor: i == 0
                                  ? hb.success
                                  : colors.secondary,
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
                              Text(
                                'TRANSACTIONS',
                                style: HomeBaseTypography.labelMd(
                                  color: colors.onSurfaceVariant,
                                ).copyWith(letterSpacing: 0.8),
                              ),
                              FilledButton.icon(
                                onPressed: () => setState(
                                  () => _showAddTxForm = !_showAddTxForm,
                                ),
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                icon: const Icon(Icons.add, size: 16),
                                label: Text(
                                  'Add Expense',
                                  style: HomeBaseTypography.labelMd(
                                    color: colors.onPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          HomeBaseExpandable(
                            expanded: _showAddTxForm,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: HomeBaseCard(
                                borderColor: colors.primary,
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          flex: 2,
                                          child: TextField(
                                            controller: _txTitleCtrl,
                                            decoration: const InputDecoration(
                                              hintText: 'Merchant or title',
                                              isDense: true,
                                              border: OutlineInputBorder(),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          flex: 1,
                                          child: TextField(
                                            controller: _txAmountCtrl,
                                            keyboardType:
                                                const TextInputType.numberWithOptions(
                                                  decimal: true,
                                                ),
                                            style: HomeBaseTypography.monoSm(
                                              color: colors.onSurface,
                                            ),
                                            decoration: const InputDecoration(
                                              hintText: '24.50',
                                              isDense: true,
                                              border: OutlineInputBorder(),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          child:
                                              DropdownButtonFormField<String>(
                                                initialValue: _selectedCategory,
                                                dropdownColor:
                                                    colors.surfaceContainerLowest,
                                                isExpanded: true,
                                                isDense: true,
                                                decoration: const InputDecoration(
                                                  border: OutlineInputBorder(),
                                                  contentPadding:
                                                      EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 10,
                                                      ),
                                                ),
                                                items: const [
                                                  DropdownMenuItem(
                                                    value: 'Groceries',
                                                    child: Text('Groceries'),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'Dining',
                                                    child: Text('Dining'),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'Subscription',
                                                    child: Text('Subscription'),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'Transport',
                                                    child: Text('Transport'),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'Income',
                                                    child: Text('Income'),
                                                  ),
                                                ],
                                                onChanged: (v) {
                                                  if (v != null) {
                                                    setState(
                                                      () =>
                                                          _selectedCategory = v,
                                                    );
                                                  }
                                                },
                                              ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child:
                                              DropdownButtonFormField<String>(
                                                initialValue:
                                                    activeDropdownAccount,
                                                dropdownColor:
                                                    colors.surfaceContainerLowest,
                                                isExpanded: true,
                                                isDense: true,
                                                decoration: const InputDecoration(
                                                  border: OutlineInputBorder(),
                                                  contentPadding:
                                                      EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 10,
                                                      ),
                                                ),
                                                items: [
                                                  for (final name
                                                      in accountNames)
                                                    DropdownMenuItem(
                                                      value: name,
                                                      child: Text(name),
                                                    ),
                                                ],
                                                onChanged: (v) {
                                                  if (v != null) {
                                                    setState(
                                                      () =>
                                                          _selectedAccount = v,
                                                    );
                                                  }
                                                },
                                              ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        TextButton(
                                          onPressed: () => setState(
                                            () => _showAddTxForm = false,
                                          ),
                                          child: const Text('Cancel'),
                                        ),
                                        const SizedBox(width: 8),
                                        FilledButton(
                                          onPressed: _submitTransaction,
                                          style: FilledButton.styleFrom(
                                            shape: const StadiumBorder(),
                                          ),
                                          child: const Text('Save'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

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
                                      ExpenseFilter.subscription =>
                                        'Subscriptions',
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
                                              i < vm.filteredTransactions.length;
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
    required this.accentColor,
    required this.remainingColor,
  });

  final Budget budget;
  final String currencySymbol;
  final Color accentColor;
  final Color remainingColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return HomeBaseCard(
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
                '${HomeBaseFormatters.formatCurrency(budget.remaining, currencySymbol, showDecimals: false)} left',
                style: HomeBaseTypography.monoSm(color: remainingColor),
              ),
            ],
          ),
          const SizedBox(height: 10),
          HomeBaseProgressBar(
            value: budget.progress,
            minHeight: 10,
            backgroundColor: colors.surfaceContainer,
            color: accentColor,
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
  const _TransactionRow({required this.tx, required this.currencySymbol});

  final ExpenseTransaction tx;
  final String currencySymbol;

  IconData _resolveIcon(String key) {
    return switch (key) {
      'shopping_bag' => Icons.shopping_bag_outlined,
      'autorenew' => Icons.autorenew,
      'south_west' => Icons.south_west,
      'local_cafe' => Icons.local_cafe_outlined,
      'directions_car' => Icons.directions_car_outlined,
      _ => Icons.receipt_long_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final isIncome = tx.type == TransactionType.income;
    final isSub = tx.type == TransactionType.subscription;

    final iconBg = isIncome
        ? hb.surfaceVariantTint
        : colors.surfaceContainerLow;
    final iconFg = isIncome
        ? hb.success
        : (isSub || tx.category == 'Dining'
              ? colors.secondary
              : colors.primary);
    final signedAmt = isIncome ? tx.amount : -tx.amount;

    return Padding(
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
                  style: HomeBaseTypography.titleMd(color: colors.onSurface),
                ),
                Text(
                  '${tx.category} · ${tx.accountName}',
                  style: HomeBaseTypography.labelSm(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            HomeBaseFormatters.formatCurrency(
              signedAmt,
              currencySymbol,
              signed: true,
            ),
            style: HomeBaseTypography.monoSm(
              color: isIncome ? hb.success : colors.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

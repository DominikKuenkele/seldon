import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';
import '../l10n/l10n.dart';
import '../models/removed_item.dart';
import 'amount_pill.dart';
import 'sheet_handle.dart';

class RecentlyRemovedButton extends StatelessWidget {
  final int count;
  final VoidCallback onPressed;

  const RecentlyRemovedButton({
    required this.count,
    required this.onPressed,
    super.key,
  });

  static const _bubble = 18.0;
  // FloatingActionButton.small draws 40 px inside a 48 px tap target.
  static const _visibleInset = 4.0;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      FloatingActionButton.small(
        heroTag: 'recently-removed',
        elevation: 0,
        backgroundColor: AppStyles.lightGray,
        foregroundColor: AppStyles.primaryBlack,
        tooltip: context.l10n.recentlyRemoved,
        onPressed: onPressed,
        child: const Icon(Icons.restore),
      ),
      Positioned(
        right: _visibleInset - _bubble / 3,
        bottom: _visibleInset - _bubble / 3,
        child: IgnorePointer(
          child: Container(
            width: _bubble,
            height: _bubble,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppStyles.primaryBlack,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$count',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                height: 1,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class RecentlyRemovedSheet extends StatelessWidget {
  final Listenable listenable;
  final List<RemovedItem> Function() items;
  final void Function(RemovedItem item) onRestore;

  const RecentlyRemovedSheet({
    required this.listenable,
    required this.items,
    required this.onRestore,
    super.key,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: listenable,
    builder: (context, _) {
      final removed = items();
      if (removed.isEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) Navigator.of(context).maybePop();
        });
      }
      return Material(
        color: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppStyles.sheetRadius),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: 16 + MediaQuery.viewPaddingOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: SheetHandle()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  context.l10n.recentlyRemoved,
                  style: AppStyles.sheetTitleStyle,
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final item in removed)
                      _RemovedRow(item: item, onRestore: () => onRestore(item)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _RemovedRow extends StatelessWidget {
  final RemovedItem item;
  final VoidCallback onRestore;

  const _RemovedRow({required this.item, required this.onRestore});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final reason = switch (item.reason) {
      RemovalReason.consumed => l10n.removedConsumed,
      RemovalReason.deleted => l10n.removedDeleted,
      RemovalReason.elsewhere => l10n.removedElsewhere,
    };
    final minutes = DateTime.now().difference(item.removedAt).inMinutes;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      title: Row(
        children: [
          Flexible(child: Text(item.name)),
          if (item.amount.isNotEmpty) ...[
            const SizedBox(width: 8),
            AmountPill(item.amount),
          ],
        ],
      ),
      subtitle: Text('$reason · ${l10n.removedAgo(minutes)}'),
      trailing: IconButton(
        icon: const Icon(Icons.add),
        tooltip: l10n.restoreItem,
        onPressed: onRestore,
      ),
      onTap: onRestore,
    );
  }
}

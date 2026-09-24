import 'package:flutter/material.dart';

import 'empty_state.dart';
import 'sheet_handle.dart';

class SelectionSheet<T> extends StatelessWidget {
  final String title;
  final List<T> items;
  final bool isLoading;
  final String Function(T) getLabel;
  final String Function(T) getId;
  final String? selectedId;
  final IconData icon;
  final void Function(T) onSelect;
  final Future<bool> Function(T)? onDelete;
  final void Function(T)? onShare;

  /// Whether an item is shared with other users; picks the share icon.
  final bool Function(T)? isShared;
  final VoidCallback? onCreate;

  const SelectionSheet({
    required this.title,
    required this.items,
    required this.isLoading,
    required this.getLabel,
    required this.getId,
    this.selectedId,
    required this.icon,
    required this.onSelect,
    this.onDelete,
    this.onShare,
    this.isShared,
    this.onCreate,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SheetHandle(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 16),
          if (isLoading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: CircularProgressIndicator(color: Colors.black),
            )
          else if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: EmptyState(
                icon: icon,
                text:
                    'No ${title.replaceAll('Select ', '').toLowerCase()}s yet',
              ),
            )
          else
            ...items.map((item) {
              final isSelected =
                  selectedId != null && getId(item) == selectedId;
              final widget = InkWell(
                onTap: () => onSelect(item),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  child: Row(
                    children: [
                      Icon(icon, size: 26, color: Colors.black),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          getLabel(item),
                          style: const TextStyle(fontSize: 18),
                        ),
                      ),
                      if (onShare != null)
                        IconButton(
                          icon: Icon(
                            isShared?.call(item) ?? false
                                ? Icons.group_outlined
                                : Icons.person_outline,
                          ),
                          tooltip: isShared?.call(item) ?? false
                              ? 'Shared'
                              : 'Share',
                          onPressed: () => onShare!(item),
                        ),
                      if (isSelected)
                        const Icon(Icons.check, size: 24, color: Colors.black),
                    ],
                  ),
                ),
              );

              if (onDelete != null) {
                return Dismissible(
                  key: ValueKey(getId(item)),
                  direction: DismissDirection.startToEnd,
                  confirmDismiss: (direction) async {
                    return await onDelete!(item);
                  },
                  background: Container(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.only(left: 20),
                    color: Colors.red.withValues(alpha: 0.2),
                    child: const Icon(
                      Icons.delete,
                      color: Colors.red,
                      size: 28,
                    ),
                  ),
                  child: widget,
                );
              }
              return widget;
            }),
          if (onCreate != null) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: onCreate,
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.black, width: 2),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.add, color: Colors.black),
                      const SizedBox(width: 8),
                      Text(
                        'Create New ${title.replaceAll('Select ', '')}',
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          SizedBox(height: 20 + MediaQuery.of(context).viewPadding.bottom),
        ],
      ),
    );
  }
}

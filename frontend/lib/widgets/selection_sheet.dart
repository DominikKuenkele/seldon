import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';
import '../l10n/l10n.dart';
import 'empty_state.dart';
import 'sheet_handle.dart';

class SelectionSheet<T> extends StatefulWidget {
  final String title;
  final String emptyText;
  final String createLabel;
  final String createHint;
  final List<T> items;
  final bool isLoading;
  final String Function(T) getLabel;
  final String Function(T) getId;
  final String? selectedId;
  final IconData icon;
  final void Function(T) onSelect;
  final Future<bool> Function(T)? onDelete;
  final void Function(T)? onShare;

  final bool Function(T)? isShared;
  final void Function(String name)? onCreate;

  const SelectionSheet({
    required this.title,
    required this.emptyText,
    required this.createLabel,
    required this.createHint,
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
  State<SelectionSheet<T>> createState() => _SelectionSheetState<T>();
}

class _SelectionSheetState<T> extends State<SelectionSheet<T>> {
  final _nameController = TextEditingController();
  bool _creating = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submitName() {
    final name = _nameController.text.trim();
    if (name.isNotEmpty) widget.onCreate!(name);
  }

  void _cancelCreating() => setState(() {
    _creating = false;
    _nameController.clear();
  });

  @override
  Widget build(BuildContext context) {
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    final keyboardOpen = keyboardHeight > 0;
    final spaceAbove = MediaQuery.sizeOf(context).height - keyboardHeight;
    return PopScope(
      canPop: !_creating,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancelCreating();
      },
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboardHeight),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: keyboardOpen ? spaceAbove : spaceAbove * 0.85,
          ),
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (keyboardOpen)
                  const SizedBox(height: 12)
                else
                  const SheetHandle(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                SizedBox(height: keyboardOpen ? 8 : 16),
                if (!_creating)
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.isLoading)
                            const Padding(
                              padding: EdgeInsets.all(40),
                              child: CircularProgressIndicator(
                                color: Colors.black,
                              ),
                            )
                          else if (widget.items.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 32),
                              child: EmptyState(
                                icon: widget.icon,
                                text: widget.emptyText,
                              ),
                            )
                          else
                            ...widget.items.map((item) {
                              final isSelected =
                                  widget.selectedId != null &&
                                  widget.getId(item) == widget.selectedId;
                              final row = InkWell(
                                onTap: () => widget.onSelect(item),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 16,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        widget.icon,
                                        size: 26,
                                        color: Colors.black,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          widget.getLabel(item),
                                          style: const TextStyle(fontSize: 18),
                                        ),
                                      ),
                                      if (widget.onShare != null)
                                        IconButton(
                                          icon: Icon(
                                            widget.isShared?.call(item) ?? false
                                                ? Icons.group_outlined
                                                : Icons.person_outline,
                                          ),
                                          tooltip:
                                              widget.isShared?.call(item) ??
                                                  false
                                              ? context.l10n.shared
                                              : context.l10n.share,
                                          onPressed: () =>
                                              widget.onShare!(item),
                                        ),
                                      if (isSelected)
                                        const Icon(
                                          Icons.check,
                                          size: 24,
                                          color: Colors.black,
                                        ),
                                    ],
                                  ),
                                ),
                              );

                              if (widget.onDelete != null) {
                                return Dismissible(
                                  key: ValueKey(widget.getId(item)),
                                  direction: DismissDirection.startToEnd,
                                  confirmDismiss: (direction) async {
                                    return await widget.onDelete!(item);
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
                                  child: row,
                                );
                              }
                              return row;
                            }),
                        ],
                      ),
                    ),
                  ),
                if (widget.onCreate != null) ...[
                  if (!_creating) const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: SizedBox(
                      width: double.infinity,
                      child: _creating
                          ? _buildNameField()
                          : OutlinedButton(
                              onPressed: () => setState(() => _creating = true),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(
                                  color: Colors.black,
                                  width: 2,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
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
                                    widget.createLabel,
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
                SizedBox(
                  height: keyboardHeight > 0
                      ? 12
                      : 20 + MediaQuery.of(context).viewPadding.bottom,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNameField() {
    return TextFieldTapRegion(
      child: Container(
        height: 56,
        padding: const EdgeInsets.only(left: 20),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.black, width: 2),
          borderRadius: BorderRadius.circular(28),
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _nameController,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(AppConstants.maxNameLength),
                ],
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: widget.createHint,
                  isDense: true,
                ),
                onTapOutside: (_) => _cancelCreating(),
                onSubmitted: (_) => _submitName(),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.check),
              tooltip: widget.createLabel,
              onPressed: _submitName,
            ),
          ],
        ),
      ),
    );
  }
}

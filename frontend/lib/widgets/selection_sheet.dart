import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'empty_state.dart';
import 'entry_field.dart';
import 'sheet_handle.dart';
import '../constants/app_styles.dart';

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
  final void Function(T item, String name)? onRename;
  final void Function(T)? onShare;
  final void Function(T)? onLocation;
  final bool Function(T)? hasLocation;

  final bool Function(T)? isShared;
  final void Function(String name)? onCreate;

  static const rowHeight = 56.0;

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
    this.onRename,
    this.onShare,
    this.onLocation,
    this.hasLocation,
    this.isShared,
    this.onCreate,
    super.key,
  });

  @override
  State<SelectionSheet<T>> createState() => _SelectionSheetState<T>();
}

class _SelectionSheetState<T> extends State<SelectionSheet<T>> {
  final _nameController = TextEditingController();
  final _nameFocus = FocusNode();
  bool _creating = false;
  T? _renaming;

  bool get _editing => _creating || _renaming != null;

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  void _submitName() {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    final renaming = _renaming;
    if (renaming == null) {
      widget.onCreate!(name);
      return;
    }
    if (name != widget.getLabel(renaming)) widget.onRename!(renaming, name);
    _cancelEditing();
  }

  void _startRenaming(T item) {
    _nameFocus.requestFocus();
    setState(() {
      _renaming = item;
      _nameController.value = TextEditingValue(
        text: widget.getLabel(item),
        selection: TextSelection(
          baseOffset: 0,
          extentOffset: widget.getLabel(item).length,
        ),
      );
    });
  }

  void _startCreating() {
    _nameFocus.requestFocus();
    setState(() => _creating = true);
  }

  void _cancelEditing() {
    _nameFocus.unfocus();
    setState(() {
      _creating = false;
      _renaming = null;
      _nameController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    final keyboardOpen = keyboardHeight > 0;
    final spaceAbove = MediaQuery.sizeOf(context).height - keyboardHeight;
    return PopScope(
      canPop: !_editing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancelEditing();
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
                if (!_editing)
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
                                  constraints: const BoxConstraints(
                                    minHeight: SelectionSheet.rowHeight,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 4,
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
                                      if (widget.onLocation != null)
                                        IconButton(
                                          icon: Icon(
                                            widget.hasLocation?.call(item) ??
                                                    false
                                                ? Icons.location_on
                                                : Icons.location_off_outlined,
                                          ),
                                          tooltip: context.l10n.shopLocation,
                                          onPressed: () =>
                                              widget.onLocation!(item),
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

                              if (widget.onDelete != null ||
                                  widget.onRename != null) {
                                return Dismissible(
                                  key: ValueKey(widget.getId(item)),
                                  direction: widget.onDelete == null
                                      ? DismissDirection.endToStart
                                      : widget.onRename == null
                                      ? DismissDirection.startToEnd
                                      : DismissDirection.horizontal,
                                  confirmDismiss: (direction) async {
                                    if (direction ==
                                        DismissDirection.endToStart) {
                                      _startRenaming(item);
                                      return false;
                                    }
                                    return await widget.onDelete!(item);
                                  },
                                  secondaryBackground: Container(
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.only(right: 20),
                                    color: AppStyles.textGray.withValues(
                                      alpha: 0.2,
                                    ),
                                    child: const Icon(
                                      Icons.edit,
                                      color: Colors.black,
                                      size: 28,
                                    ),
                                  ),
                                  background: Container(
                                    alignment: Alignment.centerLeft,
                                    padding: const EdgeInsets.only(left: 20),
                                    color: AppStyles.danger.withValues(
                                      alpha: 0.2,
                                    ),
                                    child: const Icon(
                                      Icons.delete,
                                      color: AppStyles.danger,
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
                if (widget.onCreate != null && !_editing)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _startCreating,
                        icon: const Icon(Icons.add),
                        label: Text(widget.createLabel),
                      ),
                    ),
                  ),
                if (widget.onCreate != null || widget.onRename != null)
                  _buildNameField(),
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

  // Stays mounted while not editing: iOS Safari only opens the keyboard when the
  // DOM input is focused synchronously inside the tap.
  Widget _buildNameField() {
    return Align(
      heightFactor: _editing ? null : 0,
      child: ExcludeSemantics(
        excluding: !_editing,
        child: IgnorePointer(
          ignoring: !_editing,
          child: Opacity(
            opacity: _editing ? 1 : 0,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: EntryField(
                controller: _nameController,
                focusNode: _nameFocus,
                label: widget.createHint,
                confirmLabel: _renaming == null
                    ? widget.createLabel
                    : context.l10n.rename,
                onSubmit: _submitName,
                onTapOutside: (_) => _cancelEditing(),
                textCapitalization: TextCapitalization.sentences,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

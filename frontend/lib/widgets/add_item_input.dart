import 'package:flutter/material.dart';

import '../models/item.dart';
import 'search_suggestion_item.dart';

class AddItemInput extends StatelessWidget {
  final bool isAddingItem;
  final bool isLoading;
  final List<Item> suggestions;
  final TextEditingController textController;
  final FocusNode focusNode;
  final VoidCallback onToggle;
  final VoidCallback onSubmit;
  final Function(String) onAddItem;
  final Function(String, String) onDeleteSuggestion;

  const AddItemInput({
    super.key,
    required this.isAddingItem,
    required this.isLoading,
    required this.suggestions,
    required this.textController,
    required this.focusNode,
    required this.onToggle,
    required this.onSubmit,
    required this.onAddItem,
    required this.onDeleteSuggestion,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isAddingItem && suggestions.isNotEmpty)
          Container(
            constraints: const BoxConstraints(maxWidth: 332),
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(6),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  offset: const Offset(0, 2),
                  blurRadius: 4,
                ),
              ],
            ),
            child: ListView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: suggestions.length,
              reverse: true,
              itemBuilder: (context, index) {
                final item = suggestions[index];
                return SearchSuggestionItem(
                  item: item,
                  onTap: () => onAddItem(item.name),
                  onDelete: () => onDeleteSuggestion(item.id, item.name),
                );
              },
            ),
          ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 150),
          transitionBuilder: (Widget child, Animation<double> animation) {
            return ScaleTransition(scale: animation, child: child);
          },
          child: isAddingItem
              ? Container(
                  key: const ValueKey('textfield'),
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        offset: const Offset(0, 2),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 300),
                          child: TextField(
                            controller: textController,
                            focusNode: focusNode,
                            decoration: const InputDecoration(
                              hintText: 'Enter item name',
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                            ),
                            textCapitalization: TextCapitalization.words,
                            onSubmitted: (value) => onSubmit(),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: onSubmit,
                        icon: const Icon(Icons.check),
                        tooltip: 'Add',
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      IconButton(
                        onPressed: onToggle,
                        icon: const Icon(Icons.close),
                        tooltip: 'Cancel',
                      ),
                    ],
                  ),
                )
              : FloatingActionButton(
                  key: const ValueKey('fab'),
                  onPressed: isLoading ? null : onToggle,
                  tooltip: 'Add Item',
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.add),
                ),
        ),
      ],
    );
  }
}

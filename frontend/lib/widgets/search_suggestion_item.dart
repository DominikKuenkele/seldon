import 'package:material_ui/material_ui.dart';

import '../models/item.dart';
import '../constants/app_styles.dart';

class SearchSuggestionItem extends StatelessWidget {
  final Item item;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const SearchSuggestionItem({
    super.key,
    required this.item,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: Key('suggestion_${item.id}'),
      direction: DismissDirection.startToEnd,
      background: Container(
        color: AppStyles.danger,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        child: const Icon(Icons.delete, color: Colors.white, size: 24),
      ),
      onDismissed: (direction) => onDelete(),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        title: Text(item.name),
        onTap: onTap,
      ),
    );
  }
}

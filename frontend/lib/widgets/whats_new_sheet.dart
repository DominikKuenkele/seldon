import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';
import '../l10n/l10n.dart';
import '../models/whats_new.dart';
import '../services/whats_new_service.dart';
import 'sheet_handle.dart';

/// Constant, so that icon tree shaking keeps exactly these in the font.
const whatsNewIcons = <String, IconData>{
  'edit': Icons.edit_outlined,
  'group': Icons.group_outlined,
  'location': Icons.location_on_outlined,
  'move': Icons.drive_file_move_outlined,
  'recommend': Icons.auto_awesome_outlined,
  'restore': Icons.restore,
  'search': Icons.search,
  'sort': Icons.sort,
  'update': Icons.system_update_outlined,
  'widgets': Icons.widgets_outlined,
};

/// Only while something is unread; it counts as read once the sheet closes, not already
/// while it opens.
class WhatsNewButton extends StatelessWidget {
  final WhatsNewService service;
  final Future<void> Function(List<WhatsNewRelease> releases) onOpen;

  const WhatsNewButton({
    required this.service,
    required this.onOpen,
    super.key,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: service,
    builder: (context, _) {
      if (service.unread.isEmpty) return const SizedBox.shrink();
      return FloatingActionButton.small(
        heroTag: 'whats-new',
        elevation: 0,
        backgroundColor: AppStyles.lightGray,
        foregroundColor: AppStyles.primaryBlack,
        tooltip: context.l10n.whatsNew,
        onPressed: () async {
          await onOpen(service.unread);
          await service.markRead();
        },
        child: const Icon(Icons.new_releases),
      );
    },
  );
}

class WhatsNewSheet extends StatelessWidget {
  final List<WhatsNewRelease> releases;
  final bool Function(WhatsNewAction action) canRun;
  final void Function(WhatsNewAction action) onAction;

  const WhatsNewSheet({
    required this.releases,
    required this.canRun,
    required this.onAction,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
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
                context.l10n.whatsNew,
                style: AppStyles.sheetTitleStyle,
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final release in releases)
                    for (final entry in release.entries)
                      _EntryRow(
                        entry: entry,
                        text: entry.textFor(language),
                        onAction:
                            entry.action != WhatsNewAction.none &&
                                canRun(entry.action)
                            ? () => onAction(entry.action)
                            : null,
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  final WhatsNewEntry entry;
  final WhatsNewText text;
  final VoidCallback? onAction;

  const _EntryRow({required this.entry, required this.text, this.onAction});

  @override
  Widget build(BuildContext context) {
    final action = onAction;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Icon(
        whatsNewIcons[entry.icon],
        size: AppStyles.largeIconSize,
        color: AppStyles.primaryBlack,
      ),
      title: Text(text.title),
      subtitle: Text(
        text.text,
        style: const TextStyle(color: AppStyles.textGray),
      ),
      trailing: action == null
          ? null
          : TextButton(
              onPressed: action,
              child: Text(
                context.l10n.whatsNewShow,
                style: const TextStyle(color: AppStyles.primaryBlack),
              ),
            ),
    );
  }
}

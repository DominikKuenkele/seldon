import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';
import '../l10n/l10n.dart';
import 'sheet_handle.dart';

class ShopLocationSheet extends StatelessWidget {
  final String shopName;
  final bool hasLocation;
  final VoidCallback onUseCurrent;
  final VoidCallback onRemove;

  const ShopLocationSheet({
    required this.shopName,
    required this.hasLocation,
    required this.onUseCurrent,
    required this.onRemove,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: SheetHandle()),
              Text(
                shopName,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.shopLocation,
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                  Text(
                    hasLocation
                        ? context.l10n.shopLocationSet
                        : context.l10n.shopLocationNotSet,
                    style: const TextStyle(
                      fontSize: 18,
                      color: AppStyles.textGray,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                context.l10n.shopLocationHint,
                style: const TextStyle(color: AppStyles.textGray),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onUseCurrent,
                icon: const Icon(Icons.my_location),
                label: Text(context.l10n.shopLocationUseCurrent),
              ),
              if (hasLocation) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: onRemove,
                  icon: const Icon(Icons.location_off_outlined),
                  label: Text(context.l10n.shopLocationRemove),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

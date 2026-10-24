import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';
import '../l10n/l10n.dart';
import '../models/shop_metadata.dart';
import 'sheet_handle.dart';
import 'shop_location_map.dart';

class ShopLocationSheet extends StatefulWidget {
  final String shopName;
  final GeoPoint? location;
  final VoidCallback onUseCurrent;
  final ValueChanged<GeoPoint> onPick;
  final VoidCallback onRemove;
  final ShopMapBuilder mapBuilder;

  const ShopLocationSheet({
    required this.shopName,
    required this.location,
    required this.onUseCurrent,
    required this.onPick,
    required this.onRemove,
    this.mapBuilder = buildShopLocationMap,
    super.key,
  });

  @override
  State<ShopLocationSheet> createState() => _ShopLocationSheetState();
}

class _ShopLocationSheetState extends State<ShopLocationSheet> {
  GeoPoint? _pin;

  @override
  Widget build(BuildContext context) {
    final pin = _pin;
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
                widget.shopName,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.l10n.shopLocationHint,
                style: const TextStyle(color: AppStyles.textGray),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 240,
                child: widget.mapBuilder(
                  widget.location,
                  (centre) => setState(() => _pin = centre),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.l10n.shopLocationMapHint,
                style: const TextStyle(color: AppStyles.textGray),
              ),
              const SizedBox(height: 20),
              if (pin != null && !isAtLocation(pin, widget.location)) ...[
                FilledButton.icon(
                  onPressed: () => widget.onPick(pin),
                  icon: const Icon(Icons.location_on),
                  label: Text(context.l10n.shopLocationPick),
                ),
                const SizedBox(height: 12),
              ],
              OutlinedButton.icon(
                onPressed: widget.onUseCurrent,
                icon: const Icon(Icons.my_location),
                label: Text(context.l10n.shopLocationUseCurrent),
              ),
              if (widget.location != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: widget.onRemove,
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

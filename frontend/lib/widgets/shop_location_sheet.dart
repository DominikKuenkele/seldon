import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';
import '../l10n/l10n.dart';
import '../models/shop_metadata.dart';
import '../services/location_source.dart';
import 'sheet_handle.dart';
import 'shop_location_map.dart';
import 'toast.dart';

class ShopLocationSheet extends StatefulWidget {
  final String shopName;
  final GeoPoint? location;
  final LocationSource locationSource;
  final ValueChanged<GeoPoint> onUseCurrent;
  final ValueChanged<GeoPoint> onPick;
  final VoidCallback onRemove;
  final ShopMapBuilder mapBuilder;

  const ShopLocationSheet({
    required this.shopName,
    required this.location,
    required this.locationSource,
    required this.onUseCurrent,
    required this.onPick,
    required this.onRemove,
    this.mapBuilder = buildShopLocationMap,
    super.key,
  });

  @override
  State<ShopLocationSheet> createState() => _ShopLocationSheetState();
}

class _ShopLocationSheetState extends State<ShopLocationSheet>
    with WidgetsBindingObserver {
  GeoPoint? _pin;
  PositionFix? _position;
  StreamSubscription<PositionFix>? _watching;
  late bool _following = widget.location == null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_watchIfPermitted(ask: true));
  }

  @override
  void didUpdateWidget(ShopLocationSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.location != null && widget.location != oldWidget.location) {
      _following = false;
    }
  }

  void _stopFollowing() {
    if (_following) setState(() => _following = false);
  }

  Future<void> _locate() async {
    final permitted = await _watchIfPermitted(ask: true);
    if (!mounted) return;
    if (!permitted) {
      showToast(context, context.l10n.shopLocationPermissionDenied);
      return;
    }
    setState(() => _following = true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_watching?.cancel());
    super.dispose();
  }

  // Not on `inactive`: the permission dialog makes the app inactive.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_watchIfPermitted(ask: false));
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      unawaited(_watching?.cancel());
      _watching = null;
    }
  }

  Future<bool> _watchIfPermitted({required bool ask}) async {
    final source = widget.locationSource;
    final permitted =
        await source.hasPermission() ||
        (ask && await source.requestPermission());
    if (!permitted || !mounted) return permitted;
    _watching ??= source.watchPosition().listen(
      (fix) => setState(() => _position = preferredFix(_position, fix)),
    );
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final pin = _pin;
    final position = _position;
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
                  location: widget.location,
                  position: _position,
                  following: _following,
                  onCentreChanged: (centre) => setState(() => _pin = centre),
                  onGesture: _stopFollowing,
                  onLocate: _locate,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.l10n.shopLocationMapHint,
                style: const TextStyle(color: AppStyles.textGray),
              ),
              const SizedBox(height: 20),
              // Always these two buttons: a changing height makes the map jump.
              if (_following)
                FilledButton.icon(
                  onPressed: position == null
                      ? null
                      : () => widget.onUseCurrent(position.point),
                  icon: const Icon(Icons.my_location),
                  label: Text(context.l10n.shopLocationUseCurrent),
                )
              else
                FilledButton.icon(
                  onPressed: pin == null || isAtLocation(pin, widget.location)
                      ? null
                      : () => widget.onPick(pin),
                  icon: const Icon(Icons.location_on),
                  label: Text(context.l10n.shopLocationPick),
                ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: widget.location == null ? null : widget.onRemove,
                icon: const Icon(Icons.location_off_outlined),
                label: Text(context.l10n.shopLocationRemove),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

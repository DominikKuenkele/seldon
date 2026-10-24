import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:maplibre/maplibre.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';
import '../models/shop_metadata.dart';
import '../services/map_style.dart';
import '../services/shop_location_service.dart';

typedef ShopMapBuilder = Widget Function(
  GeoPoint? location,
  ValueChanged<GeoPoint> onCentreChanged,
);

Widget buildShopLocationMap(
  GeoPoint? location,
  ValueChanged<GeoPoint> onCentreChanged,
) => ShopLocationMap(location: location, onCentreChanged: onCentreChanged);

const _germany = GeoPoint(51.16, 10.45);
const _overviewZoom = 5.0;
const _shopZoom = 15.5;
const _pinSize = 40.0;
// The glyph's tip is at 22 of its 24 units, so that point goes on the map's centre.
const _pinTip = _pinSize * 22 / 24;
const _savedColor = AppStyles.brandTealDeep;
const _unsavedColor = AppStyles.textGray;

/// MapLibre's zoom 0 shows the equator's 40,075 km on 512 logical pixels.
double metersToPixels(
  double meters, {
  required double latitude,
  required double zoom,
}) => meters * 512 * pow(2, zoom) / (40075016.686 * cos(latitude * pi / 180));

/// Within a few metres, since the camera never ends exactly where it was sent.
bool isAtLocation(GeoPoint pin, GeoPoint? location) =>
    location != null && distanceMeters(pin, location) < 3;

/// A map with a fixed pin in its centre: the shop's location is wherever the
/// map is moved to. Pin and area are teal on the saved location and grey
/// elsewhere, with the saved area still shown in teal.
class ShopLocationMap extends StatefulWidget {
  final GeoPoint? location;
  final ValueChanged<GeoPoint> onCentreChanged;

  const ShopLocationMap({
    required this.location,
    required this.onCentreChanged,
    super.key,
  });

  @override
  State<ShopLocationMap> createState() => _ShopLocationMapState();
}

class _ShopLocationMapState extends State<ShopLocationMap> {
  Future<String>? _style;
  MapController? _controller;
  late GeoPoint _centre = widget.location ?? _germany;
  late double _zoom = widget.location == null ? _overviewZoom : _shopZoom;
  Offset? _savedOnScreen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _style ??= loadMapStyle(Localizations.localeOf(context).languageCode);
  }

  @override
  void didUpdateWidget(ShopLocationMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final location = widget.location;
    if (location == oldWidget.location) return;
    _placeSaved();
    if (location != null) {
      _controller?.animateCamera(
        center: _geographic(location),
        zoom: _shopZoom,
        nativeDuration: const Duration(milliseconds: 600),
      );
    }
  }

  void _placeSaved() {
    final location = widget.location;
    final controller = _controller;
    _savedOnScreen = location == null || controller == null
        ? null
        : controller.toScreenLocation(_geographic(location));
  }

  void _onEvent(MapEvent event) {
    if (event is MapEventMoveCamera) {
      setState(() {
        _centre = GeoPoint(
          event.camera.center.lat.toDouble(),
          event.camera.center.lon.toDouble(),
        );
        _zoom = event.camera.zoom;
        _placeSaved();
      });
    }
    if (event is MapEventCameraIdle) widget.onCentreChanged(_centre);
  }

  @override
  Widget build(BuildContext context) {
    final location = widget.location;
    final onSaved = isAtLocation(_centre, location);
    final pinColor = onSaved ? _savedColor : _unsavedColor;
    final areaRadius = metersToPixels(
      shopRadiusMeters,
      latitude: _centre.latitude,
      zoom: _zoom,
    );
    final savedOnScreen = _savedOnScreen;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ColoredBox(
        color: AppStyles.lineGray,
        child: FutureBuilder<String>(
          future: _style,
          builder: (context, style) {
            if (!style.hasData) return const SizedBox.expand();
            return Stack(
              children: [
                _keepDragsFromSheet(
                  MapLibreMap(
                    options: MapOptions(
                      initStyle: style.requireData,
                      initCenter: _geographic(location ?? _germany),
                      initZoom: location == null ? _overviewZoom : _shopZoom,
                      gestures: const MapGestures.all(
                        rotate: false,
                        pitch: false,
                      ),
                    ),
                    // Inside a sheet, drags would otherwise move the sheet.
                    gestureRecognizers: {
                      Factory<OneSequenceGestureRecognizer>(
                        EagerGestureRecognizer.new,
                      ),
                    },
                    onMapCreated: (controller) {
                      _controller = controller;
                      _placeSaved();
                    },
                    onEvent: _onEvent,
                  ),
                ),
                if (!onSaved && savedOnScreen != null)
                  Positioned(
                    left: savedOnScreen.dx - areaRadius,
                    top: savedOnScreen.dy - areaRadius,
                    child: IgnorePointer(
                      child: _ShopArea(radius: areaRadius, color: _savedColor),
                    ),
                  ),
                IgnorePointer(
                  child: OverflowBox(
                    maxWidth: double.infinity,
                    maxHeight: double.infinity,
                    child: _ShopArea(radius: areaRadius, color: pinColor),
                  ),
                ),
                IgnorePointer(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.only(
                        bottom: 2 * _pinTip - _pinSize,
                      ),
                      child: Icon(
                        Icons.location_on,
                        size: _pinSize,
                        color: pinColor,
                      ),
                    ),
                  ),
                ),
                const Positioned(
                  right: 4,
                  bottom: 2,
                  child: IgnorePointer(
                    child: Text(
                      '© OpenStreetMap · Protomaps',
                      style: TextStyle(fontSize: 10, color: AppStyles.textGray),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// On Android the map's gesture recognizers win the drag (see above); on web
/// the map gets its drags straight from the browser, so Flutter only has to
/// keep the sheet from taking them too.
Widget _keepDragsFromSheet(Widget map) => kIsWeb
    ? GestureDetector(
        onVerticalDragUpdate: (_) {},
        onHorizontalDragUpdate: (_) {},
        child: map,
      )
    : map;

class _ShopArea extends StatelessWidget {
  final double radius;
  final Color color;

  const _ShopArea({required this.radius, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.15),
        border: Border.all(color: color, width: 1.5),
      ),
    );
  }
}

Geographic _geographic(GeoPoint point) =>
    Geographic(lon: point.longitude, lat: point.latitude);

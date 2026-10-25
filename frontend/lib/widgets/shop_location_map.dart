import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:maplibre/maplibre.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';
import '../l10n/l10n.dart';
import '../models/shop_metadata.dart';
import '../services/location_source.dart';
import '../services/map_style.dart';
import '../services/shop_location_service.dart';

typedef ShopMapBuilder = Widget Function({
  required GeoPoint? location,
  required PositionFix? position,
  required bool following,
  required ValueChanged<GeoPoint> onCentreChanged,
  required VoidCallback onGesture,
  required VoidCallback onLocate,
});

Widget buildShopLocationMap({
  required GeoPoint? location,
  required PositionFix? position,
  required bool following,
  required ValueChanged<GeoPoint> onCentreChanged,
  required VoidCallback onGesture,
  required VoidCallback onLocate,
}) => ShopLocationMap(
  location: location,
  position: position,
  following: following,
  onCentreChanged: onCentreChanged,
  onGesture: onGesture,
  onLocate: onLocate,
);

const _germany = GeoPoint(51.16, 10.45);
const _overviewZoom = 5.0;
const _shopZoom = 15.5;
const _minFollowZoom = 3.0;
const _cameraAnimation = Duration(milliseconds: 600);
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

// Larger than the dot itself, so a fingertip finds it.
const _dotHitRadius = 24.0;

bool hitsDot(Offset tap, Offset? dot) =>
    dot != null && (tap - dot).distance <= _dotHitRadius;

double followZoom(
  double? accuracyMeters, {
  required double latitude,
  required double shortestSide,
}) {
  if (accuracyMeters == null || accuracyMeters <= 0) return _shopZoom;
  final radiusPixels = shortestSide / 2 * 0.8;
  final zoom =
      log(
        radiusPixels *
            40075016.686 *
            cos(latitude * pi / 180) /
            (accuracyMeters * 512),
      ) /
      ln2;
  return zoom.clamp(_minFollowZoom, _shopZoom);
}

/// A map with a fixed pin in its centre: the shop's location is wherever the
/// map is moved to. Pin and area are teal on the saved location and grey
/// elsewhere, with the saved area still shown in teal.
class ShopLocationMap extends StatefulWidget {
  final GeoPoint? location;
  final PositionFix? position;
  final bool following;
  final ValueChanged<GeoPoint> onCentreChanged;
  final VoidCallback onGesture;
  final VoidCallback onLocate;

  const ShopLocationMap({
    required this.location,
    required this.position,
    required this.following,
    required this.onCentreChanged,
    required this.onGesture,
    required this.onLocate,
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
  Offset? _positionOnScreen;
  Size _viewport = Size.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _style ??= loadMapStyle(Localizations.localeOf(context).languageCode);
  }

  @override
  void didUpdateWidget(ShopLocationMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.position != oldWidget.position) _placePosition();
    if (widget.position != oldWidget.position ||
        widget.following != oldWidget.following) {
      _follow();
    }
    final location = widget.location;
    if (location == oldWidget.location) return;
    _placeSaved();
    if (location != null) {
      _controller?.animateCamera(
        center: _geographic(location),
        zoom: _shopZoom,
        bearing: 0,
        nativeDuration: _cameraAnimation,
      );
    }
  }

  void _follow() {
    final position = widget.position;
    final controller = _controller;
    if (!widget.following || position == null || controller == null) return;
    final zoom = followZoom(
      position.accuracyMeters,
      latitude: position.point.latitude,
      shortestSide: _viewport.shortestSide,
    );
    if (distanceMeters(_centre, position.point) < 1 &&
        (zoom - _zoom).abs() < 0.05) {
      return;
    }
    controller.animateCamera(
      center: _geographic(position.point),
      zoom: zoom,
      bearing: 0,
      nativeDuration: _cameraAnimation,
    );
  }

  void _placeSaved() {
    final location = widget.location;
    final controller = _controller;
    _savedOnScreen = location == null || controller == null
        ? null
        : controller.toScreenLocation(_geographic(location));
  }

  void _placePosition() {
    final position = widget.position;
    final controller = _controller;
    _positionOnScreen = position == null || controller == null
        ? null
        : controller.toScreenLocation(_geographic(position.point));
  }

  void _onEvent(MapEvent event) {
    if (event is MapEventStartMoveCamera &&
        event.reason == CameraChangeReason.apiGesture) {
      widget.onGesture();
    }
    if (event is MapEventClick &&
        hitsDot(
          event.screenPoint,
          widget.position == null ? null : _positionOnScreen,
        )) {
      widget.onLocate();
    }
    if (event is MapEventMoveCamera) {
      setState(() {
        _centre = GeoPoint(
          event.camera.center.lat.toDouble(),
          event.camera.center.lon.toDouble(),
        );
        _zoom = event.camera.zoom;
        _placeSaved();
        _placePosition();
      });
    }
    if (event is MapEventCameraIdle) widget.onCentreChanged(_centre);
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ColoredBox(
        color: AppStyles.lineGray,
        child: FutureBuilder<String>(
          future: _style,
          builder: (context, style) {
            if (!style.hasData) return const SizedBox.expand();
            return LayoutBuilder(
              builder: (context, constraints) {
                _viewport = constraints.biggest;
                return _layers(context, style.requireData);
              },
            );
          },
        ),
      ),
    );
  }

  Widget _layers(BuildContext context, String style) {
    final location = widget.location;
    final onSaved = isAtLocation(_centre, location);
    final pinColor = onSaved ? _savedColor : _unsavedColor;
    final areaRadius = metersToPixels(
      shopRadiusMeters,
      latitude: _centre.latitude,
      zoom: _zoom,
    );
    final savedOnScreen = _savedOnScreen;
    final positionOnScreen = _positionOnScreen;
    final position = widget.position;
    return Stack(
      children: [
        _keepDragsFromSheet(
          MapLibreMap(
            options: MapOptions(
              initStyle: style,
              initCenter: _geographic(location ?? _germany),
              initZoom: location == null ? _overviewZoom : _shopZoom,
              gestures: const MapGestures.all(rotate: false, pitch: false),
              // The pin and areas are drawn flat over the map.
              maxPitch: 0,
            ),
            // Inside a sheet, drags would otherwise move the sheet.
            gestureRecognizers: {
              Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
            },
            onMapCreated: (controller) {
              _controller = controller;
              _placeSaved();
              _placePosition();
              _follow();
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
        if (position != null && positionOnScreen != null)
          _onScreen(
            positionOnScreen,
            UserLocationDot(
              accuracyRadius: metersToPixels(
                position.accuracyMeters ?? 0,
                latitude: position.point.latitude,
                zoom: _zoom,
              ),
            ),
          ),
        IgnorePointer(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 2 * _pinTip - _pinSize),
              child: Icon(Icons.location_on, size: _pinSize, color: pinColor),
            ),
          ),
        ),
        Positioned(
          right: 8,
          bottom: 20,
          child: LocateButton(
            following: widget.following,
            onPressed: widget.onLocate,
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
  }
}

class LocateButton extends StatelessWidget {
  final bool following;
  final VoidCallback onPressed;

  const LocateButton({
    required this.following,
    required this.onPressed,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 2,
      child: IconButton(
        tooltip: context.l10n.mapShowMyPosition,
        onPressed: onPressed,
        icon: Icon(
          following ? Icons.my_location : Icons.location_searching,
          color: following ? AppStyles.userLocation : AppStyles.textGray,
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

Widget _onScreen(Offset point, Widget child) => Positioned(
  left: point.dx,
  top: point.dy,
  child: IgnorePointer(
    child: FractionalTranslation(
      translation: const Offset(-0.5, -0.5),
      child: child,
    ),
  ),
);

class UserLocationDot extends StatelessWidget {
  static const dotSize = 16.0;

  final double accuracyRadius;

  const UserLocationDot({required this.accuracyRadius, super.key});

  @override
  Widget build(BuildContext context) {
    final size = max(2 * accuracyRadius, dotSize);
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (2 * accuracyRadius > dotSize)
            Container(
              key: const ValueKey('accuracy'),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppStyles.userLocation.withValues(alpha: 0.15),
                border: Border.all(
                  color: AppStyles.userLocation.withValues(alpha: 0.4),
                ),
              ),
            ),
          Container(
            width: dotSize,
            height: dotSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppStyles.userLocation,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: const [
                BoxShadow(color: Color(0x40000000), blurRadius: 3),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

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

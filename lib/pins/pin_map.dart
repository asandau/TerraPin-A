import 'dart:math' show Point;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:terrapin/config/map_config.dart';
import 'package:terrapin/pins/pin_models.dart';

class PinMap extends StatefulWidget {
  const PinMap({
    super.key,
    required this.pins,
    required this.selectedId,
    required this.onSelect,
    this.onMapTap,
  });

  final List<Pin> pins;
  final String? selectedId;
  final ValueChanged<String?> onSelect;
  final void Function(double latitude, double longitude)? onMapTap;

  @override
  State<PinMap> createState() => _PinMapState();
}

class _PinMapState extends State<PinMap> {
  MapLibreMapController? _controller;
  var _styleReady = false;
  var _drawGeneration = 0;
  var _fittedKey = '';

  @override
  void didUpdateWidget(PinMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pins != widget.pins ||
        oldWidget.selectedId != widget.selectedId) {
      _draw();
    }
  }

  Future<void> _draw() async {
    final controller = _controller;
    if (controller == null || !_styleReady || !mounted) return;
    final generation = ++_drawGeneration;
    final located = [
      for (final pin in widget.pins)
        if (!pin.needsLocation) pin,
    ];

    await controller.setSymbolIconAllowOverlap(true);
    await controller.clearSymbols();
    if (!mounted || generation != _drawGeneration) return;

    final ratio = MediaQuery.devicePixelRatioOf(context);
    final images = <String, String>{};
    for (final pin in located) {
      final emoji = markerEmoji(pin);
      images.putIfAbsent(emoji, () => 'pin-${emoji.codeUnits.join('-')}');
    }
    for (final entry in images.entries) {
      final bytes = await _emojiPng(entry.key, ratio);
      if (!mounted || generation != _drawGeneration) return;
      await controller.addImage(entry.value, bytes, false, ratio);
    }

    if (located.isEmpty) return;
    await controller.addSymbols(
      [
        for (final pin in located)
          SymbolOptions(
            geometry: LatLng(pin.place!.latitude!, pin.place!.longitude!),
            iconImage: images[markerEmoji(pin)],
            iconSize: pin.id == widget.selectedId ? 1.25 : 1,
            iconAnchor: 'center',
          ),
      ],
      [
        for (final pin in located) {'pinId': pin.id},
      ],
    );

    final fitKey = located.map((pin) => pin.id).join(',');
    if (fitKey == _fittedKey) return;
    _fittedKey = fitKey;
    if (located.length == 1) {
      final place = located.first.place!;
      await controller.animateCamera(
        CameraUpdate.newLatLngZoom(
          LatLng(place.latitude!, place.longitude!),
          14,
        ),
      );
      return;
    }
    var south = located.first.place!.latitude!;
    var north = south;
    var west = located.first.place!.longitude!;
    var east = west;
    for (final pin in located.skip(1)) {
      final latitude = pin.place!.latitude!;
      final longitude = pin.place!.longitude!;
      south = latitude < south ? latitude : south;
      north = latitude > north ? latitude : north;
      west = longitude < west ? longitude : west;
      east = longitude > east ? longitude : east;
    }
    await controller.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(south, west),
          northeast: LatLng(north, east),
        ),
        left: 48,
        top: 120,
        right: 48,
        bottom: 160,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MapLibreMap(
      styleString: MapConfig.styleUrl,
      initialCameraPosition: const CameraPosition(
        target: LatLng(20, 0),
        zoom: 1.4,
      ),
      compassEnabled: false,
      attributionButtonMargins: const Point(8, 88),
      onMapCreated: (controller) {
        _controller = controller;
        controller.onSymbolTapped.add((symbol) {
          final id = symbol.data?['pinId'];
          if (id is String) widget.onSelect(id);
        });
      },
      onStyleLoadedCallback: () {
        _styleReady = true;
        _draw();
      },
      onMapClick: (Point<double> _, LatLng point) {
        final drop = widget.onMapTap;
        if (drop != null) {
          drop(point.latitude, point.longitude);
          return;
        }
        widget.onSelect(null);
      },
    );
  }
}

Future<Uint8List> _emojiPng(String emoji, double pixelRatio) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final size = 64 * pixelRatio;
  final painter = TextPainter(
    text: TextSpan(
      text: emoji,
      style: TextStyle(fontSize: 42 * pixelRatio),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter.paint(
    canvas,
    Offset((size - painter.width) / 2, (size - painter.height) / 2),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.ceil(), size.ceil());
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

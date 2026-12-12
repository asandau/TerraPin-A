import 'package:terrapin/pins/pin_models.dart';

/// Travel modes accepted by the Google Maps directions URL.
const travelModes = [
  'driving',
  'walking',
  'bicycling',
  'transit',
  'two-wheeler',
];

String travelModeLabel(String mode) {
  return switch (mode) {
    'walking' => 'Walk',
    'bicycling' => 'Bike',
    'transit' => 'Transit',
    'two-wheeler' => 'Scooter',
    _ => 'Drive',
  };
}

/// Google Maps directions aimed at the pin. Hidden while [Pin.needsLocation].
Uri navigateUri(Pin pin, String travelMode) {
  final place = pin.place;
  final latitude = place?.latitude;
  final longitude = place?.longitude;
  if (latitude == null || longitude == null) {
    throw ArgumentError('Navigate needs coordinates');
  }
  final mode = travelModes.contains(travelMode) ? travelMode : 'driving';
  return Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': '$latitude,$longitude',
    'travelmode': mode,
    'dir_action': 'navigate',
  });
}

/// Opens the stored Maps link, or a coordinate search when the pin has none.
Uri? openInMapsUri(Pin pin) {
  final stored = pin.sourceUrl?.trim() ?? '';
  if (stored.isNotEmpty) return Uri.tryParse(stored);
  final place = pin.place;
  final latitude = place?.latitude;
  final longitude = place?.longitude;
  if (latitude == null || longitude == null) return null;
  return Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': '$latitude,$longitude',
  });
}

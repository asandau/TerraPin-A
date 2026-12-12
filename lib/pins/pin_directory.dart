import 'package:terrapin/pins/pin_models.dart';

class PinDirectoryException implements Exception {
  PinDirectoryException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Loads and saves the signed-in person's places.
abstract class PinDirectory {
  Future<Library> load();

  Future<void> save(PinUpdate update);
}

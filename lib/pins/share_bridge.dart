import 'package:flutter/services.dart';
import 'package:terrapin/pins/share_intake.dart';

/// Android SEND and the iOS share extension both arrive on this channel.
class ShareBridge {
  static const channel = MethodChannel('terrapin/share');

  static Future<void> bind(ShareIntake intake) async {
    channel.setMethodCallHandler((call) async {
      if (call.method != 'shared') return;
      final payload = SharePayload.fromMap(call.arguments);
      if (payload != null) intake.accept(payload);
    });
    try {
      final initial = await channel.invokeMethod<Object?>('initialShare');
      final payload = SharePayload.fromMap(initial);
      if (payload != null) intake.accept(payload);
    } on MissingPluginException {
      // Desktop and tests have no share sheet.
    } on PlatformException {
      // The phone had nothing shared at launch.
    }
  }
}

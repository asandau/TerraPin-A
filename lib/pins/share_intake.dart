import 'package:material_ui/material_ui.dart';

class SharePayload {
  const SharePayload({this.title = '', this.text = '', this.url = ''});

  final String title;
  final String text;
  final String url;

  bool get isEmpty =>
      title.trim().isEmpty && text.trim().isEmpty && url.trim().isEmpty;

  static SharePayload? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final payload = SharePayload(
      title: raw['title']?.toString() ?? '',
      text: raw['text']?.toString() ?? '',
      url: raw['url']?.toString() ?? '',
    );
    return payload.isEmpty ? null : payload;
  }

  /// `terrapin://share?title=&text=&url=` from the iOS share extension.
  static SharePayload? fromUri(Uri uri) {
    if (uri.scheme != 'terrapin' || uri.host != 'share') return null;
    return SharePayload(
      title: uri.queryParameters['title'] ?? '',
      text: uri.queryParameters['text'] ?? '',
      url: uri.queryParameters['url'] ?? '',
    );
  }
}

/// Holds one inbound share until the organizer opens the save screen.
class ShareIntake extends ChangeNotifier {
  SharePayload? _pending;

  void accept(SharePayload payload) {
    if (payload.isEmpty) return;
    _pending = payload;
    notifyListeners();
  }

  SharePayload? take() {
    final payload = _pending;
    _pending = null;
    return payload;
  }
}

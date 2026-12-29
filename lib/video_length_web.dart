import 'package:video_player/video_player.dart';

Future<double?> videoSeconds(String path) async {
  final c = VideoPlayerController.networkUrl(Uri.parse(path));
  try {
    await c.initialize().timeout(const Duration(seconds: 10));
    return c.value.duration.inMilliseconds / 1000;
  } catch (_) {
    return null;
  } finally {
    await c.dispose();
  }
}

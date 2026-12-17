import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import '../../data/app_database.dart';
import '../../domain/media_item.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.item});
  final MediaItem item;
  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  VideoPlayerController? _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.item.url))
      ..initialize().then((_) async {
        await AppDatabase.instance.addRecentMedia(widget.item);
        if (mounted) setState(() {});
      }).catchError((Object error) {
        if (mounted) setState(() => _error = error.toString());
      });
  }

  @override
  void dispose() { _controller?.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('WebCast Pro Player')),
    body: Center(
      child: _error != null
        ? Padding(padding: const EdgeInsets.all(20), child: Text('Não foi possível reproduzir este formato: $_error'))
        : _controller?.value.isInitialized == true
          ? AspectRatio(aspectRatio: _controller!.value.aspectRatio,
              child: Stack(alignment: Alignment.bottomCenter, children: [
                VideoPlayer(_controller!),
                VideoProgressIndicator(_controller!, allowScrubbing: true),
                Align(alignment: Alignment.center, child: IconButton(
                  iconSize: 56,
                  icon: Icon(_controller!.value.isPlaying ? Icons.pause_circle : Icons.play_circle),
                  onPressed: () => setState(() => _controller!.value.isPlaying ? _controller!.pause() : _controller!.play()),
                )),
              ]))
          : const CircularProgressIndicator(),
    ),
  );
}

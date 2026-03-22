import 'dart:async';
import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:just_audio/just_audio.dart';

class FullPlayerScreen extends StatefulWidget {
  final AudioPlayer player;
  // final SongModel song;
  final bool isPlaying;
  final bool isShuffling;
  final List<SongModel> songs;
  final int currentIndex;
  final VoidCallback onPlayPause;
  final Future<int?> Function() onNext;
  final Future<int?> Function() onPrevious;
  final ValueChanged<bool> onShuffleChanged;

  const FullPlayerScreen({
    super.key,
    required this.player,
    required this.isPlaying,
    required this.songs,
    required this.currentIndex,
    required this.onPlayPause,
    required this.onNext,
    required this.onPrevious,
    required this.isShuffling,
    required this.onShuffleChanged,
  });

  @override
  State<FullPlayerScreen> createState() => _FullPlayerScreenState();
}

class _FullPlayerScreenState extends State<FullPlayerScreen> {
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  SongModel? currentSong;
  bool isPlaying = false;
  bool isShuffling = false;
  int currentIndex = 0;
  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<int?>? _currentIndexSub;

  @override
  void initState() {
    super.initState();

    currentSong = widget.songs[widget.currentIndex];
    currentIndex = widget.currentIndex;
    isShuffling = widget.isShuffling;

    _playerStateSub = widget.player.playerStateStream.listen((state) {
      if (!mounted) return;
      setState(() {
        isPlaying = state.playing;
      });
    });

    _currentIndexSub = widget.player.currentIndexStream.listen((index) {
      if (index != null && mounted) {
        final newSong = widget.songs[index];
        if (newSong != currentSong) {
          setState(() {
            currentIndex = index;
            currentSong = newSong;
          });
        }
      }
    });

    _positionSub = widget.player.positionStream.listen((p) {
      if (!mounted) return;
      setState(() => position = p);
    });

    _durationSub = widget.player.durationStream.listen((d) {
      if (!mounted) return;
      setState(() => duration = d ?? Duration.zero);
    });
  }

  @override
  void dispose() {
    _playerStateSub?.cancel();
    _positionSub?.cancel();
    _durationSub?.cancel();
    _currentIndexSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text("Now Playing"),
        backgroundColor: Colors.transparent,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTap: widget.onPlayPause,
          onHorizontalDragEnd: (details) {
            if (details.primaryVelocity! > 100) {
              widget.onPrevious();
            } else if (details.primaryVelocity! < -100) {
              widget.onNext();
            }
          },
          child: Column(
            children: [
              const SizedBox(height: 40),

              /// 🎵 Song Info
              Text(
                currentSong!.title,
                style: const TextStyle(fontSize: 20),
                textAlign: TextAlign.center,
              ),
              Text(
                currentSong!.artist ?? "Unknown Artist",
                style: const TextStyle(fontSize: 14, color: Colors.grey),
              ),
              const SizedBox(height: 4),
              Text(
                widget.songs.isEmpty
                    ? '0 / 0'
                    : '${currentIndex + 1} / ${widget.songs.length}',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),

              const SizedBox(height: 40),

              const Spacer(),

              /// 🎚 Seek Bar
              Slider(
                min: 0,
                max: duration.inSeconds.toDouble(),
                value: position.inSeconds
                    .clamp(0, duration.inSeconds)
                    .toDouble(),
                onChanged: (value) async {
                  await widget.player.seek(Duration(seconds: value.toInt()));
                },
              ),

              /// ⏱ Time
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "${position.inMinutes}:${(position.inSeconds % 60).toString().padLeft(2, '0')}",
                  ),
                  Text(
                    "${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}",
                  ),
                ],
              ),

              /// 🎮 Controls
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    iconSize: 30,
                    icon: Icon(
                      isShuffling ? Icons.shuffle : Icons.shuffle,
                      color: isShuffling ? Colors.greenAccent : Colors.white,
                    ),
                    onPressed: () {
                      setState(() {
                        isShuffling = !isShuffling;
                      });
                      widget.onShuffleChanged(isShuffling);
                      widget.player.setShuffleModeEnabled(isShuffling);
                    },
                  ),
                  IconButton(
                    iconSize: 40,
                    icon: const Icon(Icons.skip_previous),
                    onPressed: () async {
                      final newIndex = await widget.onPrevious();
                      if (newIndex == null) return;
                      if (!mounted) return;
                      setState(() {
                        currentIndex = newIndex;
                        currentSong = widget.songs[currentIndex];
                      });
                    },
                  ),
                  IconButton(
                    iconSize: 60,
                    icon: Icon(
                      widget.player.playing
                          ? Icons.pause_circle
                          : Icons.play_circle,
                    ),
                    onPressed: widget.onPlayPause,
                  ),
                  IconButton(
                    iconSize: 40,
                    icon: const Icon(Icons.skip_next),
                    onPressed: () async {
                      final newIndex = await widget.onNext();
                      if (newIndex == null) return;
                      if (!mounted) return;
                      setState(() {
                        currentIndex = newIndex;
                        currentSong = widget.songs[currentIndex];
                      });
                    },
                  ),
                ],
              ),

              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }
}

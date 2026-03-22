import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:just_audio/just_audio.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';

// import 'ext_audio_control.dart';
import 'folder_selection_screen.dart';
import 'full_player_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.example.music.channel.audio',
    androidNotificationChannelName: 'Music Playback',
    androidNotificationOngoing: true,
  );
  runApp(MyApp());
}

final OnAudioQuery _audioQuery = OnAudioQuery();
final AudioPlayer player = AudioPlayer();

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Music Player',
      theme: ThemeData.dark(),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<SongModel> songs = [];
  final ItemScrollController itemScrollController = ItemScrollController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _isSearching = false;
  String _searchQuery = '';
  SongModel? currentSong;
  bool isPlaying = false;
  bool isShuffling = false;
  int currentIndex = -1;
  bool isPlaylistSet = false;

  // StreamSubscription<int?>? _currentIndexSubscription;
  StreamSubscription<SequenceState>? _currentIndexSubscription;

  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  Set<String> allFolders = {};
  Set<String> selectedFolders = {};

  @override
  void initState() {
    super.initState();
    init();
    _searchController.addListener(_onSearchChanged);
    player.playerStateStream.listen((state) {
      if (mounted) {
        setState(() {
          isPlaying = state.playing;
        });
      }
      if (state.processingState == ProcessingState.completed) {
        playNext();
      }
    });
    player.positionStream.listen((pos) {
      if (mounted) {
        setState(() {
          position = pos;
        });
      }
    });

    player.durationStream.listen((dur) {
      if (mounted) {
        setState(() {
          duration = dur ?? Duration.zero;
        });
      }
    });

    // _currentIndexSubscription = player.currentIndexStream.listen((index) {
    //   if (index != null && mounted) {
    //     setState(() {
    //       currentIndex = index;
    //       currentSong = songs[index];
    //     _scrollToCurrentSong();
    //     });
    //   }
    // });
    _currentIndexSubscription = player.sequenceStateStream.listen((
      sequenceState,
    ) {
      final currentSource = sequenceState?.currentSource;
      final currentItem = currentSource?.tag as MediaItem?;

      if (currentItem != null && mounted) {
        setState(() {
          currentIndex = int.parse(sequenceState!.currentIndex.toString());
          // Find the song in your local list that matches the ID in the player
          currentSong = songs.firstWhere(
            (s) => s.id.toString() == currentItem.id,
            orElse: () => songs[currentIndex],
          );
        });
        _scrollToCurrentSong();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _currentIndexSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadSelectedFolders() async {
    final prefs = await SharedPreferences.getInstance();
    final selected = prefs.getStringList('selectedFolders') ?? [];
    setState(() {
      selectedFolders = selected.toSet();
    });
  }

  Future<void> _saveSelectedFolders() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('selectedFolders', selectedFolders.toList());
  }

  void _onSearchChanged() {
    setState(() {
      _searchQuery = _searchController.text;
    });
  }

  void _scrollToCurrentSong() {
    if (currentIndex >= 0 && currentIndex < songs.length) {
      itemScrollController.scrollTo(
        index: currentIndex,
        duration: const Duration(milliseconds: 300),
      );
    }
  }

  Future<void> init() async {
    await _loadSelectedFolders();
    bool hasPermission = await requestPermission();

    if (hasPermission) {
      await loadSongs();
    } else {
      print("Permission denied");
    }
  }

  Future<bool> requestPermission() async {
    bool permissionStatus = await _audioQuery.permissionsStatus();

    if (!permissionStatus) {
      permissionStatus = await _audioQuery.permissionsRequest();
    }

    if (await Permission.notification.isDenied) {
      await Permission.notification.request();
    }

    return permissionStatus;
  }

  Future<void> loadSongs() async {
    List<SongModel> fetchedSongs = await _audioQuery.querySongs();

    allFolders.clear();

    for (var song in fetchedSongs) {
      final path = song.data;
      List<String> folders = path.split('/'); // parent folder
      folders.removeLast();
      String parentFolder = "";
      for (var folder in folders) {
        if (folder.isEmpty) continue; // skip empty segments
        if (parentFolder.isEmpty) {
          parentFolder = "/$folder";
        } else {
          parentFolder = "$parentFolder/$folder";
        }
        allFolders.add(parentFolder);
      }
      List<String> sortedFolders = allFolders.toList();
      sortedFolders.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      allFolders = sortedFolders.toSet();
    }
    loadFilteredSongs(fetchedSongs: fetchedSongs);
  }

  Future<void> loadFilteredSongs({List<SongModel>? fetchedSongs}) async {
    List<SongModel> songsToFilter =
        fetchedSongs ?? await _audioQuery.querySongs();

    final filteredSongs = songsToFilter.where((song) {
      // print("Checking song: ${song.title} in folder: ${song.data}");
      if (selectedFolders.isEmpty) return true;

      final folder = song.data.split('/');
      folder.removeLast();
      final folderPath = folder.join('/');
      print("Checking folder: $folderPath against selected: $selectedFolders");
      for (var f in selectedFolders) {
        if (folderPath.contains(f)) {
          return true;
        } else {
          continue;
        }
      }
      return false;
    }).toList();
    setState(() {
      songs = filteredSongs;
      isPlaylistSet = false; // Reset playlist flag
    });
    // print("Loaded ${songs.length} songs after filtering");
  }

  Future<void> playSong(SongModel song, int index) async {
    try {
      if (!isPlaylistSet) {
        final playlist = ConcatenatingAudioSource(
          children: songs.map((s) {
            return AudioSource.uri(
              Uri.file(s.data),
              // The 'tag' is what Android Auto and the Lockscreen display
              tag: MediaItem(
                id: s.id.toString(),
                album: s.album ?? "Unknown Album",
                title: s.title,
                artist: s.artist ?? "Unknown Artist",
                // Optional: Add artwork URI if you have a path to the thumb
                // artUri: Uri.parse('file://${s.data}'),
                duration: Duration(
                  milliseconds: s.duration ?? 0,
                ), // Adding this helps hardware sync
                artUri: Uri.parse("asset:///assets/images/dummy_cover.png"),
              ),
            );
          }).toList(),
        );
        final mediaItems = songs
            .map(
              (s) => MediaItem(
                id: 'song_${s.id}',
                album: s.album ?? "Unknown",
                title: s.title,
                artist: s.artist ?? "Unknown",
                duration: Duration(milliseconds: s.duration ?? 0),
                playable: true,
              ),
            )
            .toList();

        await player.setAudioSource(playlist, initialIndex: index);
        isPlaylistSet = true;
      } else {
        // If playlist is already set, just jump to the correct index
        await player.seek(Duration.zero, index: index);
      }
      player.play();

      // Note: We are removing manual setState(currentSong) here
      // because we will handle it via a Stream in the next step.
    } catch (e) {
      print("Error playing song: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayedSongs = songs.where((song) {
      final query = _searchQuery.toLowerCase();
      return song.title.toLowerCase().contains(query) ||
          (song.artist?.toLowerCase().contains(query) ?? false);
    }).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Music Player'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(20),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8.0),
            child: Text(
              songs.isEmpty || currentIndex < 0
                  ? '${songs.length}'
                  : 'Playing ${currentIndex + 1} / ${songs.length}',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ),
        ),
        actions: [
          if (_isSearching)
            Expanded(
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                decoration: InputDecoration(
                  hintText: 'Search songs...',
                  border: InputBorder.none,
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _isSearching = false;
                      });
                    },
                  ),
                ),
                onChanged: (value) {
                  setState(() {
                    _searchQuery = value;
                  });
                },
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.search),
              onPressed: () {
                setState(() {
                  _isSearching = true;
                });
                // Don't auto-focus
              },
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () async {
              await loadSongs();
            },
          ),
          IconButton(
            icon: const Icon(Icons.folder),
            onPressed: () async {
              final result = await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => FolderSelectionScreen(
                    allFolders: allFolders,
                    selectedFolders: selectedFolders,
                  ),
                ),
              );

              if (result != null) {
                setState(() {
                  selectedFolders = result;
                });
                await _saveSelectedFolders();
                await loadFilteredSongs(); // reload songs and update UI
              }
            },
          ),
        ],
      ),

      body: displayedSongs.isEmpty
          ? const Center(child: Text('No songs found'))
          : ScrollablePositionedList.builder(
              itemScrollController: itemScrollController,
              itemCount: displayedSongs.length,
              itemBuilder: (context, index) {
                if (index >= displayedSongs.length) {
                  return const SizedBox.shrink();
                }
                final song = displayedSongs[index];

                return ListTile(
                  title: Text(song.title),
                  subtitle: Text(song.artist ?? "Unknown Artist"),
                  selected: index == currentIndex,
                  selectedTileColor: Colors.grey[700],
                  onTap: () {
                    playSong(song, index);
                  },
                );
              },
            ),

      bottomNavigationBar: currentSong == null
          ? null
          : SafeArea(
              child: GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => FullPlayerScreen(
                        player: player,
                        isPlaying: isPlaying,
                        isShuffling: isShuffling,
                        songs: songs,
                        currentIndex: currentIndex,
                        onPlayPause: () {
                          if (isPlaying) {
                            player.pause();
                          } else {
                            player.play();
                          }
                        },
                        onNext: playNext,
                        onPrevious: playPrevious,
                        onShuffleChanged: (value) {
                          setState(() {
                            isShuffling = value;
                          });
                          player.setShuffleModeEnabled(value);
                        },
                      ),
                    ),
                  ).then((_) {
                    _scrollToCurrentSong();
                  });
                },
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 30),
                  decoration: BoxDecoration(
                    color: Colors.grey[900],
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 10,
                        offset: const Offset(0, -2),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Slider(
                        min: 0,
                        max: duration.inSeconds.toDouble(),
                        value: position.inSeconds
                            .clamp(0, duration.inSeconds)
                            .toDouble(),
                        onChanged: (value) async {
                          final newPosition = Duration(seconds: value.toInt());
                          await player.seek(newPosition);
                        },
                      ),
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
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  currentSong!.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  currentSong!.artist ?? "Unknown Artist",
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              isShuffling ? Icons.shuffle : Icons.shuffle,
                              color: isShuffling
                                  ? Colors.greenAccent
                                  : Colors.white,
                            ),
                            onPressed: () {
                              setState(() {
                                isShuffling = !isShuffling;
                              });
                              player.setShuffleModeEnabled(isShuffling);
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.skip_previous),
                            onPressed: playPrevious,
                          ),
                          IconButton(
                            icon: Icon(
                              isPlaying ? Icons.pause : Icons.play_arrow,
                            ),
                            onPressed: () {
                              if (isPlaying) {
                                player.pause();
                              } else {
                                player.play();
                              }
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.skip_next),
                            onPressed: playNext,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Future<int?> playNext() async {
    // await player.seekToNext();
    if (player.hasNext) {
      await player.seekToNext();
    }
    return player.currentIndex;
  }

  Future<int?> playPrevious() async {
    // await player.seekToPrevious();
    if (player.hasPrevious) {
      await player.seekToPrevious();
    }
    return player.currentIndex;
  }
}

class MyAudioHandler extends BaseAudioHandler with QueueHandler {
  // 1. Tell Android Auto the "Home" screen exists
  @override
  Future<List<MediaItem>> getChildren(
    String parentMediaId, [
    Map<String, dynamic>? options,
  ]) async {
    // "root" is the standard ID that Android Auto asks for first
    if (parentMediaId == "root") {
      return [
        const MediaItem(
          id: 'library',
          album: 'Local Music',
          title: 'All Songs',
          playable: false, // folder
        ),
      ];
    } else if (parentMediaId == 'library') {
      // Return the actual songs currently in the queue
      return queue.value;
    }
    return [];
  }

  @override
  Future<MediaItem> getRootHints([Map<String, dynamic>? options]) async {
    return const MediaItem(id: "root", title: 'Root', playable: false);
  }
}

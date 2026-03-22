import 'package:just_audio_background/just_audio_background.dart';

Future<void> initAudiobackground() async {
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.example.music.channel.audio',
    androidNotificationChannelName: 'Music Playback',
    androidNotificationOngoing: true,
  );
}

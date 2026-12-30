import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

class AvayeKavirAudioHandler extends BaseAudioHandler with SeekHandler {
  final AndroidEqualizer equalizer = AndroidEqualizer();
  late final AudioPlayer player = AudioPlayer(
    // Reduce the initial online playback buffer to make the first sound start sooner.
    // Keep a small safety margin to limit startup stutter on slower connections.
    audioLoadConfiguration: const AudioLoadConfiguration(
      androidLoadControl: AndroidLoadControl(
        bufferForPlaybackDuration: Duration(milliseconds: 150),
        bufferForPlaybackAfterRebufferDuration: Duration(milliseconds: 1000),
      ),
    ),
    audioPipeline: AudioPipeline(androidAudioEffects: <AndroidAudioEffect>[equalizer]),
  );

  late final StreamSubscription<PlayerState> _playerStateSubscription;
  late final StreamSubscription<PlaybackEvent> _playbackEventSubscription;

  AvayeKavirAudioHandler() {
    _playerStateSubscription = player.playerStateStream.listen((_) {
      _broadcastPlaybackState();
    });
    _playbackEventSubscription = player.playbackEventStream.listen((event) {
      _broadcastPlaybackState(event);
    });
    _broadcastPlaybackState();
  }

  void publishMediaItem(MediaItem item) {
    mediaItem.add(item);
    queue.add(<MediaItem>[item]);
    _broadcastPlaybackState();
  }

  @override
  Future<void> play() => player.play();

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> stop() async {
    await player.stop();
    mediaItem.add(null);
    queue.add(<MediaItem>[]);
    _broadcastPlaybackState();
  }

  void _broadcastPlaybackState([PlaybackEvent? event]) {
    final currentState = player.playerState;
    final audioProcessingState = switch (currentState.processingState) {
      ProcessingState.idle => AudioProcessingState.idle,
      ProcessingState.loading => AudioProcessingState.loading,
      ProcessingState.buffering => AudioProcessingState.buffering,
      ProcessingState.ready => AudioProcessingState.ready,
      ProcessingState.completed => AudioProcessingState.completed,
    };

    playbackState.add(
      PlaybackState(
        controls: <MediaControl>[
          currentState.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.stop,
        ],
        androidCompactActionIndices: const <int>[0, 1],
        systemActions: const <MediaAction>{
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        processingState: audioProcessingState,
        playing: currentState.playing,
        updatePosition: event?.updatePosition ?? player.position,
        bufferedPosition: event?.bufferedPosition ?? player.bufferedPosition,
        speed: player.speed,
        updateTime: DateTime.now(),
        queueIndex: 0,
      ),
    );
  }

  Future<void> dispose() async {
    await _playerStateSubscription.cancel();
    await _playbackEventSubscription.cancel();
    await player.dispose();
  }
}

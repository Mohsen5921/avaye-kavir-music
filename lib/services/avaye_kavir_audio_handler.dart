import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

class AvayeKavirAudioHandler extends BaseAudioHandler with SeekHandler {
  final AndroidEqualizer equalizer = AndroidEqualizer();
  late final AudioPlayer player = AudioPlayer(
    // Start online MP3 playback as soon as a short initial buffer is ready.
    // just_audio's Android default is 2500ms; 250ms minimizes tap-to-audio delay.
    audioLoadConfiguration: const AudioLoadConfiguration(
      androidLoadControl: AndroidLoadControl(
        bufferForPlaybackDuration: Duration(milliseconds: 250),
        bufferForPlaybackAfterRebufferDuration: Duration(milliseconds: 1500),
      ),
    ),
    audioPipeline: AudioPipeline(androidAudioEffects: <AndroidAudioEffect>[equalizer]),
  );

  late final StreamSubscription<PlayerState> _playerStateSubscription;
  late final StreamSubscription<PlaybackEvent> _playbackEventSubscription;
  List<MediaItem> _publishedQueue = <MediaItem>[];
  int _queueIndex = 0;

  AvayeKavirAudioHandler() {
    _playerStateSubscription = player.playerStateStream.listen((_) {
      _broadcastPlaybackState();
    });
    _playbackEventSubscription = player.playbackEventStream.listen((event) {
      _broadcastPlaybackState(event);
    });
    _broadcastPlaybackState();
  }

  void publishQueue(List<MediaItem> items, int currentIndex) {
    _publishedQueue = List<MediaItem>.unmodifiable(items);
    _queueIndex = _publishedQueue.isEmpty
        ? 0
        : currentIndex.clamp(0, _publishedQueue.length - 1).toInt();
    queue.add(_publishedQueue);
    mediaItem.add(_publishedQueue.isEmpty ? null : _publishedQueue[_queueIndex]);
    _broadcastPlaybackState();
  }

  void publishCurrentIndex(int? index) {
    if (index == null || index < 0 || index >= _publishedQueue.length) return;
    _queueIndex = index;
    mediaItem.add(_publishedQueue[index]);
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
    _publishedQueue = <MediaItem>[];
    _queueIndex = 0;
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
        queueIndex: _queueIndex,
      ),
    );
  }

  Future<void> dispose() async {
    await _playerStateSubscription.cancel();
    await _playbackEventSubscription.cancel();
    await player.dispose();
  }
}

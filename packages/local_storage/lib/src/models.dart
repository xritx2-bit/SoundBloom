class StoredPlaylist {
  const StoredPlaylist({
    required this.id,
    required this.name,
    required this.createdAtMs,
    this.description,
    this.trackIds = const <String>[],
  });

  final String id;
  final String name;
  final String? description;
  final int createdAtMs;
  final List<String> trackIds;
}

class DeviceAudioPreference {
  const DeviceAudioPreference({
    required this.deviceId,
    required this.deviceName,
    this.wasapiExclusive = false,
    this.bitPerfectRequested = false,
    this.eqProfileId,
    this.preampDb = 0.0,
    this.balance = 0.0,
    this.crossfeedEnabled = false,
    this.dspBypassed = false,
  });

  final String deviceId;
  final String deviceName;
  final bool wasapiExclusive;
  final bool bitPerfectRequested;
  final String? eqProfileId;
  final double preampDb;
  final double balance;
  final bool crossfeedEnabled;
  final bool dspBypassed;
}

class PersistedPlaybackSession {
  const PersistedPlaybackSession({
    this.currentTrackId,
    this.positionMs = 0,
    this.queueTrackIds = const <String>[],
    this.queueIndex = 0,
    this.shuffle = false,
    this.repeatMode = 'off',
    this.volume = 0.75,
  });

  final String? currentTrackId;
  final int positionMs;
  final List<String> queueTrackIds;
  final int queueIndex;
  final bool shuffle;
  final String repeatMode;
  final double volume;
}

class ListeningHistoryEntry {
  const ListeningHistoryEntry({
    required this.id,
    required this.trackId,
    required this.playedAtMs,
    required this.durationPlayedMs,
  });

  final int id;
  final String trackId;
  final int playedAtMs;
  final int durationPlayedMs;
}

class StoredTrackLyrics {
  const StoredTrackLyrics({
    required this.trackId,
    required this.rawText,
    this.timingOffsetMs = 0,
    this.isManual = true,
    this.sourceLabel = 'manual',
    this.updatedAtMs = 0,
  });

  final String trackId;
  final String rawText;
  final int timingOffsetMs;
  final bool isManual;
  final String sourceLabel;
  final int updatedAtMs;
}

/// Explicit capability flags reported by each music provider.
///
/// SoundBloom never assumes raw PCM access, EQ compatibility, or lossless
/// availability unless the provider genuinely supports it.
class ProviderCapabilities {
  const ProviderCapabilities({
    required this.providerId,
    required this.displayName,
    this.supportsSearch = false,
    this.supportsFullTrackPlayback = false,
    this.supportsLiveRadio = false,
    this.supportsMetadata = false,
    this.supportsArtwork = false,
    this.supportsArtistAndAlbumInfo = false,
    this.supportsPlaylists = false,
    this.supportsSeeking = false,
    this.supportsOfflineDownloads = false,
    this.supportsLyrics = false,
    this.supportsLosslessStreaming = false,
    this.supportsAudioAnalysis = false,
    this.supportsRawPcmAccess = false,
  });

  final String providerId;
  final String displayName;
  final bool supportsSearch;
  final bool supportsFullTrackPlayback;
  final bool supportsLiveRadio;
  final bool supportsMetadata;
  final bool supportsArtwork;
  final bool supportsArtistAndAlbumInfo;
  final bool supportsPlaylists;
  final bool supportsSeeking;
  final bool supportsOfflineDownloads;
  final bool supportsLyrics;
  final bool supportsLosslessStreaming;
  final bool supportsAudioAnalysis;
  final bool supportsRawPcmAccess;

  bool get supportsDspAndBitPerfect => supportsRawPcmAccess;
}

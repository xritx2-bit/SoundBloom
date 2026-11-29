import 'audio_format.dart';

/// Core music track model shared across local files and authorized providers.
class Track {
  const Track({
    required this.id,
    required this.providerId,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.format,
    this.albumArtist,
    this.genre,
    this.trackNumber,
    this.discNumber,
    this.year,
    this.sourceUri,
    this.artworkUri,
    this.isLiked = false,
  });

  final String id;
  final String providerId;
  final String title;
  final String artist;
  final String album;
  final String? albumArtist;
  final String? genre;
  final int? trackNumber;
  final int? discNumber;
  final int? year;
  final Duration duration;
  final AudioFormat format;
  final String? sourceUri;
  final String? artworkUri;
  final bool isLiked;

  Track copyWith({
    bool? isLiked,
  }) {
    return Track(
      id: id,
      providerId: providerId,
      title: title,
      artist: artist,
      album: album,
      albumArtist: albumArtist,
      genre: genre,
      trackNumber: trackNumber,
      discNumber: discNumber,
      year: year,
      duration: duration,
      format: format,
      sourceUri: sourceUri,
      artworkUri: artworkUri,
      isLiked: isLiked ?? this.isLiked,
    );
  }
}

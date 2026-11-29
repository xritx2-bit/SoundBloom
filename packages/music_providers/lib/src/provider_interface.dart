import 'package:app_core/app_core.dart';

class ProviderSearchResults {
  const ProviderSearchResults({
    required this.providerId,
    this.tracks = const <Track>[],
    this.error,
  });

  final String providerId;
  final List<Track> tracks;
  final String? error;
}

/// Contract implemented by every local, self-hosted, and authorized online catalog provider.
abstract interface class MusicCatalogProvider {
  ProviderCapabilities get capabilities;

  Future<ProviderSearchResults> search(String query, {int limit = 25});

  Future<List<Track>> fetchTrending({String? languageOrTag, int limit = 25});
}

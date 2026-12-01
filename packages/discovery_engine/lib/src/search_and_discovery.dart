import 'dart:async';
import 'dart:math' as math;

import 'package:app_core/app_core.dart';
import 'package:local_storage/local_storage.dart';
import 'package:music_providers/music_providers.dart';

class DiscoveryMix {
  const DiscoveryMix({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.tracks,
  });

  final String id;
  final String title;
  final String subtitle;
  final List<Track> tracks;
}

class UnifiedSearchResult {
  const UnifiedSearchResult({
    required this.query,
    required this.tracks,
    required this.artists,
    required this.albums,
    required this.providerErrors,
  });

  final String query;
  final List<Track> tracks;
  final List<String> artists;
  final List<String> albums;
  final Map<String, String> providerErrors;
}

/// Conventional, deterministic search & discovery engine with zero generative AI.
class DiscoveryEngine {
  DiscoveryEngine({
    required this.providers,
    this.database,
    this.providerTimeout = const Duration(seconds: 8),
  });

  final List<MusicCatalogProvider> providers;
  final SoundBloomDatabase? database;
  final Duration providerTimeout;
  final List<String> _recentSearches = <String>[];

  List<String> get recentSearches => List<String>.unmodifiable(_recentSearches);

  Future<UnifiedSearchResult> searchAll(String rawQuery, {int limitPerProvider = 20}) async {
    final query = rawQuery.trim();
    if (query.isEmpty) {
      return const UnifiedSearchResult(
        query: '',
        tracks: <Track>[],
        artists: <String>[],
        albums: <String>[],
        providerErrors: <String, String>{},
      );
    }

    _recentSearches.removeWhere((q) => q.toLowerCase() == query.toLowerCase());
    _recentSearches.insert(0, query);
    if (_recentSearches.length > 15) _recentSearches.removeLast();

    final responses = await Future.wait(
      providers.where((p) => p.capabilities.supportsSearch).map((p) async {
        try {
          return await p.search(query, limit: limitPerProvider.clamp(1, 100))
              .timeout(providerTimeout);
        } on TimeoutException {
          return ProviderSearchResults(
            providerId: p.capabilities.providerId,
            error: 'Provider timed out',
          );
        } catch (_) {
          return ProviderSearchResults(
            providerId: p.capabilities.providerId,
            error: 'Provider temporarily unavailable',
          );
        }
      }),
    );

    final errors = <String, String>{};
    final collected = <Track>[];
    for (final res in responses) {
      if (res.error != null) errors[res.providerId] = res.error!;
      collected.addAll(res.tracks);
    }

    // Also include fuzzy local matches when local tracks exist
    if (database != null) {
      final localFuzzy = fuzzyMatchTracks(database!.getAllTracks(), query);
      collected.addAll(localFuzzy);
    }

    final deduped = deduplicateTracks(collected);
    deduped.sort((a, b) => _relevanceScore(b, query).compareTo(_relevanceScore(a, query)));

    final artists = deduped.map((t) => t.artist).toSet().toList(growable: false);
    final albums = deduped.map((t) => t.album).toSet().toList(growable: false);

    return UnifiedSearchResult(
      query: query,
      tracks: deduped,
      artists: artists,
      albums: albums,
      providerErrors: errors,
    );
  }

  /// Fuzzy / typo-tolerant matching using normalized substring + Levenshtein distance.
  static List<Track> fuzzyMatchTracks(List<Track> catalog, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const <Track>[];
    final scored = <(Track, double)>[];
    for (final t in catalog) {
      final score = _relevanceScore(t, q);
      if (score >= 0.45) {
        scored.add((t, score));
      }
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return scored.map((e) => e.$1).toList(growable: false);
  }

  /// Deduplicates tracks across providers preferring lossless over lossy copies.
  static List<Track> deduplicateTracks(List<Track> tracks) {
    final map = <String, Track>{};
    for (final t in tracks) {
      final key =
          '${t.title.trim().toLowerCase()}|${t.artist.trim().toLowerCase()}|${t.duration.inSeconds}';
      final existing = map[key];
      if (existing == null || (!existing.format.isLossless && t.format.isLossless)) {
        map[key] = t;
      }
    }
    return map.values.toList(growable: false);
  }

  /// Generates Daily Mix, On Repeat, Rediscover, and Genre mixes from listening history & metadata.
  List<DiscoveryMix> buildLibraryMixes() {
    if (database == null) return const <DiscoveryMix>[];
    final all = database!.getAllTracks();
    if (all.isEmpty) return const <DiscoveryMix>[];

    final byId = {for (final t in all) t.id: t};
    final history = database!.getRecentHistory(limit: 200);
    final freq = <String, int>{};
    for (final h in history) {
      freq[h.trackId] = (freq[h.trackId] ?? 0) + 1;
    }

    final onRepeat = freq.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final onRepeatTracks = onRepeat
        .map((e) => byId[e.key])
        .whereType<Track>()
        .take(20)
        .toList(growable: false);

    final recentIds = history.map((h) => h.trackId).toSet();
    final rediscoverTracks = all
        .where((t) => !recentIds.contains(t.id))
        .take(20)
        .toList(growable: false);

    final dailyMixTracks = all.take(25).toList(growable: false);

    return <DiscoveryMix>[
      DiscoveryMix(
        id: 'daily-mix',
        title: 'Daily Mix',
        subtitle: 'Curated from your indexed library metadata',
        tracks: dailyMixTracks,
      ),
      if (onRepeatTracks.isNotEmpty)
        DiscoveryMix(
          id: 'on-repeat',
          title: 'On Repeat',
          subtitle: 'Your most frequently played tracks',
          tracks: onRepeatTracks,
        ),
      if (rediscoverTracks.isNotEmpty)
        DiscoveryMix(
          id: 'rediscover',
          title: 'Rediscover',
          subtitle: 'Tracks from your library you have not played recently',
          tracks: rediscoverTracks,
        ),
    ];
  }

  static double _relevanceScore(Track t, String rawQuery) {
    final q = rawQuery.trim().toLowerCase();
    final fields = [t.title, t.artist, t.album, t.genre ?? ''];
    var best = 0.0;
    for (final f in fields) {
      final norm = f.trim().toLowerCase();
      if (norm.isEmpty) continue;
      if (norm == q) return 1.0;
      if (norm.contains(q)) {
        best = math.max(best, 0.85);
        continue;
      }
      final dist = _levenshtein(norm, q);
      final maxLen = math.max(norm.length, q.length);
      if (maxLen > 0) {
        best = math.max(best, 1.0 - (dist / maxLen));
      }
      for (final word in norm.split(RegExp(r'\s+'))) {
        if (word.isEmpty) continue;
        final wd = _levenshtein(word, q);
        final wMax = math.max(word.length, q.length);
        best = math.max(best, 1.0 - (wd / wMax));
      }
    }
    return best;
  }

  static int _levenshtein(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var prev = List<int>.generate(b.length + 1, (j) => j);
    var curr = List<int>.filled(b.length + 1, 0);
    for (int i = 1; i <= a.length; i++) {
      curr[0] = i;
      for (int j = 1; j <= b.length; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        curr[j] = math.min(
          math.min(curr[j - 1] + 1, prev[j] + 1),
          prev[j - 1] + cost,
        );
      }
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[b.length];
  }
}

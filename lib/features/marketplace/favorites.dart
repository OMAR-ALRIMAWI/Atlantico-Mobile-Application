import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../auth/auth_providers.dart';
import '../auth/session_view_model.dart';

final persistentFavoritesEnabledProvider = Provider<bool>(
  (ref) => ref.watch(liveBackendProvider),
);

final favoritesProvider = AsyncNotifierProvider<Favorites, Set<String>>(
  Favorites.new,
);

class Favorites extends AsyncNotifier<Set<String>> {
  final _pending = <(String, String)>{};
  DateTime? _loadedAt;

  @override
  Future<Set<String>> build() async {
    final userId = ref.watch(
      sessionProvider.select((session) => session.userId),
    );
    _loadedAt = null;
    if (userId == null) return {};
    final client = ref.watch(supabaseClientProvider);
    final ids = <String>{};
    const pageSize = 200;
    String? cursor;
    while (true) {
      var query = client
          .from('favorites')
          .select('listing_id')
          .eq('user_id', userId);
      if (cursor != null) query = query.gt('listing_id', cursor);
      final rows = await query.order('listing_id').limit(pageSize);
      ids.addAll(rows.map((row) => row['listing_id'] as String));
      if (!ref.mounted || ref.read(sessionProvider).userId != userId) {
        return const {};
      }
      if (rows.length < pageSize) {
        _loadedAt = DateTime.now();
        return ids;
      }
      cursor = rows.last['listing_id'] as String;
    }
  }

  Future<bool> toggle(String listingId) async {
    final userId = ref.read(sessionProvider).userId;
    final current = state.asData?.value;
    if (userId == null || current == null || state.isLoading) return false;
    final key = (userId, listingId);
    if (!_pending.add(key)) return true;
    final client = ref.read(supabaseClientProvider);
    final wasSaved = current.contains(listingId);
    void apply(bool saved) {
      if (!ref.mounted || ref.read(sessionProvider).userId != userId) return;
      final latest = {...?state.asData?.value};
      saved ? latest.add(listingId) : latest.remove(listingId);
      state = AsyncData(latest);
    }

    apply(!wasSaved);
    try {
      if (wasSaved) {
        await client
            .from('favorites')
            .delete()
            .eq('user_id', userId)
            .eq('listing_id', listingId);
      } else {
        try {
          await client.from('favorites').insert({
            'user_id': userId,
            'listing_id': listingId,
          });
        } on PostgrestException catch (error) {
          if (error.code != '23505') rethrow;
        }
      }
      return true;
    } catch (_) {
      apply(wasSaved);
      return false;
    } finally {
      _pending.remove(key);
    }
  }

  void refresh({bool force = true}) {
    final loaded = _loadedAt;
    if (!force &&
        loaded != null &&
        DateTime.now().difference(loaded) < const Duration(minutes: 2)) {
      return;
    }
    if (_pending.isEmpty && !state.isLoading) ref.invalidateSelf();
  }
}

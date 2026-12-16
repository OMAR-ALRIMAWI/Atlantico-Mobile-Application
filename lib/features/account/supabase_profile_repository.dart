import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_failure.dart';
import 'profile_repository.dart';

class SupabaseProfileRepository implements ProfileRepository {
  SupabaseProfileRepository(this.client);
  final SupabaseClient client;
  String _userId() =>
      client.auth.currentUser?.id ??
      (throw const AppFailure(
        FailureKind.authentication,
        'Sign in to access your profile.',
      ));
  UserProfile _map(Map<String, dynamic> row) => UserProfile(
    id: row['id'] as String,
    displayName: row['display_name'] as String,
    areaId: row['area_id'] as String?,
    accountStatus: row['account_status'] as String,
  );
  Future<T> _run<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AppFailure {
      rethrow;
    } on PostgrestException {
      throw const AppFailure(
        FailureKind.unavailable,
        'Could not save or load your profile. Check database setup and try again.',
      );
    } catch (_) {
      throw const AppFailure(
        FailureKind.network,
        'Could not connect to your profile. Please retry.',
      );
    }
  }

  @override
  Future<UserProfile?> getOwn() => _run(() async {
    final row = await client
        .from('profiles')
        .select('id,display_name,area_id,account_status')
        .eq('id', _userId())
        .maybeSingle();
    return row == null ? null : _map(row);
  });
  @override
  Future<UserProfile> saveOwn({required String displayName, String? areaId}) =>
      _run(() async {
        final id = _userId();
        final name = displayName.trim();
        if (name.length < 2 || name.length > 80) {
          throw const AppFailure(
            FailureKind.validation,
            'Use a display name of 2–80 characters.',
          );
        }
        final values = {'display_name': name, 'area_id': areaId};
        final existing = await client
            .from('profiles')
            .select('id')
            .eq('id', id)
            .maybeSingle();
        if (existing == null) {
          try {
            return _map(
              await client
                  .from('profiles')
                  .insert({'id': id, ...values})
                  .select()
                  .single(),
            );
          } on PostgrestException catch (error) {
            if (error.code != '23505') rethrow;
            return _map(
              await client.from('profiles').select().eq('id', id).single(),
            );
          }
        }
        return _map(
          await client
              .from('profiles')
              .update(values)
              .eq('id', id)
              .select()
              .single(),
        );
      });
  @override
  Future<List<ProfileArea>> areas() => _run(() async {
    final rows = await client.from('areas').select('id,name').order('name');
    return rows
        .map((row) => ProfileArea(row['id'] as String, row['name'] as String))
        .toList();
  });
}

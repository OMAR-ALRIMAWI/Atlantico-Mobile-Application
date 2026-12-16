import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_failure.dart';
import '../auth/auth_providers.dart';
import '../auth/session_view_model.dart';
import 'profile_repository.dart';
import 'supabase_profile_repository.dart';

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  if (ref.watch(liveBackendProvider)) {
    return SupabaseProfileRepository(ref.watch(supabaseClientProvider));
  }
  final id = ref.watch(sessionProvider.select((s) => s.userId));
  return DemoProfileRepository(id ?? 'guest');
});
final profileProvider = AsyncNotifierProvider<ProfileViewModel, UserProfile?>(
  ProfileViewModel.new,
);
final profileAreasProvider = FutureProvider<List<ProfileArea>>(
  (ref) => ref.watch(profileRepositoryProvider).areas(),
);

class ProfileViewModel extends AsyncNotifier<UserProfile?> {
  @override
  Future<UserProfile?> build() async {
    final identity = ref.watch(
      sessionProvider.select(
        (session) => (session.userId, session.recovering, session.displayName),
      ),
    );
    final session = ref.read(sessionProvider);
    final id = identity.$1;
    if (id == null || session.recovering) return null;
    final repository = ref.watch(profileRepositoryProvider);
    final existing = await repository.getOwn();
    if (!ref.mounted ||
        ref.read(sessionProvider).userId != id ||
        ref.read(sessionProvider).recovering) {
      return null;
    }
    if (existing != null) return existing;
    final name = session.displayName?.trim();
    if (name == null || name.length < 2 || name.length > 80) return null;
    return repository.saveOwn(displayName: name);
  }

  Future<bool> save(String name, String? areaId) async {
    final id = ref.read(sessionProvider).userId;
    if (id == null) return false;
    final result = await AsyncValue.guard(
      () => ref
          .read(profileRepositoryProvider)
          .saveOwn(displayName: name, areaId: areaId),
    );
    if (!ref.mounted || ref.read(sessionProvider).userId != id) return false;
    state = result;
    return !result.hasError;
  }
}

class DemoProfileRepository implements ProfileRepository {
  DemoProfileRepository(this.userId);
  final String userId;
  UserProfile? _profile;
  @override
  Future<UserProfile?> getOwn() async => _profile;
  @override
  Future<UserProfile> saveOwn({
    required String displayName,
    String? areaId,
  }) async {
    if (displayName.trim().length < 2) {
      throw const AppFailure(
        FailureKind.validation,
        'Use at least 2 characters.',
      );
    }
    return _profile = UserProfile(
      id: userId,
      displayName: displayName.trim(),
      areaId: areaId,
    );
  }

  @override
  Future<List<ProfileArea>> areas() async => const [
    ProfileArea('gombe', 'Gombe'),
    ProfileArea('lingwala', 'Lingwala'),
    ProfileArea('ngaliema', 'Ngaliema'),
    ProfileArea('limete', 'Limete'),
    ProfileArea('kintambo', 'Kintambo'),
  ];
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.displayName,
    this.areaId,
    this.accountStatus = 'active',
  });
  final String id, displayName, accountStatus;
  final String? areaId;
}

class ProfileArea {
  const ProfileArea(this.id, this.name);
  final String id, name;
}

abstract interface class ProfileRepository {
  Future<UserProfile?> getOwn();
  Future<UserProfile> saveOwn({required String displayName, String? areaId});
  Future<List<ProfileArea>> areas();
}

/// An account as `/api/v1/auth/me` describes it.
///
/// The API call record refers to users by id, so [id] is the value the call
/// screen needs on the other side of the line.
class AppUser {
  const AppUser({required this.id, required this.email, this.fullName, this.createdAt});

  final String id;
  final String email;
  final String? fullName;
  final DateTime? createdAt;

  String get displayName {
    final String? name = fullName;
    return name != null && name.trim().isNotEmpty ? name.trim() : email;
  }

  /// `/me` may answer the user flat, under `user`, or inside `data`.
  static AppUser? fromApiResponse(Object? raw) {
    final Map<String, Object?>? envelope = _asMap(raw);
    if (envelope == null) return null;

    final Map<String, Object?> user = _asMap(envelope['user'] ?? envelope['data']) ?? envelope;
    final String? id = _string(user, const <String>['id', 'user_id', 'userId']);
    final String? email = _string(user, const <String>['email']);
    if (id == null || email == null) return null;

    return AppUser(
      id: id,
      email: email,
      fullName: _string(user, const <String>['full_name', 'fullName', 'name']),
      createdAt: DateTime.tryParse(
        _string(user, const <String>['created_at', 'createdAt']) ?? '',
      ),
    );
  }
}

Map<String, Object?>? _asMap(Object? value) {
  if (value is Map) return Map<String, Object?>.from(value);
  return null;
}

String? _string(Map<String, Object?> json, List<String> keys) {
  for (final String key in keys) {
    final Object? value = json[key];
    if (value is String && value.isNotEmpty) return value;
  }
  return null;
}

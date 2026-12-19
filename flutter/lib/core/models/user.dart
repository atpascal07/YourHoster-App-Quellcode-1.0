/// Benutzerprofil – Felder wie `user` in den Antworten der Alt-App.
class User {
  const User({
    this.id,
    this.name = '',
    this.email = '',
    this.avatar,
    this.initials,
    this.role = 'customer',
    this.createdAt,
    this.twoFactor = false,
    this.verified = false,
  });

  final int? id;
  final String name;
  final String email;
  final String? avatar;
  final String? initials;
  final String role;
  final String? createdAt;
  final bool twoFactor;
  final bool verified;

  bool get isStaff => role == 'admin' || role == 'support';

  factory User.fromJson(Map<String, dynamic> j) => User(
        id: j['id'] is int ? j['id'] as int : null,
        name: (j['name'] ?? '') as String,
        email: (j['email'] ?? '') as String,
        avatar: j['avatar'] as String?,
        initials: j['initials'] as String?,
        role: (j['role'] ?? 'customer') as String,
        createdAt: (j['created_at'] ?? j['createdAt']) as String?,
        twoFactor: j['two_factor'] == true,
        verified: j['verified'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'avatar': avatar,
        'initials': initials,
        'role': role,
        'created_at': createdAt,
        'two_factor': twoFactor,
        'verified': verified,
      };
}

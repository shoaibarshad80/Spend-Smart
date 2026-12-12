/// Local user profile. Everything starts blank: the real values are
/// what the user registers/edits (or the Supabase `profiles` row once
/// configured) — no mock data baked in.
class UserProfile {
  final String fullName;
  final String email;
  final String phone;
  final String memberTier;
  final String joinDate;
  final double monthlyIncome;
  final String occupation;
  final int streakDays;
  final int healthScore;
  final bool biometricsEnabled;
  final bool appLockEnabled;

  /// Public URL of the profile picture (Supabase Storage), empty when
  /// no picture has been uploaded.
  final String avatarUrl;

  const UserProfile({
    required this.fullName,
    required this.email,
    this.phone = '',
    this.memberTier = 'Smart Saver',
    this.joinDate = '',
    this.monthlyIncome = 0,
    this.occupation = '',
    this.streakDays = 0,
    this.healthScore = 0,
    this.biometricsEnabled = false,
    this.appLockEnabled = false,
    this.avatarUrl = '',
  });

  UserProfile copyWith({
    String? fullName,
    String? email,
    String? phone,
    String? memberTier,
    String? joinDate,
    double? monthlyIncome,
    String? occupation,
    int? streakDays,
    int? healthScore,
    bool? biometricsEnabled,
    bool? appLockEnabled,
    String? avatarUrl,
  }) =>
      UserProfile(
        fullName: fullName ?? this.fullName,
        email: email ?? this.email,
        phone: phone ?? this.phone,
        memberTier: memberTier ?? this.memberTier,
        joinDate: joinDate ?? this.joinDate,
        monthlyIncome: monthlyIncome ?? this.monthlyIncome,
        occupation: occupation ?? this.occupation,
        streakDays: streakDays ?? this.streakDays,
        healthScore: healthScore ?? this.healthScore,
        biometricsEnabled: biometricsEnabled ?? this.biometricsEnabled,
        appLockEnabled: appLockEnabled ?? this.appLockEnabled,
        avatarUrl: avatarUrl ?? this.avatarUrl,
      );
}

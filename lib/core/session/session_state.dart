import '../models/profile_models.dart';

enum SessionStatus {
  initializing,
  signedOut,
  personWaiting,
  phoneWaiting,
  blocked,
  signedIn,
}

class SessionState {
  final SessionStatus status;
  final UserProfile? profile;
  final DateTime? lastUpdated;
  final bool isOffline;
  final bool isRefreshingProfile;

  /// User-facing status/error sentence (e.g., session ended, blocked, waiting)
  final String? message;

  /// Context for waiting screens
  final String? pendingUserId;
  final String? pendingCompanyName;
  final DateTime? lastWaitingCheckAt;

  const SessionState({
    required this.status,
    this.profile,
    this.lastUpdated,
    this.isOffline = false,
    this.isRefreshingProfile = false,
    this.message,
    this.pendingUserId,
    this.pendingCompanyName,
    this.lastWaitingCheckAt,
  });

  const SessionState.initializing() : this(status: SessionStatus.initializing);

  const SessionState.signedOut({String? message})
    : this(status: SessionStatus.signedOut, message: message);

  SessionState copyWith({
    SessionStatus? status,
    UserProfile? profile,
    DateTime? lastUpdated,
    bool? isOffline,
    bool? isRefreshingProfile,
    String? message,
    bool clearMessage = false,
    String? pendingUserId,
    String? pendingCompanyName,
    DateTime? lastWaitingCheckAt,
  }) {
    return SessionState(
      status: status ?? this.status,
      profile: profile ?? this.profile,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      isOffline: isOffline ?? this.isOffline,
      isRefreshingProfile: isRefreshingProfile ?? this.isRefreshingProfile,
      message: clearMessage ? null : (message ?? this.message),
      pendingUserId: pendingUserId ?? this.pendingUserId,
      pendingCompanyName: pendingCompanyName ?? this.pendingCompanyName,
      lastWaitingCheckAt: lastWaitingCheckAt ?? this.lastWaitingCheckAt,
    );
  }
}

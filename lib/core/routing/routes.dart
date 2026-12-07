abstract final class Routes {
  static const onboarding = '/welcome';
  static const signIn = '/sign-in';
  static const signUp = '/sign-up';
  static const forgotPassword = '/forgot-password';
  static const verifyEmail = '/verify-email';
  static const privacyNotice = '/privacy';

  // Bottom-navigation tabs (exactly five).
  static const explore = '/explore';
  static const map = '/map';
  static const leaderboard = '/leaderboard';
  static const passport = '/passport';
  static const profile = '/profile';

  // Pushed screens.
  static String cafe(String id) => '/cafe/$id';
  static String cafeTab(String id, String tab) => '/cafe/$id?tab=$tab';
  static String questCamera(String cafeId) => '/cafe/$cafeId/quest';
  static String cafeGallery(String cafeId) => '/cafe/$cafeId/gallery';
  static String checkIn(String cafeId) => '/cafe/$cafeId/check-in';
  static const notifications = '/notifications';
  static const settings = '/settings';
  static const hallOfFame = '/hall-of-fame';

  // Administration.
  static const admin = '/admin';
  static const adminCafes = '/admin/cafes';
  static String adminCafe(String id) => '/admin/cafes/$id';
  static const adminNewCafe = '/admin/cafes/new';
  static const adminQuests = '/admin/quests';
  static String adminQuest(String id) => '/admin/quests/$id';
  static const adminNewQuest = '/admin/quests/new';
  static const adminBadges = '/admin/badges';
  static const adminModeration = '/admin/moderation';
  static const adminReports = '/admin/reports';

  static const publicRoutes = {onboarding, signIn, signUp, forgotPassword, privacyNotice};
  static const authRoutes = {signIn, signUp, forgotPassword};
}

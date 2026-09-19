class UserSession {
  static int? userId;
  static String userName = '';
  static String userEmail = '';
  static String userType = 'غير محدد';

  static bool get isLoggedIn {
    return userId != null;
  }

  static void setUser({
    required int id,
    required String name,
    required String email,
    required String userType,
  }) {
    userId = id;
    userName = name;
    userEmail = email;
    UserSession.userType = userType;
  }

  static void updateUser({String? name, String? email, String? userType}) {
    if (name != null) {
      userName = name;
    }

    if (email != null) {
      userEmail = email;
    }

    if (userType != null) {
      UserSession.userType = userType;
    }
  }

  static void clear() {
    userId = null;
    userName = '';
    userEmail = '';
    userType = 'غير محدد';
  }
}

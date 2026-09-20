class UserSession {
  static int? userId;
  static String userName = '';
  static String userEmail = '';

  static bool get isLoggedIn {
    return userId != null;
  }

  static void setUser({
    required int id,
    required String name,
    required String email,
  }) {
    userId = id;
    userName = name;
    userEmail = email;
  }

  static void updateUser({String? name, String? email}) {
    if (name != null) {
      userName = name;
    }

    if (email != null) {
      userEmail = email;
    }
  }

  static void clear() {
    userId = null;
    userName = '';
    userEmail = '';
  }
}

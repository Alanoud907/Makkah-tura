class FavoritesService {
  static final Set<String> _favoritePlaces = {};

  static bool isFavorite(String placeName) {
    return _favoritePlaces.contains(placeName);
  }

  static void toggleFavorite(String placeName) {
    if (_favoritePlaces.contains(placeName)) {
      _favoritePlaces.remove(placeName);
    } else {
      _favoritePlaces.add(placeName);
    }
  }

  static List<String> get favoritePlaces {
    return _favoritePlaces.toList();
  }

  static void removeFavorite(String placeName) {
    _favoritePlaces.remove(placeName);
  }
}

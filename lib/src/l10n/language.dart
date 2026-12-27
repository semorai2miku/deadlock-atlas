/// Stable persisted locale keys. Game data adapters also run in isolates,
/// so no code outside the widget tree depends on a global current locale.
enum AppLanguage {
  zh,
  en;

  String pick(String chinese, String english) => switch (this) {
    zh => chinese,
    en => english,
  };
}

import 'dart:ui';

enum StageTheme {
  sunlitCrypt('Sunlit Crypt', Color(0xff18101c), Color(0xffffd588)),
  cobaltCatacombs('Cobalt Catacombs', Color(0xff101827), Color(0xff91dbff));

  const StageTheme(this.title, this.ink, this.accent);
  final String title;
  final Color ink, accent;

  static StageTheme forChapter(int chapter) =>
      chapter.isEven ? cobaltCatacombs : sunlitCrypt;

  /// Maps stone, engraving and light colors while baking the room texture.
  Color roomColor(int argb) {
    final original = Color(argb);
    if (this == sunlitCrypt) return original;
    return Color.from(
      alpha: original.a,
      red: original.b * .63,
      green: original.r * .67,
      blue: original.r * .94,
    );
  }
}

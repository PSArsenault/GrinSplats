# Artwork sources

The Shaded silhouette is drawn from a polygon with directional edge shading. The Stepped silhouette uses the eleven band widths from the first build. Starburst and Round use the addon's archived 0.4.4 and 0.4.11 silhouettes, respectively. The two TGA files here are the input masks from those development archives.

Run `python artwork/build_sprites.py` and `python artwork/build_legacy_styles.py` with Pillow installed to regenerate the 21 base textures. Then run `python artwork/build_medium.py` for the seven intermediate outline fills. The Plus, Spark and Heart healing shapes each have an original polygon and use the Shaded style’s directional edge shading.

Run `python artwork/build_font.py` with fontTools to build both Grin Pixel faces from the original grids. GrinPixelNumbersFine.ttf keeps the original numeric outlines and spacing. GrinPixelText.ttf contains the 95 printable ASCII characters for menu labels and combat outcomes. The two fixed labels in Settings.lua can also render directly from the letter grids. Run `python test_font.py` to compare every fallback glyph with its source. The older numeric font is archived in this directory. The Blizzard font choices reference assets in the game client.

The project avatar uses GrinSplats' Shaded artwork and its numeric font. The gallery contains crops from the author's WoW screenshots.

# Pocket Menagerie / 口袋动物 · 像素
14 original, hand-plotted full-body sprites for Sunwidget. No third-party artwork, fonts, icon libraries or pretrained image generation are needed to draw the sprites. Each animal has its own contour and markings; this is not a low-resolution filter applied to another material.

The shared 64 × 64 coordinate system uses crisp pixel clusters, usually 15–28 opaque colors per animal, an upper-left light edge and a dark warm silhouette. Hooves, paws, feet and the snake's lower contour lie on grid row 57. Output is a lossless 6× nearest-neighbor enlargement (384 × 384 transparent RGBA PNG). Set nearest-neighbor sampling when displaying at custom scales; WidgetKit can still rasterize differently by device and display mode.

Use Python 3 with Pillow. Run `python3 make_pixel.py OUTDIR` to rebuild the PNGs in `OUTDIR/Pixel` and the labeled contact sheet `OUTDIR/pixel-contact.png`. The companion QA manifest records pixel bounds and checksums. This set is static source artwork; it contains no implied movement or animation support.

# Pre-rendered OOBE text (for the DBY preinit 2D renderer)

Rendered offline with H7 donor fonts (PIL truetype):
- EN: `/system/fonts/HarmonyOS_Sans.ttf`
- ZH: `/system/fonts/HarmonyOS_Sans_SC.ttf`

Files: `text-<lang>-<slug>@1x.png` (24px cap ~ 12vp@2x layout) and `@2x` (48px ~ 24fp*2).
White text with alpha; place over the dark OOBE backgrounds. Regenerate/extend with
`tools/extract/`... see `SOURCES.md` (script `tools/text_assets.sh` in work/oobe-ui).

These are convenience assets; the true UI uses system font stack at runtime
(font sizes from resource index: 10/12/14/16/18/20/21/24/28/35/36/46/50 fp; see `../specs/sizes.txt`).

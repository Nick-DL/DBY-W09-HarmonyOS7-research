# H7 fonts (HarmonyOS Sans) — extracted from donor /system/fonts

copied here (HM7 donor `WKI-W10`, HarmonyOS 7 image, all files dated 2024-06-06):
- `HarmonyOS_Sans.ttf` (Regular, 342,076 B)
- `HarmonyOS_Sans_Italic.ttf`
- `HarmonyOS_Sans_Condensed.ttf`
- `HarmonyOS_Sans_Condensed_Italic.ttf`
- `HarmonyOS_Sans_Digit.ttf`, `HarmonyOS_Sans_Digit_Medium.ttf`

NOT copied (available in donor, size):
- `HarmonyOS_Sans_SC.ttf` (20,617,156 B, Simplified Chinese)
- `HarmonyOS_Sans_TC.ttf` (9,980,028 B, Traditional Chinese)
- `HYQiHeiL3.ttf` (20,983,272 B) + `HYQiHeiL3Ext.ttf` (3,332,008 B)
- `HMSymbolVF.ttf` (4,126,300 B, symbol variable font)
- `HMOSColorEmojiCompat.ttf` (16,819,640 B) etc.

Full H7 system font directory listing: `font-list-h7-system-fonts.txt` (many Noto fonts for scripts).
OOBE `HwStartupGuide` itself uses the system font stack (no font files inside the HAP); the UI is
English/default in the donor resource index, and Chinese/Japanese/etc. strings come from the same
font stack (HarmonyOS Sans SC/TC + Noto fallbacks).

License note: HarmonyOS Sans is Huawei proprietary, extracted from the donor image for the
DBY port research only; do not redistribute publicly.

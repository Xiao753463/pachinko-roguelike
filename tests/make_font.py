import os, sys, subprocess, tempfile

PROJ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(PROJ, "assets", "ui_font.otf")

# 提案要求「厚重黑體」：優先拿系統的 Noto Sans TC 可變字重，實例化 wght=900；
# 找不到才退回舊的 Regular 子集來源。
VF = r"C:\Windows\Fonts\NotoSansTC-VF.ttf"
REG = os.path.join(os.environ.get("TEMP", ""), "NotoSansCJKtc-Regular.otf")

chars = set()
for root, _dirs, files in os.walk(os.path.join(PROJ, "scripts")):
    for fn in files:
        if fn.endswith(".gd"):
            with open(os.path.join(root, fn), encoding="utf-8") as fh:
                chars.update(fh.read())

# Printable ASCII so numbers/latin labels never fall back.
chars.update(chr(c) for c in range(0x20, 0x7F))
# Symbols the UI draws directly.
chars.update("×÷−—…・「」（）％°←→↑↓◆●○★☆")
chars.discard("\n")
chars.discard("\r")
chars.discard("\t")

text = "".join(sorted(chars))
tmp = os.path.join(tempfile.gettempdir(), "pachinko_chars.txt")
with open(tmp, "w", encoding="utf-8") as fh:
    fh.write(text)

src = REG
if os.path.exists(VF):
    from fontTools.ttLib import TTFont
    from fontTools.varLib import instancer
    f = TTFont(VF)
    inst = instancer.instantiateVariableFont(f, {"wght": 900}, inplace=True, updateFontNames=False)
    src = os.path.join(tempfile.gettempdir(), "pachinko_black900.ttf")
    inst.save(src)
    print("source: NotoSansTC-VF wght=900")

cmd = [
    sys.executable, "-m", "fontTools.subset", src,
    "--text-file=" + tmp,
    "--output-file=" + OUT,
    "--layout-features=*", "--name-IDs=*",
    "--notdef-glyph", "--notdef-outline",
    "--recommended-glyphs", "--glyph-names",
    "--symbol-cmap", "--legacy-cmap",
]
print("chars:", len(text))
subprocess.run(cmd, check=True)
print("font bytes:", os.path.getsize(OUT))

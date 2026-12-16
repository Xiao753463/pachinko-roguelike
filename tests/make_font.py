import os, sys, subprocess, tempfile

PROJ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(os.environ["TEMP"], "NotoSansCJKtc-Regular.otf")
OUT = os.path.join(PROJ, "assets", "ui_font.otf")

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

cmd = [
    sys.executable, "-m", "fontTools.subset", SRC,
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
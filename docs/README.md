# docs/ — 匯出好的 Web 版（GitHub Pages 用）

這個資料夾是 Godot 匯出的靜態網站，直接由 GitHub Pages 從 `/docs` 提供（不需建置流程）。
`index.html` 是入口，`index.wasm`（引擎，約 32 MB）與 `index.pck`（遊戲內容，約 5 MB）是資料。

目前 `index.*` 是 **v4（模組化 Prototype，入口 `Game.tscn`）**。舊版留在子資料夾：
`v12/` = v3.1（`Build.tscn`）、`v13/` = v1.3（`Main.tscn`）。

- 不要直接雙擊 `index.html`：`file://` 會被 CORS 擋住，一定要透過 http(s)。
- 本機要預覽：資料夾內附 `preview-local.bat`（需 Python），或用
  `python -m http.server 8123` 後開 `http://localhost:8123/`。
- 要重新生成這個資料夾，回上一層執行：

  ```powershell
  godot --headless --path . --export-release "Web" docs/index.html
  ```

玩家版說明（怎麼玩、怎麼分享）在 `README-share.txt`。
`.nojekyll` 是給 GitHub Pages 用的，讓它不要對檔案做 Jekyll 處理，請保留。

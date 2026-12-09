# Software UI HTML Guide Skill (`software-ui-html-guide`)

一套專門用來生成 **清爽、圖解化、純單檔離線 HTML 軟體操作手冊** 的 Agent Skill，適用於桌面軟體（Qt / WinForms / Electron）、Web 應用、測試台、HMI、儀表板以及 Vector CANoe Panel（`.xvp`）。

---

## ✨ 設計理念：兩層式漸進揭露（Progressive Disclosure）

傳統軟體說明書常將大量截圖、步驟、技術細節與參數表全部堆在同一頁，造成視覺壓迫與難以查找重點。本 Skill 規範了一套 **「極簡第一層 ＋ 彈窗第二層」** 架構：

### 第一層（主畫面）— 極簡三欄對照列
每一項功能皆採由左至右三欄式排列：
1. **左欄 — 截圖紅框標註 (`1~x`)**：清晰裁切出對應 UI 區域，使用**純空心紅框**（`fill="none"`、無背景調暗遮罩）與左上角紅底白字編號圈點元件。
2. **中欄 — 功能說明（白話簡介）**：1～2 句口語化解釋元件作用，並以紅色加粗 **`(1)`、`(2)`** 與左圖編號一一對應，搭配最多 1 顆極簡狀態標籤。
3. **右欄 — 使用情境與詳情入口**：1～2 句說明實務上何時用到、會出現什麼現象，並提供 **`查看詳細說明 →`** 按鈕（點擊左圖亦可展開）。

### 第二層（點擊展開的 Modal 詳情視窗）
- **放大定位＋一鍵切換全圖**：預設顯示紅框區塊放大圖，可一鍵切換整張視窗全圖定位（並強制 `flex-shrink: 0` 防止長彈窗擠壓圖片）。
- **逐步操作與觀察重點**：依 **`(1)`、`(2)`** 編號對應實際點擊流程與畫面回饋。
- **選用視覺輔助**：視需求附上水平色塊流程／時序圖、參數或欄位對照表。
- **選用規格依據與 PDF 跳頁連結**：**並非所有軟體 UI 都需要規格書對照**——建立手冊前會先向使用者詢問是否有需參考的規格文件／PDF；若無，則**完全省略規格依據與 PDF 跳頁區塊**，保持版面俐落。
- **快捷鍵支援**：支援 `ESC` 關閉彈窗、`←` / `→` 切換上一項與下一項。

---

## 📂 檔案架構

```text
software-ui-html-guide/
├── SKILL.md                     # Agent Skill 核心規範與標準執行流程 (Step 0 ~ Step 4)
├── README.md                    # 本說明文件
└── scripts/
    ├── render_xvp_panel.ps1     # Vector CANoe .xvp Panel 自動化 2x 截圖與元件座標萃取腳本 (Windows PowerShell)
    └── validate_ui_guide.py     # HTML 結構、視覺鐵則、PDF 頁碼與 Headless 瀏覽器截圖驗收腳本
```

---

## 🚀 安裝方式（用於 Antigravity / 相容 Agent Skills 環境）

將本資料夾複製或 Clone 至全域或工作區 Skills 目錄：

```powershell
git clone https://github.com/rdriftKing/software-ui-html-guide.git "$env:USERPROFILE\.gemini\config\skills\software-ui-html-guide"
```

（或放於專案工作區內的 `.agents\skills\software-ui-html-guide\`。）

---

## 🛠️ 執行流程概覽

1. **Step 0 — 確認是否有需參考的規格文件（必問）**：先向使用者確認是否需要參考或連結規格文件／PDF；若無，第二層彈窗與頂部列皆不放置規格依據區塊。
2. **Step 1 — 取得高解析度截圖與精確座標**：一般桌面／Web UI 可透過實際畫面擷取或布局幾何量測；Vector CANoe `.xvp` Panel 可直接執行 `scripts/render_xvp_panel.ps1` 自動渲染 2x PNG 與座標 JSON。
3. **Step 2 — 核對程式行為與（選用）規格文件**：對齊實際 UI 邏輯、預設值與提示訊息；若 Step 0 有指定 PDF，則以 `pymupdf` 實查所有 `#page=NNN` 頁碼。
4. **Step 3 — 產出單檔離線 HTML**：將截圖以 Base64 內嵌一次於隱藏 `<svg><defs>`，透過 `<use href="#..."/>` 與 `viewBox` 裁切共用，確保單檔離線零偏移開啟。
5. **Step 4 — 自動化驗證與視覺驗收**：執行 `scripts/validate_ui_guide.py` 檢核標籤平衡、無半透明紅填色與暗化遮罩、JS 綁定、可選 PDF 頁碼範圍，並產出 Headless Edge/Chrome 截圖以肉眼確認無編號遮字或跑版。

---

## 🔧 內建輔助腳本說明

### 1. `scripts/render_xvp_panel.ps1`（Vector CANoe `.xvp` 專用）
讀取 `.xvp` 與選用 `.vsysvar` 預設值，渲染高解析度 PNG 並匯出每個群組與控制項座標 JSON：

```powershell
powershell -ExecutionPolicy Bypass -File scripts/render_xvp_panel.ps1 `
  -XvpPath "<path-to-panel>.xvp" `
  -VsysvarPath "<optional>.vsysvar" `
  -OutPng "scratch/ui_2x.png" `
  -OutJson "scratch/ui_boxes.json"
```

### 2. `scripts/validate_ui_guide.py`（HTML 品質與截圖驗收）
檢查生成的單檔 HTML 是否符合規範，並可選擇性檢驗 `.xvp` 符號覆蓋率、`.pdf` 頁碼範圍與輸出 Headless 瀏覽器預覽截圖：

```powershell
python scripts/validate_ui_guide.py `
  --html "<path-to-guide>.html" `
  --xvp "<optional.xvp>" `
  --pdf "<optional.pdf>" `
  --screenshot "scratch/guide_preview.png"
```

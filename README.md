<p align="center">
  <img src="logo-kit/pastability-lockup-horizontal.svg" alt="Pastability" width="420" />
</p>

<p align="center">
  <strong>Local-first macOS clipboard studio, top-left Dynamic Island scroll drum, workspaces, and file drop vault.</strong><br/>
  Pure Swift 6 · Zero external dependencies · Everything stays on your Mac.
</p>

---

## Highlights

* **Top-Left Pure-Black Dynamic Island (Notch & Atoll Friendly):** Collapses to a compact `32 × 32` logo badge at the top-left corner (`x = 8`) so it blocks nothing and never overlaps center-notch tools like Atoll. Hover, click, drag files onto the icon, or press `⌃⌘V` to unfurl.
* **Machine-Craft Scroll Drum:** Pure `#000000` scroll gallery with calibrated Vernier rails and GPU-composited `.visualEffect` scaling — cards shrink cleanly toward the edges and expand large and crisp in the center focal bay. Also includes a Full Studio Gallery (`⤢`) with Horizontal Cover-Flow Carousel, Grid, and Compact List views.
* **Workspaces & Interactive File Drop Vault:** Organize clips and staged files across `All`, `Work`, `Dev`, `Design`, `Drops`, or custom color-coded Workspaces. Drag files, folders, or images directly onto the logo or island to stage them, drag them right back out into any app, reveal in Finder, or 1-click compress to `.zip`.
* **Rich Multi-Format Support:** Text (with live keyword highlights & inline editing), Images & Screenshots (thumbnails + on-device Apple Vision OCR indexing), Files (Finder icons + file sizes), Code (syntax-highlighted), Links (tracking stripper), Colors (Hex / RGB / HSL swatches), and Quick Scratchpad Notes.
* **Keyword + Typo-Tolerant + On-Device Semantic Search:** Supports natural concept recall (`flight` → boarding pass, `invoice` → receipt), fuzzy typo tolerance, date ranges (`All Time`, `Today`, `7d`, `30d`, `Archive`), sort modes, and search operators (`app:safari`, `tag:work`, `type:code`, `is:pinned`).
* **27 Smart Paste & Developer Transforms (`⌘K`):** Clean broken PDF line breaks, strip URL tracking params (`utm_*`, `fbclid`, `gclid`…), mask API keys & secrets, decode JWT claims, Base64 & URL encode/decode, convert Unix timestamps, CSV → Markdown table, pretty/minify JSON, case conversions, SHA-256 hash, and local on-device summarization.
* **Dynamic Snippets Library:** Create reusable templates with live variables (`{{date}}`, `{{iso_date}}`, `{{time}}`, `{{uuid}}`, `{{clipboard}}`) that expand automatically on paste.
* **Offline QR Code Handoff:** Turn any copied URL, text, or Wi-Fi snippet into a scannable QR code using local `CoreImage` to transfer straight to your iPhone.
* **Secret Shield & Privacy:** Auto-blurs detected API keys, JWTs, and bearer tokens with 1-tap masked copy; ignores concealed password-manager clipboard events; zero network requests.
* **Sequential Paste Queue (`⌃⌘B`), Multi-Select Merge & 8s Undo (`⌘Z`):** Queue multiple clips to paste one-by-one, merge selected clips, or undo any delete/clear immediately.

---

## Keyboard Shortcuts

| Shortcut | Action |
|---|---|
| `⌃⌘V` / `⌃⌘N` | Toggle Top-Left Pastability Island |
| `⌃⌘T` | Interactive Screen Region OCR (Apple Vision) |
| `⌃⌘B` | Paste Next Clip from Sequential Paste Queue |
| `⌘K` | Smart Paste & 27 Developer/Writing Transforms |
| `⌘C` / `↩` | Copy Back / Paste Selected Clip |
| `⌘Z` | Undo Recent Delete or Clear |
| `Esc` | Collapse Island |

---

## Install

### Download Prebuilt Release
Download the latest `Pastability-v3.0.0-macOS-arm64.zip` from [Releases](../../releases), unzip it, and move `Pastability.app` into `/Applications`.

> Because the release is ad-hoc signed, if macOS Gatekeeper prompts on first launch, right-click `Pastability.app` → **Open** (or run `xattr -dr com.apple.quarantine /Applications/Pastability.app`).

### Build from Source (macOS 14+, Swift 6.2+)
Requires only Apple Command Line Tools (`swift`) — no Xcode project required:

```bash
git clone https://github.com/Swight5/Pastability.git
cd Pastability
swift run PastabilitySelfTest
./scripts/install-app.sh
open /Applications/Pastability.app
```

---

## Project Structure

* `Sources/PastabilityCore/` — `Sendable` models (`ClipItem`, `WorkspaceItem`, `SnippetItem`), `SemanticSearchEngine`, `SmartPasteEngine` (27 transforms + `SensitiveDataDetector`), `SyntaxHighlighter`, and `LocalVaultStore`.
* `Sources/PastabilityApp/` — Native AppKit + SwiftUI Top-Left Island (`NotchShelfController`, `TopLeftIslandView`), Full Studio Gallery (`HistoryPanelView`), `VisionOCRService`, `QRCodeGenerator`, `GlobalHotkeyManager`, `ScreenshotWatcher`, and `PreferencesView`.
* `Tests/PastabilityCoreTests/` — Core engine verification suite (`27` assertions).
* `logo-kit/` — Finalized Folded Copy-Slip P vector masters, `AppIcon.icns`, monochrome menu-bar icons, and `BRAND_SPEC.md`.

## License

MIT — see [LICENSE](LICENSE).

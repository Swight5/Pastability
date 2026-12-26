<p align="center">
  <img src="logo-kit/pastability-lockup-horizontal.svg" alt="Pastability" width="420" />
</p>

<p align="center">
  <strong>Everything you copy, kept on your Mac.</strong><br/>
  A clipboard history for macOS 14 and later. Swift 6, no dependencies, no network access.
</p>

<p align="center">
  <img src="docs/studio.png" alt="The studio: a sidebar of galleries beside a grid of saved clips" width="820" />
</p>

## What it does

* **The shelf.** Point at the notch, or press `⌃⌘V`, and it opens into a row of cards: the newest is large and in the middle, older ones shrink away to the right, and pinned ones wait on the left. Swipe, scroll or use the arrow keys. Click a card to copy it, double-click to paste it. While another notch app is running, the shelf sits beside the notch as a small tab.
* **Galleries.** Clips sort themselves into Text, Links, Code, Images, Files and Colors. Make your own for a project, and whatever you copy while it is open goes in there. `⌘G` shows them all as stacks.
* **Drag in, drag out.** Drag cards into any app, several at once if you select them. Drag files to the notch to keep them, zip them or send them with AirDrop.
* **Paste without opening anything.** `⌃⌘1` to `⌃⌘9` paste your nine latest clips. Pinned clips are left out.
* **The studio.** The full window, with a sidebar for galleries and tags, three layouts (carousel, grid and list) and a details panel.
* **Every part of the logo means something.** White paper is the clip Return will paste, with its blue copy behind it. A folded orange corner means pinned. A red dash marks what is on the clipboard now.
* **Search.** Finds words, near-misses and related ideas, including text inside images. Also accepts `app:safari`, `tag:work`, `type:code` and `is:pinned`.
* **Transforms (`⌘K`).** 27 of them: clean up PDF line breaks, strip tracking from links, format JSON, decode JWTs, turn CSV into a table and more.
* **Paste queue.** Line up several clips, then paste them in order with `⌃⌘B`.
* **Snippets.** Reusable text with `{{date}}`, `{{time}}`, `{{uuid}}` and `{{clipboard}}` filled in as you paste.
* **Insights.** What you save, where it comes from and what you reuse.
* **Private by design.** API keys and tokens stay hidden until you reveal them. Password managers are ignored. Nothing leaves your Mac.
* **Backups.** Save and restore from Settings. Backups hold clips and their text, but not image files.

<p align="center">
  <img src="docs/shelf.png" alt="The shelf hanging from the notch, with a row of clip cards" width="820" />
</p>

## Shortcuts

| Keys | Action |
|---|---|
| `⌃⌘V` or `⌃⌘N` | Open or close the shelf |
| `⌃⌘1` to `⌃⌘9` | Paste a recent clip |
| `⌃⌘G` | Open or close the studio |
| `⌃⌘T` | Copy text from an area of the screen |
| `⌃⌘B` | Paste the next clip in the queue |
| `↩` / `⌘C` | Paste / copy the selected clip |
| `←` / `→` | Move through the cards |
| `Space` | Open the selected card (shelf) |
| `⌘G` | Show every gallery (shelf) |
| `⌘K` | Transform the selected clip |
| `⌘I` | Show details (studio) |
| `⌘Z` | Undo a delete |
| `Esc` | Step back, then close |

## Install

Download the zip from [Releases](https://github.com/Swight5/Pastability/releases/latest), unzip it and move Pastability to Applications. It needs a Mac with Apple silicon and macOS 14 or later.

The app is ad-hoc signed, so macOS may block it the first time. Open **System Settings → Privacy & Security** and choose **Open Anyway**. To let it paste for you, turn it on under **Accessibility** there too. Each update asks for that again.

### From source

You need Apple's Command Line Tools with Swift 6.2 or later. Xcode isn't required.

```bash
git clone https://github.com/Swight5/Pastability.git
cd Pastability
swift run PastabilitySelfTest
./scripts/install-app.sh
open /Applications/Pastability.app
```

## Free, Pro and licensing

Licensing is **off** until you create a signing key. Without one, every feature is unlocked and the app never asks for a license.

1. Create your key once: `swift run PastabilityLicense keygen`. The private key is saved in `~/Library/Application Support/Pastability Signing`. Back it up and never commit it.
2. Set `purchaseURL` in `Sources/PastabilityCore/Licensing.swift` to your checkout page. The Buy button stays hidden until you do.
3. Rebuild with `./scripts/install-app.sh`. New installs now get a 14-day trial, then move to Free.
4. For each sale, run `swift run PastabilityLicense issue "Customer Name"` and send the key it prints.

Licenses are checked on the customer's Mac with an Ed25519 signature, so no server is needed.

| | Free | Pro |
|---|---|---|
| Clips, search, pins, text from images | Unlimited | Unlimited |
| Transforms | 6 | 27 |
| Snippets | 10 | Unlimited |
| Paste queue, your own galleries, Insights | | Included |

Nothing is deleted or hidden when a trial ends.

## Project layout

* `Sources/PastabilityCore`: clips, search, transforms, licensing, insights and storage
* `Sources/PastabilityApp`: the shelf, studio, settings and welcome window
* `Sources/PastabilityLicense`: the seller's command-line tool
* `Tests/PastabilityCoreTests`: checks run by `swift run PastabilitySelfTest`
* `logo-kit`: logo, icons and brand notes

Development builds can draw every screen with made-up clips, without touching your own: `swift run Pastability --snapshots <folder>`. `--check-capture` tests capture, drops and ZIPs, `--check-shelf` drives the shelf’s window with a made-up pointer, and `--check-typing` needs the keyboard for a moment.

## License

MIT. See [LICENSE](LICENSE).

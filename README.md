<div align="center">
  <p align="center">
    <img src="docs/icon.png" width="150" alt="Mino Logo">
  </p>
  <h1 align="center">Mino</h1>
  <p align="center"><em>Minuto Cero &middot; Minimalismo</em></p>
  <p>A lightweight, native macOS menu bar app to track GitHub releases with Homebrew integration.</p>
  
  [![macOS](https://img.shields.io/badge/macOS-12.0+-000000?style=flat&logo=apple&logoColor=white)](https://apple.com/macos)
  [![Swift](https://img.shields.io/badge/Swift-5.0+-FA7343?style=flat&logo=swift&logoColor=white)](https://swift.org)
  [![License](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
  [![Security](https://img.shields.io/badge/Security-Hardened-success.svg)](SECURITY.md)
</div>


<img width="1920" height="1080" alt="Mino" src="https://github.com/user-attachments/assets/fbd8cbf4-3079-47e0-acab-d3deb7e80aaf" />

## Features

- **👀 Menu Bar Integration**: Unobtrusive status bar icon with inline repository information
- **⚡️ Inline Actions**: Hover over any repository to reveal contextual action buttons with expanded, easy-to-click target areas — view release notes and download binary assets, open the repo on GitHub, install via Homebrew, or delete
- **🍺 Homebrew Integration**: Detects installed Casks automatically and enables one-click install/update with native mug iconography directly from the menu (only shown if Homebrew is installed)
- **📦 In-App Asset Downloads**: Download release binaries (DMGs, PKGs, source archives) directly from the Release Notes viewer with live transfer speeds, ETA estimation, percentage bars, and instant "Show in Finder" reveal
- **🔄 Targeted Single-Repo Refresh**: Press `CMD + R` on any selected repository to immediately refresh all its metadata (releases, GitHub topics, description, and newly published Homebrew casks) as if freshly added
- **🧩 Integrated Search**: A sleek, centered search field with an intelligent Tag Cloud. Filter your repositories by language, topic, or status instantly using the auto-generated suggestion cloud.
- **🧠 Quick Add**: Copy a GitHub repository URL, open the menu, and the header intelligently transforms into a "Quick Add" action with dynamic iconography. Bypass modal windows completely!
- **📏 Text Size & Zoom**: Choose a base text size from 11 to 21 pt for the repository list and Release Notes. Zoom adjusts the interface to the available screen space.
- **⏱ Tooltip Tracker**: The refresh countdown is hidden for a cleaner look — simply hover over the refresh icon to see the time remaining and last refresh timestamp, or hover over the footer for casks count.
- **🎯 Multi-Hunt Window**: The floating "Add Repositories..." window acts as a persistent tracking hub. Keep it open while you browse Safari, and simply hit `CMD+C` on sequential GitHub URLs. Mino automatically sniffs your clipboard and queues them up for rapid batch-ingestion without ever losing focus.
- **📂 Quick Reveal**: After installing a Cask, the app reveals the application in Finder
- **🔐 Hardened Security & Resilience**: GitHub OAuth tokens stored in macOS Keychain with minimal scopes (`""`), strict domain allowlist validation, atomic configuration persistence, link protocol isolation, and SHA-256 asset verification (see [SECURITY.md](SECURITY.md))
- **💾 Persistent Disk Cache**: Instant launch even with 713+ repositories. Full release metadata and HTTP ETags are persisted to disk (`~/.config/Mino/cache.json`), rendering the entire menu and release notes immediately without cold-start network bursts
- **🛡 Smart Launch & HTTP 304 Rate Limit Shield**: Unconditional startup refreshes are eliminated. Unchanged repositories respond with `304 Not Modified` via conditional `ETag` headers, consuming **0 units** of your GitHub API quota
- **⚡️ Deep Linking (`mino://`)**: Native URL scheme integration for adding repos/casks (`mino://add/...`), launching notes directly from PopClip/Raycast (`mino://notes/...`), and toggling decorative UI accents (`mino://handle`)
- **★ Favorites**: Right-click any repository (or hit `CMD + S`) to mark it as a favorite. A gold ★ appears inline — toggles instantly without closing the menu.
- **🎮 Dual-Player Keyboard Navigation**: Full, conflict-free keyboard navigation. Use Arrow keys and `ENTER` for the main repository list (Player 1), and `WASD`, `TAB`, and `SPACE` for secondary panels (Preferences & Release Notes) simultaneously without modal locking.
- **✨ Liquid-Crystal Reflection**: Continuous horizontal sheen animation across header, footer, release notes, preferences, and beer mug handle synchronized at 1-minute intervals (toggle with `CMD + G`).
- **🌍 Localized**: English, Spanish, French, German, Italian, Portuguese, Mandarin Chinese, Hindi, Arabic, Russian, and Japanese with automatic system detection
- **🔄 Auto-Start**: Launch at login via native macOS LaunchAgent
- **🎨 Light & Dark Mode**: Full support, including a forced-dark HUD panel for notifications

## Installation

### Prerequisites

- macOS 12.0+
- Xcode Command Line Tools (`xcode-select --install`)
- [Homebrew](https://brew.sh/) (optional, for Cask integration)

### Homebrew (Recommended)

```bash
brew install nad-bit/tap/mino
```

### Build from Source

```bash
git clone https://github.com/nad-bit/Mino.git
cd Mino/SwiftApp
chmod +x build.sh
./build.sh
```

The compiled app bundle will be at `build/Mino.app`. Move it to `/Applications` or run it directly:

```bash
open build/Mino.app
```

> **Note**: No Xcode project needed. The `build.sh` script compiles all Swift sources directly with `swiftc` into a Universal binary (Apple Silicon & Intel). Run `./build.sh --test` to execute the automated verification test suite.

The audit tests use a temporary configuration and check authenticated rate limits with a fictitious token in memory, so the test runner can start without a Keychain prompt.

> **Important**: If macOS blocks the compiled application from running (saying it's damaged or cannot be verified), remove the quarantine attribute by running:
> ```bash
> xattr -dr com.apple.quarantine /Applications/Mino.app
> ```

## Usage

### Adding Repositories

**Fastest Way (Quick Add):**
1. Copy any GitHub repository URL to your clipboard.
2. Click the Mino menu bar icon. A **Quick Add** button will instantly appear at the top.
3. Click it. You're done.

**Multi-Hunt Way (Batch Processing):**
Click the `(+)` button in the menu to open the floating Window.
- Don't close the window! Keep it hovering on your screen.
- Go to your browser, copy a URL (`CMD+C`). Watch Mino automatically catch the link. Click the Add button.
- The window remains open and the text field clears. Cycle through your browser tabs, copying and adding rapidly.

**Standard Manual Input:**
- Enter `owner/repo` format (e.g., `microsoft/vscode`).
- Enter a Homebrew **Cask name** (e.g., `lulu` or `stats`) to automatically resolve and track its GitHub repository. No prefixes required.

**Automation & URL Scheme (`mino://`):**
Integrate Mino with macOS Shortcuts, PopClip, Alfred, Raycast, or custom terminal scripts:

- **Add Repositories or Casks (`mino://add/<target>`)**:
  - `mino://add/owner/repo` (e.g. `mino://add/nad-bit/mino`)
  - `mino://add/cask_name` (e.g. `mino://add/firefox`)
  - `mino://add/https://github.com/owner/repo`

- **Instant Release Notes Launcher (`mino://notes/<target>`)**:
  - `mino://notes/owner/repo` (e.g. `mino://notes/nad-bit/mino`)
  - `mino://notes/cask_name` (e.g. `mino://notes/firefox`)
  - Opens the Release Notes popover directly under the status bar icon with full keyboard focus. Perfect for one-click PopClip or Raycast actions when selecting text anywhere in macOS.

- **Beer Mug Handle Silhouette Toggle (`mino://handle`)**:
  - `mino://handle` (toggles on/off)
  - `mino://handle/on`, `mino://handle/off`, or `mino://handle/toggle`
  - Persists preference in `repos.json` and displays dynamic HUD feedback with vector-slashed iconography.

### Menu Interface

Each repository displays its name, latest version, and time since release. Hover over a row to reveal action buttons aligned to the right:

| Button | Action |
|--------|--------|
| 🍺 | Install/update via Homebrew (if available) |
| 📄 | View release notes & download assets |
| ↗ | Open the repository on GitHub |
| 🗑 | Remove from watch list |

Repos with a recent release show a **●** freshness indicator (green / orange / grey) before the name when the *New Release Indicator* option is enabled in Preferences. The threshold (1–30 days) is configurable.

Right-click any row to toggle a **★** favorite mark.

Press `CMD + J` or click the beer mug handle (ASA) to cycle through repositories with unread updates in menu order. Mino clears the search if it hides any pending repositories. Hover over the handle to see how many are unread.

When both a repository name and its version are truncated, hover over either label to see the full name and version together.

### Filtering
Simply start typing in the **Integrated Search** field at the top of the menu to filter your repository list in real-time. It features an intelligent **Tag Cloud** that suggests languages and topics from your collection for instant filtering without typing.

### Release Notes

Release Notes opens next to the repository row when there is room. On narrow screens, the popover can shrink into a column or open above or below the menu. Notes wrap to the available width at your selected text size. Hover over a truncated title to see the full repository name.

### Preferences

Accessible via the **Preferences** menu item:

| Option | Description |
|--------|-------------|
| **GitHub Account** | Connect via OAuth for 5,000 req/hr limit (vs 60/hr unauthenticated) |
| **Menu bar icon** | Choose an outline or filled eye |
| **Menu layout** | Segmented control: Choose between 3 distinct UI arrangements (Columns, Cards, Tags) |
| **Text Size** | Stepped picker control: Choose your preferred reading comfort (11pt to 21pt) |
| **Sort by** | Segmented control: Date or Name |
| **New Release Indicator** | Toggle the ● freshness dot (Columns/Cards) or dynamic pill color (Tags) and configure threshold (1-30 days) |
| **Show Owner Name** | Toggle `owner/` prefix in repo names |
| **Refresh Interval** | Slider: 1-24 hours between auto-checks |
| **Global Hotkey** | Set global hotkey to open/close the menu |
| **Start at Login** | Toggle macOS LaunchAgent |

Preferences follows the menu zoom. Labels, icons, and controls grow while margins and card spacing stay fixed. Scroll the panel if the screen is too short to show all the settings.

### About Mino

Right-click the status bar icon or press `CMD + M` with the menu open. Press `CMD + T` to show or hide the tentacles. Reduce Motion keeps the tentacles still.

### System Permissions

Mino requires certain macOS permissions to function seamlessly:
- **Background Activity (Login Items)**: Required to allow the app to run persistently in the menu bar and start automatically when you log into your Mac.
- **App Management (Privacy & Security)**: Required because Mino executes background scripts (`brew reinstall`) that modify or install other applications inside your `/Applications` folder. macOS enforces this protection to prevent silent app tampering.

### Security & Resilience

Mino adheres to strict defense-in-depth principles across authentication, networking, IPC, and data storage:

- **Least Privilege OAuth Scope**: Uses GitHub's official Device Authorization Flow with an empty scope (`""`), granting public read access and the full 5,000 req/hr API quota with zero access to private code or write permissions.
- **Exact Endpoints GitHub Host Allowlist**: Authorization headers (`Authorization: Bearer`) are exclusively dispatched to Mino's verified API endpoints (`api.github.com`, `raw.githubusercontent.com`, and `github.com`), completely rejecting arbitrary subdomains or third-party hosts. Remote asset and avatar downloads are proactively isolated without credentials.
- **Credential Stripping on Third-Party Redirects**: Downloads through `URLSession` utilize `SafeDownloadRedirectDelegate` to strip `Authorization: Bearer` headers immediately if GitHub redirects requests to external cloud storage (e.g. AWS S3 CDNs).
- **Secure Keychain Storage**: Tokens are stored and updated via native macOS Keychain Services (`SecItemUpdate` / `SecItemAdd`)—never written in raw configuration files or system logs.
- **Link & Protocol Isolation**: Clickable links in release notes strictly enforce `https://`, `http://`, or `mailto:` protocols to prevent execution of dangerous system schemes (`file://`, `shortcuts://`, `terminal://`, etc.).
- **Structural HTML & Markdown Sanitization**: Release notes are sanitized prior to HTML parsing, stripping high-risk executable tags (`<script>`, `<iframe>`, `<object>`, `<embed>`, `<form>`), inline JavaScript event handlers (`onload`, `onclick`, `onerror`), and dangerous pseudo-protocols (`javascript:`, `vbscript:`, `data:`) across both `href` and `src` attributes. Embedded raw HTML tags are shielded with temporary placeholders during markdown inline parsing to prevent attribute corruption.
- **Pre-Decode XML Entity & Decompression Bomb Protection**: Remote images are inspected using `CGImageSource` metadata prior to rasterization, validating pixel dimensions (max 4,096 px) and total pixel area (max 16 megapixels). Vector inputs are screened to reject XML entity expansion (`<!ENTITY`, `<!DOCTYPE`) and PDF documents enforce bounding box limits before allocation.
- **Asset Filename Sanitization**: File downloads are sanitized against directory traversal sequences (`../`), path separators, and ASCII control characters to safeguard the local filesystem.
- **Canonical `mino://` URL Scheme Depth Limit**: Custom scheme targets are validated against strict depth constraints (maximum 3 path segments: `owner/repo`, `tap/cask`, or `cask`), rejecting nested paths and command injections.
- **Atomic Persistence & Fail-Safe Recovery**: Configuration (`repos.json`) is saved via atomic writes (`.atomic`) and continuously mirrored to `repos.json.bak`. If corruption ever occurs, Mino automatically restores from backup to safeguard your repository collection.
- **Atomic Transactions & Thread-Safe Concurrency**: Configuration state is managed through `ConfigManager.modifyConfig` executing under recursive mutex locks, and `GitHubAPI` sessions are atomically swapped under synchronization locks to eliminate multithreaded race conditions.
- **Strict Homebrew Tap Target Correlation**: Diagnostics from third-party tap installations are validated against canonical syntax (`Utils.isValidMinoTarget`) and strictly correlated with the requested cask name, preventing manipulation through crafted diagnostic output.
- **Rate Limit Isolation & Quota Conservation**: Rate limit tracking strictly segregates unauthenticated IP-based quotas (60 req/hr) from authenticated user quotas (5,000 req/hr), purging stale state on token transitions and throttling UI hover updates with a 3-second cooldown to avoid wasteful quota consumption.
- **Streaming Cryptographic Hashes**: Incorporates `Utils.computeSHA256` via Apple's `CryptoKit` with 64KB chunked streaming to verify file integrity with $O(1)$ memory consumption.
- **Resource Protection & Memory Guards**: Remote release images are capped at 10 MB in memory, and the local disk cache (`~/Library/Caches/com.nad.mino/ReleaseImages`) is managed with automated background LRU pruning (150 MB quota / 30-day TTL).
- **Automated Verification Suite (27 Comprehensive Audit Test Groups)**: All security controls, host allowlists, URL regexes, decompression bomb guards, HTML sanitizers, multi-language localization integrity, cryptographic asset checksum validation, persistent cache serialization, ETag restoration, atomic download replacement, POSIX permissions, and dual-player keyboard navigation routines are verified via automated tests in `SwiftApp/Tests/AuditValidationTests.swift` compiled directly against production sources (`./build.sh --test`).

## Configuration & Cache

User configuration and persistent caches are stored in:
```
~/.config/Mino/repos.json   # Tracked repositories and user settings
~/.config/Mino/cache.json   # Persistent release metadata and HTTP ETags
```

> **Note**: Sensitive tokens are NOT stored in these files — they are protected in the macOS Keychain.

## Keyboard Shortcuts

Mino is designed for power users.

- **Global Hotkey**: Press **`Ctrl + Alt + M`** (customizable in Preferences) to open or close the main menu from anywhere on your Mac.

Use these shortcuts while the main menu is open:

| Shortcut | Action |
|----------|--------|
| `CMD + M` | Open About Mino panel |
| `CMD + I` | Show Release Notes & Assets for selected repo |
| `CMD + N` | Open new "Multi-Hunt" batch addition window |
| `CMD + O` | Open selected repo on GitHub |
| `CMD + ,` | Open Preferences |
| `CMD + G` | Toggle liquid-crystal reflection sheen effect |
| `CMD + H` | Toggle the beer mug handle (ASA) |
| `CMD + T` | Show or hide the About Mino tentacles |
| `CMD + V` | Quick Add repository detected on clipboard |
| `CMD + F` | Focus Search field |
| `CMD + R` | Refresh metadata and version for selected repo (or full refresh if none selected) |
| `CMD + C` | Copy GitHub URL of selected repo to clipboard |
| `CMD + S` | Mark or unmark selected repo as Starred (Favorite) |
| `CMD + B` | Install or update the focused repo via Homebrew |
| `CMD + L` | Scroll to and select the last added repository |
| `CMD + J` | Jump to the next repository with unread updates |
| `CMD + 0` | Reset interface zoom to 100% |
| `CMD + 1..9` | Select 105% through 145% in 5-point steps. If the screen caps zoom below 145%, the nine shortcuts share the available range. |
| `CMD +` / `CMD -` | Move to the next or previous zoom level using the steps available on the current screen. |
| `CMD + Z` | Undo last repository deletion |
| `CMD + Q` | Quit Mino |
| `CMD + ⌫` | Delete the selected repo |
| `ESC`     | Close active secondary popover, clear search, or dismiss menu |

### Dual-Player Keyboard Navigation

Mino features a conflict-free dual-player control scheme so you can interact with secondary panels without losing keyboard control over the main repository list:

**Player 1 — Main Menu & Repositories:**
- `↑` / `↓`: Move selection up and down the repository list
- `←` / `→`: Cycle through inline action buttons on the selected repository
- `ENTER`: Trigger the focused inline action button, or open the repository on GitHub if no button is focused
- `TAB`: Switch focus between Search field and Repository list

**Player 2 — Preferences & Release Notes Secondary Panels:**
- `TAB` / `Shift + TAB`: Cycle through Preferences controls or toggle between "Notas" and "Archivos" in Release Notes
- `W` / `S`: Navigate up/down through Preferences controls or Release Assets
- `A` / `D` or `←` / `→`: Adjust segmented pickers (Menu Layout, Text Size) and sliders (Update Interval)
- `SPACE`: Toggle checkboxes, click buttons, or download the selected release asset

## Architecture

Mino uses a modern, coordinator-based architecture driving a fully native **NSPopover** interface with a virtualized **NSTableView** for high performance with hundreds of repositories.

```
SwiftApp/
├── build.sh                         # Universal build script (ARM64/x86_64, packaging & tests)
├── Tests/
│   └── AuditValidationTests.swift   # Automated security, parsing, and recovery test suite
└── Sources/
    ├── main.swift                   # Application entry point
    ├── AboutEyeButton.swift         # About Mino’s eye icon
    ├── AboutTentaclePanel.swift     # Tentacles around the About popover
    ├── AboutViewController.swift    # About Mino panel
    ├── AddRepoViewController.swift  # Multi-Hunt batch ingestion window
    ├── AppDelegate.swift            # App lifecycle, popover orchestration, and global shortcuts
    ├── BeerHandlePanel.swift        # ASA rendering and unread-update controls
    ├── ConfigManager.swift          # Atomic JSON persistence and fail-safe backup recovery
    ├── Constants.swift              # Performance thresholds, timings, and layout metrics
    ├── FelineEyeIcon.swift          # Dynamic cat eye status bar icon rendering
    ├── FooterMenuItemView.swift     # Repository counts, update trigger, and quit actions
    ├── GeneratedColor.swift         # Dynamic app accent colors derived from app icon
    ├── GitHubAPI.swift              # GitHub REST API client with domain allowlist & rate limits
    ├── GitHubAuth.swift             # Device Flow OAuth protocol & least-privilege token retrieval
    ├── GlobalHotkeyManager.swift    # System-wide hotkey listener and recorder
    ├── HUDPanel.swift               # Floating feedback overlay with progress tracking & Finder reveal
    ├── HeaderMenuItemView.swift     # Search bar, Quick Add, and popular tags bar
    ├── HomebrewManager.swift        # Homebrew Cask discovery, verification, and CLI bridge
    ├── MainPopoverViewController.swift # Core UI controller (NSTableView, Search, Tag Cloud)
    ├── Models.swift                 # Data structures (RepoInfo, AppConfig, RepoConfig)
    ├── NoSearchResultsView.swift    # Empty state view for filtered searches
    ├── OAuthWindowController.swift  # GitHub Device Flow OAuth authorization window
    ├── RefreshCoordinator.swift     # Background update cycles, 30-worker pool, exact timers
    ├── ReleaseNotesWindowController.swift # Release notes viewer and in-app asset download manager
    ├── RepoCoordinator.swift        # Lifecycle actions (add, delete, install, single refresh)
    ├── RepoMenuItemView.swift       # Virtualized row views (Columns, Cards, Tags layouts)
    ├── SettingsViewController.swift # Preferences, UI scaling, layout modes, and intervals
    ├── SheenOverlayView.swift       # Metal-accelerated liquid-crystal reflection overlay
    ├── Translations.swift           # Localization engine (11 languages)
    └── Utils.swift                  # Relative date formatting, styling, and window utilities
```

## License

This project is licensed under the MIT License — see the [LICENSE](LICENSE) file for details.

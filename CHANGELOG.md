# Changelog

All notable changes to Mino will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [2.4.5] - 2026-12-30

### Appearance & Popovers

- Choose an outline or filled menu bar eye in Preferences. The reflection now sweeps across the settings cards, and both text-size symbols and the value use a regular weight.
- About Mino and Add Repositories resize their controls with the menu zoom while keeping their margins and spacing fixed.
- Command-T toggles the About Mino tentacles and briefly confirms their state. The tentacles sit behind the popover when shown. While a refresh runs, the eye rotates and the tentacles sway more quickly. The eye also blinks after a minute of idle time in the popover.
- In Add Repositories, the eye blinks when a repository link is filled from the clipboard and closes briefly when clicked to dismiss the popover. Reduce Motion makes dismissal immediate.

## [2.4.4] - 2026-12-29

### About Mino

- Minor tentacles added...
- Three tentacles sway around the About popover and gather on one side when space is tight. Reduce Motion keeps them still.
- About Mino has a small Easter egg that respects Reduce Motion.

### Menu & Preferences

- Click the beer mug handle (ASA) to cycle through repositories with unread updates in menu order. Hover over the handle to see the count. If search is hiding pending repositories, Mino clears it before jumping to the next one.
- Press Command-J to jump to the next repository with unread updates, even when the ASA is hidden.
- On screens capped below 145%, Command-1 through Command-9 spread across the available zoom range. Command-plus and Command-minus follow the same steps on those displays.
- Preferences scales its text, icons, and controls with the menu while keeping its margins and card spacing fixed. The focused control stays selected, and the panel scrolls when the screen is too short.
- When a repository name and version are both truncated, either tooltip shows the full name on the first line and the full version underneath.

### Release Notes

- Notes fits into the available space beside the menu and can open above or below it when the sides are too narrow. The text wraps at the available width and keeps its selected size.
- Tables fill the available text width at any zoom level and keep their column proportions in narrow popovers.
- Long repository titles stay on one line with an ellipsis. Hover to read the full name. The Files tab can scroll horizontally when download details need more room.

### Build & Testing

- The audit runner starts without reading the macOS Keychain. Authenticated rate-limit checks use a fictitious token in memory.

## [2.4.3] - 2026-12-21 - Deminos tus Ojos

### Menu & Preferences
- Press Command-L to scroll to and highlight the last repository you added. Mino remembers it across launches and clears the search if it hides that repository.
- The shortcut for toggling the reflection effect is now Command-G.
- In Preferences, the reflection sweeps behind the controls and cards.

### Release Notes
- The reflection sweeps across the repository header and the tags card when visible.
- Reopening Release Notes after changing the menu scale updates the popover size and wraps the repository description to the new width.
- Repository descriptions render with consistent contrast in Light, Dark, and High Contrast modes, including when they start with an emoji.

## [2.4.2] - 2026-12-03

### Release Notes
- Restored Markdown and HTML tables, including GitHub-style Markdown tables with optional outer pipes.
- Images appear as they finish loading. Large captures are downsampled to the display width, and cache eviction no longer drops successfully loaded images.
- Releases with an empty body show the annotated tag message when available, or the message of the commit the tag points to.

### Downloads & Homebrew
- Fixed a cancellation race that could interfere with a second download using the same filename. Each download now holds its destination reservation until its own cleanup finishes.
- The HUD now lets you cancel Homebrew cask installations while they are queued. The cancel button disappears when the operation starts.

### Menu & Preferences
- The search field recenters when a long query is cleared.
- Preferences closes with the main menu. Holding Command-comma toggles Preferences once per key press.
- The scale HUD stays in front of the menu and Release Notes when the interface is resized.
- The native Text Size control aligns with Menu Layout and displays its current value in semibold at full contrast. WASD adjustments briefly highlight the corresponding button, and rapid changes are grouped before saving.

### Reflection & App Icon
- Refined the reflection with a softer highlight that follows the menu scale and respects Reduce Motion. During a refresh, the same sweep crosses the beer mug handle (ASA) after it docks.
- Expanded the random build-time app icon palette from 25 to 48 colors. The icon and the in-app accent use the same tint.

## [2.4.1] - 2026-11-23

### Concurrency Hardening
- **UUID-Based Multitask Download Identities**: Decoupled visual asset filenames from internal task tracking by issuing unique `UUID` identifiers per operation (`downloadId`). Completely eliminates state collisions, progress overwrites, and crossed cancellations when downloading identically named assets (e.g. `latest.dmg`, `app.zip`) from different repositories concurrently.
- **Atomic Destination Path Reservation**: Implemented `reserveAtomicDestination` with an active reservation registry. Resolves file destination paths atomically before download initiation, preventing race conditions where simultaneous downloads could select the same filename or overwrite completed files.
- **True Atomic Asset Replacement via `replaceItemAt`**: Upgraded asset publishing from manual deletion and relocation to macOS `FileManager.default.replaceItemAt`, eliminating zero-byte and missing-file windows while guaranteeing the previous asset remains intact if replacement fails.
- **HUD Task Lifecycle & ID Reuse Safeguards**: Hardened `registerOrUpdateTask` in `HUDPanel` to explicitly invalidate lingering auto-dismiss timers, clear stale checksums/destinations, and reset completion states upon task reactivation.
- **Scrollable & Height-Constrained Multitask HUD**: Capped maximum multi-task HUD height to screen-safe bounds (380 pt) with an integrated `NSScrollView`, preventing screen overflow when queuing many concurrent operations.
- **POSIX Permission Normalization on Startup**: Added `ConfigManager.ensureSecurePOSIXPermissions` on launch, normalizing directory permissions (`0700`) and configuration file permissions (`0600`) for existing and upgraded installations alike.
- **Unified Transactional Mutations**: Migrated composite preference and favorite state changes (`handleToggleFavorite`, `applySheenEffectState`, `applyBeerHandleState`) to atomic `ConfigManager.modifyConfig` transactions.
- **Accurate `SECURITY.md` Policy**: Corrected security documentation to reflect Device Flow OAuth, `formulae.brew.sh` read-only queries, and supported 2.4.x release tier.

### Dual-Player Keyboard Navigation & Accessibility
- **Dual-Player Keyboard Control Scheme**: Completely eliminated modal key hijacking between panels, enabling concurrent navigation without closing secondary views:
  - **Player 1 (Main Menu & Repository List)**: Dedicated Arrow Keys (Up/Down) and Enter/Space drive repository list navigation, inline actions (Release Notes, Open Releases, Install, Delete), and menu shortcuts directly, even while secondary popovers (Settings or Release Notes) are open.
  - **Player 2 (Settings & Release Notes Panels)**: Independent navigation powered by **WASD**, **Space**, and **TAB / Shift+TAB**, eliminating key collisions with the main repository list.
- **Settings Focus Navigation & Geometric Symmetry**:
  - Full keyboard cycle across all 9 preferences controls (Menu Layout, Text Size picker, Checkboxes, Interval slider, GitHub token actions) with high-visibility 2.0 pt accent focus rings.
  - Rebuilt the Text Size control into a symmetrical native-style segmented picker (`TextSizePickerView`) featuring decrement, step level indicator, and increment buttons with keyboard stepping (`A`/`D` or `Space`).
  - Standardized control widths to exactly 114.0 pt across Menu Layout, Text Size Picker, and Update Interval slider to achieve visual symmetry.
- **Release Notes Keyboard Interaction & Clean Default Focus**:
  - `TAB` cleanly toggles between "Notas" (rendered release notes) and "Archivos" (binary release assets).
  - Uncluttered default state: switching to the "Archivos" tab leaves assets unfocused by default.
  - Pressing `W`/`S` initiates selection on demand, navigating through binary assets with an accent border, while `Space` triggers the download of the focused asset.

### User Interface Polish & Animations
- **Animated Beer Handle (ASA) Dismissal**: Restored the smooth slide-and-fade exit animation (`hideAnimated`) for the decorative beer mug handle when secondary popovers open, eliminating abrupt cutoffs and matching the native ~0.25s macOS popover entrance. Protected with re-entrancy guards to prevent race conditions during rapid popover toggling.
- **Dynamic Version Layout & Scale Awareness**: Factored in UI scale (`effectiveScale`) and natural string dimensions when calculating version label constraints in `RepoMenuItemView`, preventing premature ellipsis truncation when ample horizontal space is available.
- **Refined HUD Notifications**:
  - Updated repository addition confirmation from the imperative verb `"Add"` to the completed past participle **`"Added"`** / **«Añadido»** (`repoAdded`), fully localized across all 11 supported languages.
  - Redesigned the disabled Beer Mug Handle icon in `HUDPanel` to a true native SF Symbol template glyph (`isTemplate = true`) on a 48×48 pt canvas, featuring a 6.0 pt knockout mask and 3.0 pt rounded diagonal slash (~45°). Eliminates the dark silhouette artifact and ensures crisp, brilliant white rendering in dark HUD mode.

### Automated Testing
- **Comprehensive Keyboard & UI Verification (Test 24 & Test 22 Updates)**: Added automated test suites validating dual-player keyboard routing, TAB asset focus defaults, WASD selection stepping, control width constraints (114.0 pt), HUD template glyph properties, and localized strings across the entire test matrix (24 audit tests passing 100%).

## [2.4.0] - 2026-11-21 - Padre

### Dynamic Multi-Task HUD & Visual Polish
- **Dynamic Multitasking HUD**: Smart layout transition between single-task compact cards (340pt) and multi-task vertically stacked lists (400pt) for concurrent downloads and Homebrew installations. Each active operation features independent progress tracking, metrics, cancellation buttons, and completion states without blocking other active tasks.
- **Top-Anchored HUD Positioning**: Positioned the HUD in the upper third (~20-25% from top of screen), matching native macOS system HUDs. Anchored top edge ensures smooth downward expansion when concurrent tasks are queued.
- **Clean Completion Cards & Suppressed Tooltips**: Retained cryptographic SHA-256 hash display on download completion while completely eliminating intrusive AppKit truncation tooltips upon hovering.
- **Enhanced Inline Keyboard Focus**: Thickened keyboard selection focus ring to 2.5 pt with accent tint background, corner radius, and optimized symbol point size to guarantee zero overlap with action icons.
- **Global Hotkey Auto-Revert**: Added an automatic 7-second timeout to the shortcut recording button ("Pulsa teclas..."), safely reverting to the previous shortcut if no key combination is pressed.
- **Metal Liquid-Crystal Reflection**: Continuous horizontal sheen animation across header, footer, release notes, settings, and beer mug handle synchronized at 1-minute intervals.

### Security Architecture & Comprehensive Audit
- **Formal Security Policy**: Published comprehensive `SECURITY.md` detailing Mino's defense-in-depth architecture, responsible disclosure process, and vulnerability triage commitments.
- **Read-Only Cask Discovery**: Eliminated unattended tap trust execution during background cask searches (`findCaskForRepo`), ensuring that tracking repositories or typing in the search box remains strictly read-only and never modifies system security state.
- **Safe Installation Trust Pipeline**: Automatic tap trust remains available strictly when the user explicitly triggers Cask installation or update, enforcing strict cask correlation and target validation.
- **Gatekeeper Quarantine on Downloads**: Attached native `com.apple.quarantine` (`kLSQuarantineTypeWebDownload`) attributes to all downloaded release assets (`DMG`, `PKG`, `ZIP`) and declared `LSFileQuarantineEnabled` in `Info.plist`.
- **Non-Destructive Atomic Downloads**: Destination asset files are no longer preemptively removed before downloading; downloads write to a temporary file, verify SHA-256 integrity, and atomically replace the destination only upon success.
- **Scheme Authorization Hardening**: Enforced strict `https` scheme verification before attaching `Bearer` authorization headers to trusted GitHub hosts.
- **Target Validation Hardening**: Hardened `Utils.isValidMinoTarget` to reject targets starting with `-`, mitigating flag injection in CLI wrappers.

### Data Integrity & Concurrency
- **Atomic Configuration Mutations**: Replaced isolated struct assignments across `AppDelegate`, `RepoCoordinator`, and `SettingsViewController` with atomic `ConfigManager.shared.modifyConfig` transactions, eliminating race conditions under concurrent worker pools.
- **File System Permissions Hardening**: Enforced POSIX directory permissions `0700` on `~/.config/Mino` and file permissions `0600` on `repos.json` and `cache.json`.
- **Keychain Accessibility Protection**: Configured `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` on token storage.
- **Robust `.git` Suffix Stripping**: Replaced global `.git` string replacements with `Utils.stripGitSuffix`, preventing accidental corruption of repositories like `owner/.github` or `user/site.github.io`.

### User Experience & Non-Destructive Scaling
- **Release Asset Download Counts & Columnar Alignment**: Added real-time download counts for binary release assets (`.dmg`, `.pkg`, `.zip`, etc.) parsed directly from GitHub's release API payload. Displayed inside an elegant pill badge with subtle capsule borders and background, paired with a right-aligned columnar file size layout and generous margins to completely eliminate visual clustering between download counts and byte sizes.
- **Minimalist Centered Search Field**: Refactored the header search control from an asymmetrical encapsulated `NSSearchField` to a borderless, minimalist centered `NSTextField` with a subtle separator underline matching the "Add Repository" aesthetic. Completely eliminates the optical and geometric offset of the leading search icon, achieving absolute symmetry with the insertion cursor and placeholder text strictly centered under the popover arrow.
- **Hierarchical ESC Dismissal for Secondary Windows**: Ensured that pressing ESC while the Release Notes window (or Preferences, About, Add Repo) is open closes only the secondary window, leaving the main menu popover open and focused. Subsequent ESC presses then clear search text or dismiss the main menu hierarchically.
- **Release Notes Popover Scroll Safety & Anchor Recycling**: Resolved an issue where scrolling the repository list while a Release Notes popover was open caused the popover to jump or reappear anchored to an unrelated repository at the opposite end of the list upon row recycling. Implemented real-time boundary intersection tracking on `clipView` scroll notifications to dismiss the popover cleanly when its anchor row scrolls out of view, and hardened `RepoMenuItemView.reconfigure` to dismiss the popover if its cell is repurposed for a different repository.
- **Decoupled User Preference & Screen Scale**: Separated `userPreferredScale` in configuration from dynamic `effectiveScale`. Moving Mino to a smaller monitor now scales down the interface temporarily without permanently overwriting or losing the user's configured scale preference when returning to a larger display.
- **Release Notes Scale Persistence & Shortcut Support**: Kept the Release Notes window continuously visible and active during scale changes, dynamically resizing in sync with the menu without closing. Added global shortcut forwarding (`CMD +`, `CMD -`, `CMD 0..9`) directly from `ReleaseNotesView` and `ReleaseNotesTextView`, while preserving the active tab and scroll offset.
- **Non-Destructive HTML Sanitization**: Restricted event handler stripping strictly to HTML tags, preserving legitimate text and code blocks containing phrases like `online = true`. Blocked `<style>` tag injection vectors.

### ProMotion & Rendering Performance
- **Instant Responsive Hover & GPU Compositing**: Integrated immediate layer background transitions on hover state changes paired with `layerContentsRedrawPolicy = .onSetNeedsDisplay`, eliminating display-pass lag and ensuring responsive row highlighting alongside buttery 60/120Hz ProMotion GPU compositing.

### Network Resilience & Outage Backoff
- **Intelligent Outage Backoff**: Differentiated `lastRefreshAttempt` from successful refreshes. When a full refresh cycle encounters 100% network or rate limit failures, Mino avoids advancing the full interval and schedules an automatic fast retry within 5 minutes.

## [2.3.2] - 2026-10-10

### Scheduling Resilience & Minute Precision
- **Drift-Free Minute Anchoring**: Anchored automatic and manual refresh cycles strictly to the initial minute (`truncateToMinute`), ensuring subsequent scheduled refreshes always trigger at the first second (`:00`) of the expected minute according to the configured hourly interval (e.g., a refresh at `07:13:42` schedules subsequent runs precisely at `08:13:00`, `09:13:00`, `10:13:00`). Completely eliminates cumulative interval drift caused by network request latency.
- **Fail-Safe Refresh Timestamp Commitment**: Decoupled `UserDefaults` timestamp commitment from refresh initiation. `LastRefreshDate` is now persisted strictly upon successful completion of repository updates, preventing interrupted or crashed refreshes from falsely registering as complete and skipping configured refresh intervals on relaunch.

### Cache Concurrency & Integrity
- **Serialized Cache Write Pipeline**: Introduced a dedicated serial queue (`cacheQueue`) and generation tracking (`cacheGeneration`) in `ConfigManager` to serialize disk cache operations. Rapid consecutive saves automatically coalesce, discarding stale in-flight snapshots before disk encoding to minimize redundant I/O.
- **Cache File Resurrection Prevention**: Synchronized `clearDiskCache()` with the serial write queue and invalidated queued tasks, guaranteeing that background asynchronous writes can never recreate `cache.json` after the cache has been cleared or during session logout.
- **Persistent Timestamp Synchronization (`savedAt`)**: Exposed `savedAt` in `ConfigManager.loadCache()` and integrated it as an authoritative fallback in `AppDelegate` for environments where `UserDefaults` lacks `LastRefreshDate`, preserving cache freshness tracking across preference resets.

### Keyboard Shortcuts & Productivity
- **Dynamic Menu & Release Notes Scaling (`CMD + 0..9`, `CMD +`, `CMD -`)**: Added native viewport scaling in fine-grained steps of 5% (1.0x to 1.45x / 100% to 145% of base size), with immediate visual feedback via a transient HUD notification displaying the active scale percentage (e.g. `115%`):
  - `CMD + 0`: Reset scale to 1.0x (100% / base size).
  - `CMD + 1` through `CMD + 9`: Directly set scale multipliers in 5% steps from 1.05x (105%) up to 1.45x (145%).
  - `CMD +` / `CMD =` and `CMD -`: Increment or decrement scale by +5% or -5% with automatic screen-safe bounds clamping.
  - **Screen-Safe Proportional Locking & Dynamic Resolution Tracking**: Menu dimensions scale uniformly and automatically clamp to the maximum safe scale permitted by the screen's vertical bounds (`88%` of `NSScreen.visibleFrame`). Listens to `didChangeScreenParametersNotification` and re-validates scale upon menu opening, automatically downscaling if the user moves between high and low-resolution monitors (e.g. from 1440p down to 1080p).
  - **Beer Mug Handle (ASA) Sub-Pixel Quantization Resilience**: Solved floating point discrepancy where AutoLayout's internal 32-bit `Float` constraint storage induced a 12-millionth of a point shortfall on specific scales (110%, 120%, 135%, 145%), causing the handle to temporarily hide. Added a 2.0 pt numerical epsilon tolerance so the ASA displays reliably across all scales.
  - **Tag Cloud Screen-Safe Ceiling Enforcement**: Dynamically calculated tag cloud row heights in `NoSearchResultsView` based on active font size and scale, capping row generation and clamping view height so that even at maximum font size (21 pt) and scale (145%) the popover never reaches the screen bottom or pushes the header off-screen.
  - **Repository Name Priority & Version Tooltip**: Maintained absolute horizontal layout priority for repository names over version strings; version width constraints scale proportionally with the menu, truncating gracefully when space is tight while providing the full version in a rich tooltip upon hover.
  - **Comprehensive UI Element Scaling**: Fully scaled the search field container, magnifying glass, and clear button symbols in the header, alongside release notes descriptions, download asset rows, tags, and empty state tag cloud pills.
  - **Proportional Beer Mug Handle (ASA) Scaling**: All handle tube thickness, width, corner radii, and vertical insets dynamically scale in exact 1:1 proportion with the menu header and footer.
  - **Preferences Isolation**: The Preferences panel remains strictly fixed to native macOS HIG dimensions, ensuring that user-configured font sizes (11–21 pt) serve as the pristine base font size.
  - **URL Scheme Integration (`mino://scale/<val>`, `mino://set?scale=<val>`)**: Supported external scaling commands via URL scheme (e.g., `mino://scale/1.15`, `mino://scale/115`, or `mino://scale/reset`).
- **Beer Mug Handle Toggle Shortcut (`CMD + H`)**: Added native support for `CMD + H` while the main popover is open to immediately toggle the decorative beer mug handle (ASA) silhouette with dynamic vector HUD feedback, complementing the `mino://handle` URL scheme.

### User Interface & Tooltips
- **Unified Temporal Refresh Tooltip**: Consolidated all refresh lifecycle information onto the Refresh button tooltip (`FooterMenuItemView`), showing both the upcoming refresh countdown (`Actualizar (xx h xx min)`) and the exact last execution timestamp (`Última actualización: xx:xx`) on separate lines.
- **Homebrew Cask Breakdown in Repository Counter**: Repurposed the repository counter tooltip to cleanly display the total number of Homebrew Casks (`source: "brew"`) tracked in the library (e.g. `6 Casks`, `1 Cask`, or `2/6 Casks` when filtering search results), fully localized across all 11 supported languages.

### Automated Testing
- **Test Cache Sandbox & Rate Limit Shielding**: Added automated backup and atomic restoration of `~/.config/Mino/cache.json` and in-memory ETags in the test suite runner (`AuditValidationTests`). Compiling and running tests (`./build.sh`) no longer wipes out the user's persistent release cache, preventing unnecessary cold starts and conserving GitHub API quota across development cycles.
- **Streamlined High-Value Test Suite (16 Core Test Suites)**: Refactored and pruned `AuditValidationTests.swift`, eliminating redundant mock tests, cosmetic drawing checks, and placebo assertions. Consolidated cryptographic digest and asset integrity checks into a unified pipeline, while strengthening verification of zero-drift minute anchoring (`truncateToMinute`), serialized disk cache queue protections against file resurrection, and shortcut command dispatch.

## [2.3.1] - 2026-10-06
 
### Performance & Audit Hardening
- **Persistent Disk Cache (`cache.json`) & Rate Limit Shield**: Persisted repository release metadata and HTTP ETags to `~/.config/Mino/cache.json`, enabling instant 0 ms cold starts for libraries with 900+ repositories. Subsequent launches reuse cached ETags for `304 Not Modified` conditional requests, consuming **0 units** of the GitHub API rate limit for unchanged repositories.
- **Smart Launch Refreshing**: Eliminated unconditional launch refresh bursts by validating `lastRefreshTime` against the configured interval on startup, preventing redundant API quota consumption across frequent application restarts.
- **ETag Support for Commit Tracking**: Extended GitHub conditional HTTP requests (`If-None-Match`) to commit-based tracking endpoints (`${repo}:commits`), preventing redundant rate limit consumption when repositories using commit tracking have not changed.
- **Global Rate Limiter for Tag Discovery**: Introduced `GlobalRateLimiter` to strictly enforce global 250ms spacing between tag backfill requests across all concurrent workers.
- **Concurrent Release Notes Asset Pre-fetching**: Pre-downloaded images concurrently via a bounded `TaskGroup` in `ReleaseNotesViewController`, eliminating sequential loading delays while preventing thread pool exhaustion.
- **Smart Matching for In-Notes Release Downloads**: Enabled native cryptographic verification and download engine for download links found inside release notes text. Supports transferred/renamed repositories (e.g. `rclone-ui/rclone-ui` to `rclone/rclone-ui`), link query parameters, and maintains the popover open during downloads without unexpected dismissal.

### URL Scheme (`mino://`) & Productivity Integrations
- **Beer Mug Handle (ASA) Toggle**: Added `mino://handle` (toggle), `mino://handle/[on|off|toggle]`, and `mino://set?beer_handle=true|false` to control the decorative beer mug handle silhouette, with persistent storage in `repos.json` (`beer_handle_enabled`) and dynamic `HUDPanel` feedback.
- **Instant Release Notes Launcher**: Added `mino://notes/<target>` for direct integration with text-action utilities like PopClip, OpenClip, Raycast, or Terminal. Resolves repositories by full name (`owner/repo`), short repo name, cask name, or GitHub URL, instantly opening the Release Notes popover under the status bar icon with full keyboard focus.
- **Repository Management**: Canonicalized repository additions strictly under `mino://add/<target>` (e.g. `mino://add/owner/repo`, `mino://add/cask_name`, or GitHub URLs), cleanly eliminating routing ambiguity and preventing naming collisions with existing and future command verbs.

### Automated Testing
- **Expanded Audit Test Suite (21 Test Suites)**: Added Test 20 and Test 21 to `AuditValidationTests.swift`, verifying URL parsing, target resolution across formats, ASA toggling, vector-slashed iconography, persistent disk cache serialization, ETag restoration, and 100% dictionary completeness across all 11 supported languages.

## [2.3.0] - 2026-10-04 "Ocelot"

### Performance & Scalability
- **HTTP Conditional Requests with ETag (`304 Not Modified`)**: Integrated GitHub ETag cache headers (`If-None-Match`) into release and commit polling. Unmodified repositories respond with lightweight HTTP 304, consuming 0 primary rate limit units and bypassing JSON parsing, memory allocations, and model replacement for near-instant refreshes.
- **Dedicated Persistent Download Session**: Replaced per-asset `URLSession` creation and teardown with a long-lived, dedicated `downloadSession` equipped with `SafeDownloadRedirectDelegate` for credential protection.
- **Non-Blocking RAM Image Cache (0 ms UI)**: Eliminated synchronous disk reads on the main thread during release notes rendering via `getRAMCachedImage`. Images not in memory are decoded asynchronously in background detached tasks and swapped in on the main actor without UI stutter.
- **Concurrent Tag Backfill Engine**: Parallelized `startTagBackfillSequence` across 4 concurrent workers with 250ms rate-limiting throttle, slashing tag discovery time for massive libraries (900+ repositories) from 15+ minutes down to seconds.
- **Precomputed Search Index (`SearchIndex`)**: Implemented an in-memory normalized cache for repository names and tags in `MainPopoverViewController`, eliminating thousands of redundant lowercase string transformations and array allocations per keystroke.
- **Optimized Age Label Updates**: `updateAllAgeLabels` now targets exclusively visible rows via `tableView.enumerateAvailableRowViews`, preventing unnecessary view passes across virtualized tables.

### Security & Integrity
- **Official GitHub Asset `digest` Integration**: `GitHubAPI.parseReleaseAssets` now extracts and prioritizes GitHub's official SHA-256 asset `digest` field over release body markdown parsing, providing authoritative cryptographic verification with zero regex overhead.
- **Hardened Rate Limit API Diagnostics**: Migrated connection status and quota checks in Settings to the dedicated `/rate_limit` endpoint, eliminating scope friction (supports empty scopes / Device Code OAuth) without consuming rate limit quotas. 401 Unauthorized responses and public fallbacks are strictly barred from contaminating authenticated status views.

### Added & Improved
- **Interactive HUD Download Progress with Cancellation**: Added a responsive "Cancelar" button to `HUDPanel` during active asset downloads with immediate task cancellation and temporary file cleanup.
- **Refined Download Completion & Cancellation HUD**:
  - Download completion now displays a clean `Xxx MB • Descarga completada` banner with the computed `SHA-256` digest placed on its own monospaced line below, with full hash tooltip on hover.
  - Dedicated `showCancellation` HUD alert styled with `xmark.circle.fill` in system orange.
  - Full localization for `downloadCancelled` across all 11 supported languages.
- **Automated Audit Verification Suite (18 Test Suites)**: Expanded test coverage in `AuditValidationTests.swift` to 18 automated suites, verifying ETag behavior, RAM cache lookup, digest parsing, HUD cancellation, and rate limit isolation.

## [2.2.8] - 2026-10-04

### Security
- **Strict Rate Limit Scope Segregation**: Hardened `GitHubAPI.currentRateLimit` and `GitHubAPI.recordRateLimit` to isolate unauthenticated IP quotas (60 req/hr) from authenticated user quotas (5,000 req/hr). Mismatched or public rate limit responses are rejected whenever an authenticated token is active, preventing quota pollution, desynchronization, and state leakage across sessions.
- **Immediate Rate Limit Cache Invalidation (`clearRateLimits()`)**: Implemented synchronous cache purging across all rate limit windows when connecting or deleting tokens in Preferences, preventing stale in-memory quota tracking from preceding authentication states.
- **Embedded HTML Tag & Attribute Shielding**: Updated `Utils.processInlineMarkdown` to extract and shield raw HTML tags (`<[^>]+>`) with temporary placeholders before running inline markdown link/URL regex passes, preventing regex corruption of `src` and `href` attributes inside embedded HTML elements (e.g. `<img ... />` inside blockquotes).

### Added
- **GitHub Error Code Warning Tooltip**: The red triangle icon (`exclamationmark.triangle.fill`) for repositories with errors now displays the raw error code sent by GitHub (e.g. `Error HTTP 404`, `Error HTTP 403`, `Error HTTP 429`) in its tooltip, cleanly complementing the localized user-friendly explanation shown in the repository name tooltip (`⚠️ Repositorio no encontrado o privado`).
- **Native Markdown Blockquote (`<blockquote>`) Formatting**: Implemented semantic blockquote parsing for Markdown lines beginning with `>` in `Utils.convertMarkdownToHTML`, rendering with a left-accent border line (`border-left`) aligned with GitHub's web presentation.
- **Rate Limit Hover Throttling & In-Flight Guards**: Added a 3-second cooldown window and concurrent in-flight lock (`isFetchingRateLimit`) when hovering over the "Connected to GitHub" status badge in Preferences, providing instantaneous zero-latency display of cached metrics while preventing redundant GitHub API quota consumption from rapid cursor oscillations.
- **Curated Default Repositories**: Updated `Models.swift` with modern macOS utilities and tools (`Homebrew/brewui`, `robbietilton/Compositor`, `vorssaint/vorssaint-utils`, `Licoy/StrokeMouse`, `USBridge-Technologies/USBridge-Remote`, `TokTok/qTox`, `aimen08/noty`, `apedley/transmogrify`).
- **Expanded Audit Verification Suite (16 Test Suites)**: Added Test 16 for error code tracking, HTTP status formatting, and warning tooltip discrimination across UI modes, bringing the test suite to 16 fully automated test suites covering cryptographic verification, cache safety, rate limits, and macOS status bar compatibility.

### Improved
- **Consolidated Menu Bar Layout & Dimensioning**: Consolidated the popover width calculation into a single source of truth (`Constants.menuWidth = 512.0`), removing the redundant $O(N)$ CoreText string measuring loop on popover presentation and removing dead calculation methods in `RepoMenuItemView`.
- **UI Aesthetic Harmonization**:
  - Aligned search tag pill opacity in `NoSearchResultsView` (`0.14` background / `0.30` border) with `ReleaseNotesWindowController` (`ClickableTagPill`).
  - Harmonized card container borders (`createCardBox`) in `ReleaseNotesWindowController` (`0.20` border alpha) with Preferences group boxes (`SettingsViewController`).
- **Optical Calibration in Feline Eye Iconography**:
  - Calibrated vertical pupil centering in `FelineEyeIcon.swift` ($y = 8.18\,\text{pt}$, height $7.0\,\text{pt}$) to guarantee an optically symmetric $\approx 0.70\,\text{pt}$ breathing opening at both upper and lower almond vertices.
  - Aligned the application icon in `GenerateIcon.swift` to Option A (solid filled almond with personality accent color and `.evenOdd` cutout pupil, $h=9.2\,\text{pt}$, center $y=8.18\,\text{pt}$, width $3.2\,\text{pt}$).

## [2.2.7] - 2026-09-27

### Security
- **Comprehensive HTML Sanitization**: Neutralized executable pseudo-protocols (`javascript:`, `vbscript:`, and `data:`) across both `href` and `src` attributes in `Utils.sanitizeHTML(_:)` to prevent stored XSS vectors in release notes.
- **HTTP Redirect Credential Stripping**: Added `SafeDownloadRedirectDelegate` to asset and source archive downloads, ensuring `Authorization: Bearer` headers are immediately purged if requests are redirected away from trusted GitHub hosts (e.g. to third-party CDNs such as AWS S3).
- **Pre-Decode Protection Against XML Entities & Oversized PDFs**: Enhanced `GitHubAPI.safeDecodeImage` to detect and reject XML entity expansion (`<!ENTITY`, `<!DOCTYPE`) payloads before vector parsing, and enforce bounding box limits on PDF documents via `CGPDFDocument`.
- **Atomic URLSession Swapping**: Protected `GitHubAPI._session` with `NSLock` synchronization, guaranteeing atomic pointer reassignment and teardown in `resetSession()` during high-concurrency background refreshes.
- **Atomic Configuration Transactions**: Introduced `ConfigManager.modifyConfig(_:)` executing under recursive mutex locks to guarantee isolated read-mutate-write cycles, alongside thread-safe helpers (`addRepo`, `removeRepo`, `toggleFavorite`, `updateDownloadPath`).
- **Strict Homebrew Trust Target Correlation**: Hardened `HomebrewManager.extractTrustTarget` with canonical syntax validation (`Utils.isValidMinoTarget`) and exact correlation against the requested cask name, preventing manipulation via crafted stderr output. Upgraded `HomebrewManager` to strict `Sendable` conformance.
- **Streaming SHA-256 Digest Calculation**: Added `Utils.computeSHA256(for:)` leveraging Apple's `CryptoKit` with 64KB chunked streaming to enable asset verification with $O(1)$ memory consumption.
- **Expanded Audit Verification Suite**: Expanded `AuditValidationTests.swift` with Test 12 (CryptoKit SHA-256 verification), upgraded Test 11 to audit multi-language localization completeness across all 11 supported locales against the English base dictionary, and updated Tests 4, 7, and 9 for 100% automated regression coverage against all audit findings.

### Added
- **Exclusive Feline Eye Iconography & Branding**: Introduced a custom-designed feline eye symbol featuring a vertical slit pupil and subtle anatomical tilt (12°), procedurally drawn with Core Graphics in `FelineEyeIcon.swift`.
- **Refined AppIcon & Asset Catalog**: Generated unified macOS icon assets from the new solid-fill feline design (widened 3.5pt pupil), updating `AppIcon.icns`, application binaries, and repository documentation.
- **Fluid Menu Bar Layer Animations**: Reimplemented menu bar status icon animations (`Bounce`, `Wiggle`, `Rotate`, `Scale`, and `Refresh`) using Core Animation layer transforms (`CAKeyframeAnimation` / `CABasicAnimation`), delivering smooth micro-interactions independent of native SF Symbols.
- **Localized Feline Status Tooltip ("Miau")**: Hovering over the menu bar status icon displays a localized feline onomatopoeia tooltip across all 11 supported languages (`en`: "Meow", `es`: "Miau", `fr`: "Miaou", `de`: "Miau", `it`: "Miao", `pt`: "Miau", `zh`: "喵", `hi`: "म्याऊँ", `ar`: "مواء", `ru`: "Мяу", `ja`: "ニャー").
- **100% Dictionary Completeness Across All 11 Supported Locales**: Synchronized all settings, storage, cache, and Homebrew integration keys across French, German, Italian, Portuguese, Chinese, Hindi, Arabic, Russian, and Japanese, bringing each language to 138/138 keys identical to the base English catalog.

### Improved
- **High-Contrast Connection Status Badge**: Enhanced GitHub authentication status pill in Preferences with increased background opacity (0.38 in Light Mode, 0.28 in Dark Mode), a crisp 0.5pt border outline, and deep emerald typography for pristine legibility across light and dark desktop themes.

## [2.2.6] - 2026-09-20

### Added
- **Quick Add Keyboard Shortcut (`CMD + V`)**: Added support for `CMD + V` (`⌘V`) while the main popover is open. Instantly adds the repository detected on the clipboard via Quick Add (matching `ENTER` and clicking the Quick Add row), while preserving standard clipboard paste behavior in text input fields when no new repository is detected.
- **Smart Autolinking in Release Notes**: Enhanced `Utils.convertMarkdownToHTML` with intelligent autolinking for bare URLs (`https://...`), GitHub username mentions (`@user`), and issue/pull-request references (`#123` linked directly to the parent repository). Code blocks and backticked spans (``` ` ```) are strictly protected from mutation.
- **Automated Verification Coverage (Tests 10 & 11)**: Expanded the production audit test suite (`AuditValidationTests.swift`) with Test 10 (Markdown and mention autolinking validation) and Test 11 (Spanish error and placeholder localization integrity).

### Fixed
- **Tags Menu Layout Margin Alignment**: Corrected the leading constraint for the "Etiquetas" (Tags) menu design in `RepoMenuItemView.swift` (`setupTagsView`) from `12pt` to `18pt` and updated its width calculations, achieving visual alignment with the "Columnas" and "Tarjetas" layouts, the search header, and the footer.
- **Context Menu Popover Dismissal Isolation**: Suppressed right-click contextual menus on both the Release Notes text view and the Search Field (`MenuSearchField`), preventing secondary menus from hijacking responder focus and breaking the popover's dismiss-on-outside-click behavior, while preserving right-clicks on repository rows for toggling favorite status.
- **Spanish Error & Input Placeholder Localizations**: Restored missing localization keys in `Translations.i18n["es"]` for API errors and input placeholders (`apiRepoNotFound`, `apiRateLimit`, `apiHttpError`, `repoPlaceholder`, `brewDownloadErrorTitle`, `brewDownloadErrorMsg`), restoring 100% dictionary completeness between English and Spanish.


## [2.2.5] - 2026-09-18

### Security
- **Exact Endpoints GitHub Host Allowlist**: Replaced broad wildcard suffixes (`*.github.com` and `*.githubusercontent.com`) with an exact allowlist restricted strictly to Mino's real endpoints (`api.github.com`, `raw.githubusercontent.com`, and `github.com`), eliminating exposure to arbitrary third-party or infrastructure subdomains.
- **Authorization Header Isolation for Assets**: Proactively removed `Authorization: Bearer` headers from remote image and avatar downloads, ensuring OAuth tokens are strictly sent only to authenticated GitHub API endpoints.
- **Decompression Bomb Protection via `CGImageSource`**: Implemented pre-decode image inspection (`safeDecodeImage`) using `CGImageSourceCopyPropertiesAtIndex` to validate pixel dimensions and total area before allocating memory. Rejects corrupted or malicious decompression bombs exceeding 4096 px or 16 megapixels without allocating giant bitmaps in RAM.
- **Structural HTML & Markdown Sanitization**: Introduced `Utils.sanitizeHTML(_:)` to strip high-risk executable tags (`<script>`, `<iframe>`, `<object>`, `<embed>`, `<form>`), inline JavaScript event handlers (`onload`, `onclick`, `onerror`), and dangerous pseudo-protocols (`javascript:`, `vbscript:`, `data:`) before handing release notes content to the `NSAttributedString` HTML parser.
- **Asset Filename Sanitization**: Added `Utils.sanitizeFileName(_:)` across release asset and source archive downloads to eliminate path traversal sequences (`../`), normalize path separators, strip ASCII control characters, and enforce maximum filename boundaries.
- **Canonical `mino://` URL Scheme Depth Limit**: Hardened custom scheme target parsing to restrict path depth to a maximum of 3 canonical segments (`owner/repo`, `tap/cask`, `cask`), strictly rejecting ambiguous or deeply nested input (`a/b/c/d/...`).
- **Thread-Safe `ConfigManager` Concurrency Isolation**: Protected global mutable `config` and `token` state with `NSRecursiveLock` to prevent multithreaded race conditions across background tasks and UI updates.
- **Automatic Untrusted Tap/Cask Resolution & Recovery**: Added automated trust target extraction from Homebrew error diagnostics (`extractTrustTarget`). When installing a cask from a third-party tap referenced by short name (e.g. `frame`), Mino automatically detects the untrusted cask error, executes `brew trust --cask <target>`, and retries installation seamlessly without manual user intervention.
- **Production-Linked Test Suite Execution**: Refactored the audit test suite (`SwiftApp/Tests/AuditValidationTests.swift`) to compile and execute directly against production sources (`Sources/*.swift`), guaranteeing automated regression coverage against real code.

### Added
- **Dynamic Horizontal Progress Bar**: Added a sleek, 2pt horizontal progress bar (`controlAccentColor`) anchored to the bottom edge of the header view. Smoothly animates in real-time as concurrent worker tasks finish refreshing repositories and casks during background checks.
- **Vector & SVG Image Rendering in Release Notes**: Enhanced `GitHubAPI.safeDecodeImage` to safely decode SVG vector images (such as GitHub Camo badges from *shields.io*) with payload size guards (max 2 MB) and dimension validation, resolving broken badge images across release notes.
- **Tag Cloud Aesthetic Redesign (`NoSearchResultsView`)**: Overhauled tag suggestion buttons when searches yield no results or the library is empty, adding a 0.5pt subtle border profile, accent-tinted translucent backgrounds, high-contrast text, and interactive hover illumination with pointing-hand cursors.
- **Proportional SF Symbol Sizing in Notes Header**: The beer mug symbol (`mug`) in release notes titles now scales dynamically with the title's font size and user menu font preferences instead of remaining at a fixed point size.
- **Symmetrical Search Field Centering (`MenuSearchFieldCell`)**: Implemented a custom search field cell enforcing balanced horizontal insets. Keeps the placeholder ("Buscar…"), blinking text caret, and query string centered at the exact mathematical midpoint of the menu header, preventing horizontal jumps when the cancel ("X") button activates.

### Fixed
- **Status Icon Animation Freeze on Launch**: Decoupled the initial refresh cycle and tag backfill on startup with a 300 ms dispatch delay to allow the main runloop and AppKit layout pass to complete freely. Replaced discrete single-shot rotations with a continuous repeating symbol effect (`.repeating`) that spins smoothly throughout the entire refresh.
- **Caps Lock Keyboard Shortcuts Compatibility**: Subtracted `.capsLock` from AppKit modifier flags and normalized key characters to lowercase across both `AppDelegate` and `GlobalHotkeyManager`, ensuring in-app shortcuts (`CMD+R`, `CMD+F`, `CMD+,`, etc.) function consistently whether Caps Lock is on or off.
- **Release Notes Tag & Card Contrast in Dark Mode**: Balanced card backdrop opacity (35% `windowBackgroundColor`) and redone tag pills (`ClickableTagPill`) with 0.5pt accent borders and `.labelColor` text, ensuring crisp legibility against light desktop wallpapers in Dark Mode.
- **Subpixel Layout Jitter**: Rounded popover target widths to integer points (`ceil`), eliminating subpixel rounding shifts across different menu widths.
- **Search Field Focus & Caret Stability**: Guarded `searchField.stringValue` reassignments during menu reloads to avoid resetting Cocoa's field editor buffer while the user is actively typing.

### Changed
- **Origin & Minimalist Ethos**: Documented the origin of the name *"Minuto Cero · Minimalismo · Minino"* in `README.md`.


## [2.2.4] - 2026-09-15

### Security
- **Strict Host Allowlist for GitHub Authorization**: Enforced strict allowlist validation (`github.com`, `api.github.com`, `*.githubusercontent.com`, `*.github.com`) before attaching `Authorization: Bearer` headers to prevent potential token exfiltration to untrusted domains (M-01).
- **Least Privilege OAuth Scope**: Changed GitHub Device Flow authorization scope from broad `repo` (which requested read/write access to private code) to empty scope `""`, granting public read-only access and the full 5,000 req/hr rate limit without private repository exposure (M-02).
- **Release Notes Link Scheme Restriction**: Restricted clickable links in release notes to `https://`, `http://`, and `mailto:` protocols, blocking arbitrary system URL schemes (`file://`, `shortcuts://`, etc.) (M-05).
- **`mino://` URL Input Validation**: Added strict regular expression validation to sanitize targets received via the `mino://` custom scheme, rejecting malformed inputs and potential argument injection (M-04).
- **Homebrew Tap Trust Hardening**: Removed the deprecated global environment override `HOMEBREW_NO_REQUIRE_TAP_TRUST = "1"`, relying strictly on explicit per-cask trust verification (M-03).

### Added
- **Interactive Download Progress & Completion HUD**: Enhanced `HUDPanel` with real-time ETA calculation (`~15s`), completion percentage, jitter-free monospaced tabular digits for transfer speed/bytes, stylized destination folder path badge (e.g. `📁 ~/Desktop`), and interactive click-to-reveal in Finder.
- **Single-Repo Full Refresh (`CMD + R`)**: Pressing `CMD + R` on a selected repository row now performs a full refresh of all repository metadata (tags/topics, description, Homebrew cask discovery, and latest release/version info) as if freshly added, equipped with race-condition guards against simultaneous background refresh cycles. Pressing `CMD + R` when no row is selected triggers a full global refresh.
- **Homebrew Icon Standardization (`mug`)**: Replaced the generic shipping box icon (`shippingbox`) with the iconic beer mug symbol (`mug`) across menu inline action buttons, release notes cask headers, and the Homebrew installation HUDPanel.
- **Automated Validation Test Suite**: Introduced `SwiftApp/Tests/AuditValidationTests.swift` covering host allowlist matching, URL target regex validation, link scheme filtering, and configuration recovery.
- **Build Script Integration (`--test` & `--publish-tap`)**: Added automatic pre-build test execution to `build.sh`, a dedicated `--test` flag, and explicit `--publish-tap` command for Homebrew Tap updates.

### Fixed
- **Timer Refresh Drift Elimination & Exact Minute Cadence**: Fixed accumulated drift in periodic refresh cycles by truncating timestamps to the minute (`:00` seconds), anchoring automatic cycles to strict interval increments (e.g., 07:13 -> 08:13 -> 09:13), dispatching precise one-shot firing timers (`Timer(fire:...)`), and listening to `NSWorkspace.didWakeNotification` for immediate overdue triggers upon waking from system sleep.
- **Default Sample Repository Update**: Replaced `SoulSniper-V2/SnapState` with `ganeshmshetty/openclip` in the default initial repository configuration (`Models.swift`).
- **Atomic Configuration Persistence & Backup (`repos.json`)**: Implemented atomic writes (`.atomic`) and automatic synchronization with `repos.json.bak` on every save, preventing configuration file corruption (M-12).
- **Fail-Safe Config Recovery**: Added automatic fallback to `repos.json.bak` and corrupt-state archival if parsing fails, completely eliminating the risk of accidental repository list erasure on startup (M-12).
- **Keychain Safe Update**: Replaced unconditional delete-and-add with `SecItemUpdate` and graceful fallback to `SecItemAdd`, preventing token loss if addition fails (M-13).
- **Disk Cache LRU Pruning & Storage Quota**: Implemented background LRU pruning for the release images cache (`~/Library/Caches/com.nad.mino/ReleaseImages`) capped at 150 MB and 30-day TTL (M-07).
- **Image Download Memory Guard**: Added a 10 MB payload limit in `fetchLocalImageURL` to prevent memory spikes from gigantic remote release image assets (M-09).
- **OAuth Polling Task Lifetime**: Implemented `NSWindowDelegate` and structured cancellation of polling tasks upon window closing or cancellation (M-10).
- **Long Version Tag Truncation & Dual Hover Tooltips**: Prevented extremely long release tag names (e.g. `auto-ce69b578b4d8aaf05dea0ac1cca044e06dc259c5`) from squeezing out repository names in menu rows. Prioritized repository title compression resistance, truncated version badges with maximum width bounds (`140px` in tags, `160px` in cards, `120px` in columns), and added dynamic contextual tooltips that show the full version string on hover over **both** the version badge and the repository title when truncated (or multi-line repo title + version if both are truncated).
- **Scalable Segmented Control in Release Notes**: Dynamically scaled the "Notas / Archivos" `NSSegmentedControl` font size (`11pt` to `18pt`) and AppKit control size (`.small`, `.regular`, `.large`) proportionally to the user's custom `menuFontSize` preference.
- **High-Throughput Refresh Worker Pool**: Connected `Constants.threadPoolMaxWorkers` directly to `RefreshCoordinator` and calibrated worker pool size to `30` concurrent workers (replacing the previous static 8-worker bottleneck and unused 5-worker constant). Reduced repository refresh times from ~35s down to 1–3s on large libraries (700+ repositories) through HTTP/2 multiplexing while staying safely within GitHub's secondary rate limit boundaries.
- **Novelty Indicator Dots Sizing & Gray Dot Visibility in Columns Layout**: Fixed horizontal clipping of freshness indicator circles (`●`) when using font sizes >= 19pt by dynamically sizing the leading slot width to fit the glyph cell plus margin. Restored visibility of gray indicator circles (`.systemGray`) for releases older than 90 days. Balanced optical leading margin (`12pt` when dots are enabled vs `18pt` when disabled) so the visual left edge of the circles perfectly matches the left margin of repository names when circles are deactivated. Safely managed explicit width constraints across cell recycling without deactivating AppKit internal intrinsic content size constraints.
- **GitHub API Rate Limit Tooltip & Error Discrimination**: Fixed disparity where the Preferences tooltip always indicated 5,000 of 5,000 available while repositories displayed "API rate limit exceeded". Replaced blanket mapping of HTTP 403 to rate limit errors with strict header inspection (`x-ratelimit-remaining == 0` for true quota exhaustion vs secondary concurrency limits, SAML SSO enforcement, or repository permission errors). Added real-time rate limit tracking from live response headers and immediate cache retrieval for tooltips.

## [2.2.3] - 2026-08-05

### Added
- **Custom URL Scheme (`mino://`)**: Added support for external automation tools (PopClip, Alfred, Raycast, Shortcuts, terminal scripts) to trigger repository additions via `mino://add/<owner/repo>`, `mino://add/<cask>` or full GitHub URLs.
- **Success & Completion HUDPanels**: Unified repository addition feedback with styled HUDPanels featuring success (`checkmark.circle.fill`) and error (`exclamationmark.triangle.fill`) SF Symbol icons.
- **Complete i18n Localization Coverage**: Added missing asset and tab translation strings across 9 languages (fr, de, it, pt, zh, hi, ar, ru, ja).

### Fixed
- **Timer Refresh Drift**: Fixed accumulated drift in automatic refresh cycles by capturing `lastRefreshTime` at the start of refresh trigger execution rather than after network requests complete.
- **Release Notes & Assets Container Margin Symmetry**: Centered release notes text/images/tables and asset rows with uniform 25px container margins and vertical scroller width compensation.

## [2.2.2] - 2026-08-03

### Added
- **In-App Release Asset Downloads**: Integrated native downloading of release binaries (DMGs, PKGs, source zip/tar.gz archives) directly within the application without opening a browser.
- **Segmented Control Navigation**: Replaced static release version pill with a 2-segment `NSSegmentedControl` ("Notas" / "Archivos"), granting 100% full height to both release notes and asset downloads.
- **HUDPanel Download Progress**: Added real-time progress HUD with live download speed (`MB/s`), file size, percentage bar, and auto-dismiss completion state.
- **Automatic Duplicate Filename Handling**: Appends macOS-style numerical suffixes (`filename (1).ext`) when downloading to prevent overwriting existing files in the download directory.
- **SF Symbol HUD Icons**: Added contextual SF Symbols (`shippingbox`, `arrow.down.circle`, `checkmark.circle.fill`, `exclamationmark.triangle.fill`) across Homebrew installation and download HUD states.

### Fixed
- **Large Asset Download Timeouts**: Resolved network timeout errors on large file downloads by isolating download tasks into a dedicated `URLSession` with 1-hour resource timeouts.
- **Streamed Progress Bar Reporting**: Replaced `URLSession.download(for:)` with `URLSession.bytes(for:)` chunk streaming, restoring real-time progress updates.
- **HUDPanel Text Layout & Multi-line Wrapping**: Fixed element clipping by enabling multi-line text wrapping for long Homebrew messages and middle-truncation for long filenames.
- **Stable Progress Text Formatting**: Formatted byte counts with fixed 2-decimal precision (`String(format: "%.2f MB")`) and 150ms UI update throttling to eliminate text width jumps.
- **Full-Width Asset Container Alignment**: Pinned asset stack container width to the scroll view content view, aligning file size labels and download icons flush to the right window margin.
- **Right-Edge Scrollbar Alignment**: Pinned asset scroll view directly to window bounds, placing vertical scrollbars flush against the right window edge matching release notes.
- **Stationary Mouse Hover Highlights**: Fixed sticky row highlights during asset list scrolling by observing scroll bounds changes and validating cursor coordinates.
- **NSTextView Convergence Warnings & Auto Layout Crashes**: Eliminated `NSTextView` layout convergence warnings and Auto Layout view hierarchy crash exceptions during popover initialization.

### Changed
- **Configurable Download Location**: Defaults to `~/Desktop` and configurable via `download_path` in `repos.json` / `AppConfig`.

## [2.2.1] - 2026-08-01

### Added
- **Last Refresh Tooltip**: Added a localized tooltip to the repository count label in the footer showing the date and time of the last repository refresh across all 11 supported languages.
- **Persistent Refresh Timestamp**: Persisted `lastRefreshTime` in `UserDefaults` so the last update date and time is retained across application restarts.

### Fixed
- **Synchronous Network UI Freeze**: Resolved a 60+ second main-thread freeze when opening release notes containing remote images (`<img src="https://...">`) by sanitizing remote image URLs before `NSAttributedString` creation, reducing render time from 63.1s to 0.06s.
- **HTML Comments Stripping**: Fixed blank release notes rendering for releases containing unclosed or inline HTML comments (e.g. Sparkle signatures `<!-- sparkle-sign-warning:...-->`).
- **Inline HTML Tags Rendering**: Preserved valid inline HTML tags (such as `<p align="center">`) so raw HTML element tags render as formatted HTML rather than escaped plain text entities.

### Changed
- **Release Notes Layout Symmetry**: Re-aligned release notes body text with custom asymmetrical text insets, achieving 20 pt left/right text margins while keeping the vertical scrollbar flush against the right window edge.

## [2.2.0] - 2026-07-28

### Added
- **Beer Mug Handle ("ASA")**: Added decorative beer mug handle synchronized with the main popover, with auto-debounce and immediate hide on height reduction.
- **Notes Card Containers**: Encapsulated release notes header and footer in styled card containers matching the Preferences window design.
- **Dynamic Tag Cloud Capacity**: Removed fixed tag limits to display as many tags as fit dynamically within the popover.

### Fixed
- **Release Notes Image Visualization**: Fixed local image rendering for PNG, JPG, and SVG assets by bypassing WebKit file:// restrictions and directly injecting pre-loaded NSImages into text attachments.
- **3rd-Party CDN Authentication Rejection**: Scoped `Authorization: Bearer` headers strictly to GitHub domains, resolving image download blocks on external CDNs.
- **Duplicate API Rate Limits**: Cached release bodies during initial repo refresh, preventing duplicate API requests on release notes open.
- **Markdown & HTML Formatting**: Fixed release notes formatting so headers, bullet lists, links, tables, and images render with proper structure instead of collapsing into a single paragraph.
- **Release Notes Link Interactivity**: Made links in release notes 100% clickable to open in default web browser while preserving standard arrow cursor over plain text (eliminating text selection I-beam).

## [2.1.9] - 2026-07-13

### Added
- **Search Matches Counter**: Shows the number of filtered results in the search bar (e.g., "32/400 Repositories").
- **CMD + S Shortcut**: Added keyboard shortcut `CMD + S` to quickly toggle repositories as favorites.
- **Homebrew Update Cask Step**: Integrated automatic `brew update` execution before installing any cask.

### Changed
- **Cards Layout Label Styling**: Applied `.secondaryLabelColor` to the date for repositories older than 90 days or when the "Indicate Novelties" feature is disabled. Owner labels now consistently use `.tertiaryLabelColor` across all layouts (including error states).

## [2.1.8] - 2026-06-21

### Added
- **Customizable Global Hotkey**: Added support for custom global keyboard shortcuts via a recorder button in Preferences, setting `Ctrl + Alt + M` as the default and migrating previous configurations automatically.

### Fixed
- **Escape Key Dismissal**: Fixed focus handling in Settings and About windows where Escape would fail to close the window on first open due to delayed activation resetting the first responder.
- **Keyboard List Navigation**: Refactored keyboard list selection to track the row index instead of cell view references, eliminating navigation jumping and highlight loss when scrolling past visible items.
- **Stationary Mouse Selection Hijack**: Locked hover selection changes unless the mouse cursor physically moves, preventing list scrolls from triggering row highlights under a stationary cursor.
- **Menu Shortcut Conflicts**: Isolated command key combinations so registering a custom hotkey containing modifier keys (e.g. `CMD`) does not trigger app command shortcuts.
- **Action Button Focus Rings**: Corrected action button height offsets to prevent selection focus rings from being clipped by the table cell boundaries.
- **Quick Add Priority**: Cleared active table highlights when closing the main menu so that pressing Enter immediately upon reopening triggers Quick Add if a valid repository is on the clipboard.
- **Quick Add Highlight & Navigation**: Enforced mutual exclusion between the repository list highlight and the Quick Add header highlight. Integrated keyboard arrow navigation (Up/Down) to seamlessly move focus between the list and the Quick Add header.

## [2.1.7] - 2026-06-19

### Added
- **API Rate Limit Tooltips**: Added a dynamic multiline tooltip to the GitHub connection status badge in Preferences, displaying current API request quotas (remaining/total), reset countdown time, and connection type.

### Fixed
- **Stuck Release Notes Context Menu**: Fixed an issue where right-clicking on the release notes body would display the system's text context menu, which would remain floating on screen and fail to dismiss when clicking outside or switching applications.

## [2.1.6] - 2026-06-19

### Added
- **Repository Description (About) in Notes**: Displays the repository description (About) between the repository name and the version pill in the Release Notes window, with automatic wrapping.
- **Dynamic Quick Add Font Size**: Quick Add text now scales with the font size setting from Preferences.

### Changed
- **Centered Tags in Notes**: The tags footer at the bottom of the Release Notes window is now horizontally centered.
- **Cards Layout Age Text Coloring**: Removed the colored dot in the Cards layout and instead colored the repository age text using the freshness color.
- **Improved Contrast & Tone Separation**: Applied `.tertiaryLabelColor` for repositories older than 90 days or when "Indicar novedades" is disabled, distinguishing the age text from the owner name prefix.
- **Optimized Refresh Process**: Removed redundant `brew update` calls after refreshes and deactivated periodic cask discovery for manual repositories (retained only on addition).

### Fixed
- **Refresh Timeout Errors**: Increased HTTP request timeout from 10s to 30s to prevent "The request timed out" failures with large repository lists under concurrent requests.
- **Sudo / Password Prompts in Installer**: Added proper interception of password/sudo prompts for packages requiring authentication during installation.
- **Empty Version Pill in Error State**: Hides the version label when a repository has an error and no version info is available, avoiding an empty or compacted pill layout in Cards view.

## [2.1.5] - 2026-06-09

### Added
- **Homebrew Tap Trust Support**: Added seamless handling for untrusted third-party taps by injecting `HOMEBREW_NO_REQUIRE_TAP_TRUST=1` in all executed subprocesses and automatically calling `brew trust --cask <cask>` prior to installation.

### Changed
- **Cell Reuse for Repository Table**: Refactored the repository popover list to use real `NSTableView` cell recycling (`reconfigure(with:)`). This significantly reduces CPU overhead, view allocations, and layout passes when scrolling lists with hundreds of repositories.

### Fixed
- **Residual Memory Leaks**: Mitigated a residual memory leak of ~6 MB/day by invalidating and recreating the `URLSession` after each refresh cycle, clearing `NSTextStorage` WebKit cache buffers, and purging `URLCache` when closing Release Notes.
- **Table Cell Blanking on Scroll**: Fixed an issue where recycled rows appeared blank by surgically removing custom size constraints while preserving internal `NSStackView` and label intrinsic constraints.
- **Release Notes Popover Float on Scroll**: Fixed a cell-reuse bug where the release notes popover would remain visible and anchor to a newly recycled row during scroll by closing it when the corresponding cell is repurposed.

## [2.1.4] - 2026-05-31

### Added
- **Keyboard Focus Navigation (`←` / `→` & `ENTER`)**: Added horizontal keyboard navigation using left/right arrows to cycle through inline action buttons (`Install/Update`, `View Notes`, `Open Repo`, `Delete Repo`) on the highlighted repository row, triggering them via `ENTER`.
- **Inline Action Shortcuts**: Documented new inline action shortcuts `CMD + B` (Install/Update), `CMD + C` (Copy URL), and `CMD + DELETE` (Delete) to instantly invoke actions on the currently selected repository.

### Changed
- **On-Demand Release Notes**: Release notes are no longer downloaded during bulk refresh cycles. The body content (HTML/Markdown) is now fetched lazily when the user opens the Release Notes window for a specific repository. With 300+ tracked repos, this eliminates ~300–900 unnecessary API calls per refresh and removes several megabytes of cached HTML from persistent memory.
- **Version-Pinned Notes**: On-demand release notes now fetch the body for the exact version displayed in the menu (via `/releases/tags/{tag}`) instead of `/releases/latest`, preventing a mismatch when a newer release exists on GitHub but the menu hasn't refreshed yet.
- **Dead Code Removal**: Removed the unused `downloadGlobalCaskMap()` function — a vestige of the legacy periodic `cask.json` catalog download that was replaced by event-driven discovery in v2.0.6.
- **Dynamic Text Scaling in Menu Header/Footer**: Fully integrated text scaling (up to 21pt) in the popover header and footer, including dynamic search field size and fully vertically centered search input text.
- **Favorites Star Layout**: Resized and adjusted the constraints of the Favorites star symbol to prevent clipping at larger font sizes.

### Fixed
- **Memory Optimization**: Disabled in-memory URL caching across all HTTP sessions (`GitHubAPI`, `URLSession.shared`). With large tracking lists, the default `URLCache` accumulated response data across refresh cycles that macOS never reclaimed, causing a progressive RAM increase over days of use.
- **Premature Refresh on Interval Change**: Reducing the refresh interval in Preferences (e.g. from 2h to 1h) no longer triggers an unintended immediate refresh when the elapsed time since the last refresh exceeds the new interval. The countdown now resets cleanly from the moment of change.
- **Duplicate OAuth Window**: Clicking the "Connect" button in Preferences while an OAuth authentication window is already open now brings the existing window to the front instead of spawning a duplicate.
- **Keyboard Delete Confirmation**: Resolved a bug where the delete confirmation (second `Enter` press) could not be triggered via the keyboard due to action buttons filtering by alpha value.
- **Stale Keyboard Outlines**: Fixed a bug where the focused button outline (blue ring) would persist after changing rows during the 2-second delete confirmation period.
- **Stale Keyboard Focus under Mouse**: Cleared active inline action button keyboard focus when highlighting rows with the mouse.
- **Delete Confirmation Reset on Navigation**: Canceling the inline delete confirmation immediately upon row unhighlight (by mouse or keyboard) rather than waiting for the 2-second timer to expire.

## [2.1.3] - 2026-05-30

### Added
- **Surgical UI Updates**: Implemented granular row updates for repository favorites and real-time age labels. Changes are now reflected instantly in the data source, ensuring visual persistence even when scrolling through large lists with recycled rows.
- **Interactive Tag Filtering**: Enhanced the "Release Notes" window by making footer tags clickable. Selecting a tag now automatically filters the main repository list, providing a fluid search experience.
- **Quick Add Status Feedback**: Introduced a vibrant orange color and semibold weight for the "Adding..." status in the header, providing clear visual differentiation from the static "Ready to add" state.
- **Search Shortcut**: Implemented `CMD + F` to instantly focus the search field when the main menu is open, improving keyboard-driven navigation.

### Changed
- **Intelligent Scroll Preservation**: Refactored the menu rebuild engine to capture and restore the user's scroll position during background updates, deletions, and undos. This eliminates jarring view jumps and provides a rock-solid navigation experience.
- **Centralized Window Management**: Migrated the Release Notes window dimensions and layout to a constant-driven system with dynamic content scaling, ensuring a clean appearance across all window sizes.
- **Native Window Coordination**: Streamlined the UI architecture by transitioning to a fully native `NSPopover` lifecycle and implementing an exclusion system that ensures only one focused window is open at a time.

### Fixed
- **Input Field State Persistence**: Resolved a persistent UI bug in the "Add Repository" dialog where long strings would cause the placeholder and cursor to become off-center. The window now resets to a 100% fresh state on every opening.
- **Config-UI Sync**: Fixed a latency issue where the footer's refresh tooltip didn't update immediately after changing the refresh interval in Preferences.
- **Optical UI Alignment**: Corrected a subtle vertical misalignment in header elements and resolved a "stepped" visual glitch in the Settings popover anchoring.
- **Freshness Reliability**: Simplified the "new update" indicator logic to be exclusively triggered by visual visibility upon closing the menu, eliminating accidental dismissals.
- **Tag Search Injection**: Resolved a filtering bug where prepending the "#" symbol to tag-based searches made the filter ineffective.

## [2.1.2] - 2026-05-06

### Added
- **Undo Delete**: Implemented a global `CMD+Z` shortcut to instantly undo the last repository deletion, complete with cache restoration and zero API latency.
- **Copy Repository URL**: Added `CMD+C` shortcut to quickly copy the GitHub URL of the currently selected repository directly to the clipboard.
- **Performance Optimization**: Implemented a high-performance sorting algorithm using pre-calculated keys (Schwartzian transform) to eliminate redundant date parsing, resulting in significantly faster search filtering for large repository lists (200+).

### Changed
- **Intuitive Shortcuts**: Remapped the "About" window shortcut to `CMD+M` (for Mino) and the "Release Notes" shortcut to `CMD+I` (for Info) to better align with native macOS application conventions.
- **UI Architecture**: Relocated the Settings button to the Header and the Refresh button to the Footer to ensure consistent popover anchoring and eliminate vertical layout jumps during menu resizing.
- **Interface Harmonization**: Standardized the visual materials of the "Add Repository" and "About" windows by utilizing native system vibrancy, matching the premium aesthetics of the Preferences and Notes popovers.

### Fixed
- **Tooltip Refresh**: Resolved an issue where the "Refresh" button tooltip failed to update its age indicator due to the button relocation and view hierarchy traversal changes.
- **Visual Stability**: Resolved "ghost hover" artifacts where buttons remained highlighted after the menu resized or moved away from a stationary mouse.
- **Duplicate Prevention**: Fixed a critical race condition that could cause a fatal crash if a user manually added a repository and simultaneously triggered an undo action.
- **Case-Insensitive Configs**: Enhanced all repository existence checks to be completely case-insensitive, preventing conflicting configurations.
- **Interaction Fluidity**: Resolved a UI toggle bug in the Settings button and implemented asynchronous execution for popover triggers to ensure perfectly smooth animations.
- **Architecture Cleanup**: Removed dead code, vestigial `NSMenuDelegate` conformances, and renamed misleading legacy variables (`menuIsOpen` to `popoverIsOpen`) to ensure a perfectly clean `NSPopover` codebase.

## [2.1.1] - 2026-05-04

### Added
- **"Action Pill" Redesign**: Introduced a minimalist, stable, fixed-size UI for adding repositories, featuring the "Watchful Eye" with interactive breathing and error animations.
- **Zero-Prefix Smart Detection**: Mino now intelligently distinguishes between GitHub repositories (owner/repo) and Homebrew casks (standalone name) automatically. No more `brew:` prefix required.
- **Global Keyboard Shortcuts**: Restored standard macOS shortcuts (`CMD+,` for Settings, `CMD+I` for About, `CMD+N` for Add Repo) and implemented a robust list navigation system (`Arrows`, `Return`, `CMD+B`, `CMD+L`, `CMD+Backspace`).

### Changed
- **Unified Settings UI**: Re-engineered the Preferences window with a master design system featuring minimalist section titles, pill-style status badges, and a dense vertical hierarchy for a more professional "Control Center" feel.
- **Respectful Clipboard Automation**: The clipboard auto-fill now only triggers if the input field is empty, prioritizing user intent over automation.
- **Premium About Experience**: Redesigned the "About" window with a glassmorphism background, improved hierarchical equilibrium, and consolidated version info.
- **Localized Placeholders**: The repository input now features a localized placeholder ("owner/repo or cask") across 11 supported languages.
- **Simplified Controls**: Removed the redundant "New Indicator" checkbox in favor of a zero-value disable logic on the stepper.
- **Refined GitHub Status**: Improved account connection feedback with an integrated status pill and a more intuitive "Disconnect" flow.

### Fixed
- **Typography Rhythm**: Resolved excessive line breaks after lists in the Release Notes window by transitioning from manual HTML injection to native `NSParagraphStyle` spacing.
- **Quick Add Feedback Loop**: Fixed a race condition ensuring the "Adding..." message remains visible and centered until the operation completes.
- **UI Stability**: Fixed a bug where changing the menu layout would accidentally disable the update indicator controls.

## [2.1.0] - 2026-05-03

### Added
- **High-Performance Virtualized List:** Completely replaced the static menu stack with a virtualized `NSTableView` architecture. Mino now handles hundreds of repositories with 60 FPS scrolling and near-zero memory growth.
- **Instant Launch Experience:** Heavy initialization tasks and initial refreshes have been deferred to background processes, allowing the menu bar icon to appear and respond instantly upon application launch.
- **Intelligent Tag Cloud Resizing:** The search interface now dynamically calculates and adjusts the menu height to fit the tag cloud perfectly, ensuring zero wasted space or cut-off content.

### Changed
- **Zero-Margin Design System:** Implemented a master `NSStackView` architecture with absolute zero spacing and a "plain" table style to eliminate legacy margins and gaps between the header, list, and footer.
- **Optimized Disk Persistency:** Re-engineered the refresh coordinator to perform batch updates to the configuration file, drastically reducing disk I/O during large repository updates.
- **Refined Search UX:** The search field now maintains its focus more reliably, and the "No Results" view has been integrated into the main layout stack for a more fluid transition.

### Fixed
- **Startup Latency:** Resolved a critical 15-second hang at launch caused by synchronous view rendering.
- **Layout Inconsistencies:** Fixed several edge cases where the popover would fail to shrink correctly after clearing a search or deleting the last repository.
- **Scrolling Obstructions:** Removed incorrect constraints that were preventing smooth vertical scrolling in large lists.

## [2.0.0] - 2026-05-02

### Changed
- **NSPopover Architecture:** The entire menu interface and all secondary windows (Settings, About, Add Repository, and Release Notes) have been rebuilt using a modern, crystalline `NSPopover` architecture. This provides a fluid, unified macOS experience without external floating windows.
- **Dynamic & Responsive UI:** Windows now auto-calculate their dimensions using `fittingSize`. Both the "Add Repository" and "About" panels have been compacted to eliminate wasted space, ensuring a "pill-like" and non-intrusive appearance.
- **Interactive Visual Feedback:** Added a new "Watchful Eye" interaction for the Add Repo panel, featuring a peaceful breathing animation and a reactive "ouch" state (symbol change + shake) upon dismissal.
- **Pill-Style Visual Language:** Introduced a new design system based on colored "pills" for metadata (versions, tags, and app info), providing a cleaner and more professional aesthetic.
- **Modernized Settings:** Replaced system alert sheets with non-blocking, inline confirmation states and auto-reset timers.
- **Enhanced Focus Management:** Re-engineered the window focus logic to ensure the menu always dismisses correctly when clicking outside, even after displaying high-level HUD alerts.
- **Maintenance & Stability:** Consolidated logic into specialized ViewControllers and removed legacy window controllers, reducing codebase complexity and improving build cleanliness.
- **Granular Error Feedback:** Added specific handling for GitHub API rate limits (429) and permission errors (403).

## [1.5.7] - 2026-04-28

### Added
- **Frictionless Deletion:** Deleting a repository from the menu is now instantaneous and inline. This removes the intrusive modal confirmation dialog while maintaining safety through a deliberate two-click interaction pattern.

### Changed
- **Under-the-Hood:** Conducted a major architectural refactor, decomposing the main application delegate into specialized coordinators to improve code maintainability.
- **Code Optimization:** Centralized and DRYed up the UI layout engine and repository data cleanup logic, reducing boilerplate and improving performance.

## [1.5.6] - 2026-04-21

### Added
- **Dynamic Text Size Selector:** Replaced the binary "Compact Mode" toggle with a flexible text size picker (10pt–16pt) that scales the entire menu UI proportionally.
- **Visual Symmetry Refinement:** Perfectly aligned the header icons (Refresh/Quick Add) with footer buttons (Preferences) on a shared vertical axis (30pt).
- **Quick Add Iconography:** Added a dynamic `arrow.right` symbol to the Quick Add interface for clearer action feedback.
- **Scalable Empty State:** Implemented `EmptyMenuPlaceholderView`, a custom centered placeholder that respects the user's preferred text size.
- **Universal Accessibility Scaling:** Extended font scaling to the Release Notes window and the search Tag Cloud.
- **Justified Tag Cloud Layout:** Re-engineered the tag suggestion interface with a fluid, justified flow layout.
- **Smart Search Feedback:** Implemented a mutually exclusive search state (No results vs. Tag Cloud).

### Fixed
- **Time Format Pluralization:** Restored the universal abbreviated time format (e.g. `1h 15min`) in tooltips, fixing pluralization errors across all languages.
- **Search UI Stability:** Fixed layout glitches where search messages would wrap into multiple lines; enforced 400pt minimum width.
- **Quick Add Stability:** Fixed 'ghost' visibility bugs and implemented middle-truncation for extremely long repository names.
- **Legacy Cleanup:** Fully removed the deprecated "isCompactMode" logic.

## [1.5.5] - 2026-04-14

### Added
- **Hybrid Refresh Model (Burst Mode):** Combined the best of both worlds—Mino now prioritizes your most critical repositories (Favorites first, then new additions) but lets the macOS native network stack manage the concurrency queue. This restores the "instantaneous" feel for large lists while maintaining a smart update order.
- **High-Performance Sorting:** Optimized the list preparation logic for users with large collections (200+ repositories). By switching to a hash-map based sorting algorithm (O(N) lookup), the refresh operation now starts instantly with zero UI lag.
- **Centralized UI Design System:** Migrated all hardcoded UI dimensions, timings, and typography rules into a unified constants architecture. This enables a consistent scale across all menu layouts and simplifies future aesthetic adjustments (e.g. global font scaling).
- **Instant Account Disconnection:** Optimized the GitHub logout process by removing redundant UI reconstructions. Disconnecting an account is now immediate and zero-cost, as the existing menu cache remains valid.

### Changed
- **Relative Typography Scaling:** All text elements in the menu now derive their size from a single base font constant (`menuBaseFontSize`), ensuring perfect proportions regardless of layout density or mode.
- **Unified Menu Width Logic:** Standardized minimum (320pt) and target (400pt) widths across the search, header, and content views to prevent layout flicker during rapid interactions.

## [1.5.4] - 2026-04-14

### Added
- **Error Indicator in Menu:** All three menu layouts (Columns, Cards, Tags) now display a red warning triangle (SF Symbol) before the repository name when a network or API error occurs, replacing or complementing the freshness dot. The triangle is sized to match the dot slot (12pt) for perfect alignment across all rows.
- **Cached Data on Error:** When a repository enters an error state, its last known version is preserved and displayed in a subdued style (plain secondary-color text) alongside the error indicator, making it clear the data is historical but still available.
- **Errors Sorted to Bottom:** Repositories in an error state are always pushed to the end of the list, regardless of the active sort order (name or date), preventing alignment disruptions in the healthy portion of the list.
- **Refresh Tooltip with Minutes:** The Refresh button tooltip now shows hours *and* minutes when more than one hour remains until the next automatic update (e.g. "Actualizar (3 horas, 17 min)").
- **HTTP 429 Localization:** Specialized localization for "Too Many Requests" (429) across all 11 supported languages, replacing the generic technical error with a descriptive, user-friendly message.

### Changed
- **Preferences Footer:** The author and version string moves to the footer of the Preferences window; the app icon and name remain in the header.
- **OAuth UI Redesign:** The GitHub OAuth connection flow now renders inside a styled card (NSBox) with centered layout, softer typography, and smooth animated window resizing when the panel appears or dismisses.
- **No Refresh on Token Deletion:** Disconnecting a GitHub account no longer triggers an immediate full re-fetch (which would exhaust the unauthenticated rate limit of 60 req/hr). The menu is redrawn using the existing cache instead.
- **Smarter Commit Fallback:** When a repository previously had a release version cached and the unauthenticated API returns a 404, Mino no longer falls back to the commit SHA. The 404 is treated as a false negative (common for org repos without a token) and the existing cache is preserved.

### Fixed
- **API Error Ghost Highlights:** Resolved a visual glitch where repositories would unexpectedly light up as "newly updated" following a temporary network lapse or GitHub API rate limit error.
- **Resilient Memory Cache:** When the API fails, existing `RepoInfo` (version, date, body) is preserved in memory. Only the `error` field is updated, preventing false-positive "new release" highlights upon recovery.
- **Ghost Pill in Tags Layout:** Fixed an invisible empty oval appearing in the Tags layout for error-state repositories with no cached version, caused by stale `drawsBackground`/`backgroundColor` state on the reused shared label.
- **Cached Version Not Displaying:** Fixed a double-write bug where a second `if errorMessage != nil` block inside the stack-building code was silently clearing the version string that had just been configured in the block above it.

## [1.5.3] - 2026-04-11

### Added
- **API Error Localization:** Network errors and warnings natively surfaced from the GitHub architecture ("Repository not found", "API Rate Limit exceeded") are now completely localized across all 11 supported languages. Messages are correctly parameterized for dynamic HTTP status codes and strict punctuation has been eliminated for a cleaner aesthetic.

### Changed
- **Native macOS Modal Sheets:** Promoted the embedded generic `NSAlert` confirmation panels in Preferences (e.g. Delete GitHub Token) to true macOS interactive sheets via `beginSheetModal`. These natively darken the parent window and slide down structurally from the title bar, locking focus gracefully as expected in AppKit.
- **UI Legacy Cleanup:** Pruned deprecated floating Window and Alert overlays across `UIHandlers.swift` tracking back to version 1.2.0, streamlining the central handler exclusively for global non-anchored commands.

### Fixed
- **Homebrew Discovery Deadlock:** Rewrote the background `Process` execution pipeline within `HomebrewManager` to read pipeline payloads concurrently before enforcing the `waitUntilExit` event loop. This completely eradicates a native macOS 64KB pipe-buffer overflow deadlock that would freeze the "Add Repository" UI state (causing an infinite "Añadiendo repo..." bug) whenever an ambiguously-named repository (like "CapSoftware/Cap") triggered a massively verbose Cask lookup payload.
- **Apple Silicon Fatal Crashes:** Instated an explicit `codesign --sign - --force --deep` post-compilation procedure directly into the `build.sh` pipeline exactly prior to payload zipping. By explicitly restoring ad-hoc integrity hashes uniquely into the finalized bundles after performing `lipo` architectural extraction, M-series Macs will no longer execute Mino with a native `Killed: 9` termination crash upon launch.

## [1.5.2] - 2026-04-07

### Added
- **Favorites (★):** Right-click any repository row to instantly toggle it as a favorite. A gold ★ appears after the release age (Columns, Cards) or after the version pill (Tags) — always reserving its space so column alignment is never disturbed. Favorite state persists in config and toggles in-place with a 150ms fade animation, keeping the menu open the whole time.

### Changed
- **Menu Layouts Redesigned (4 → 3):** The "Hybrid" layout has been retired and its best feature — the freshness color dot — has been absorbed into the other two row-based layouts:
  - **Columns & Cards:** When *Indicar novedades* is enabled, a small ● appears before the repository name, colored by release freshness (🟢 recent / 🟠 aging / ⚫ old). When disabled, the row reverts to plain text with no indicator.
  - **Tags:** The version pill is now dynamic — a fixed blue when the indicator is OFF, and freshness-colored when ON. All three layouts share the same Preferences checkbox uniformly (no more forced-on state for Tags).
- **✦ Indicator Retired:** The four-pointed sparkle symbol has been removed from all layouts. The colored dot replaces it in Columns/Cards; the ★ exclusively denotes Favorites.
- **Event-Driven Homebrew Cask Discovery:** Removed the heavy periodic download of the global `cask.json` catalog (triggered on launch and every 24 h). Discovery now fires reactively — only when a `manual` repository receives a real version update — using local `brew search`/`brew info` calls. Startup time and network traffic reduced significantly for large tracking lists.

### Fixed
- **Automatic Layout Migration:** Users who had "Hybrid" selected in their preferences are automatically and silently migrated to "Columns" on the next launch — no data loss, no user action required.
- **Tags Layout Preferences:** Corrected the *Indicar novedades* checkbox and stepper, which were previously stuck in a disabled state when the Tags layout was active.

## [1.5.1] - 2026-04-05


### Fixed
- **Sticky Button Hover State:** Resolved a visual glitch where inline action buttons (Install, Notes, Open Releases, Delete) and header/footer controls (Refresh, Add, Preferences, Quit) would remain stuck in their highlighted appearance the next time the menu was opened. The root cause was that macOS never delivers the `mouseExited` event when a click dismisses the menu mid-hover. A defensive `resetHoverState()` method now forcefully clears hover visuals whenever a button fades out of view, guaranteeing a perfectly clean state on every menu open.

## [1.5.0] - 2026-04-02

### Added
- **Omni-Search Interface:** A unified search bar that filters both repository names and tags seamlessly, providing a single source of truth for discovery.
- **Intelligent Tag Cloud:** Automatic discovery of the 25 most popular tags across the library, displayed as interactive suggestions when no search results are found.
- **Resilient Tag Cloud Layout:** Fixed a coordinate system inversion bug (`FlippedView`) that caused tags to be rendered from bottom-to-top.
- **Real-Time Tag Synchronization:** The suggestion cloud now updates instantly when repositories are added or removed, ensuring search suggestions remain perfectly in sync with the library state.
- **Zero-Configuration Discovery:** Automatic backfilling of repository topics via GitHub API for legacy or unconfigured repositories, enabling instant tag searching without manual effort.
- **400pt Layout Unification:** Established a robust 400pt minimum width baseline across all menu modes (Cards, Hybrid, Columns) to ensure a spacious and consistent visual experience for the search interface.
- **Deterministic Tag Sorting:** Implemented a dual-key sort (Frequency descending, Alphabetical ascending) to prevent random reordering of suggestion labels when frequencies match.
- **Tag Cache Optimization:** Throttled tag indexing for large collections (200+ repos) to prevent UI flickering and redundant CPU usage during background updates.
- **Smart Menu Persistence:** Eliminated redundant menu reconstructions when closing the menu. The application now perfectly preserves the "seen" status of repositories using in-memory view persistence, ensuring zero CPU cost for simple browsing sessions.
- **Continuous Age Updates:** Repository "age" labels (e.g., "59m" → "1h") now dynamically update in real-time every minute synchronously in the background. The timestamps are always perfectly up-to-date the exact millisecond the menu is opened.
- **Memory Overhaul:** Destroyed a significant source of memory churn by migrating to a static shared `ISO8601DateFormatter`. This single architectural patch instantly eradicates 160+ heavy object allocations per minute related to continuous time calculation updates.
- **Settings Optimization:** Prevented an expensive, full-scale menu reconstruction from firing unnecessarily every time the user adjusted the "Refresh Interval" slider in Preferences. The UI now relies entirely on the optimized background tick to reflect these temporal changes natively.
- **Double-Hashtag Normalization:** Fixed a redundant rendering issue where repositories with existing hashtags in their topics would display as `##tag` in the suggestion cloud.
- **Layout Stabilization:** Resolved the "1-line wrap" bug by prioritizing calculated target widths (400pt+) over AppKit's intermediate rendering reports during the first render frame.

## [1.4.9] - 2026-03-29

### Added
- **Performance Overhaul:** Optimized the application's underlying architecture to eliminate unnecessary background CPU and disk usage, particularly for large repository lists (160+ repos).
- **Smart Menu Reconstruction:** Refined the pre-rendering system to skip the entire menu rebuild process when closing the menu if no repos were hovered or read, ensuring zero-cost closures.
- **Preferences UI Modernization:** Replaced inconsistent switches with a clean, macOS-standard checklist for menu settings.
- **Aesthetic Refinement:** Justified numerical steppers and restored the 'Start at Login' master switch for better visual balance and hierarchy.
- **Smarter Tooltips:** Error messages in the menu now show descriptive failure reasons without redundant repository names.
- **UI Polish:** Refined the "Add Repository" success animation to be more subtle and consistent with the app's dynamic theme.

## [1.4.8] - 2026-03-28

### Added
- **Performance Overhaul:** Major optimization of the application's underlying architecture to eliminate unnecessary background CPU and disk usage.
- **Smart Menu Reconstruction:** Implemented a pre-rendering system that only rebuilds the menu UI when data actually changes, ensuring the menu opens instantly while staying idle when closed.
- **Optimized Background Timers:** The countdown timer now skips expensive UI reconstruction while the menu is closed, drastically reducing battery impact.
- **High-Performance Quick Add:** Optimized clipboard monitoring using `changeCount` tracking and regular expression caching. This prevents CPU spikes even when large amounts of text are copied to the system pasteboard.
- **Fluid Preferences Interaction:** Added a debouncing mechanism to the Settings window controls. Interactions with steppers, sliders, and switches are now perfectly smooth, deferring heavy rebuild operations until the user pauses.

### Fixed
- **Empty Release Notes Fallback:** Mino now mirrors GitHub's own web behavior when a release is published without a description body. If the release `body` is `null` or empty, the app automatically resolves the tag reference, dereferencing both lightweight and annotated tags, and displays the underlying commit message as the release notes content. Repositories like `nataliarsand/readdown` v1.8 now correctly render their full changelog instead of showing a blank window.

## [1.4.7] - 2026-03-27

### Changed
- **Grouped Preferences Design:** Rebuilt the Settings window layout from the ground up. All options are now neatly framed inside four logically grouped, borderless `NSBox` cards featuring native iOS-style translucent backgrounds and rounded paddings, retiring the legacy horizontal line separators.
- **Iconographic UI:** Upgraded all text-heavy segmented controls in the Preferences panel to use crisp, localized SF Symbols (e.g. `clock` for Date Sort, `square.grid.2x2` for Card Layout), making the interface instantly readable regardless of the active language.
- **Text Safety Anchors:** Implemented dynamic text truncation (`.byTruncatingTail`) on all variable-length localized settings labels. Expanded the base window width to 480pt to comfortably display verbose translations without crushing the trailing switches and buttons.

### Fixed
- **Flaky Save Interactions:** Re-engineered continuous background saves for all numeric interactions (`NSSlider`, `NSStepper`) using a 0.5s `DispatchWorkItem` debounce. Configurations now safely and flawlessly commit to disk the exact moment the user lifts their hand off the mouse, completely bypassing historical AppKit tracking loop drops.

## [1.4.6] - 2026-03-22

### Changed
- **Menu Aesthetics:** Centered the search field text for a more balanced look.
- **Repository Count UI:** Moved the repository count label from the bottom of the Preferences window to the footer of the main menu, neatly centered between the "Preferences" and "Quit" buttons.
- **Translations:** Shortened the repository count label across all supported languages (e.g. from "Vigilando 119 repositorios" to "119 repositorios") to prevent text truncation in the newly constrained menu footer space.
- **Preferences Polish:** Reduced the height of the Preferences window by 40 points to eliminate the white space left by the relocated repository count label.
- **Repo Typographic Hierarchy:** When viewing tracked repositories, the repository's owner handle is now rendered in a cleanly dimmed, regular-weight font to naturally recede from the bold repository name, dramatically improving scannability.
- **Empty Search State:** Searching for a repository that produces zero matches now presents a sleek, centered "eye.slash" icon in striking red to instantly confirm the filtered state.

### Fixed
- **Release Notes HTML Spacing:** Re-engineered the Markdown-to-HTML interpreter to systematically inject blank lines before block elements. Repositories using custom markdown paragraphs, nested lists, or bold-headers will now render with perfect vertical symmetry natively in macOS.

## [1.4.5] - 2026-03-18

### Changed
- **Header Aesthetics:** Increased the menu header height from 26pt to 32pt. This flawlessly aligns the hover background geometry of the Header Action Buttons (Refresh/Add) with the Footer Buttons (Preferences/Quit), resolving an optical squash illusion and yielding a perfectly symmetrical interface.
- **Button Brightness:** Gently increased the hover opacity of all inline `MenuActionButton` elements from 15% to 20% to drastically improve visual contrast and tactile feedback.

### Fixed
- **Phantom Red Dot:** Fixed a persistent state bug where the unread notification pulse remained active if background updates successfully resolved *while* the user was actively holding the menu open. The system now executes a strict `clearUnreadPulse()` synchronization upon closing the menu, guaranteeing the red dot remains tightly coupled to what the user implicitly consumed on screen.

## [1.4.4] - 2026-03-14

### Fixed
- **Quick Add UI:** Solved a regression where long repository names would abnormally widen the menu.
- **Improved Truncation:** The Quick Add header now correctly truncates long names in the middle, matching the repository list behavior.
- **Visual Consistency:** Standardized the header font size (11pt) and aligned control buttons (-18pt trailing) to match the main interface perfectly.
- **Luminance Balance:** Adjusted the "+" icon's normal state color to match the subtle tone of other control icons (Refresh, Quit, Preferences).

## [1.4.3] - 2026-03-14

### Added
- **Stealth Search (Final):** The search field is now always present in the header and automatically receives focus when opening the menu for instant typing.
- **Content-Driven Opacity:** The search field remains subtly semitransparent (25% opacity) even with focus to maintain a clean look. It transitions to 100% opacity instantly as soon as the first character is entered.
- **UI Simplification:** Permanently removed the "Show Search" preference as the new always-available design makes it redundant.

### Fixed
- **Interaction Robustness:** Eliminated an issue where the search field would gain focus but remain opaque, and fixed hover interference from the repository list.
- **Translation Cleanup:** Removed obsolete search-related labels in all 11 supported languages.
## [1.4.1] - 2026-03-13

### Changed
- **Search UI Simplification:** Removed the `CMD + F` shortcut to prevent accidental menu closures. The search toggle has been renamed to "Show Search" and moved under the "Start at Login" option in Preferences for better accessibility.
- **Status Indicator Decoupling:** The red dot notification is now independent of repository highlighting. Opening the menu clears the red dot immediately, while repository highlights persist until explicitly hovered, ensuring a less intrusive notification experience.
- **Refresh Tooltip Stability:** Optimized the refresh button tooltip to only update when the time actually changes, improving stability on macOS. Restored the classic ellipses to the "Refreshing..." status.

### Fixed
- **New Repo Notification:** Guaranteed that adding a new repository correctly triggers the red notification pulse immediately.
- **Notification State Cleanup:** Synchronized the notification state to wipe memory of deleted repositories, preventing phantom notifications if a repo is re-added.

## [1.4.0] - 2026-03-13

### Added
- **Integrated Header Search:** The dedicated search row has been retired in favor of a sleek, centered search field (30% width) integrated directly into the menu header between action icons.
- **Dynamic Tooltip Tracker:** The refresh countdown text is now hidden by default to maximize aesthetics, accessible instantly via a native hover tooltip on the refresh icon.
- **Horizontal Symmetry (18pt):** Unified the entire interface to a strict 18pt horizontal margin. All primary controls (Refresh, Add, Search, Preferences, and Quit) now align perfectly with repository list items for a professional, native feel.
- **Header Highlight Polish:** Converted the refresh icon into a native `MenuActionButton`, enabling the same subtle, high-quality hover background highlighting found on other menu actions.
- **Improved Tooltip Support:** Added intelligent hover tooltips for repository names that are too long for the menu width, ensuring full visibility without breaking the layout.

### Changed
- **Unified Confirmation Animations:** Synchronized the "Add Repository" success feedback; the menu icon and the floating window now both perform the same signature green `.bounce` SF Symbol effect.
- **Keyboard Robustness:** Rewrote the shortcut handler to be significantly more resilient. `CMD + ,` is now bulletproof, and common accidental keystrokes (like `CMD+Q` or `CMD+N`) no longer cause the menu to close unexpectedly.

### Fixed
- **Quick Add Race Condition:** Guaranteed that newly added repositories correctly display their red notification dot even if a background refresh occurs while the menu is actively held open.
- **Translation Consistency:** Refined Portuguese, German, and French strings to ensure "Quick Add" headers and live progress states match the new compact UI.

## [1.3.9] - 2026-03-10

### Added
- **Dynamic Action Status:** When a repository is being added via the Quick Add mechanism or the Hub, the menu header instantly transforms to display an "Añadiendo {dueño}/{repo}..." progress state to provide real-time feedback over slow network connections before seamlessly updating the UI.

### Fixed
- **Phantom Indicator Bug:** Overhauled the `NSMenu` lifecycle handling to guarantee the Red Notification "Iris" remains organically synchronized with the user's focus. The 'visto' state is now strictly enforced only upon *closing* the menubar, meaning newly-added repositories are accurately decorated with the red notification dot until explicitly dismissed.
- **State Purge on Deletion:** Eliminating a repository now synchronously wipes its lingering "last-seen" memory state, preventing bugs where re-adding a previously deleted repository would bypass the notification dot entirely.
- **Dangling Release Notes:** Solved a visual glitch where the floating Release Notes window remained open after its associated repository was forcefully deleted from the main menu list.
- **Foreign Cask Resilience:** Greatly enhanced the exception handling for Homebrew Casks sourced from third-party TAPs (custom external repositories). Mino now cleanly intercepts the `404` errors returned by the public `formulae.brew.sh` API instead of crashing the URLSession parser natively.

## [1.3.8] - 2026-03-08

### Added
- **Global Localization Expansion:** Mino is now natively accessible to hundreds of millions of new users with full UI translation support for **Mandarin Chinese**, **Hindi**, **Arabic**, **Russian**, and **Japanese**. The application automatically detects and adopts your Mac's primary system language natively.

## [1.3.7] - Density & Hue Expansion - 2026-03-06

### Added
- **Compact Mode:** Transitioned the Easter Egg Density logic into a designated `NSSwitch` UI component in the `SettingsWindowController.swift`. Users can now explicitly toggle extreme repository density (shrinking rows from 22pt to 16pt), translating the label natively across all 6 supported languages.
- **Color Palette Expansion:** Expanded the curated list of colors in `GenerateIcon.swift` from 12 static colors to over 20 neon-themed, distinct colors (e.g. Cyberpunk Yellow, Crimson Red) to dramatically lower the odds of visually identical sequential builds.

### Fixed
- **Universal App Icon Color Sync:** Fixed a compilation desync in `build.sh` where `swift GenerateIcon.swift` generated three separate random colors for `Intel`, `Silicon`, and `Universal` builds. Decoupled the generation logic upstream so exactly *one* `AppIcon.icns` and exactly *one* `GeneratedColor.swift` property are shared universally before generating the macOS file structures.

## [1.3.6] - Panther Hotfix - 2026-03-05

### Fixed
- **Architectural Memory Leak:** Completely eliminated the severe RAM and CPU spikes introduced in v1.3.5 when interacting with the "Add Repository" window. The dynamic UI color synchronization has been re-engineered from a heavy runtime image processor into a zero-cost build-time code injection. Rendering the tint colors now consumes 0.0% CPU and RAM.

## [1.3.5] - Lynx - 2026-03-05

### Added
- **Intelligent Homebrew Cask Updates:** The top-level menu refresh interval now silently runs `brew update` in a background thread if it detects that any of your tracked repositories with an installed Homebrew Cask have released a new version on GitHub. This effectively eliminates the "Cask Not Found" errors when users immediately try to update right after a new release drops.
- **Dynamic Personality Colors:** Abandoned the static blue system color. The app now compiles its icon natively during `build.sh` by randomly selecting from a curated palette of vibrant colors (Electric Pink, Toxic Green, Neon Turquoise, etc.). Each compilation generates a visually unique Mino. 
- **UI Color Synchronization:** The animated SF Symbol "Eye" floating inside the "Add Repository" window now dynamically scans the generated application bundle at runtime and synchronizes its own tint color to seamlessly match the randomly generated App Icon.

### Changed
- **Animation Polish:** Removed duplicate scale animation triggers from the menu bar icon when interacting with certain action buttons. The visual confirmation is now a singular, precise pulse.
- **Code Optimization:** Conducted a comprehensive cleanup of dead code, specifically targeting legacy `showAbout` methods and pruning 11 orphaned localization keys from the translation mapping file.

### Fixed
- **Menu Row UI Flashing:** Completely removed the visual stammer and flash of inline tracking icons that occurred at the very instant a user clicked to open the menu while the width was dynamically calculated. State transitions for hovering are now suspended securely until the view is fully rendered on screen.

## [1.3.4] - Argos Hotfix - 2026-03-03
### Fixed
- **Pure Stealth Mode:** Removed experimental `NSApp` activation policies that were causing Mino's icon to temporarily pop into the macOS Dock when opening windows like Settings or Add Repository. Mino is now perfectly invisible in the Dock again while retaining the WindowServer fix from 1.3.3.

## [1.3.3] - Argos - 2026-03-03

### Fixed
- **The "Stuck Dock" WindowServer Anomaly:** Successfully identified and patched a complex, framework-level bug introduced in version 1.0.0 where Mino's custom interface abruptly hijacked the macOS menu tracking loop. By meticulously yielding the main thread and deferring UI actions until after the native `menuDidClose` event organically completes, macOS WindowServer can finally reclaim proper edge-detection, guaranteeing the Dock's auto-hide mechanism remains flawless.

## [1.3.2] - 2026-03-02
### Added
- **Multi-Hunt Repository Hub:** The "Add Repository" window now functions as a persistent, `.floating` background-aware targeting hub. It actively monitors your clipboard while you browse Safari, seamlessly queuing sequential GitHub URLs for one-click ingestion without dismissing the window. 
- **Zarpazo Interaction:** Successfully added repositories trigger a native, animated "cat swipe" (`pawprint`) visual confirmation to provide satisfying tactile feedback.
- **Pluralized Tooltips:** Semantic updates across English and Spanish localized files to reflect sequential addition capabilities ("Add Repositories...").

### Changed
- **Modern Segmented UI:** Stripped the legacy radio buttons and instructional text from the Add Repository window in favor of a clean, highly compact `NSSegmentedControl` layout.
- **Expanded Interaction Targets:** Dramatically increased the clickable surface area (`intrinsicContentSize` override to 26x26) for inline hover actions (Install, Delete, Notes) in the repository menu, removing frustrating dead zones and making them immensely easier to trigger.

## [1.3.1] - 2026-03-02
### Fixed
- **Unread Status Syncing**: Relocated the background "Last Seen" chronometer trigger from the menu-open event to the menu-close event, guaranteeing that any active asynchronous background fetches that complete while the menu is visually held open will be correctly stamped as "read", eliminating phantom red indicator dots.
- **Installing Notification Persistence**: Abolished the strict 3.0-second fade-out timer on the "Installing Cask" HUD Notification. The processing indicator now persists indefinitely directly on screen throughout lengthy Homebrew auto-updates, remaining visible until the explicit completion-callback overrides the display with the final success panel.
- **Singleton Window Loophole**: Stripped the `.miniaturizable` style flag from all native popup interfaces (Preferences, Release Notes). This surgically disables the macOS Dock minimize feature, eliminating a loophole where users could evade the strict "Only one floating window allowed" application constraint by hiding active UI elements in their Dock.

## [1.3.0] - Ojo - 2026-03-01
### Added
- **Dynamic SF Symbol Icon**: Removed the static `icon.png` asset from the repository. Mino now programmatically compiles its own `AppIcon.icns` bundle directly from the native `eye.fill` SF Symbol upon every local build.
- **Native WebKit Renderer:** Migrated the Release Notes window from a simple Markdown string parser to a complete HTML WebKit bridge. Mino now securely requests pre-compiled `application/vnd.github.html+json` markup from GitHub's servers to flawlessly render complex lists, nested formatting, explicit image dimensions, and text alignments verbatim.
- **Glass Vibrancy Interfaces:** Add Repo and Preferences windows now employ native, system-adaptive `NSVisualEffectView` popover materials, blending seamlessly with dynamic macOS desktop backgrounds and respecting system accessibility contrast settings.
### Fixed
- **HUD Animating Freeze:** Fixed a critical RunLoop collision where opening the top menu bar paused macOS main-thread timers, permanently freezing the HUD success panel on the screen. The custom timer now safely executes on `.common` modes across event blockages.
- **Weak Regex Parser:** Rewrote the Quick Add algorithm using a strict inclusion array (`[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+`) to prevent the capture of typographic curly-quotes and extraneous punctuation marks from sentence boundaries.

## [1.2.5] - Hunter - 2026-03-01
### Added
- **Hybrid Quick Add System**: Dramatically sped up the repository addition process. If you have a valid, untracked GitHub URL in your clipboard, Mino will now transform the top "Refresh" menu area into a fully clickable, edge-to-edge "Quick Add" button containing the repository name. Adding repos is now a stealthy 2-click operation with zero modal windows.
- **Dynamic Translation Space**: Reduced all localized "Refresh Repositories" strings simply to "Refresh" to maximize horizontal menu real estate for the new feature.
### Fixed
- **Duplicate Prevention**: The standard "Add Repository" window now securely ignores clipboard URLs that are already tracked by Mino, preventing accidental duplicate repo attempts.
- **Menu Alignment Stability**: Hardcoded precise constraint masks to the custom menu items (Header and Footer) to enforce strict right-justification, preventing macOS's standard flexible menu stretching from center-aligning the icon controls.

## [1.2.4] - 2026-02-28
### Added
- **Major Localization Update**: Mino is now natively translated into French (`fr`), German (`de`), Italian (`it`), and Portuguese (`pt`), intelligently adapting to your macOS system language alongside English and Spanish.
### Fixed
- **HUD Visibility**: Prevented macOS from forcefully hiding the floating notification HUD when the `Finder` automatically opens to reveal newly installed Homebrew Casks.

## [1.2.3] - 2026-02-28
### Added
- **Clipboard Auto-Detect**: The application now seamlessly detects GitHub URLs copied to your clipboard while the "Add Repo" window is active.
### Fixed
- **Settings Sliders Stutter**: Refactored the interval and indicator sliders to offload filesystem saves onto an asynchronous rendering thread, removing trailing stutters on track jumps.
- **Relased Notes Aesthetics**: Replaced the colorful Emoji fallback block character with a fully native, monochrome SF Symbol (\`shippingbox\`) matching the app styling.

## [1.2.2] - 2026-02-28
### Fixed
- **Missing HUD Animations**: Restored the `.wiggle` (error) and `.bounce` (success) visual menu icon animations that were inadvertently removed when transitioning from native `NSAlert`s to HUD Notification panels.

## [1.2.1] - 2026-02-28
### Fixed
- **Interval Slider Bug**: Fixed a UX bug where dragging the "Refresh Interval" slider would not save the configuration unless the window was closed. Interactions now save instantly in the background.
- **Alert Fatigue**: Removed overlapping modal pop-ups for minor informational errors (e.g., duplicated repos, network failures). These are now handled smoothly by the floating HUD Notification panel.
- **Homebrew Quarantine**: Removed the obsolete `--no-quarantine` flag from the internal installation scripts, squashing the deprecated yellow warnings.
- **Build Tools**: Guarded the internal `build.sh` Homebrew auto-deployment script behind a `--release` flag to prevent local compilation hashes from overriding the public `mino.rb` repository cache.

## [1.2.0] - 2026-02-28

### Added
- **Automated Homebrew Cask Discovery**: Mino now checks in the background (every 24h) if manually added repositories have been published to the official Homebrew Cask catalog, and silently links them for one-click installation.
- **Root Privilege Assistant**: Installing Homebrew Casks that require Administrator permissions (`sudo`) no longer causes the app to hang. Mino safely intercepts the security prompt and displays a native macOS warning with the exact Terminal command (`brew reinstall`) needed to proceed.

### Changed
- **Singleton UI Architecture**: Completely redesigned the window management system. 'Add Repository' and 'Release Notes' dialogs are now proper native floating windows (`NSWindowController`) instead of blocking modals.
- Windows are now mutually exclusive; opening a new window automatically dismisses the previous one, and clicking the menu no longer duplicates windows if they were already open.
- Fixed a z-index bug where the "Installing..." HUD panel would freeze behind macOS security alerts.

## [1.1.1] - 2026-02-27

### Added
- Homebrew installations (both via the README command and the in-app Install button) now automatically apply the `--no-quarantine` flag to prevent macOS Gatekeeper from blocking the app on first launch.

## [1.1.0] - 2026-02-27
### Added
- **GitHub Device Flow OAuth**: Users can now authenticate with a simple "Connect GitHub" button that opens their browser, eliminating the need to manually create and paste Personal Access Tokens.
- Automated app icon generation from `icon.png` during the build process to reduce repository footprint.

## [1.0.8] - 2026-02-27

### Added
- Optionally disable AppKit symbol animations and HUD panel fade animations based on the macOS accessibility setting for reduced motion (`NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`).

## [1.0.7] - 2026-02-26

### Fixed
- Fixed an issue where the Update Interval slider in Preferences would visually reset if another setting was modified before closing the window.

## [0.9.1] - 2026-02-22

### Added
- **Configurable New Release Indicator**: Toggle on/off and set threshold (1-30 days) in Preferences
- Monochromatically neutral ✦ symbol replaces the old 🟢 emoji for a cleaner look

### Changed
- Sort option replaced from dropdown (`NSPopUpButton`) to `NSSegmentedControl` for one-click switching
- Indicator days slider dynamically updates label text

### Fixed
- HUD notification panel now forces dark appearance, fixing invisible text in Light Mode

## [0.9.0] - 2026-02-22

### Added
- **Inline Menu Actions**: Hover over any repository to reveal action buttons (install, release notes, open releases, delete) — replaces submenus entirely
- Direct synchronous `NSMenuDelegate` broadcasting for reliable hover highlighting
- Click on a repository row opens its main GitHub page
- Menu guard: `setupMenu()` no longer rebuilds items while the menu is open, preventing hover freeze

### Changed
- All repo menu items now use uniform width for consistent button alignment
- `autoenablesItems` disabled on `NSMenu` to allow custom-view items to participate in highlighting

### Fixed
- Off-by-one hover highlight (now uses `willHighlight` item parameter instead of stale `isHighlighted`)
- Homebrew install button only shown when Homebrew is actually installed on the system

## [0.8.0] - 2026-02-21

### Changed
- **Full rewrite from Python/rumps to native Swift/AppKit** — zero external dependencies
- Compiled via `build.sh` using `swiftc` directly (no Xcode project required)
- Concurrent API fetching with Swift `async/await` and `TaskGroup`
- Native `NSWindow`-based Preferences (token, interval slider, toggles, sort)
- HUD notification panel (`NSPanel`) with fade animations
- Secure token storage via native macOS Keychain Services (replaces `keyring` library)

### Added
- Show/Hide menu icons toggle (`SF Symbols`)
- Multi-line token field with smart clipboard paste detection
- Token masking (shows only last 4 characters)
- Delete token button
- About section integrated into Preferences window

### Removed
- Python runtime dependency
- All pip packages (`rumps`, `keyring`, `requests`)
- PyInstaller build process



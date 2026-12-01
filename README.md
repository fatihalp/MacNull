# MacNull

MacNull frees up disk space by finding old build files, developer caches, and other junk. Review what it finds before moving items to the Trash.

## Download and install

Requires a Mac with Apple silicon and macOS 14 (Sonoma) or later.

1. Open the [latest MacNull release](https://github.com/fatihalp/MacNull/releases/latest).
2. Under **Assets**, download the file ending in `.dmg`.
3. Open the DMG from **Downloads** and drag **MacNull** into **Applications**.
4. Open **MacNull** from **Applications**.

## What MacNull cleans

MacNull lists everything it finds, and nothing is removed until you review the list and choose **Clean**. Caches, logs, and temporary files are deleted permanently. User files and items that can't be recreated go to the Trash.

**Safe Clean** selects system junk such as caches, logs, and old downloads, and leaves developer and app caches unselected. **Deep Clean** also selects developer and app caches, and it scans project build folders and Docker.

### System files

- App caches in `~/Library/Caches`, `~/.cache`, and the macOS per-user cache and temp folders
- System caches in `/Library/Caches`
- App and system logs, including crash and diagnostic reports
- Unreadable preference files, and preferences of apps that are no longer installed
- Login items that point to apps that are gone
- Old autosaved document versions
- Failed and partial downloads in Downloads
- iPhone and iPad backups older than 30 days
- Installer packages left after an update
- Disk images and macOS or iOS restore images (`.ipsw`) in Downloads older than a week
- Unused CPU code inside universal apps (the apps are changed in place)
- Home folders of user accounts that were removed from the Mac
- Mail attachments saved by Mail, Outlook, and Spark
- Items in the Trash

### Leftovers from deleted apps

When an app is no longer installed, MacNull finds the folders named after its bundle ID in `~/Library/Caches`, `~/Library/Logs`, `~/Library/HTTPStorages`, `~/Library/Saved Application State`, and `~/Library/WebKit`.

### Browsers

Cache files from Safari, Google Chrome, Firefox, Arc, Brave, Microsoft Edge, Opera, and Vivaldi. Logins, cookies, history, and bookmarks are kept.

### Developer tools

- **Package managers:** npm, npx, Yarn, pnpm, Bun, Cargo, rustup (downloads and old toolchains), Pub and the Dart analysis server, Gradle (caches, daemons, and old wrapper versions), old Node.js versions installed by Laravel Herd (the newest and the default version are kept), Homebrew, pip, uv, Ruff, CocoaPods, Composer, Swift Package Manager, Playwright, Cypress, Puppeteer, vcpkg, Turborepo, and leftover Docker Desktop installers
- **Xcode:** DerivedData, archives, device support files, simulator caches, and SwiftUI previews
- **Code editors:** caches from Visual Studio Code, Cursor, Windsurf, Zed, and Phpactor
- **AI coding tools:** caches, runtimes, logs, and session history from Claude (including old Claude Code versions the Claude app downloaded), Codex, Antigravity (Gemini), opencode, and GitHub Copilot. Safe Clean doesn't select conversation history.

### Desktop apps

Caches from WhatsApp, Claude, Slack, Discord, Postman, Wispr Flow, Spotify, Zoom, JetBrains IDEs, Steam, Google Chrome (code, GPU, Screen AI, and on-device model caches, plus packages downloaded by Google Updater), Brave, and the macOS photo and media analysis services. Messages, media, and settings are kept.

### Deep Clean only

- **Project build folders:** `node_modules`, `.next`, `.nuxt`, `.turbo`, `.parcel-cache`, and git-ignored `dist` folders in Node projects; `target` in Rust and Maven projects; `.build` in Swift packages; `build` in Gradle, Flutter, Node, and CMake projects; `.gradle`; Python `venv`, `__pycache__`, and `.pytest_cache`; CocoaPods `Pods`; `.dart_tool`; and `vendor` in PHP and Go projects. A folder is found only next to the project file that creates it, such as `package.json` or `Cargo.toml`. Running the project's install or build command brings it back.
- **Docker:** build cache, unused images, and stopped containers, removed with Docker's own prune commands. Unused volumes are listed one by one and never selected for you, because they can hold database data. The command line never removes volumes.

## Build from source

With Swift 6 installed, run `swift build`. Use `swift run MacClean` to open the app or `swift run MacClean help` for CLI commands.

MacNull is available under the [BSD 3-Clause License](LICENSE).

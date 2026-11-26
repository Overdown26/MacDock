# MacDock

> ## About this fork
> Fork of [FChatin/MacDock](https://github.com/FChatin/MacDock). All credit for the original app goes to its author.
>
> Changes made here:
> - Windows 11 style taskbar and list-style Start menu, opened with the Command key
> - Window engine: maximize, edge and corner snapping, exact restore, Option+Tab between windows, Command+Tab restores minimized windows
> - Calendar flyout, battery indicator, eject button for external drives, draggable app icons
> - Temperature of a chosen city (Mexico City by default), from [Open-Meteo](https://open-meteo.com). It is the only feature that uses the network: it sends the city's coordinates and the search text, without using the Mac's location
> - Removed the search box, trash, show desktop and Task View buttons, forced Finder pin and notification badges; window titles instead of thumbnails
> - Closing an app's last window quits it (Finder and Claude stay; any app can be kept running from its icon menu)
> - Minimizing without animation by hiding the app, from the taskbar and the yellow button of single-window apps
> - The taskbar hides while an app is in full screen; one click handles all windows of an app
> - No Screen Recording permission needed; crash, race condition and launch hang fixes
> - Interface text translated to English
>
> Parts of the original description below may no longer match this fork.

A feature-rich Windows-style taskbar for macOS. Brings the familiar Windows taskbar experience to your Mac with modern design and extensive customization.

![MacDock](https://img.shields.io/badge/macOS-13.0+-blue.svg)
![Swift](https://img.shields.io/badge/Swift-5.9-orange.svg)
![License](https://img.shields.io/badge/License-MIT-green.svg)

## ✨ Features

### Core Functionality
- **Windows-style Taskbar** - Full-width taskbar at the bottom of your screen
- **Multi-monitor Support** - Independent taskbar on each monitor with per-screen window filtering
- **Start Menu** - Windows 11-style start menu with app grid and search
- **System Tray** - Pin apps to run in the background (like Windows system tray)
- **Window Management** - Minimize, restore, close, and maximize windows
- **Application Badges** - Show notification counts on app icons (Mail, Messages, etc.)

### Advanced Features
- **Window Thumbnails** - Live preview of all windows on hover with minimize/restore controls
- **Grouped Mode** - Group windows by application or show each window separately
- **Keyboard Shortcuts** - Fully customizable global hotkeys with Carbon API
- **Smart Window Sizing** - Auto-resize windows to fit above taskbar
- **Per-Monitor Windows** - Option to show only windows on current monitor
- **Pinned Apps** - Keep frequently used apps always visible
- **Blacklist** - Hide specific apps from taskbar
- **Power Menu** - Sleep, restart, shutdown, lock, and logout actions

### Customization
- **Appearance** - Customize colors, opacity, icon size, and alignment
- **Localization** - Built-in English and Turkish with external language file support
- **Click Behavior** - Choose between minimize or hide on click
- **Middle-click Close** - Close windows with middle mouse button
- **Modern UI** - Translucent design with smooth animations and blur effects

## 📸 Screenshots

_(Add screenshots here once you have them)_

## 🚀 Installation

### Option 1: Build from Source (Recommended)

```bash
git clone https://github.com/yourusername/MacDock.git
cd MacDock
./build_app.sh   # Build MacDock.app
./install.sh     # Install to /Applications/
```

### Option 2: Development Mode

```bash
./run.sh         # Quick test
# or
swift run        # Direct Swift execution
```

## 🎯 First Run

1. **Grant Accessibility Permission**
   - A prompt will appear on first launch
   - Go to **System Settings → Privacy & Security → Accessibility**
   - Find MacDock in the list and enable it
   - Restart the application

2. **macOS Dock Hidden**
   - MacDock automatically hides the system Dock while running
   - The system Dock returns when you quit MacDock

3. **Taskbar Appears**
   - A full-width taskbar appears at the bottom of your screen
   - All running applications are displayed here
   - Each monitor gets its own taskbar

## 💡 Usage

### Click Behaviors

- **Single click inactive app** → Brings app to front
- **Single click active app** → Minimizes the app (or hides if set in preferences)
- **Double-click title area** → Maximizes window above taskbar
- **Middle-click** → Closes the window (if enabled in settings)
- **Hover with thumbnails enabled** → Shows live window previews

### Right-Click Context Menu

- **Close** / **Close All** → Close window(s)
- **Minimize** / **Restore** → Change window state
- **Pin to Taskbar** → Keep app icon always visible
- **Add to Tray** → Pin app to system tray
- **Hide from Taskbar** → Add to blacklist

### Start Menu

- Click the **grid icon** on the left (or press configured hotkey)
- **Search** → Type to find apps instantly
- **All Applications** → Browse all installed apps alphabetically
- **Right-click app** → Pin to taskbar or launch
- **User button** → Opens System Settings (Users & Groups)
- **Power button** → Sleep, restart, shutdown, lock, or logout

### Window Preview

When hovering over an app with multiple windows (grouped mode):
- **Live thumbnails** of all windows
- **Click thumbnail** → Activate that window
- **Close button** on each thumbnail
- **Minimized indicator** for minimized windows
- Preview updates in real-time

### Keyboard Shortcuts

Configure in **Settings → Shortcuts** with global hotkeys that work system-wide:
- **Lock Screen** (default: ⌃⌘L) → Lock your Mac instantly
- **Show Desktop** (default: ⌥⌘D) → Hide all windows to show desktop
- **Start Menu** → Toggle start menu
- **Sleep Display** → Put display to sleep

Shortcuts persist after screen lock/unlock using Carbon API for reliability.

## ⚙️ Settings

Access via **Start button → Settings** or **Right-click taskbar → Settings**:

### General
- **Language** - Choose UI language (English, Turkish, or add custom)
- **Launch at Login** - Automatically start with macOS
- **Hide macOS Dock** - Hide system Dock while MacDock is running
- **Show Clock** - Display time and date in taskbar

### Appearance
- **Background Color** - Customize taskbar color with color picker
- **Opacity** - Adjust transparency (0-100%) with live preview
- **Icon Alignment** - Left or Center alignment for running apps
- **Item Width** - Standard width for taskbar items (adjusts dynamically when full)
- **Minimum Item Width** - Smallest size when many apps are open

### Behavior
- **Group Windows by Application** - Windows-style grouping or separate items per window
- **Click Behavior** - Minimize or hide windows when clicking active app
- **Show Window Thumbnails on Hover** - Live previews with 200ms delay
- **Auto-resize Windows** - Adjust new windows to fit above taskbar
- **Middle-click to Close** - Enable middle mouse button to close windows
- **Show App Notification Badges** - Display counts from Mail, Messages, Reminders, etc.
- **Show Windows on Current Monitor Only** - Filter windows by monitor in multi-screen setup

### Shortcuts
- **Customize global hotkeys** - Click to record, requires at least one modifier key (⌘, ⌥, ⌃, ⇧)
- **Four configurable actions** - Lock Screen, Show Desktop, Start Menu, Sleep Display
- Works even after screen lock/wake

### Blacklist
- **Hide specific apps** from appearing in taskbar
- Useful for background utilities and menu bar apps
- Add running apps with one click

## 🌍 Adding Languages

MacDock supports external language files without recompilation. To add a new language:

1. Navigate to: `~/Library/Application Support/MacDock/Languages/`
2. Create a JSON file named with the language code (e.g., `de.json` for German, `fr.json` for French)
3. Copy the structure from `en.json` (found in app bundle or repo) and translate all strings
4. Restart MacDock or change language in Settings → General
5. Your language will appear in the language picker automatically

### Language File Structure

```json
{
    "_meta": {
        "name": "Deutsch",
        "code": "de",
        "author": "Your Name",
        "version": "1.0"
    },
    "app": {
        "name": "MacDock",
        "settings": "Einstellungen",
        "quit": "MacDock beenden"
    },
    "taskbar": {
        "pinToTaskbar": "An Taskleiste anheften",
        "showDesktop": "Desktop anzeigen"
    }
    // ... more strings following the same structure
}
```

**Note:** The `_meta` section is required. The `name` field is what appears in the language picker.

### Built-in Languages

- **English** (`en`) - Default, always available
- **Turkish** (`tr`) - Full translation

Contributions for additional languages are welcome!

## 📋 System Requirements

- **macOS** 13.0 (Ventura) or later
- **Accessibility permissions** (required for window management)
- **Architecture** - 64-bit Intel or Apple Silicon (Universal Binary ready)
- **Screen Recording permission** (optional, for window thumbnails)

## 🔧 Troubleshooting

### Taskbar Not Visible
1. Check if MacDock is running: Open **Activity Monitor** → Search "MacDock"
2. Kill any existing instances: `killall MacDock`
3. Restart: `open /Applications/MacDock.app`
4. Check Console.app for error messages

### Cannot Control Windows (Minimize/Restore Not Working)
1. Go to **System Settings → Privacy & Security → Accessibility**
2. Find MacDock in the list and ensure the checkbox is **enabled**
3. If not in list, click **+** and add `/Applications/MacDock.app`
4. **Remove and re-add** MacDock if it's already there but not working
5. Restart MacDock after changing permissions

### Window Previews Not Showing
1. Go to **System Settings → Privacy & Security → Screen Recording**
2. Enable MacDock for screen recording
3. Restart MacDock

### Keyboard Shortcuts Not Working After Screen Lock
- Should work automatically (uses Carbon API for persistence)
- If not working, check **System Settings → Privacy & Security → Accessibility**
- Restart MacDock to re-register hotkeys

### System Dock Not Returning After Quitting
MacDock should auto-restore the Dock. If it doesn't:
```bash
defaults delete com.apple.dock autohide
killall Dock
```

### Taskbar Appearing on Wrong Monitor
- Each monitor should have its own taskbar automatically
- Try unplugging and replugging displays
- Restart MacDock: `killall MacDock && open /Applications/MacDock.app`

### High CPU Usage
- Disable "Show Clock" in settings (updates every second)
- Disable window thumbnails if not needed
- Reduce number of open applications
- Check Console.app for excessive logging

### Reset All Settings to Defaults
If settings are corrupted or causing issues:
```bash
defaults delete com.example.MacDock
rm -rf ~/Library/Application\ Support/MacDock/
```
Then restart MacDock.

## 🗑️ Uninstallation

1. **Quit MacDock** (⌘Q or Start Menu → Quit MacDock)
2. **Delete the application:**
   ```bash
   rm -rf /Applications/MacDock.app
   ```
3. **Remove preferences and data** (optional):
   ```bash
   defaults delete com.example.MacDock
   rm -rf ~/Library/Application\ Support/MacDock/
   ```
4. **Remove from Login Items:**
   - **System Settings → General → Login Items**
   - Find MacDock and click the **-** button

The system Dock will automatically return. If it doesn't:
```bash
defaults delete com.apple.dock autohide
killall Dock
```

## 🛠️ Building from Source

### Requirements
- **Xcode Command Line Tools**: `xcode-select --install`
- **Swift 5.9+** (comes with Xcode CLT)
- **macOS 13.0+** for building and running

### Build Commands

```bash
# Clone repository
git clone https://github.com/yourusername/MacDock.git
cd MacDock

# Build .app bundle
./build_app.sh

# Install to /Applications (requires sudo for /Applications write)
./install.sh

# Or run directly without installing
./run.sh

# Or use Swift Package Manager directly
swift build                    # Debug build
swift build -c release        # Release build (faster)
swift run                     # Run without building .app
```

### Build Output
- **Debug build**: `.build/debug/MacDock` (executable)
- **App bundle**: `.build/MacDock.app` (created by `build_app.sh`)
- **Installed**: `/Applications/MacDock.app` (after `install.sh`)

### Development Tips
- Use `./run.sh` for quick testing during development
- Language files are copied during build - edit in `Resources/Languages/`
- Changes to SwiftUI views hot-reload in Xcode previews
- Enable verbose logging by checking Console.app during runtime

## 🏗️ Architecture

### Technology Stack
- **Language**: Swift 5.9
- **UI Framework**: SwiftUI
- **Window Management**: Accessibility API (AXUIElement)
- **Hotkeys**: Carbon Event Manager API
- **Multi-monitor**: NSScreen API
- **Build System**: Swift Package Manager

### Key Components
- **LocalizationManager** - JSON-based i18n without recompilation
- **HotkeyManager** - Carbon-based global hotkeys with persistence
- **WindowManager** - Accessibility API wrapper for window operations
- **AppMonitor** - Tracks running applications and their windows
- **ThumbnailPreview** - CGWindowListCreateImage for live previews
- **BadgeManager** - Reads notification counts via Accessibility + AppleScript

## 📄 License

MIT License - see [LICENSE](LICENSE) file for details.

## 🤝 Contributing

Contributions are welcome! Here's how you can help:

### Bug Reports
- Check existing [Issues](https://github.com/yourusername/MacDock/issues) first
- Include macOS version, MacDock version, and steps to reproduce
- Attach screenshots or screen recordings if relevant
- Check Console.app for error logs

### Feature Requests
- Open an issue with the `enhancement` label
- Describe the use case and expected behavior
- Be specific about which settings/behaviors you'd like changed

### Code Contributions
1. Fork the repository
2. Create a feature branch: `git checkout -b feature/amazing-feature`
3. Make your changes with clear commit messages
4. Test thoroughly on your Mac
5. Submit a Pull Request with description of changes

### Language Contributions
- Add new language files (see "Adding Languages" section)
- Submit via PR with the new `.json` file
- Native speakers preferred for accuracy

### Development Guidelines
- Follow Swift style conventions
- Add comments for complex logic
- Test on both Intel and Apple Silicon if possible
- Ensure Accessibility permissions work correctly
- Update README.md if adding user-facing features

## 🙏 Acknowledgments

- Inspired by Windows 11 Taskbar
- Uses Apple's Accessibility API for window management
- Built with SwiftUI and modern Swift concurrency
- Community feedback and contributions

## 📞 Support

- **Issues**: [GitHub Issues](https://github.com/yourusername/MacDock/issues)
- **Discussions**: [GitHub Discussions](https://github.com/yourusername/MacDock/discussions)
- **Email**: your.email@example.com (if you want to provide)

## ⭐ Star History

If you find MacDock useful, please consider giving it a star on GitHub! It helps the project grow and reach more users.

---

**Made with ❤️ for the macOS community**

**Enjoy MacDock! 🎉**

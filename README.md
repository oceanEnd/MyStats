# MyStats

See what your Mac is busy doing, right from the menu bar or desktop.

[简体中文](README.zh-CN.md) · macOS 14+ · SwiftUI & WidgetKit · [MIT](LICENSE)

![Two MyStats widgets showing CPU, GPU, memory pressure, CPU temperature and swap in light and dark appearances](docs/images/preview.png)

*Two sample workloads rendered by the app’s SwiftUI views. The memory bar shows usage by length and system pressure by color.*

## Reading the widget

- **CPU and GPU** show system-wide usage. The menu bar panel updates CPU every two seconds and GPU every five seconds. The first CPU reading needs two samples.
- **Memory** shows used and total capacity in GiB, plus swap. Green, orange and red indicate normal, elevated and critical pressure. VoiceOver announces the pressure level.
- **CPU temperature** is optional. Turn on *Monitor CPU temperature* in the menu bar to sample every ten seconds. Turning it off stops polling and releases the sensor connection.

Small and medium widgets follow the system appearance. Open the menu bar panel for the most recent sample. WidgetKit schedules desktop updates and may delay the requested 30-second refresh. A cached reading keeps its original timestamp.

## Run it

Use a Mac with macOS 14 or newer, a full installation of Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen). Open Xcode once to finish setup. From the repository root run

```sh
brew install xcodegen
./Scripts/run.sh
```

Click the bar chart in the menu bar. To add a widget, right-click the desktop, choose **Edit Widgets** and search for **MyStats**. Leave the app running to keep samples current.

For a permanent copy, quit the app and run `./Scripts/install.sh`. The installer atomically replaces MyStats in `~/Applications`, keeping the path available during updates. It attempts to roll back if widget registration fails. Builds use ad hoc signing without a developer team. For a custom Xcode location, set `DEVELOPER_DIR` to its `Contents/Developer` directory.

**Widget missing after a macOS update?** Leave any existing widget in place and run `./Scripts/repair-widget.sh` from the repository root. It checks the installed app first and builds a local copy if needed. It repairs missing registration, respects disabled widgets and leaves your desktop layout and login items alone. If the widget was already removed, add it again from **Edit Widgets** after repair.

## How the numbers are collected

| Reading | Source | When a reading is missing |
| --- | --- | --- |
| CPU | Delta of Mach host CPU ticks | The next sample establishes a new baseline |
| GPU | IOAccelerator device utilization | A dash appears if the driver omits the counter |
| Memory and swap | Mach VM statistics and sysctl | Unavailable fields stay empty |
| Temperature | Mean of valid core and die sensors on supported Apple silicon | A dash appears if no suitable sensor responds |

[Memory accounting](Host/SystemMonitor.swift) subtracts free pages excluding speculative pages and external pages from physical capacity. Values can differ from Activity Monitor by sampling time and OS version. The optional temperature reader uses an undocumented, read-only SMC interface. Hardware support varies even within a chip generation.

The sandboxed host samples locally without listing processes or running shell commands. It serves a read-only snapshot at `127.0.0.1:49761` over HTTP (`GET /snapshot`). The widget validates the reply and keeps the last good sample in its own sandbox. Loopback has no peer authentication. Other local processes can read these metrics or occupy the port. There is no analytics service.

## Development

```sh
./Scripts/verify.sh       # Fixture tests, loopback tests and signed Release build
./Scripts/preview.sh      # Rebuild both README images from sample data
./Scripts/test-sensors.sh # Optional hardware check with isolated preferences
```

The [CI workflow](.github/workflows/ci.yml) runs the first command on macOS. It needs Python 3 for the local HTTP checks. Edit [project.yml](project.yml) to change targets. XcodeGen recreates the project during each build. For test cases and manual checks see [Contributing](CONTRIBUTING.md).

## Credits

[Stats](https://github.com/exelban/stats) by Serhiy Mytrovtsiy provided the Apple silicon sensor key lists. See the [third-party notices](THIRD_PARTY_NOTICES.md) and [upstream MIT license](LICENSES/Stats-MIT.txt).

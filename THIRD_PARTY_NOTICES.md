# Third-party notices

The Apple Silicon temperature sensor key lists in [TemperatureMonitor.swift](Host/TemperatureMonitor.swift)
are adapted from the sensor definitions in [Stats](https://github.com/exelban/stats/blob/master/Modules/Sensors/values.swift)
by Serhiy Mytrovtsiy. The source file carries a 2020 copyright notice.
The [upstream license](https://github.com/exelban/stats/blob/master/LICENSE)
is included in [LICENSES/Stats-MIT.txt](LICENSES/Stats-MIT.txt).

MyStats reads the selected keys through its own IOKit bridge. Stats is not a runtime dependency.

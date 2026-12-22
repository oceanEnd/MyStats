# MyStats

在菜单栏和桌面小组件里，随时看 Mac 的 CPU、GPU 和内存负载。

[English](README.md) · macOS 14 及以上 · SwiftUI 与 WidgetKit · [MIT 许可](LICENSE)

![MyStats 浅色和深色小组件，展示 CPU、GPU、内存压力、温度和交换空间](docs/images/preview.zh-CN.png)

*两组示例负载由应用的 SwiftUI 视图渲染。内存条的长度表示用量，颜色表示系统压力。*

## 怎样看这些数字

- **CPU 和 GPU** 显示整机利用率。菜单栏面板每 2 秒更新 CPU，每 5 秒更新 GPU 和内存。CPU 需要两次采样才能显示首个读数。
- **内存** 显示已用容量、总容量和交换空间，单位为 GiB。绿色、橙色、红色依次代表正常、偏高、严重三种内存压力。旁白也会读出压力等级。
- **CPU 温度** 默认关闭。在菜单栏勾选「监测 CPU 温度」后，每 10 秒读取一次。取消勾选会停止采样并释放传感器连接。

小号和中号组件自动跟随系统明暗外观。想看最新读数，可以点菜单栏图标。桌面组件请求每 30 秒刷新，实际时间由 WidgetKit 调度。主应用不可用时，组件会标明缓存并保留原来的采样时间。

## 在 Mac 上运行

需要 macOS 14 或更高版本、完整的 Xcode 和 [XcodeGen](https://github.com/yonaskolb/XcodeGen)。首次使用先打开 Xcode 完成初始化。在仓库根目录运行以下命令。

```sh
brew install xcodegen
./Scripts/run.sh
```

点击菜单栏的柱状图图标打开面板。右键点按桌面，选择「编辑小组件」，搜索 **MyStats** 即可添加。关闭面板后仍会采样，退出应用后停止。

要安装到 `~/Applications`，先退出应用，再运行 `./Scripts/install.sh`。默认安装不会新增登录项。更新时脚本会原子替换应用，保持原路径可用。小组件注册检查失败时会尝试回滚。构建采用本机临时签名，无需开发者团队。自定义 Xcode 路径时，将 `DEVELOPER_DIR` 指向其 `Contents/Developer` 目录。

## 登录时自动恢复小组件注册（可选）

如果 macOS 更新后在「编辑小组件」里找不到 MyStats，可以启用登录检查。这项功能需要把应用安装到 `~/Applications`。`./Scripts/run.sh` 只会打开构建目录中的应用。

| 操作 | 在仓库根目录运行 |
| --- | --- |
| 安装并启用检查 | `./Scripts/install.sh --with-widget-login` |
| 已安装新版，单独启用检查 | `./Scripts/widget-login.sh enable` |
| 查看启用状态和上次检查结果 | `./Scripts/widget-login.sh status` |
| 停用登录检查，保留应用 | `./Scripts/widget-login.sh disable` |

启用时和每次登录 Mac 桌面时，系统都会通过当前用户的 LaunchAgent 运行检查程序。首次检查约 6 秒后，程序会复核一次。必要时再等 12 秒做最后一次检查，随后退出。检查期间不会启动主应用，也不会读取传感器数据。

只有确认注册缺失，且应用与扩展的标识和签名通过校验时，检查程序才会尝试补回注册。它会保留手动禁用状态、调试选择和已选中的其他副本。

**手动修复**　保留桌面上现有的小组件，运行 `./Scripts/repair-widget.sh`，无需启用登录检查。脚本优先使用已安装的应用，未安装时会构建本地版本。两种修复方式都不会改动桌面布局。如果已经移除了小组件，修复后请在「编辑小组件」里重新添加。

## 采样与隐私

CPU 使用 Mach 计数器差分。GPU 读取 IOAccelerator 的整机利用率。[已用内存估算](Host/SystemMonitor.swift)从物理容量中扣除非推测空闲页和外部页，交换空间及压力来自 sysctl。采样时刻与系统版本会影响它和活动监视器之间的差异。

可选温度功能通过未公开的只读 SMC 接口，计算受支持 Apple 芯片上有效核心和芯片温度的均值。驱动或机型无法提供某项读数时，该项显示「—」。

沙盒内的主应用只采集本机汇总值，无需枚举进程或调用命令行。小组件通过 `127.0.0.1:49761` 请求只读的 `GET /snapshot`，校验通过后在自己的沙盒里缓存。回环连接没有进程身份认证，其他本机进程也可能读取这些指标或占用端口。应用没有接入分析服务。

## 开发与测试

```sh
./Scripts/verify.sh       # 模拟数据、回环测试、Release 构建与签名校验
./Scripts/preview.sh      # 用示例数据重新生成两种语言的 README 配图
./Scripts/test-sensors.sh # 可选，用隔离的偏好设置检查本机传感器
```

[自动化检查](.github/workflows/ci.yml)在 macOS 上执行第一条命令，本机 HTTP 测试需要 Python 3。修改工程配置请编辑 [project.yml](project.yml)，构建时会重新生成 Xcode 工程。更多细节见[贡献指南](CONTRIBUTING.md)。

## 致谢

Apple 芯片温度传感器键表参考了 Serhiy Mytrovtsiy 的 [Stats](https://github.com/exelban/stats)。详见[第三方声明](THIRD_PARTY_NOTICES.md)和[上游 MIT 许可](LICENSES/Stats-MIT.txt)。

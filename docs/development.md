# 构建和测试

[首页](../README.md) · [安装与使用](deployment.md)

## 构建独立应用

使用 Apple Silicon Mac、Apple 命令行开发工具、支持动态库和 venv 的 Python 3.13。已验证环境为 macOS 27、Swift 6.4.2 和 Python 3.13.18。首次构建需要访问 PyPI 和 GitHub。

```sh
git clone https://github.com/byMyWill/KiteProxy.git
cd KiteProxy
python3 -m venv .venv
.venv/bin/python3 -m pip install -r requirements.txt
bash build.command
bash Tests/run.sh
bash Tools/package.sh
```

| 输出 | 用途 |
| --- | --- |
| `dist/0.2.0/KiteProxy.app` | 可直接复制到目标 Mac 的完整应用包 |
| `dist/KiteProxy-0.2.0-arm64.dmg` | 包含应用和 Applications 快捷方式的磁盘镜像 |
| `.build/` | Swift 缓存、打包中间文件、下载的内核和许可证 |

[构建脚本](../build.command)将 Swift 部署目标设为 macOS 14，并从 [Mihomo v1.19.36](https://github.com/MetaCubeX/mihomo/releases/tag/v1.19.36) 下载 darwin-arm64 版本。解压前校验 SHA-256。缓存校验失败时请移走损坏的下载文件再试。升级内核需要同步更新版本、校验值、许可证来源和订阅请求标识。

PyInstaller 将 Python、PyYAML、certifi 和管理程序封装为 `KiteBridge`。应用内的 `Contents/MacOS/` 保存 Swift 主程序、KiteBridge 和 Mihomo，`Contents/Resources/Licenses/` 保存第三方许可证和内核来源。构建脚本执行本地 ad hoc 签名和嵌套签名验证。本仓库仅提交源码、构建脚本和文档，安装包在本地生成。

构建和测试不会启动桌面应用。若正在直接使用默认输出目录中的应用，请指定新目录防止覆盖。打包脚本使用默认版本目录，只有使用默认构建路径时才运行。

```sh
out="$(mktemp -d "$PWD/.build-next.XXXXXX")"
bash build.command "$out"
bash Tests/run.sh "$out/KiteProxy.app"
```

## 代码路径

| 文件 | 职责 |
| --- | --- |
| [main.swift](../Sources/main.swift) | 窗口、菜单栏、正常退出 |
| [View.swift](../Sources/View.swift) | 概览、订阅、分流规则与连接设置 |
| [Model.swift](../Sources/Model.swift) | 部署包内进程的启动和通信、界面状态、刷新网络后应用代理 |
| [System.swift](../Sources/System.swift) | 查找主网络服务、检查冲突、设置或关闭轻舟代理 |
| [subscriptions.py](../Sources/subscriptions.py) | HTTPS、套餐元数据、YAML、分享链接和本地规则编译 |
| [bridge.py](../Sources/bridge.py) | 实例锁、订阅持久化、内核校验、重载和测速 |

Swift 通过标准输入输出与 KiteBridge 逐行交换 UTF-8 JSON。添加订阅时请求中含有私密链接，不要记录请求正文。响应包含展示所需的节点名和套餐信息，不回传订阅地址和节点密码。管理程序使用随机回环控制端口及随机令牌管理 Mihomo。主混合端口为 17897。测速独立使用临时内核。

订阅或规则变更先构造候选配置，运行内核预检，通过后重载并写入本地文件。若新内核启动失败，会尝试重新启动旧配置。手动刷新则复用现有配置，直接重启内核以重建连接。

## 离线验证

`bash Tests/run.sh` 依次进行签名检查、[Python 单元测试](../Tests/test_bridge.py)、[Swift 内存测试](../Tests/route.swift) 和包内自测。包内自测在临时目录内分配随机回环端口，使用虚构节点、内置解析器和真实 Mihomo。验证规则加载、进程更替、节点保留，并通过刷新后的代理访问本机临时 HTTP 服务。该测试需要本机套接字权限，无需真实订阅。

```sh
.venv/bin/python3 -B Tests/test_bridge.py
dist/0.2.0/KiteProxy.app/Contents/MacOS/KiteBridge --self-test
bash Tools/screenshots.sh
```

只运行 Python 测试不会检查打包结果。修改 Python 代码后需要重新构建。截图脚本在图形会话中使用虚构数据渲染四个页面，不启动管理程序或内核。

系统代理写入仅对字典变换做自动化验证。如需实机测试，请使用可中断的测试网络，分别核对关闭状态、开启后跨服务刷新、其他代理冲突、授权失败和正常退出。不要在正在提供网络的旧版旁启动新应用。

## 数据文件

`~/Library/Application Support/KiteProxy/` 为私有数据目录。配置文件由管理程序以 0600 权限原子写入，未加密。不要把以下文件加入仓库或反馈附件。

- `library.json` 保存订阅、节点、模式和自定义规则。仅在文件不存在时尝试读取旧版轻舟的 `profiles.json`。
- `measurements.json` 保存测速记录。刷新网络时清空。
- `network-service` 只记录轻舟开启系统代理时的网络服务标识。正常关闭后删除。
- `.lock` 是实例锁。临时配置 `run-*.json` 和 `probe-*/` 也可能包含节点凭据。
- 旧版配置、备份和旧内核不会随升级自动删除。移除新版订阅不清理旧版备份。

# 开发与测试

[返回首页](../README.md) · [部署与恢复](deployment.md)

在当前仓库根目录编辑和构建。所有脚本都从自身位置定位项目，不依赖旧的源码目录。开发机上已有代理运行时，使用离线测试和模拟截图即可，不要启动 `Sources/main.swift`、直接运行 `Sources/bridge.py` 或打开第二个应用包。

## 代码路径

| 文件 | 职责 |
| --- | --- |
| [main.swift](../Sources/main.swift) | 创建窗口和菜单栏，在退出前协调恢复与关闭。 |
| [View.swift](../Sources/View.swift) | 显示节点、订阅和连接设置，处理用户操作。 |
| [Model.swift](../Sources/Model.swift) | 启动 Python 子进程，解码状态，筛选、排序并计算推荐节点。 |
| [System.swift](../Sources/System.swift) | 读取系统代理，备份和还原网络服务配置，检测外部更改。 |
| [bridge.py](../Sources/bridge.py) | 导入 Verge、校验配置、管理 Mihomo、执行测速与订阅更新。 |
| [build.command](../build.command) | 收集 PyYAML 源文件和许可证，生成图标、编译 Swift、打包及临时签名。 |

启动时，Swift 运行 `/usr/bin/python3 -IBS` 加载包内管理程序。两端通过标准输入输出逐行交换 UTF-8 JSON。请求包含 `action` 和 `value`，响应是界面状态快照。快照会显示节点名和订阅标题，不能直接用作公开日志。

管理程序先获取用户目录的独占锁，再校验内核。没有 `profiles.json` 时才自动导入。主内核提供固定的本机混合端口 17897，控制接口使用随机回环端口和随机令牌。测速使用临时内核和临时端口，不切换主节点。系统代理的修改和恢复由 Swift 单独处理。

## 离线验证

先按[构建与验证](deployment.md#构建与验证)创建虚拟环境。以下命令会在本仓库生成应用包，建议只从个人应用目录运行日常使用的版本，避免与构建输出重叠。

```sh
PYTHON="$PWD/.venv/bin/python3" bash build.command
bash Tests/run.sh
```

- [Python 测试](../Tests/test_bridge.py)通过系统 Python 导入**刚打包的**管理程序和 PyYAML。修改 `Sources/bridge.py` 后要先重建。测试使用虚构配置、临时目录和模拟调用，不访问订阅服务器。
- [Swift 测试](../Tests/route.swift)在内存中验证空设置、自定义例外和已有代理的往返恢复，检查外部更改能否被识别。不调用 `SystemRoute.write`。
- 单独调试 Python 逻辑可运行 `.venv/bin/python3 -B Tests/test_bridge.py`，此时直接导入源码。包内依赖和签名仍需完整测试覆盖。

## 更新截图

在有图形会话的 Mac 上，从仓库根目录运行以下脚本。

```sh
bash Tools/screenshots.sh
git diff --stat -- docs/screenshots
```

[渲染工具](../Tools/Screenshots.swift)构建真实的 `MainScreen`，以演示数据覆盖界面状态，使用浅色外观离屏生成两倍分辨率 PNG。它不链接应用入口，不调用 `Model.launch()`，也不需要启动内核。日期和时间随渲染环境变化。

| 文件 | 检查内容 |
| --- | --- |
| [overview.png](screenshots/overview.png) | 选中与推荐节点不同，八行完整可见，未深测项显示占位符。 |
| [profiles.png](screenshots/profiles.png) | 日常网络与备用线路的额度、日期、操作按钮可见。 |
| [settings.png](screenshots/settings.png) | 四项模拟验证结果、代理恢复和测速说明可见。 |

所有图片底部均应显示「演示数据 · 未连接真实订阅」。更换图标时运行构建脚本，再将 `.build/Kite.iconset/icon_128x128@2x.png` 复制为 `docs/icon.png`。

## 订阅兼容范围

- 导入需包含 `proxies`、`proxy-groups` 和 `rules`。基础配置检查上限为 500 个节点、150000 条规则。测速单轮另有 80 个节点的限制。
- 节点类型允许 `vless`、`vmess`、`trojan`、`ss`、`anytls`、`hysteria2`、`tuic`、`socks5` 和 `http`。具体参数仍须通过本机内核预检。
- 策略组允许 `select`、`fallback`、`url-test` 和 `load-balance`，不支持通过 `use` 引用外部集合。界面使用首个直接包含可用节点的 `select` 组，列表数量可能少于订阅总数。
- 手动更新直连 HTTPS 地址，拒绝重定向，最多读取 4 MiB 有效订阅内容。更新会应用本地规则增删，原选中节点消失时取消。重新导入会以 Verge 的配置替换本地副本。
- 自定义脚本、外部规则提供器、外部插件和部分证书或文件引用不在支持范围内。不要将含真实凭据的订阅作为测试夹具。

## 本地数据

应用数据位于当前用户的 `~/Library/Application Support/KiteProxy/`。管理程序将目录权限设为 `0700`，通过 `private()` 写入的配置权限为 `0600`。这些文件没有加密。

| 文件 | 用途 |
| --- | --- |
| `profiles.json`、`previous.json` | 当前配置和最近一次订阅操作前的副本，含明文订阅地址及节点凭据。 |
| `scores.json` | 按订阅和节点保存的测速结果。 |
| `restore.plist` | 接管前的网络服务标识和代理配置。恢复前请保留。 |
| `mihomo`、`Country.mmdb` | 从本机复制的独立内核和地理数据库。 |
| `.lock`、`run-*.json`、`probe-*/` | 实例锁、临时内核与测速配置。临时配置也可能包含凭据。 |

提交前检查 `git status --short`、`git diff --cached --stat` 和 `git diff --cached --check`。仅提交源码、测试、构建脚本、文档和演示图片。请勿上传数据目录、系统代理输出、应用包、真实节点列表或含有订阅参数的错误日志。

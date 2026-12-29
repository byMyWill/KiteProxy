# 在 Mac 上部署轻舟

[返回首页](../README.md) · [开发与测试](development.md)

轻舟是本机桌面应用，依赖当前登录用户的 Verge 数据和 macOS 网络服务。构建、安装和启动是三个独立步骤。如果已有轻舟在提供代理，可以先完成构建和测试，等方便中断连接时再升级。

## 构建与验证

在目标 Mac 上执行以下命令检查工具。未安装 Apple 命令行开发工具时，先执行 `xcode-select --install` 并完成安装。

```sh
uname -m
xcode-select -p
swiftc --version
python3 --version
/usr/bin/python3 --version
```

当前验证环境为 arm64、macOS 27、Swift 6.4.2、构建用 Python 3.13、应用运行用系统 Python 3.9.6。构建脚本会把 PyYAML 纯 Python 模块和许可证放到应用内。运行时还需要本机的 `/usr/bin/python3` 和 `/usr/bin/curl`，无需激活开发虚拟环境。

首次获取源码并构建。如果已有检出目录，直接在项目根目录从第三条命令开始。

```sh
git clone https://github.com/byMyWill/KiteProxy.git
cd KiteProxy
python3 -m venv .venv
.venv/bin/python3 -m pip install -r requirements.txt
PYTHON="$PWD/.venv/bin/python3" bash build.command
bash Tests/run.sh
otool -l dist/KiteProxy.app/Contents/MacOS/KiteProxy | grep -A 5 LC_BUILD_VERSION
```

- 看到签名验证通过、Python 测试输出 `OK`、Swift 输出 `3 proxy round-trip checks OK (in memory)`，说明包内资源与离线检查通过。这里没有验证实际订阅或外网连通性。
- 检查末尾的 `minos`。脚本使用 Swift 编译器的默认部署目标。即使 `Info.plist` 写着 14.0，实际二进制也可能要求更高版本，例如本次在 macOS 27 构建得到 27.0。建议在目标设备构建。
- 应用仅使用 ad hoc 签名，未使用 Developer ID 签名或公证。遇到启动拦截时，请核对来源、签名和系统版本，保留系统安全检查。
- 默认输出到 `dist/`。如果正在使用该目录中的应用，请改用独立目录构建并指定测试路径，避免覆盖运行中的包。

```sh
out="$(mktemp -d "$PWD/.build-next.XXXXXX")"
PYTHON="$PWD/.venv/bin/python3" bash build.command "$out"
bash Tests/run.sh "$out/KiteProxy.app"
```

## 首次导入

首次启动前确认以下条件。如果轻舟已经在运行，请勿打开另一份应用。

1. 本机安装了可信来源的 Clash Verge Rev，且应用名和位置为 `/Applications/Clash Verge.app`。轻舟从 `Contents/MacOS/verge-mihomo` 复制内核，复制前及之后启动时会检查签名团队 `JPH3Z7PPBB`。
2. 当前用户已在 Verge 成功应用远程 YAML 订阅。轻舟读取 `~/Library/Application Support/io.github.clash-verge-rev.clash-verge-rev/` 下的 `Country.mmdb`、`profiles.yaml`、`config.yaml`、`clash-verge.yaml` 和 `profiles/` 内的订阅、规则文件。导入会检查所有远程订阅，当前项必须为远程订阅。
3. 当前订阅与 Verge 生效配置中的节点一致。至少一个 `select` 组直接列出可用节点。具体限制见[兼容范围](development.md#订阅兼容范围)。
4. 用以下只读命令查看端口和当前代理设置。若有程序监听 17897，先确认归属。不要为了安装而强制结束进程。系统代理输出可能含内部网络信息，请勿公开。

```sh
lsof -nP -iTCP:17897 -sTCP:LISTEN
scutil --proxy
```

首次安装可在 Finder 中将构建好的 `KiteProxy.app` 复制到个人「应用程序」目录再打开。看到「内核运行中」和「独立运行 · 未接管系统」后，核对订阅、节点和模式。应用会将内核、GeoIP 和配置复制到自己的数据目录。成功导入后可独立启动，后续不会自动同步 Verge 的内核或数据库。

## 验证线路

在「连接设置」点击「验证线路」，或仅为一次 curl 请求指定代理。以下命令会访问 GitHub，不会更改全局环境或系统代理。

```sh
/usr/bin/curl -q --proxy http://127.0.0.1:17897 --noproxy '' \
  --connect-timeout 5 --max-time 15 --head https://github.com/
```

检查站点的最终 HTTP 响应。代理返回的 `200 Connection established` 只表示隧道建立成功。若处于直连模式，或规则命中了直连，请求成功也不能证明已使用所选节点。

## 接管与恢复

接管是可选项。只需要单个应用使用轻舟时，保留独立运行即可。接管前记录当前网络服务原有的 HTTP、HTTPS、SOCKS 及例外设置。如果原代理由其他程序提供，确保恢复时它仍可用。

点击「接管系统代理」并确认后，轻舟会保存当前主网络服务的配置，尝试把三项代理设为 `127.0.0.1:17897`。macOS 可能要求授权。已有例外列表会保留，没有列表时会加入本机和常用私网地址。遇到 PAC 或自动代理发现时轻舟会拒绝接管。不要让两个客户端同时改写系统代理。切换网络服务前先恢复原配置。

### 恢复系统代理

- **正常退出**时先点击「恢复原代理」，核对系统代理，再按 ⌘Q。直接按 ⌘Q 也会尝试恢复，恢复记录仍存在时应用会取消退出。关闭窗口只会隐藏界面。
- **异常退出**后，保留数据目录和 `restore.plist`。确认原实例已经退出，再打开轻舟，点击「恢复原代理」。恢复针对接管时保存的网络服务。
- **提示代理被外部部分更改**时，在「系统设置 → 网络 → 对应服务 → 详细信息 → 代理」逐项对照接管前记录。只有原本关闭的项目才应关闭。若三项均已不指向轻舟，应用会清理恢复记录并保留外部设置。不要删除恢复记录来强行解除提示。

## 升级与回退

1. 在独立目录构建和测试新包，保留旧包。正在使用轻舟时不要直接覆盖、启动新包或更换内核。
2. 选择方便中断连接的时段。先恢复原代理，再正常退出旧版。确认端口释放后，将 `~/Library/Application Support/KiteProxy/` 备份到个人受保护的位置。备份包含明文凭据。
3. 替换应用并启动新版，先在独立模式验证。订阅更新或重新导入会重载内核并清空测速记录。重新导入只更新配置，不更新已有内核和 GeoIP。
4. 如果需要回退，先恢复代理并退出新版，再换回旧包。只有数据也需要回退时，才在应用退出、没有待恢复配置的前提下保留现有数据并换回备份。再次独立验证后再决定是否接管。

卸载同样先恢复代理并退出，然后移走应用。确认没有恢复需求后再处理本机数据和备份。移除应用包不会清除订阅凭据。

## 常见问题

| 现象 | 排查方法 |
| --- | --- |
| 无法导入 PyYAML | 在项目目录运行 `.venv/bin/python3 -m pip show PyYAML`，确认构建命令显式传入同一解释器。 |
| 找不到原订阅或签名校验失败 | 核对 Verge 安装位置、来源和版本。不同签名或非标准目录需要另行适配。 |
| 提示另一个实例或端口占用 | 先检查菜单栏和 `lsof` 输出。已有实例运行时继续使用它，避免启动第二份。 |
| 订阅操作不可用 | 等待任务结束，确认内核在线且已恢复原代理。切换和更新都会短暂中断轻舟连接。 |
| 更新时节点已消失 | 先在旧列表中选择新旧配置都存在的节点。若无共同节点，在 Verge 确认新配置后再重新导入。 |
| 测速正常但没有推荐 | 检查下载样本、ChatGPT 可达性和记录时间。超出 80 个节点时可以逐行单测。 |

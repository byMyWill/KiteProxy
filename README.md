<p align="center"><img src="docs/icon.png" alt="轻舟的纸飞机图标" width="96"></p>

# 轻舟 · KiteProxy

面向 Apple Silicon Mac 的 SwiftUI 代理客户端。轻舟从本机 Clash Verge Rev 导入远程订阅，用独立的 Mihomo 内核运行。你可以先在本地端口验证线路，比较节点的响应时间和下载速度，再决定哪些应用使用它。

**默认只监听 `127.0.0.1:17897`，不自动接管系统代理。** 需要已有的 Clash Verge Rev 安装和可用订阅。仓库不提供节点、订阅、内核或 GeoIP 数据。

[部署与恢复](docs/deployment.md) · [开发与测试](docs/development.md) · [报告问题](https://github.com/byMyWill/KiteProxy/issues)

![节点概览。当前选中西雅图，测速推荐东京，等待用户手动选择。](docs/screenshots/overview.png)

上图及下方截图均由实际 SwiftUI 视图离屏渲染。订阅、额度、节点和测量值均为虚构数据。

## 从源码开始

需要 macOS、Apple 命令行开发工具和支持 `venv` 的 Python 3。完整 Xcode 和 Rust 均非必需。已在 Apple Silicon、macOS 27 上验证构建和离线测试。首次导入的适配基线为 Clash Verge Rev 2.5.10 与 Mihomo 1.19.33。

```sh
git clone https://github.com/byMyWill/KiteProxy.git
cd KiteProxy
python3 -m venv .venv
.venv/bin/python3 -m pip install -r requirements.txt
PYTHON="$PWD/.venv/bin/python3" bash build.command
bash Tests/run.sh
```

产物为 `dist/KiteProxy.app`，只做本机临时签名。上述步骤不会启动客户端。**如果轻舟正在运行，请到这里停下**，等方便切换时再按[升级步骤](docs/deployment.md#升级与回退)操作。新旧版本共用端口和用户数据。

## 第一次使用

1. 按[首次导入清单](docs/deployment.md#首次导入)确认本机文件和订阅。打开应用，在「节点概览」核对当前订阅、节点和模式。导入会沿用 Verge 的规则、全局或直连模式。
2. 打开「连接设置」→「验证线路」。轻舟通过独立端口访问知乎、菜鸟、GitHub 和 ChatGPT。HTTP 4xx 表示站点已响应，但没有接受这次请求。
3. 只想让某个应用使用代理时，在该应用内配置 HTTP 或 SOCKS5 代理 `127.0.0.1`，端口 `17897`。需要系统代理时，再点击「接管系统代理」并确认。
4. 关闭窗口后轻舟仍在菜单栏运行。点击「恢复原代理」可以撤销接管。按 ⌘Q 退出也会尝试恢复。[异常退出处理](docs/deployment.md#恢复系统代理)

| 我的订阅 | 连接设置 |
| --- | --- |
| [![两份订阅的用量、到期日和更新操作](docs/screenshots/profiles.png)](docs/screenshots/profiles.png) | [![四个站点的连接验证结果及代理恢复说明](docs/screenshots/settings.png)](docs/screenshots/settings.png) |
| 额度和日期来自上次更新。切换、更新或重新导入前，请先恢复原代理。 | 验证当前模式下的访问结果。规则模式可能让部分请求直连。 |

## 如何选择节点

「智能测速」先通过临时内核向 `www.gstatic.com/generate_204` 发起 HTTPS HEAD 请求，每轮最多 80 个节点。首轮响应最快的 5 个节点进入深测。如果当前节点可用且未入选，就额外测它。每行的仪表按钮可以单测一个节点。

深测补测两次，取成功请求首字节时间的中位数，同时检查 ChatGPT 首页和 Cloudflare 的 1 MiB 下载样本。每轮最多下载 6 份样本，另计握手、其他请求和服务商倍率。下载值包含建连时间。探测站点和节点会收到相应的网络请求。

| 评分项 | 权重 | 如何看 |
| --- | ---: | --- |
| 请求成功率 | 40% | 三次轻量请求中成功的比例 |
| 首字节时间 | 20% | 越短越好，350 ms 以内得满分 |
| 响应波动 | 10% | 成功样本的最大值减最小值 |
| 样本下载 | 15% | 短时平均速度，单位 MiB/s |
| ChatGPT 可达性 | 15% | 仅检查站点响应，不能验证账号或模型权限 |

推荐只考虑最近 30 分钟内有有效下载数据且 ChatGPT 探测成功的节点。测速不会自动切换线路。换网络后建议重新测量。

## 数据和限制

- 仅导入受支持的远程 Clash YAML。更新由用户手动发起，直连原 HTTPS 地址，不跟随重定向。请只使用可信订阅。
- 不提供 TUN、跨网络自动接管或开机自启。不会执行订阅脚本。外部插件、外部代理集合和部分策略组布局无法导入。
- 配置、订阅地址、节点凭据和上一份备份以明文保存在 `~/Library/Application Support/KiteProxy/`。不要把这个目录或真实订阅截图贴到 Issue。见[本地数据说明](docs/development.md#本地数据)。
- 相关项目有 [Mihomo](https://github.com/MetaCubeX/mihomo)、[Clash Verge Rev](https://github.com/clash-verge-rev/clash-verge-rev) 和 [PyYAML](https://github.com/yaml/pyyaml)。轻舟与这些项目无官方隶属关系。

<p align="center"><img src="docs/icon.png" alt="轻舟的纸飞机图标" width="96"></p>

# 轻舟 · KiteProxy

轻舟是面向 Apple Silicon Mac 的独立代理客户端。0.2.0 将 Mihomo、管理程序和 Python 运行环境打包到一个应用里。安装后可直接添加 HTTPS 订阅、选择节点、编辑分流规则，无需安装 Clash、Python 或开发工具。

[安装与升级](docs/deployment.md) · [从源码构建和测试](docs/development.md) · [报告问题](https://github.com/byMyWill/KiteProxy/issues)

![节点概览，左侧提供刷新网络和系统代理开关](docs/screenshots/overview.png)

## 开始使用

1. 打开本地构建的 DMG，将轻舟拖到「应用程序」。本仓库提供源码和打包脚本。已有旧版运行时请先阅读[升级说明](docs/deployment.md#从旧版升级)。
2. 在「我的订阅」粘贴可信的 HTTPS 订阅地址，点击「解析并启用」。名称可以留空。服务商提供套餐信息时，界面会显示用量、总量和到期日。
3. 在「节点概览」选择节点，在「连接设置」验证线路。默认仅在本机提供 HTTP 和 SOCKS5 混合端口 `127.0.0.1:17897`。需要时再开启系统代理。
4. **换 Wi-Fi、热点或唤醒后无法联网时，点击侧栏或菜单栏的「刷新网络」。** 轻舟会重启主内核，清空测速缓存并保留节点、模式和分流规则。已开启系统代理时会重新应用到当前主网络服务。现有连接会断开，部分应用需要重新连接。

| 我的订阅 | 分流规则 |
| --- | --- |
| [![添加订阅、套餐额度和更新](docs/screenshots/profiles.png)](docs/screenshots/profiles.png) | [![自定义规则编辑器和内置策略](docs/screenshots/rules.png)](docs/screenshots/rules.png) |

截图均来自实际 SwiftUI 视图，订阅和测量值为演示数据。

## 订阅和分流

支持含 `proxies` 的 YAML、分享链接列表及其 Base64 编码。客户端只提取节点，忽略远端监听器、DNS、策略组和分流规则。更新时保留同名节点，原节点消失时选择第一个可用节点。详见[格式和限制](docs/deployment.md#订阅格式)。

「分流规则」按行录入，点击「保存并应用」后所有订阅共用。自定义规则从上到下优先匹配，然后尝试内置规则。仅规则模式使用这些策略。

```text
DOMAIN,ads.example.org,REJECT
DOMAIN-SUFFIX,example.org,PROXY
IP-CIDR,192.168.20.0/24,DIRECT
```

第一行拦截指定主机，第二行让同域的其他主机走所选节点，第三行让指定子网直连。内置 12 条规则覆盖 localhost、.local、常见私网、回环地址、.cn 和最终的代理兜底。没有按国家查询 IP 归属地。

## 测速与连接验证

「智能测速」通过独立的临时内核测试最多 80 个节点。先向 Google 的轻量端点发送 HTTPS HEAD 请求，再对最快的五个候选和可用的当前节点补测两次，同时检查 ChatGPT 首页和 Cloudflare 1 MiB 下载样本。每轮最多六份样本，另计请求开销和服务商倍率。行内仪表按钮可以单测节点。

评分由成功率 40%、首字节时间 20%、波动 10%、下载速度 15% 和 ChatGPT 可达性 15% 组成。推荐仅使用 30 分钟内有有效下载且站点探测通过的节点。测速不会自动切换节点，也无法验证账号权限。

[查看连接设置](docs/screenshots/settings.png)。「验证线路」通过主内核访问知乎、菜鸟、GitHub 和 ChatGPT。服务端会收到这些请求。HTTP 4xx 表示站点有响应但未接受请求。

## 数据和项目来源

订阅地址、节点凭据和规则以明文保存在当前用户的 `~/Library/Application Support/KiteProxy/`。请勿上传此目录、真实链接或未脱敏的截图。仓库不提供节点、订阅或账号。构建使用 [Mihomo](https://github.com/MetaCubeX/mihomo/tree/v1.19.36)、[PyYAML](https://github.com/yaml/pyyaml)、[certifi](https://github.com/certifi/python-certifi) 和 [PyInstaller](https://github.com/pyinstaller/pyinstaller)。

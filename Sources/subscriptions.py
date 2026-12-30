"""Subscription formats and local routing policy. Remote settings never control listeners."""
import base64
import ipaddress
import json
import re
import ssl
import time
import urllib.parse as url
import urllib.request as request

import certifi
import yaml

GROUP = 'Kite'
BUILTINS = [
    'DOMAIN,localhost,DIRECT',
    'DOMAIN-SUFFIX,local,DIRECT',
    'IP-CIDR,127.0.0.0/8,DIRECT,no-resolve',
    'IP-CIDR,10.0.0.0/8,DIRECT,no-resolve',
    'IP-CIDR,172.16.0.0/12,DIRECT,no-resolve',
    'IP-CIDR,192.168.0.0/16,DIRECT,no-resolve',
    'IP-CIDR,169.254.0.0/16,DIRECT,no-resolve',
    'IP-CIDR6,::1/128,DIRECT,no-resolve',
    'IP-CIDR6,fc00::/7,DIRECT,no-resolve',
    'IP-CIDR6,fe80::/10,DIRECT,no-resolve',
    'DOMAIN-SUFFIX,cn,DIRECT',
    'MATCH,PROXY',
]


class InputError(ValueError):
    pass


def need(ok, message):
    if not ok:
        raise InputError(message)


def rules(text):
    need(len(text.encode()) <= 32768, '规则文本超过 32 KiB')
    result = []
    for number, line in enumerate(text.splitlines(), 1):
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        msg = f'第 {number} 行规则无效，请检查类型、目标和策略'
        parts = [v.strip() for v in line.split(',')]
        need(len(parts) == 3, msg)
        kind, target, action = parts
        kind, action = kind.upper(), action.upper()
        need(action in ('DIRECT', 'PROXY', 'REJECT'), msg)
        if kind in ('IP-CIDR', 'IP-CIDR6'):
            try:
                network = ipaddress.ip_network(target)
            except ValueError:
                raise InputError(msg) from None
            need(network.version == (4 if kind == 'IP-CIDR' else 6), msg)
            result.append(f'{kind},{network},{action},no-resolve')
        else:
            need(kind in ('DOMAIN', 'DOMAIN-SUFFIX', 'DOMAIN-KEYWORD'), msg)
            need(len(target) <= 253 and all(re.fullmatch(r'[a-zA-Z0-9_-]{1,63}', label)
                                          for label in target.split('.')), msg)
            result.append(f'{kind},{target.lower()},{action}')
    return [r.replace(',PROXY', ',' + GROUP) for r in result + BUILTINS]


def config(nodes, custom=''):
    need(isinstance(nodes, list) and 0 < len(nodes) <= 500, '需要 1 至 500 个节点')
    valid = []
    seen = {'DIRECT', 'REJECT', 'GLOBAL', GROUP, 'PASS', 'COMPATIBLE'}
    for p in nodes:
        need(isinstance(p, dict) and isinstance(p.get('name'), str), '节点格式无效')
        name = p['name']
        if re.search(r'^(?:\[[^\]]+\])?(?:到期时间|套餐到期|剩余流量|官网|距离下次|流量剩余|过期时间)', name):
            continue
        need(0 < len(name) <= 256 and name.isprintable() and name not in seen, '节点名称无效、重复或与策略组冲突')
        seen.add(name)
        need(p.get('type') in ('vless','vmess','trojan','ss','anytls','hysteria2','tuic','socks5','http'),
             '订阅包含不支持的节点类型')
        need(isinstance(p.get('server'), str) and p['server'] and 0 < int(p.get('port', 0)) <= 65535,
             '节点地址或端口无效')
        blocked = {'private-key-path','certificate','private-key','ca','plugin','plugin-opts','interface-name',
                   'dialer-proxy','routing-mark','key','ech-opts','ca-str','certificate-path'}
        need(not blocked.intersection(p), '不支持外部插件或文件引用')
        valid.append(p)
    need(valid, '没有可用节点')
    return {'proxies':valid, 'proxy-groups':[{'type':'select','name':GROUP,'proxies':[p['name'] for p in valid]}],
            'rules':rules(custom)}


def decode(value):
    raw = ''.join(value.split())
    return base64.b64decode(raw + '=' * (-len(raw) % 4), altchars=b'-_', validate=True).decode('utf-8-sig')


def link(text, index):
    scheme, body = text.split('://', 1)
    default = f'{scheme.upper()} {index}'
    if scheme == 'vmess':
        obj = json.loads(decode(body))
        p = dict(type=scheme, name=obj.get('ps') or default, server=obj['add'], port=int(obj['port']),
                 uuid=obj['id'], alterId=int(obj.get('aid') or 0), cipher=obj.get('scy') or 'auto',
                 tls=obj.get('tls') == 'tls')
        transport = obj.get('net') or 'tcp'
        opts = obj
    else:
        need(scheme in ('ss','vless','trojan','hysteria2','hy2'), '不支持此分享链接类型')
        if scheme == 'ss' and '@' not in body.split('#')[0]:
            data, sep, name = body.partition('#')
            body = decode(data) + sep + name
        u = url.urlsplit(scheme + '://' + body)
        opts = dict(url.parse_qsl(u.query))
        p = dict(type='hysteria2' if scheme == 'hy2' else scheme,
                 name=url.unquote(u.fragment) or default, server=u.hostname, port=u.port)
        auth = url.unquote(u.netloc.rsplit('@', 1)[0])
        need('@' in u.netloc and auth, '节点缺少认证信息')
        if scheme == 'ss':
            need('plugin' not in opts, '不支持外部插件')
            p['cipher'], p['password'] = (auth if ':' in auth else decode(auth)).split(':', 1)
            return p
        if scheme == 'vless':
            p.update(uuid=auth, tls=opts.get('security') in ('tls','reality'))
            if opts.get('flow'):
                p['flow'] = opts['flow']
            if opts.get('security') == 'reality':
                p['reality-opts'] = {'public-key':opts['pbk'], 'short-id':opts.get('sid','')}
        else:
            p['password'] = auth
        if p['type'] == 'hysteria2' and opts.get('obfs'):
            p.update({'obfs':opts['obfs'],'obfs-password':opts['obfs-password']})
        transport = opts.get('type','tcp')
    if opts.get('sni'):
        p['servername' if scheme in ('vmess','vless') else 'sni'] = opts['sni']
    if opts.get('fp'):
        p['client-fingerprint'] = opts['fp']
    need(transport in ('tcp','ws','grpc'), '不支持该传输方式')
    if transport == 'ws':
        ws = {'path':opts.get('path') or '/'}
        if opts.get('host'):
            ws['headers'] = {'Host':opts['host']}
        p.update({'network':'ws','ws-opts':ws})
    elif transport == 'grpc':
        p.update({'network':'grpc','grpc-opts':{'grpc-service-name':opts.get('serviceName') or opts.get('path','')}})
    return p


def parse(data):
    text = data.decode('utf-8-sig').strip()
    need(text, '订阅内容为空')
    if re.fullmatch(r'[A-Za-z0-9+/=_\s-]+', text) and '://' not in text:
        text = decode(text).strip()
    if re.match(r'^[\w-]+://', text):
        lines = [s.strip() for s in text.splitlines() if s.strip()]
        need(len(lines) <= 500, '订阅超过 500 个节点')
        return [link(s, i) for i, s in enumerate(lines, 1)]
    # Reject YAML aliases before construction to avoid recursive/expanding structures.
    need(not any(isinstance(t, yaml.tokens.AliasToken) for t in yaml.scan(text)), '暂不支持 YAML 别名')
    doc = yaml.safe_load(text)
    need(isinstance(doc, dict) and doc.get('proxies'), '未找到节点，请使用含 proxies 的 YAML 或分享链接订阅')
    return doc['proxies']


class NoRedirect(request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kw):
        raise InputError('订阅返回重定向，请使用最终 HTTPS 地址')


def refresh(item, custom=''):
    address = item['url']
    u = url.urlsplit(address)
    need(u.scheme == 'https' and u.hostname and u.username is None and len(address) <= 8192,
         '请输入完整的 HTTPS 订阅地址')
    tls = request.HTTPSHandler(context=ssl.create_default_context(cafile=certifi.where()))
    op = request.build_opener(request.ProxyHandler({}), NoRedirect(), tls)
    with op.open(request.Request(address, headers={'User-Agent':'mihomo/1.19.36 KiteProxy/0.2'}),timeout=15) as response:
        data = response.read(4194305)
        headers = response.headers
    need(len(data) <= 4194304, '订阅超过 4 MiB')
    try:
        nodes = parse(data)
    except InputError:
        raise
    except (LookupError, ValueError, TypeError, AttributeError, yaml.YAMLError):
        raise InputError('订阅解析失败，请检查 YAML 或分享链接格式') from None
    c = config(nodes, custom)
    names = c['proxy-groups'][0]['proxies']
    node = item.get('node')
    if node not in names:
        node = names[0]
    title = item.get('title','').strip() or headers.get('Profile-Title','').strip()
    if title.lower().startswith('base64:'):
        try:
            title = decode(title[7:])
        except ValueError:
            title = ''
    if not title or not title.isprintable() or '://' in title:
        title = '我的订阅'
    info = headers.get('Subscription-Userinfo','')
    extra = {k.lower():int(v) for k,v in re.findall(r'\b(upload|download|total|expire)\s*=\s*(\d{1,18})\b',info,re.I)}
    return dict(item, title=title[:60], extra=extra, updated=int(time.time()), config=c, group=GROUP, node=node)

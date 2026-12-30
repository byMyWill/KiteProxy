"""Local manager. Only send presentation data back to the desktop client."""
import sys, os, json, time, re, subprocess, socket, threading, fcntl, secrets, copy
import http.client, urllib.parse, tempfile, math, statistics
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor, as_completed
from subscriptions import InputError, GROUP, BUILTINS, config, rules, refresh, need

os.umask(0o077)
BIN = Path(sys.executable).parent / 'mihomo'
ROOT = Path.home()/'Library/Application Support/KiteProxy'
PORT = 17897


def private(path, data):
    temp = path.with_suffix('.tmp'+secrets.token_hex(5))
    try:
        temp.write_bytes(data)
        temp.chmod(0o600)
        os.replace(temp,path)
    finally: temp.unlink(missing_ok=True)
def dump(data):
    return json.dumps(data,ensure_ascii=False,allow_nan=False).encode()
def library():
    path = ROOT / 'library.json'
    if path.exists():
        return json.loads(path.read_bytes())
    data = dict(version=2, active='', mode='rule', items=[], custom='')
    # Upgrade only KiteProxy's own data. Keep the 0.1 file intact for rollback.
    legacy = ROOT / 'profiles.json'
    if legacy.is_file():
        old = json.loads(legacy.read_bytes())
        for item in old['items']:
            try:
                c = config(item['config']['proxies'])
                names = c['proxy-groups'][0]['proxies']
                node = item['node'] if item['node'] in names else names[0]
                fields = {k:item[k] for k in ('id','title','extra','url','updated')}
                data['items'].append(dict(fields, config=c, group=GROUP, node=node))
            except (ValueError, TypeError, KeyError):
                continue
        if data['items']:
            ids = [i['id'] for i in data['items']]
            data.update(active=old['active'] if old['active'] in ids else ids[0], mode=old['mode'])
    return data


def runtime(c,port,ctl,secret,mode):
    return dict(c,**{'mixed-port':port,'mode':mode,'bind-address':'127.0.0.1','allow-lan':False,
            'external-controller':'127.0.0.1:'+str(ctl),'secret':secret,'log-level':'warning',
            'tun':{'enable':False},'profile':{'store-selected':False}})
def prepare():
    need(BIN.is_file() and os.access(BIN, os.X_OK), '缺少内置 Mihomo，请重新安装完整应用')
    for f in ROOT.glob('run-*.json'):
        f.unlink(missing_ok=True)
    for d in ROOT.glob('probe-*'):
        if d.is_dir() and not d.is_symlink():
            (d/'check.json').unlink(missing_ok=True)


def validate(c):
    p=ROOT/('run-'+secrets.token_hex(6)+'.json')
    try:
        private(p,dump(c))
        result=subprocess.run([str(BIN),'-d',str(ROOT),'-f',str(p),'-t'],capture_output=True,timeout=12)
        need(result.returncode==0,'内核配置预检失败，原设置已保留')
    finally:p.unlink(missing_ok=True)
def available():
    with socket.socket() as s:
        s.bind(('127.0.0.1',0))
        return s.getsockname()[1]
def encode(s):
    return urllib.parse.quote(s,safe='')
class Core:
    def __init__(self):
        self.proc=None
    def alive(self):
        return self.proc is not None and self.proc.poll() is None
    def api(self,path,body=None,method='PUT',timeout=3):
        conn=http.client.HTTPConnection('127.0.0.1',self.ctl,timeout=timeout)
        try:
            conn.request('GET' if body is None else method,path,None if body is None else dump(body),
                        {'Authorization':'Bearer '+self.token,'Content-Type':'application/json'})
            r=conn.getresponse();raw=r.read()
            need(200<=r.status<300,'内核未接受操作')
            return json.loads(raw) if raw else {}
        finally:conn.close()
    def select(self,i,mode):
        node=i['node']
        for key in [i['group'],'GLOBAL']:
            self.api('/proxies/'+encode(key),{'name':node})
            need(self.api('/proxies/'+encode(key)).get('now')==node,'节点未切换')
        self.api('/configs',{'mode':mode},'PATCH')
        need(self.api('/configs')['mode'].lower()==mode,'模式未切换')
    def start(self,i,mode):
        with socket.socket() as s:
            s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            try:s.bind(('127.0.0.1',PORT))
            except OSError:raise InputError('本地端口 17897 已被占用，请关闭重复实例后重试')
        self.token=secrets.token_hex(32); self.ctl=available()
        self.path=ROOT/('run-'+secrets.token_hex(6)+'.json')
        private(self.path,dump(runtime(i['config'],PORT,self.ctl,self.token,mode)))
        try:
            self.proc=subprocess.Popen([str(BIN),'-d',str(ROOT),'-f',str(self.path)],stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
            for _ in range(100):
                if not self.alive():break
                try:self.api('/version',timeout=.4)
                except Exception:time.sleep(.08);continue
                self.select(i,mode)
                with socket.create_connection(('127.0.0.1',PORT),timeout=2):pass
                return
            raise InputError('内核启动失败，检查本地端口或配置')
        except Exception:self.stop();raise
        finally:self.path.unlink(missing_ok=True)
    def stop(self):
        if self.alive():
            self.proc.terminate()
            try:self.proc.wait(3)
            except subprocess.TimeoutExpired:self.proc.kill();self.proc.wait()
        self.proc=None

def fetch(port,url,size=0,diagnostic=False):
    # No cookies, credentials, user URLs or system proxies. Timing is end-to-end.
    args=['/usr/bin/curl','-q','-s','--proxy','http://127.0.0.1:'+str(port),'--noproxy','','-o','/dev/null',
          '--max-time','8' if size else '5','--connect-timeout','3','--max-filesize',str(size or 1024*1024),
          '-w','%{http_code} %{time_starttransfer} %{time_total} %{size_download}']
    if diagnostic:
        args+=['-A','KiteProxy/0.2 (macOS; connectivity check)']
    elif not size: args+=['-I']
    try:
        r=subprocess.run(args+[url],capture_output=True,timeout=10,env={'PATH':'/usr/bin:/bin','LC_ALL':'C'})
        code,first,total,nbytes=map(float,r.stdout.split())
        if diagnostic:
            if code>=400:return 0,'HTTP '+str(int(code))
            if 200<=code<400 and first>0:return max(1,round(first*1000)),'HTTP '+str(int(code))
            return 0, {28:'超时',7:'连接失败',60:'证书异常',35:'TLS 异常',56:'接收失败'}.get(r.returncode,'无响应')
        if r.returncode or not 200<=code<400:return 0,0
        if size and nbytes!=size:return 0,0
        return max(1,round(first*1000)),round(nbytes/(1024*1024)/max(.001,total),2) if size else 0
    except Exception:return (0,'未响应') if diagnostic else (0,0)
def display_score(ms,ok,total,jitter,rate,ai):
    if not ms:return 0
    if not rate or ai is None:return None
    value=40*ok/total+20*min(1,350/ms)+10*max(0,1-jitter/400)+15*min(1,math.log2(1+rate)/4)+15*int(ai)
    return min(round(value),100 if ai else 65)
class App:
    def __init__(self):
        self.core=Core();self.data=None;self.msg='准备中';self.busy=False;self.hist={};self.sortlock=threading.RLock()
        self.cancel=threading.Event();self.quit=threading.Event();self.worker=None
        self.tmp=None;self.health=''
    def current(self):
        return next(i for i in self.data['items'] if i['id']==self.data['active'])
    def snapshot(self):
        if not self.data:
            return dict(message=self.msg, busy=self.busy)
        common = dict(custom=self.data.get('custom',''), builtins=BUILTINS)
        if not self.data['items']:
            return dict(online=False, busy=self.busy, message=self.msg, profiles=[], **common)
        i=self.current();records=self.hist.get(i['id'],{})
        candidates=next(g['proxies'] for g in i['config']['proxy-groups'] if g['name']==i['group'])
        rows=[]
        for p in i['config']['proxies']:
            n=p['name']
            if n not in candidates:continue
            m=re.search(r'(?:流量倍率[:：]|^\[)([0-9.]+)',n)
            row={'name':n,'kind':p['type'].upper(),'cost':float(m[1]) if m and m[1].count('.')<=1 and m[1]!='.' else 1}
            row.update(records.get(n,{}))
            if row.get('rate')==0:row['score']=None
            rows.append(row)
        return dict(online=self.core.alive(),busy=self.busy,mode=self.data['mode'],active=i['id'],selected=i['node'],message=self.msg,
           health=self.health,rows=rows,**common,profiles=[dict(id=p['id'],title=p['title'],count=len(p['config']['proxies']),rules=len(p['config']['rules']),
            updated=p['updated'] or 0,used=int(p['extra'].get('upload',0))+int(p['extra'].get('download',0)),total=int(p['extra'].get('total',0)),expiry=int(p['extra'].get('expire') or 0)) for p in self.data['items']])
    def send(self,msg=None):
        with self.sortlock:
            if msg is not None:self.msg=msg
            if not self.quit.is_set():
                print(dump(self.snapshot()).decode(),flush=True)
    def boot(self):
        ROOT.mkdir(mode=0o700,parents=True,exist_ok=True)
        need(not ROOT.is_symlink(),'数据目录异常')
        ROOT.chmod(0o700)
        self.lock=open(ROOT/'.lock','a')
        try:fcntl.flock(self.lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        except OSError:raise InputError('另一个轻舟实例正在运行')
        prepare()
        self.data=library()
        if not self.data['items']:
            self.send('请在「我的订阅」添加 HTTPS 订阅')
            return
        if (ROOT/'measurements.json').exists():
            try:self.hist=json.loads((ROOT/'measurements.json').read_bytes())
            except ValueError:pass
        self.core.start(self.current(),self.data['mode'])
        self.save()
        self.send('独立内核已就绪')
    def save(self):
        private(ROOT/'library.json',dump(self.data))
    def reset_network(self):
        need(self.data and self.data['items'],'请先添加订阅')
        self.send('正在重建代理连接…')
        self.core.stop()
        self.health=''
        self.hist={}
        self.core.start(self.current(), self.data['mode'])
        private(ROOT/'measurements.json',dump({}))
        self.send('网络已刷新 · 已保留当前节点和模式')
    def update(self,action,value):
        need(self.data,'管理程序尚未就绪')
        old=copy.deepcopy(self.data)
        i=self.current() if old['items'] else None
        need(i or action in ('add','rules'),'请先添加订阅')
        if action in ('select','mode'):
            if action=='select':
                need(value in [r['name'] for r in self.snapshot()['rows']],'该节点不可用')
                i['node']=value
            else:
                need(value in ('global','rule','direct'),'模式无效')
                self.data['mode']=value
            try:self.core.select(i,self.data['mode']);self.save()
            except Exception:
                self.data=old;self.core.select(self.current(),old['mode']);raise
            self.health='';self.send('设置已保存，仅影响轻舟的新连接')
            return
        candidate = copy.deepcopy(old)
        items = candidate['items']
        custom = candidate.get('custom','')
        if action=='add':
            entry = json.loads(value)
            address = entry['url'].strip()
            need(not any(p['url']==address for p in items),'该订阅已存在')
            item = refresh(dict(id=secrets.token_hex(10),title=entry['title'],url=address),custom)
            items.append(item)
            candidate['active']=item['id']
        elif action=='refresh':
            items[old['items'].index(i)] = refresh(i,custom)
        elif action=='switch':
            need(any(p['id']==value for p in items),'订阅不存在')
            candidate['active']=value
        elif action=='rules':
            compiled=rules(value)
            candidate['custom']=value
            for p in items:
                p['config']['rules']=compiled
        elif action=='remove':
            need(any(p['id']==value for p in items),'订阅不存在')
            candidate['items']=items=[p for p in items if p['id']!=value]
            if value==candidate['active']:
                candidate['active']=items[0]['id'] if items else ''
        else:raise InputError('未知请求')
        target = next((p for p in items if p['id']==candidate['active']),None)
        reload = action!='remove' or value==old['active']
        if target and reload:
            validate(runtime(target['config'],PORT,17991,secrets.token_hex(20),candidate['mode']))
        need(not self.quit.is_set(),'操作已取消')
        was_running = self.core.alive()
        try:
            if reload:
                self.core.stop()
                if target:
                    self.core.start(target,candidate['mode'])
            self.data=candidate
            self.save()
        except Exception:
            self.data=old
            if reload:
                self.core.stop()
                if i and was_running:self.core.start(i,old['mode'])
            raise
        self.health=''
        if action in ('remove','refresh'):
            self.hist.pop(value if action=='remove' else i['id'], None)
            private(ROOT/'measurements.json',dump(self.hist))
        self.send({'rules':'规则已保存 · 规则模式下生效','remove':'已移除订阅',
                   'add':'订阅已添加并启用','switch':'订阅已切换'}.get(action,'订阅已更新'))
    def measure(self,full,target=''):
        i=self.current();c=i['config']
        rows=[r['name'] for r in self.snapshot()['rows']]
        records=self.hist.setdefault(i['id'],{})
        if not full:
            need(not target or target in rows,'无此节点')
            rows=[target or i['node']]
        need(len(rows)<=80,'单轮最多支持 80 个节点')
        ports={}
        for n in rows:
            p=available()
            while p in ports.values() or p==PORT:p=available()
            ports[n]=p
        with tempfile.TemporaryDirectory(prefix='probe-',dir=ROOT) as d:
            config={'mode':'rule','log-level':'silent','allow-lan':False,'ipv6':c.get('ipv6',False),'dns':c.get('dns',{}),
                'proxies':[n for n in c['proxies'] if n['name'] in ports],
                'listeners':[{'name':'p'+str(p),'type':'http','listen':'127.0.0.1','port':p,'proxy':n} for n,p in ports.items()],
                'rules':['MATCH,REJECT']}
            f=Path(d)/'check.json';private(f,dump(config))
            self.tmp=subprocess.Popen([str(BIN),'-d',d,'-f',str(f)],stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
            try:
                for _ in range(60):
                    if self.tmp.poll() is not None:raise InputError('独立测速内核启动失败')
                    try:
                        with socket.create_connection(('127.0.0.1',ports[rows[0]]),timeout=.2):break
                    except OSError:time.sleep(.08)
                else:raise InputError('测速端口未就绪')
                f.unlink(missing_ok=True)
                def sample(n,rounds):
                    times=[]
                    for _ in range(rounds):
                        if self.cancel.is_set():break
                        times.append(fetch(ports[n],'https://www.gstatic.com/generate_204')[0])
                    return times
                def metric(times,rate=None,ai=None):
                    good=[t for t in times if t]; count=max(1,len(times))
                    ms=round(statistics.median(good)) if good else 0
                    jitter=max(good)-min(good) if good else 0
                    return dict(ms=ms,ok=len(good),attempts=count,jitter=jitter,rate=rate,ai=ai,
                        score=display_score(ms,len(good),count,jitter,rate,ai),stamp=time.time())
                samples={}
                with ThreadPoolExecutor(max_workers=4) as pool:
                    fs={pool.submit(sample,n,1):n for n in rows}
                    for ftr in as_completed(fs):
                        if self.cancel.is_set():break
                        n=fs[ftr];samples[n]=ftr.result()
                        records[n]=metric(samples[n]);self.send('连通测试  %d / %d'%(len(samples),len(rows)))
                poolnames=sorted((n for n in samples if samples[n][0]),key=lambda n:samples[n][0])[:5]
                if full and i['node'] not in poolnames and samples.get(i['node'],[0])[0]:poolnames.append(i['node'])
                for idx,n in enumerate(poolnames):
                    if self.cancel.is_set():break
                    self.send('深测  %d / %d  ·  %s'%(idx+1,len(poolnames),n.split('流量倍率')[0].rstrip('-')))
                    times=samples[n]+sample(n,2)
                    if self.cancel.is_set():break
                    ai=bool(fetch(ports[n],'https://chatgpt.com/')[0])
                    if self.cancel.is_set():break
                    _,rate=fetch(ports[n],'https://speed.cloudflare.com/__down?bytes=1048576',1048576)
                    records[n]=metric(times,rate,ai)
                private(ROOT/'measurements.json',dump(self.hist))
                self.send('已停止本轮测试' if self.cancel.is_set() else ('测速完成 · 未自动切换节点' if poolnames else '探测站点无响应，无法排名'))
            finally:
                self.tmp.terminate()
                try:self.tmp.wait(2)
                except subprocess.TimeoutExpired:self.tmp.kill();self.tmp.wait()
                self.tmp=None
    def run(self,a,v):
        try:
            if a=='start':
                if self.data and self.data['items'] and hasattr(self,'lock'):
                    self.core.start(self.current(),self.data['mode']);self.send('内核已恢复')
                else:
                    if hasattr(self,'lock'):self.lock.close()
                    self.boot()
            elif a=='reset':self.reset_network()
            elif a in ('test','single'):self.measure(a=='test',v)
            elif a=='check':
                results=[]
                for label,url in [('知乎','https://www.zhihu.com/'),('菜鸟','https://www.runoob.com/'),('GitHub','https://github.com/'),('ChatGPT','https://chatgpt.com/')]:
                    if self.cancel.is_set():break
                    ms,status=fetch(PORT,url,diagnostic=True)
                    results.append(label+(' '+str(ms)+'ms' if ms else ' '+status))
                    self.health='   ·   '.join(results);self.send('正在验证本地代理')
                self.send('验证结束 · HTTP 4xx 表示已收到站点响应，但请求未获准')
            else:self.update(a,v)
        except ValueError as e:
            self.msg=str(e) if isinstance(e,InputError) else '数据格式无效，请核对订阅'
        except Exception as e:self.msg='操作失败 · '+type(e).__name__+'，请检查网络或本机权限'
        finally:
            with self.sortlock:
                self.busy=False;self.send()
    def launch(self,a,v=''):
        if a=='cancel':self.cancel.set();return
        with self.sortlock:
            if self.busy or self.quit.is_set():return
            self.busy=True;self.cancel.clear()
            self.worker=threading.Thread(target=self.run,args=(a,v),daemon=True)
            self.worker.start()
    def loop(self):
        self.launch('start')
        def watch():
            while not self.quit.wait(3):
                with self.sortlock:
                    if not self.busy and self.data and self.core.proc is not None and not self.core.alive():
                        self.launch('start')
        watcher=threading.Thread(target=watch,daemon=True)
        watcher.start()
        try:
            for line in sys.stdin:
                cmd=json.loads(line)
                if cmd['action']=='quit':break
                self.launch(cmd['action'],cmd.get('value',''))
        finally:
            self.quit.set();self.cancel.set()
            watcher.join()
            if self.tmp and self.tmp.poll() is None:self.tmp.terminate()
            if self.worker:self.worker.join()
            self.core.stop()
def self_test():
    # Use a private directory and a random port. Do not inspect the user's library.
    global ROOT, PORT
    with tempfile.TemporaryDirectory() as temp:
        ROOT = Path(temp)
        PORT = available()
        app = App()
        try:
            import subscriptions
            subscriptions.ssl.create_default_context(cafile=subscriptions.certifi.where())
            app.boot()
            assert not app.data['items']
            c = config(subscriptions.parse(b'proxies: [{name: Demo, type: http, server: 127.0.0.1, port: 9}]'))
            app.data.update(active='demo',items=[dict(id='demo',title='Demo',config=c,group=GROUP,
                            node='Demo',extra={},updated=0,url='https://example.invalid')])
            app.update('rules','DOMAIN,example.invalid,REJECT')
            first = app.core.proc.pid
            app.reset_network()
            assert app.core.proc.pid != first and app.core.alive()
            assert library()['custom']=='DOMAIN,example.invalid,REJECT'
            assert app.core.api('/proxies/Kite')['now']=='Demo'
            # Check the actual mixed port after restart, without any public network requests.
            import http.server
            class Local(http.server.BaseHTTPRequestHandler):
                def do_HEAD(self):
                    self.send_response(204)
                    self.end_headers()
                def log_message(self, *args):
                    pass
            with http.server.HTTPServer(('127.0.0.1',0),Local) as server:
                server.timeout=5
                thread=threading.Thread(target=server.handle_request)
                thread.start()
                ms,_=fetch(PORT,'http://127.0.0.1:%d/'%server.server_port)
                thread.join()
                assert ms>0, 'Loopback request through the refreshed proxy failed'
            print('Bundled parser, CA, rules, core restart and loopback proxy request OK')
        finally:
            app.core.stop()
            app.lock.close()


if __name__=='__main__':
    sys.stdin.reconfigure(encoding='utf-8')
    sys.stdout.reconfigure(encoding='utf-8')
    if sys.argv[1:] == ['--self-test']:
        self_test()
    else:
        App().loop()

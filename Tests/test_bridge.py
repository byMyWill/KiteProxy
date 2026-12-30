import unittest,sys,tempfile,contextlib,io,os,json
from pathlib import Path
from unittest.mock import patch
sys.path.insert(0,sys.argv.pop(1) if len(sys.argv)>1 else str(Path(__file__).resolve().parents[1]/'Sources'))
import bridge as b
import subscriptions as sub
import base64
def sample():
    c={'proxies':[{'type':'trojan','name':name,'password':'synthetic-secret','server':'example.invalid','port':443} for name in ['剩余流量：测试','A','B']],
       'proxy-groups':[{'name':'Test','type':'select','proxies':['A','B']}],
       'rules':['MATCH,Test'],'dns':{'listen':'0.0.0.0:53'},'tun':{'enable':True},'listeners':[{}],'external-controller':'x','secret':'ignore'}
    return c
class Test(unittest.TestCase):
    def test_filter(self):
        c=b.config(sample()['proxies'])
        self.assertEqual(c['proxy-groups'][0]['proxies'], ['A','B'])
        self.assertEqual(c['rules'][-1],'MATCH,Kite')
    def test_isolation(self):
        c=b.runtime(b.config(sample()['proxies']),17897,30000,'random','rule')
        self.assertEqual(c['external-controller'],'127.0.0.1:30000')
        self.assertFalse(c['tun']['enable']);self.assertFalse(c['allow-lan'])
        self.assertEqual(c['secret'],'random');self.assertNotIn('listeners',c)
    def test_secret(self):
        a=b.App();a.data={'active':'one','mode':'rule','items':[dict(id='one',title='test',group='Test',node='A',extra={},updated=0,url='https://example.org/private',config=sample())]}
        self.assertNotIn('synthetic-secret',str(a.snapshot()))
        self.assertNotIn('example.org',str(a.snapshot()))
    def test_rules(self):
        out=b.rules('# header\nDOMAIN-SUFFIX,Example.com,proxy\nIP-CIDR,10.0.0.0/8,REJECT')
        self.assertEqual(out[:2],['DOMAIN-SUFFIX,example.com,Kite','IP-CIDR,10.0.0.0/8,REJECT,no-resolve'])
        self.assertEqual(out[-1],'MATCH,Kite')
        for invalid in ['MATCH,DIRECT','IP-CIDR,::1/128,DIRECT','DOMAIN,bad host,DIRECT',
                        'DOMAIN,x.invalid,OTHER','DOMAIN,x.invalid,PROXY,unexpected','RULE-SET,x,PROXY']:
            with self.assertRaisesRegex(ValueError,'第 1 行'):
                b.rules(invalid)
    def test_private(self):
        with tempfile.TemporaryDirectory() as t:
            p=Path(t)/'x';b.private(p,b'1');b.private(p,b'2')
            self.assertEqual(p.read_bytes(),b'2');self.assertEqual(p.stat().st_mode&0o777,0o600)
    def test_bad_source(self):
        for address in ('http://example.org', 'https://foo:bar@example.org','file:///tmp/foo'):
            with self.assertRaises(ValueError):b.refresh({'url':address})
    def test_score(self):
        self.assertEqual(b.display_score(0,0,1,0,None,None),0)
        self.assertIsNone(b.display_score(20,1,1,0,None,None))
        self.assertEqual(b.display_score(150,3,3,0,16,True),100)
        self.assertLess(b.display_score(150,1,3,500,1,False),65)
    def test_external(self):
        c=sample();c['proxies'][1]['plugin']='not-allowed'
        with self.assertRaises(ValueError):b.config(c['proxies'])
    def test_rollback(self):
        a=b.App();a.data={'active':'one','mode':'rule','items':[dict(id='one',title='test',group='Test',node='A',extra={},updated=0,config=sample())]}
        with patch.object(a.core,'select',side_effect=[ValueError('reject'),None]):
            with self.assertRaises(ValueError):a.update('select','B')
        self.assertEqual(a.current()['node'],'A')
    def test_fetch(self):
        from types import SimpleNamespace
        with patch.object(b.subprocess,'run',return_value=SimpleNamespace(stdout=b'200 0.3 0.5 1048576',returncode=0)):
            self.assertEqual(b.fetch(1,'https://example.org',1048576),(300,2.0))
            self.assertEqual(b.fetch(1,'https://example.org',2048),(0,0))
    def test_share_links(self):
        def encoded(raw):
            return base64.urlsafe_b64encode(raw.encode()).decode().rstrip('=')
        vm = json.dumps({'ps':'vm','add':'node.invalid','port':'443','id':'demo','net':'ws'})
        auth = encoded('aes-256-gcm:password')
        links = [f'vmess://{encoded(vm)}',f'ss://{auth}@ss.invalid:443#SS',
                 'trojan://abc@test.invalid:443?sni=node.invalid#Trojan',
                 'vless://id@test.invalid:443?security=tls&type=ws&path=%2Fa#Test',
                 'hy2://pass@node.invalid:443#HY']
        for raw in ('\n'.join(links),encoded('\n'.join(links))):
            ps = b.config(sub.parse(raw.encode()))['proxies']
            self.assertEqual([p['type'] for p in ps],['vmess','ss','trojan','vless','hysteria2'])
            self.assertEqual(ps[3]['ws-opts']['path'],'/a')
            self.assertEqual(ps[1]['password'],'password')

    def test_plan(self):
        from unittest.mock import MagicMock
        resp = MagicMock()
        resp.__enter__.return_value=resp
        resp.headers={'Profile-Title':'base64:VGVzdA==',
                      'Subscription-Userinfo':'Upload=12; download=30; TOTAL = 400; expire=1700000000'}
        resp.read.return_value=b.dump(sample())
        with patch.object(sub.request,'build_opener') as op:
            op.return_value.open.return_value=resp
            item=b.refresh(dict(id='one',url='https://example.invalid/sub',node='B'))
            self.assertEqual(item['title'],'Test')
            self.assertEqual(item['node'],'B')
            self.assertNotIn('dns',item['config'])
            a=b.App()
            a.data=dict(items=[item],active='one',mode='rule')
            plan=a.snapshot()['profiles'][0]
            self.assertEqual((plan['count'],plan['total'],plan['used'],plan['expiry']),(2,400,42,1700000000))
            resp.read.return_value=b'<html>error</html>'
            with self.assertRaises(ValueError): b.refresh(item)
            resp.read.return_value=b'X'*4194305
            with self.assertRaises(ValueError): b.refresh(item)

    def test_yaml(self):
        self.assertEqual(sub.parse(b'proxies:\n  - name: ABC')[0]['name'],'ABC')
        with self.assertRaises(ValueError):sub.parse(b'proxies: &p [*p]')
        with self.assertRaises(ValueError):b.config(sample()['proxies']*2)

class Lifecycle(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root=Path(temp.name)
        self.enterContext(patch.object(b,'ROOT',self.root))
        self.enterContext(contextlib.redirect_stdout(io.StringIO()))
        self.a=b.App()
        self.a.data=b.library()
        self.entry=dict(id='one',title='Demo',config=b.config(sample()['proxies']),group='Kite',
                        node='B',extra={},updated=0,url='https://example.invalid')
        self.validate=self.enterContext(patch.object(b,'validate'))
        self.start=self.enterContext(patch.object(self.a.core,'start'))
        self.stop=self.enterContext(patch.object(self.a.core,'stop'))

    def add(self):
        with patch.object(b,'refresh',return_value=self.entry):
            self.a.update('add',json.dumps(dict(title='Demo',url=self.entry['url'])))
        self.stop.reset_mock()
        self.start.reset_mock()

    def test_fresh(self):
        self.assertEqual(self.a.snapshot()['profiles'],[])
        self.a.update('rules','DOMAIN,test.invalid,DIRECT')
        self.assertEqual(b.library()['custom'],'DOMAIN,test.invalid,DIRECT')
        self.start.assert_not_called()
        self.add()
        self.assertEqual(self.a.current()['node'],'B')
        with self.assertRaises(ValueError):self.a.update('add',json.dumps(self.entry))
        self.a.update('remove','one')
        self.assertFalse(b.library()['items'])

    def test_upgrade(self):
        old=dict(items=[self.entry],active='one',mode='global')
        (self.root/'profiles.json').write_bytes(b.dump(old))
        upgraded=b.library()
        self.assertEqual(upgraded['version'],2)
        self.assertEqual(upgraded['mode'],'global')
        self.assertEqual(upgraded['items'][0]['node'],'B')
        self.assertEqual((self.root/'profiles.json').read_bytes(),b.dump(old))

    def test_preflight_failure(self):
        self.add()
        before=b.library()
        self.validate.side_effect=ValueError('bad')
        with self.assertRaises(ValueError):self.a.update('rules','DOMAIN,example.org,REJECT')
        self.stop.assert_not_called()
        self.assertEqual(self.a.data,before)
        self.assertEqual(b.library(),before)

    def test_restart_failure(self):
        self.add()
        before=b.library()
        self.start.side_effect=[ValueError('bad'),None]
        with patch.object(self.a.core,'alive',return_value=True):
            with self.assertRaises(ValueError):self.a.update('rules','DOMAIN,example.org,REJECT')
        self.assertEqual(self.start.call_count,2)
        self.assertEqual(self.a.data,before)
        self.assertEqual(b.library(),before)

    def test_reset(self):
        self.add()
        self.a.hist={'one':{'cached':123}}
        self.a.health='stale'
        self.a.reset_network()
        self.assertFalse(self.a.hist)
        self.assertFalse(self.a.health)
        self.stop.assert_called_once()
        self.start.assert_called_once_with(self.entry,'rule')
        self.assertEqual(self.a.current()['node'],'B')

if __name__=='__main__':unittest.main()

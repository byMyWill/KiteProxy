import unittest,sys,tempfile,contextlib,io,os,json
from pathlib import Path
from unittest.mock import patch
sys.path.insert(0,sys.argv.pop(1) if len(sys.argv)>1 else str(Path(__file__).resolve().parents[1]/'Sources'))
import bridge as b
def sample():
    c={'proxies':[{'type':'trojan','name':name,'password':'synthetic-secret'} for name in ['剩余流量：测试','A','B']],
       'proxy-groups':[{'name':'Test','type':'select','proxies':['A','B']}],
       'rules':['MATCH,Test'],'dns':{'listen':'0.0.0.0:53'},'tun':{'enable':True},'listeners':[{}],'external-controller':'x','secret':'ignore'}
    return c
class Test(unittest.TestCase):
    def test_filter(self):
        c=b.base(sample());self.assertEqual(b.names(c),['A','B']);self.assertNotIn('listen',c['dns'])
        self.assertEqual(b.selection(c,'B'),('Test','B'))
        self.assertEqual(b.selection(c,'missing'),('Test','A'))
    def test_isolation(self):
        c=b.runtime(b.base(sample()),17897,30000,'random','rule')
        self.assertEqual(c['external-controller'],'127.0.0.1:30000')
        self.assertFalse(c['tun']['enable']);self.assertFalse(c['allow-lan'])
        self.assertEqual(c['secret'],'random');self.assertNotIn('listeners',c)
    def test_secret(self):
        a=b.App();a.data={'active':'one','mode':'rule','items':[dict(id='one',title='test',group='Test',node='A',extra={},updated=0,url='https://example.org/private',config=sample())]}
        self.assertNotIn('synthetic-secret',str(a.snapshot()))
        self.assertNotIn('example.org',str(a.snapshot()))
    def test_overlay(self):
        c=b.overlay(sample(),{'prepend':['a','b'],'append':['c'],'delete':['MATCH,Test']})
        self.assertEqual(c['rules'],['a','b','c'])
    def test_private(self):
        with tempfile.TemporaryDirectory() as t:
            p=Path(t)/'x';b.private(p,b'1');b.private(p,b'2')
            self.assertEqual(p.read_bytes(),b'2');self.assertEqual(p.stat().st_mode&0o777,0o600)
    def test_bad_source(self):
        for s in ['../secret','/tmp/foo','./abc']:
            with self.assertRaises(ValueError):b.child(Path('/tmp'),s)
        with self.assertRaises(ValueError):b.refresh({'url':'http://example.org'})
    def test_score(self):
        self.assertEqual(b.display_score(0,0,1,0,None,None),0)
        self.assertIsNone(b.display_score(20,1,1,0,None,None))
        self.assertEqual(b.display_score(150,3,3,0,16,True),100)
        self.assertLess(b.display_score(150,1,3,500,1,False),65)
    def test_external(self):
        c=sample();c['proxies'][0]['plugin']='not-allowed'
        with self.assertRaises(ValueError):b.base(c)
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
if __name__=='__main__':unittest.main()

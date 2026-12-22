from pathlib import Path
from tempfile import TemporaryDirectory
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from build_routes import compile_lists,core

with TemporaryDirectory() as d:
    p=Path(d)
    (p/"direct.txt").write_text("")
    def build(a,b):
        (p/'vpn.txt').write_text(a)
        (p/'proxy.txt').write_text(b)
        compile_lists(p,p)
    build('EXAMPLE.org\n192.0.2.0/24','2001:db8::/64\nexample.com')
    assert 'proxy6 { 2001:db8::/64 }' in (p/'lists.nft').read_text()
    assert '/example.org/4#inet#flint#vpn_dns4,6#inet#flint#vpn_dns6' in (p/'flint.conf').read_text()
    for a,b in [('example.org','sub.example.org'),('192.0.2.0/24','192.0.2.1'),('https://test.com',''),('; drop','')]:
        try: build(a,b)
        except ValueError: continue
        raise AssertionError(a)
for name in ('sing-box','proxy','xray'):
    for bad in ({'type':'direct'},{'protocol':'freedom'},{'type':'socks','detour':'direct'}):
        try: core(name,bad)
        except ValueError: continue
        raise AssertionError(name)
    cfg=core(name,{'protocol':'vless'} if name=='xray' else {'type':'socks'})
    assert len(cfg['outbounds'])==1
    assert cfg['inbounds'][0].get('stack')==(None if name=='xray' else 'gvisor')
    assert 'stack' not in cfg['inbounds'][0].get('settings',{})
print('PASS')

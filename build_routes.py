"""Offline policy compiler. Only explicit, validated data enters nft/dnsmasq."""
import ipaddress as ip
import json, re, shutil, tempfile, os
from pathlib import Path

root = Path(__file__).resolve().parent
names = ('direct', 'vpn', 'proxy')
def compile_lists(source, dest, extra=None):
    domains, networks = {}, []
    commands = [f'flush set inet flint {n}{v}' for n in names for v in (4,6)]
    dns = []
    for n in names:
        entries = (source / (n+'.txt')).read_text().splitlines()
        for line in entries + (extra or {}).get(n,[]):
            s = line.split('#')[0].strip().lower()
            if not s:
                continue
            try:
                a = ip.ip_network(s)
            except ValueError:
                if not (len(s)<=253 and re.fullmatch(r'(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{1,62}',s)):
                    raise ValueError(f'Invalid rule: {s}')
                for old, owner in domains.items():
                    if owner != n and (('.'+old).endswith('.'+s) or ('.'+s).endswith('.'+old)):
                        raise ValueError('Domain policies overlap')
                if s not in domains:
                    dns.append(f'nftset=/{s}/4#inet#flint#{n}_dns4,6#inet#flint#{n}_dns6')
                domains[s]=n
            else:
                if any(a.version==b.version and a.overlaps(b) and n!=owner for b,owner in networks):
                    raise ValueError('IP policies overlap')
                if (a,n) not in networks:
                    networks.append((a,n))
                    commands.append(f'add element inet flint {n}{a.version} {{ {a} }}')
    (dest/'lists.nft').write_text('\n'.join(commands)+'\n')
    (dest/'flint.conf').write_text('\n'.join(dns)+'\n')
    print(f'{len(domains)} domains, {len(networks)} networks')

def core(name, outbound):
    x = name == 'xray'
    dev = {'xray':'fl-xray','sing-box':'fl-sing','proxy':'fl-proxy'}[name]
    if not isinstance(outbound,dict):
        raise ValueError('Expected one outbound object')
    if x:
        if set(outbound)-{'protocol','settings','streamSettings','tag','mux'} or outbound.get('protocol') not in ('vless','vmess','trojan','shadowsocks','socks'):
            raise ValueError('Unsupported Xray outbound')
        inbound = dict(protocol='tun',settings=dict(name=dev,mtu=1380,gateway=["198.18.0.9/30"],autoSystemRoutingTable=[]))
        return dict(inbounds=[inbound],outbounds=[outbound])
    if outbound.get('type') not in ('vless','vmess','trojan','shadowsocks','socks','hysteria2','tuic') or 'detour' in outbound:
        raise ValueError('Unsupported sing-box outbound')
    addr = '198.18.0.1/30' if name=='sing-box' else '198.18.0.5/30'
    # The default stack re-enters TCP through the fw4 input chain, which rejects it.
    inbound = dict(type='tun',interface_name=dev,address=[addr],auto_route=False,mtu=1380,stack='gvisor')
    return dict(inbounds=[inbound],outbounds=[dict(outbound,tag='exit')],route=dict(final='exit'))

def build():
    os.umask(0o077)
    out = root/'private'
    out.mkdir(mode=0o700,exist_ok=True)
    dest = Path(tempfile.mkdtemp(prefix='bundle-',dir=out))
    for f in (root/'router').iterdir():
        if f.is_file() and not f.name.startswith('.'):
            shutil.copy(f,dest/f.name)
    for helper in (root/'scripts').glob('*.sh'):
        shutil.copy(helper,dest/helper.name)
    from services import render
    render(dest)
    from sites import load_sites
    compile_lists(root/'rules',dest,load_sites(out))
    password=out/'adguard.hash'
    if password.exists():
        hashed=password.read_text().strip()
        if not re.fullmatch(r'\$2[aby]\$[0-9]{2}\$[./0-9A-Za-z]{53}',hashed):
            raise ValueError('Invalid AdGuard Home bcrypt hash')
        template=(root/'config'/'adguard.yaml.in').read_text()
        (dest/'AdGuardHome.yaml').write_text(template.replace('@HASH@',hashed))
        (dest/'upstream.conf').write_text('no-resolv\nserver=127.0.0.1#5353\n')
    else:
        print('AdGuard not configured. Run ./flintctl dns init to include DNS.')
    secrets = dest/'private'
    secrets.mkdir(mode=0o700)
    for name in ('amnezia','sing-box','xray','proxy'):
        address = out/(name+'.ip')
        if not address.exists():
            continue
        expected = ip.IPv4Address(address.read_text().strip())
        (secrets/address.name).write_text(str(expected)+'\n')
        if name == 'amnezia':
            # Only awg setconf syntax. No wg-quick hooks or automatic routes.
            cfg=(out/'amnezia.conf').read_text()
            if re.search(r'(?im)^\s*(Address|DNS|Table|MTU|PreUp|PostUp|PreDown|PostDown|SaveConfig)\s*=',cfg):
                raise ValueError('Use stripped awg setconf format')
            addr=ip.IPv4Interface((out/'amnezia.addr').read_text().strip())
            if addr.network.prefixlen!=32:
                raise ValueError('Expected a /32 AmneziaWG address')
            (secrets/'amnezia.addr').write_text(str(addr)+'\n')
            (secrets/'amnezia.conf').write_text(cfg)
        else:
            data=json.loads((out/(name+'.json')).read_text())
            (secrets/(name+'.json')).write_text(json.dumps(core(name,data))+'\n')
        print('Configured:',name)
    print(dest)
if __name__=='__main__':
    build()

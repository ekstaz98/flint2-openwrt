"""Compile local-only services. Device identifiers live outside Git."""
import ipaddress as ip
import json, re, os, tempfile
from pathlib import Path
root=Path(__file__).resolve().parent

def settings():
    src=root/'private/services.json'
    if not src.exists():
        src=root/'config/services.json'
    cfg=json.loads(src.read_text())
    if set(cfg) != {'usb_uuid','tailscale_ip','trusted_devices','allow_ssh'}:
        raise ValueError('Unexpected services.json fields')
    uuid=cfg['usb_uuid']
    if not isinstance(uuid,str) or (uuid and not re.fullmatch('[a-fA-F0-9]{8}-(?:[a-fA-F0-9]{4}-){3}[a-fA-F0-9]{12}',uuid)):
        raise ValueError('Expected an ext4 UUID')
    ts=cfg['tailscale_ip']
    peers=cfg['trusted_devices']
    if type(cfg['allow_ssh'])!=bool or not isinstance(peers,list) or not isinstance(ts,str):
        raise ValueError('Invalid service settings')
    if bool(ts)!=bool(peers) or ts in peers or (cfg['allow_ssh'] and not peers):
        raise ValueError('Set a router address and separate trusted peers together')
    for addr in peers+([ts] if ts else []):
        if not isinstance(addr,str) or ip.IPv4Address(addr) not in ip.ip_network('100.64.0.0/10'):
            raise ValueError('Expected Tailscale IPv4')
    home=dict(line.split('=',1) for line in (root/'private/home').read_text().splitlines())
    lan=ip.IPv4Interface(home['LAN']+'/24')
    if not lan.ip.is_private or lan.ip.is_loopback or lan.ip==lan.network.network_address or lan.ip==lan.network.broadcast_address:
        raise ValueError('Expected private LAN address')
    return cfg,lan

def render(dest):
    cfg,lan=settings()
    ts=cfg['tailscale_ip']
    uuid=cfg['usb_uuid'].lower()
    addresses=[str(lan.ip)]+([ts] if ts else [])
    def write(name,content):
        (dest/name).write_text(content+'\n')
    def template(name,values):
        s=(root/'config'/(name+'.in')).read_text()
        for k,v in values.items(): s=s.replace('@'+k+'@',v)
        write(name,s)
    template('nginx.conf',{'LISTEN':f'listen {lan.ip}:8080;'})
    if ts:
        content=(dest/'nginx.conf').read_text().replace(f'listen {lan.ip}:',f'listen {ts}:')
        write('nginx-tail.conf',content.replace('flint-nginx','flint-tail'))
    template('smb.conf',{'INTERFACES':' '.join(addresses)})
    if uuid:
        write('mount.uci',f'''set fstab.flint=mount
set fstab.flint.target='/mnt/flint'
set fstab.flint.uuid='{uuid}'
set fstab.flint.fstype='ext4'
set fstab.flint.options='rw,nosuid,nodev,noexec'
set fstab.flint.enabled='1'\n''')
    write('usb.uuid',uuid)
    write('tail.ip',ts)
    write('home.conf',f'host-record=flint.home.arpa,{lan.ip}')
    ports='445, 8080' if uuid else '8080'
    rules=[f'iifname "br-lan" ip saddr {lan.network} ip daddr {lan.ip} tcp dport {{ {ports} }} accept']
    if ts:
        peers=', '.join(sorted(set(cfg['trusted_devices'])))
        allowed=ports+(', 22' if cfg['allow_ssh'] else '')
        rules.append(f'iifname "tailscale0" ip saddr {{ {peers} }} ip daddr {ts} tcp dport {{ {allowed} }} accept')
    rules+=['iifname "tailscale0" drop','iifname != "lo" tcp dport { 445, 8080 } drop']
    write('input.nft','\n'.join(rules))
    write('ts-forward.nft','iifname "tailscale0" drop\noifname "tailscale0" drop')
    print('nginx: enabled | Samba:', 'configured' if uuid else 'off', '| Tailscale peers:',len(cfg['trusted_devices']))

def build_services():
    os.umask(0o077)
    private=root/'private'
    private.mkdir(exist_ok=True,mode=0o700)
    dest=Path(tempfile.mkdtemp(dir=private,prefix='services-'))
    import shutil
    for file in ('flint-services','usb-watch','tail-start','index.html','service-run'):
        shutil.copy(root/'router'/file,dest/file)
    render(dest)
    print(dest)

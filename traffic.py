"""Render vnStat 2 JSON locally without aggregating overlapping interfaces."""
import csv, json, sys, re

LABELS={'br-lan':'LAN','br-vpn':'VPN LAN','fl-awg':'AmneziaWG','fl-sing':'sing-box',
        'fl-xray':'Xray','fl-proxy':'PROXY','tailscale0':'Tailscale'}

def size(n):
    for unit in ('B','KiB','MiB','GiB','TiB','PiB'):
        if n<1024: break
        n/=1024
    return f'{n:.2f} {unit}'

def render(stream, mode, only=''):
    wan=stream.readline().strip()
    data=json.load(stream)
    if str(data.get('jsonversion'))!='2': raise ValueError('Expected vnStat JSON v2')
    if only=='wan':
        if not wan or wan=='-': raise ValueError('WAN is offline. Specify its device name.')
        only=wan
    devices=[d for d in data['interfaces'] if not only or d['name']==only]
    if not devices: raise ValueError('No matching interface')
    devices.sort(key=lambda d:(d['name']!=wan,d['name']))
    if mode=='csv':
        writer=csv.writer(sys.stdout)
        writer.writerow(['device','role','day','rx_bytes','tx_bytes','total_bytes'])
    else:
        print(f'{"Interface":<16} {"Role":<12} {"Period":<16} {"RX":>13} {"TX":>13} {"RX+TX":>13}')
    for dev in devices:
        name=dev['name']
        if not re.fullmatch('[a-zA-Z0-9_][a-zA-Z0-9_.:-]*',name): raise ValueError('Unexpected interface name')
        label='WAN' if name==wan else LABELS.get(name,'other')
        t=dev['traffic']
        rows=[t['total']] if mode=='show' else t['day' if mode=='csv' else mode]
        if not rows and mode!='csv': print(name,'— нет данных за период')
        for row in rows:
            period='total'
            if mode!='show':
                d=row['date']
                period=f"{d['year']:04d}-{d['month']:02d}"
                if mode!='month': period+=f"-{d['day']:02d}"
                if mode=='hour': period+=f" {row['time']['hour']:02d}:00"
            rx,tx=int(row['rx']),int(row['tx'])
            if mode=='csv':
                writer.writerow([name,label,period,rx,tx,rx+tx])
            else:
                print(f'{name:<16} {label:<12} {period:<16} {size(rx):>13} {size(tx):>13} {size(rx+tx):>13}')

if __name__=='__main__':
    try: render(sys.stdin,sys.argv[1],sys.argv[2])
    except (ValueError,KeyError,TypeError) as exc: sys.exit(f'vnStat: {exc}')

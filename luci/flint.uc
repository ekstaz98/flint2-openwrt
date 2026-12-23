'use strict';
import { readfile, writefile, popen, access, mkdir, unlink, rmdir } from 'fs';
const root = '/etc/flint/';
const job = '/tmp/flint-panel/';
const groups = ['direct','vpn','proxy'];
function run(cmd) {
    let fd = popen(cmd + ' 2>/dev/null');
    if (!fd) return '';
    let s = fd.read('all');
    fd.close();
    return trim(s || '');
}
function status() {
    let out = {}, counts = split(run('nft list chain inet flint enforce'), '\n');
    let guard = run('nft list chain inet fw4 forward');
    for (let k in groups) {
        let vpn = k == 'vpn', direct = k == 'direct';
        let dev = direct ? 'eth1' : vpn ? 'fl-awg' : 'fl-proxy';
        let svc = vpn ? 'flint' : 'flint-vina';
        let mark = vpn ? 'f101' : 'f104';
        let rules = direct ? '' : run('nft list chain inet flint ' + k);
        let lock = index(guard,'flint-lock-' + k) >= 0;
        let up = access('/sys/class/net/' + dev);
        let c = { dev, up, lock, packets:0, bytes:0,
            rx:int(readfile('/sys/class/net/' + dev + '/statistics/rx_bytes') || '0'),
            tx:int(readfile('/sys/class/net/' + dev + '/statistics/tx_bytes') || '0') };
        for (let s in counts) {
            if (index(s,direct ? 'f100' : mark) < 0) continue;
            let m = match(s,/counter packets ([0-9]+) bytes ([0-9]+)/);
            if (m) { c.packets=int(m[1]); c.bytes=int(m[2]); }
        }
        if (!direct) {
            c.running = system('/etc/init.d/' + svc + ' running >/dev/null 2>&1') == 0;
            c.ready = up && index(rules,mark)>=0 && !lock;
            c.guard = index(guard,'br-lan" meta mark != 0x0000f100 drop')>=0 &&
                index(guard,dev)>=0 && length(counts)>3;
            let drops=match(rules,/counter packets ([0-9]+) bytes [0-9]+ drop/);
            c.drops=drops ? int(drops[1]) : 0;
        }
        out[k]=c;
    }
    let history={};
    for (let period in ['day','month']) {
        let raw=run('vnstat --json ' + (period=='day'?'d':'m') + ' 1');
        try {
            for (let item in json(raw).interfaces) {
                if (index(['eth1','fl-awg','fl-proxy','br-lan'],item.name)<0) continue;
                let rows=item.traffic[period];
                let r=rows[length(rows)-1];
                if (!history[item.name]) history[item.name]={updated:item.updated.timestamp};
                if (r) history[item.name][period]={rx:r.rx,tx:r.tx,date:r.date};
            }
        } catch(e) {}
    }
    return { paths:out, history, now:time() };
}
function readlists() {
    let entries={direct:[],vpn:[],proxy:[]};
    for (let line in split(readfile(root+'flint.conf') || '', '\n')) {
        if (!trim(line) || substr(trim(line),0,1)=='#') continue;
        let m=match(line,/^nftset=\/([^\/]+)\/4#inet#flint#(vpn|direct|proxy)_dns4,6#inet#flint#(vpn|direct|proxy)_dns6$/);
        if (!m || m[2]!=m[3]) die('FORMAT');
        push(entries[m[2]],m[1]);
    }
    for (let line in split(readfile(root+'lists.nft') || '', '\n')) {
        if (!trim(line) || match(line,/^flush set inet flint (direct|vpn|proxy)[46]$/)) continue;
        let m=match(line,/^add element inet flint (direct|vpn|proxy)[46] \{ ([0-9a-fA-F:., \/]+) \}$/);
        if (!m) die('FORMAT');
        for (let ip in split(m[2],',')) push(entries[m[1]],trim(ip));
    }
    return { entries, revision:run('sha256sum /etc/flint/flint.conf /etc/flint/lists.nft') };
}
function compile(entries) {
    let names={}, ranges=[], dns=[], sets=[], total=0;
    for (let k in groups)
        for (let v in [4,6]) push(sets,'flush set inet flint '+k+v);
    for (let k in groups) {
        let input=entries[k];
        if (type(input)!='string' || length(input)>24000) die('SIZE');
        for (let line in split(input,'\n')) {
            let s=lc(trim(line));
            if (!s) continue;
            if (++total>512 || length(s)>253) die('SIZE');
            let parts=split(s,'/'), a=iptoarr(parts[0]);
            if (a) {
                let bits=length(a)*8, prefix=length(parts)==1 ? bits : int(parts[1]);
                if (length(parts)>2 || (length(parts)==2 && !match(parts[1],/^[1-9][0-9]*$/)) ||
                    prefix<1 || prefix>bits || !match(parts[0],/^[a-f0-9:.]+$/)) die('CIDR');
                let path='';
                for (let n in a) for (let b=7;b>=0;b--) path+=((n >> b) & 1) ? '1' : '0';
                if (index(substr(path,prefix),'1')>=0) die('ALIGN');
                path=substr(path,0,prefix);
                for (let other in ranges)
                    if (bits==other.bits && (index(other.path,path)==0 || index(path,other.path)==0)) die('OVERLAP');
                push(ranges,{bits,path});
                push(sets,'add element inet flint '+k+(bits==32?'4':'6')+' { '+s+' }');
            } else {
                if (!match(s,/^[a-z0-9.-]+\.[a-z][a-z0-9-]+$/)) die('DOMAIN');
                for (let label in split(s,'.'))
                    if (!length(label) || length(label)>63 || match(label,/^-|-$/)) die('DOMAIN');
                for (let name,owner in names)
                    if (name==s || (owner!=k && (substr('.'+name,-length(s)-1)=='.'+s || substr('.'+s,-length(name)-1)=='.'+name))) die('OVERLAP');
                names[s]=k;
                push(dns,'nftset=/'+s+'/4#inet#flint#'+k+'_dns4,6#inet#flint#'+k+'_dns6');
            }
        }
    }
    return {dns:join('\n',dns)+'\n', nft:join('\n',sets)+'\n'};
}
function change(args,apply) {
    if (!mkdir('/tmp/flint-panel',0700)) return {error:'BUSY'};
    let result={error:'FAILED'};
    try {
        let op='apply';
        if (apply) {
            if (readlists().revision!=args.revision) die('STALE');
            let cfg=compile(args);
            if (!writefile(job+'dns',cfg.dns) || !writefile(job+'nft',cfg.nft)) die('FAILED');
        } else {
            if (index(['vpn','proxy'],args.group)<0 || index(['start','stop','restart','lock','unlock'],args.action)<0) die('ACTION');
            op=args.group+' '+args.action;
        }
        if (system('/usr/libexec/flint-panel '+op+' >/dev/null 2>&1')==0) result={ok:true};
    } catch(e) { result={error:e.message || 'INVALID'}; }
    unlink(job+'dns'); unlink(job+'nft'); rmdir('/tmp/flint-panel');
    return result;
}
return { flint: {
    status:{call:function(){return status();}},
    lists:{call:function(){try{return readlists();}catch(e){return {error:'FORMAT'};}}},
    control:{args:{group:'',action:''},call:function(req){return change(req.args,false);}},
    apply:{args:{direct:'',vpn:'',proxy:'',revision:''},call:function(req){return change(req.args,true);}}
} };

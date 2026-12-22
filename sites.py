"""Keep personal rules out of Git. Publish only a validated replacement."""
from pathlib import Path
import fcntl, json, os, sys, tempfile
from build_routes import root, names, compile_lists

def load_sites(directory):
    src = directory/'sites.json'
    data = json.loads(src.read_text()) if src.exists() else {n:[] for n in names}
    if not isinstance(data,dict) or set(data)!=set(names):
        raise ValueError('Invalid groups')
    for entries in data.values():
        if not isinstance(entries,list) or any(not isinstance(s,str) or not s or '#' in s or any(c.isspace() for c in s) for s in entries):
            raise ValueError('Invalid personal entries')
    return data

def run(args):
    folder=root/'private'
    folder.mkdir(mode=0o700,exist_ok=True)
    with (folder/'.sites.lock').open('a') as lock:
        fcntl.flock(lock,fcntl.LOCK_EX)
        data=load_sites(folder)
        if args==['list']:
            for n in names:
                print(n.upper())
                for raw in (root/'rules'/(n+'.txt')).read_text().splitlines():
                    public=raw.split('#')[0].strip()
                    if public: print('  [repo]',public)
                for s in sorted(data[n]): print(' ',s)
            return
        if args!=['check']:
            if len(args)<3 or args[0] not in ('add','remove','move') or args[1].lower() not in names:
                raise ValueError('sites add|remove|move GROUP SITE... | list | check')
            action,group=args[0],args[1].lower()
            for token in args[2:]:
                site=token.lower()
                if not site or '#' in site or any(c.isspace() for c in site):
                    raise ValueError('Pass one domain or CIDR per argument')
                owner=next((n for n in names if site in data[n]),None)
                if action=='remove':
                    if owner!=group: raise ValueError('Personal entry not found in this group')
                    data[group].remove(site)
                elif action=='move':
                    if not owner: raise ValueError('Personal entry not found')
                    data[owner].remove(site)
                    data[group].append(site)
                elif owner!=group:
                    data[group].append(site)
        with tempfile.TemporaryDirectory(dir=folder) as tmp:
            compile_lists(root/'rules',Path(tmp),data)
            if args!=['check']:
                path=Path(tmp)/'sites.json'
                path.write_text(json.dumps(data,indent=2,sort_keys=True)+'\n')
                path.replace(folder/'sites.json')

if __name__=='__main__':
    os.umask(0o077)
    try: run(sys.argv[1:])
    except (ValueError,OSError) as exc: sys.exit(str(exc))

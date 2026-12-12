#!/bin/bash
# [laptop, host, no root] Records a working RP4 card so 36-build-card-image.sh can rebuild it exactly, offline.
# Reads the card only. Mount its root read-only first:  udisksctl mount -b /dev/sdX2 -o ro,noload
# Usage: 35-capture-card.sh /run/media/$USER/rp4root
#   build/card/packages.lock  (git)   name version explicit|dep file sha256, for every package
#   rp4build/card/pkgs/       (local) the exact package files + signatures
#   rp4build/card/home.tar    (local, private) alarm's home: settings, theme, ROMs, BIOS, saves.
#                             Left out: caches, browser profiles, ssh, keyrings, shell history.
#   rp4build/card/local.tar   (local) /usr/local files of the card (debug tools)
# Not captured (root-only on the card): Wi-Fi networks, Bluetooth pairings, passwords, ssh host keys.
set -euo pipefail
R=${1:?usage: $0 <mounted card root>}; T=$HOME/Projects/RP4Linux
[ -d "$R/var/lib/pacman/local" ] || { echo "$R is not an RP4 root"; exit 1; }
O=$T/rp4build/card; mkdir -p "$O/pkgs"
python3 -I - "$R" "$T" <<'PY'
import glob,hashlib,os,re,shutil,subprocess,sys
R,T=sys.argv[1:]; W=T+'/rp4build'; D=W+'/card/pkgs'
files={}
for d in [R+'/var/cache/pacman/pkg',R+'/var/cache/rp4-m2a',R+'/var/cache/rp4-m2b',W+'/out/pkg',W+'/out/pkgcache-m2',W+'/out/pkgcache-m2a',
          W+'/out/pkgcache-m2b',W+'/out/pkgcache-m25',W+'/out/pkgcache-m3',D,'/var/cache/pacman/pkg']:
    for f in sorted(glob.glob(d+'/*.pkg.tar.*')):
        m=re.match(r'(.+)-([^-]+-[^-]+)-(aarch64|any)\.pkg\.tar\.\w+$',os.path.basename(f))
        if m: files.setdefault((m[1],m[2]),f)
t=subprocess.run(['bsdtar','-tf',W+'/dl/ArchLinuxARM-aarch64-latest.tar.gz','./var/lib/pacman/local/*/desc'],capture_output=True,text=True,check=True).stdout
base={m.groups() for m in re.finditer(r'/local/(.+)-([^-/]+-[^-/]+)/desc',t)}
out=[];lost=[]
for d in sorted(glob.glob(R+'/var/lib/pacman/local/*/desc')):
    s=open(d).read(); g=lambda k:(re.search(r'%'+k+r'%\n(.*)',s) or [0,''])[1]
    k=(g('NAME'),g('VERSION')); why='dep' if g('REASON')=='1' else 'explicit'
    if k in base: out.append((*k,why,'base','-')); continue
    f=files.get(k)
    if not f: lost.append(' '.join(k)); continue
    n=os.path.basename(f); dst=D+'/'+n
    for a in ('','.sig'):
        if os.path.exists(f+a) and not os.path.exists(dst+a): shutil.copyfile(f+a,dst+a)
    out.append((*k,why,n,hashlib.sha256(open(dst,'rb').read()).hexdigest()))
if lost: sys.exit('no package file for: '+', '.join(lost))
open(T+'/rp4pro/build/card/packages.lock','w').write(''.join(' '.join(x)+'\n' for x in out))
print(len(out),'packages,',sum(x[3]=='base' for x in out),'from the base tarball')
PY
tar -C "$R/home/alarm" --numeric-owner --exclude=./.cache --exclude='./.config/google-chrome*' --exclude='./.config/chromium' \
  --exclude='./.config/BraveSoftware' --exclude='./.config/microsoft-edge*' --exclude=./.ssh --exclude=./.local/share/keyrings \
  --exclude=./.bash_history --exclude=./.config/pulse/cookie --exclude=./ES-DE/logs -cf "$O/home.tar" .
chmod 600 "$O/home.tar"
tar -C "$R" --numeric-owner -cf "$O/local.tar" usr/local
ls -la "$O" | tail -n +2; du -sh "$O/pkgs"

import re,html,subprocess,os,json
t=open('ed.html',encoding='utf8').read(); rows=re.findall(r'<tr.*?</tr>',t,re.S); out=[]
for r in rows:
    m=re.search(r'(\d\d)\.(\d\d)\.(\d{4})',r); a=re.search(r'href="([^"]*\.mp3)"',r); w=re.search(r'href="([^"]*tur=word[^"]*)"',r); p=re.search(r'href="([^"]*tur=pdf[^"]*)"',r)
    if m and a and w: out.append(dict(date=f'{m[3]}-{m[2]}-{m[1]}',mp3=html.unescape(a[1]).replace('http://','https://'),doc='https://www.turkiye.gov.tr'+html.unescape(w[1]),pdf='https://www.turkiye.gov.tr'+html.unescape(p[1])))
print(len(out),[o['date'] for o in out])
os.makedirs('d',exist_ok=True); ok=[]
for o in out[:10]:
    for k in ('mp3','pdf'):
        f=f"d/{o['date']}.{k}"
        if not os.path.exists(f): subprocess.run(['curl','-sSfL','-m','90','-o',f,o[k]])
        print(f,os.path.getsize(f) if os.path.exists(f) else None, subprocess.run(['file','-b',f],capture_output=True,text=True).stdout[:60].strip())
import re,html,subprocess,urllib.parse,os
dh=html.unescape(html.unescape(open('dh.html',encoding='utf8',errors='ignore').read()))
L=set(re.findall(r'https://dinhizmetleri\.diyanet\.gov\.tr/Detay/(\d+)/(\d{8})-cuma-hutbesi',dh)); print(len(L))
for i,d in sorted(L,key=lambda z:-int(z[0]))[:16]:
    iso=f'{d[4:]}-{d[2:4]}-{d[:2]}'
    if not os.path.exists(f'd/{iso}.mp3'): continue
    p=html.unescape(subprocess.run(['curl','-sSL','-m','60',f'https://dinhizmetleri.diyanet.gov.tr/Detay/{i}/x'],capture_output=True,text=True).stdout)
    links=sorted(set(re.findall(r'href="([^"]*\.(?:pdf|docx?))"',p,re.I))); print(iso,[urllib.parse.unquote(l).split('/')[-1] for l in links])
    open(f'd/{iso}.links','w').write('\n'.join(links))

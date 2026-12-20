"""Launch-teaser build: hide the app's name in the static files of the user app (deploy_out root).
Usage: TEASER=1 bash scripts/build.sh   (build.sh calls this when TEASER=1)
The runtime part (teaser screen, masking, guessing game) is switched on from the admin app."""
import json, os, re, sys
out = sys.argv[1] if len(sys.argv) > 1 else 'deploy_out'
NAME = 'نزلني'
DESC = 'نزلني · شي جديد راح يغيّر طريقة السكن بكركوك'
p = os.path.join(out, 'index.html')
s = open(p, encoding='utf-8').read()
s = re.sub(r'<title>.*?</title>', f'<title>{NAME}</title>', s, count=1, flags=re.S)
s = re.sub(r'(<meta (?:name|property)="(?:description|og:description|twitter:description)" content=")[^"]*', lambda m: m.group(1) + DESC, s)
s = re.sub(r'(<meta (?:property|name)="(?:og:title|twitter:title|og:site_name)" content=")[^"]*', lambda m: m.group(1) + NAME, s)
s = re.sub(r'<script type="application/ld\+json">.*?</script>', '', s, flags=re.S)
s = re.sub(r'<noscript><h1>.*?</noscript>', f'<noscript><h1>{NAME}</h1><p>{DESC}</p></noscript>', s, count=1, flags=re.S)
s = s.replace('أجرلي', NAME).replace('AJARLI', '').replace('Ajarli', '')
open(p, 'w', encoding='utf-8').write(s)
m = os.path.join(out, 'manifest.json')
j = json.load(open(m, encoding='utf-8'))
j['name'] = j['short_name'] = NAME
j['description'] = DESC
json.dump(j, open(m, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
for f in ['llms.txt']:
    try: os.remove(os.path.join(out, f))
    except FileNotFoundError: pass
print('teaser build: static name hidden')

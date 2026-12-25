import csv,json,os,shutil,collections,sys
csv.field_size_limit(10**9)
R,D=sys.argv[1:3]
shutil.rmtree(D,ignore_errors=True);os.makedirs(D)
bb={}
def pts(c):
    if isinstance(c[0],(int,float)):yield c
    else:
        for x in c:yield from pts(x)
for f in json.load(open(R+'repo/brasil/ufs.geojson'))['features']:
    p=list(pts(f['geometry']['coordinates']));u=f['properties']['uf'];bb[u]=[min(x[1] for x in p),max(-50.5 if u=='ES' else -180,min(x[0] for x in p)),max(x[1] for x in p),max(x[0] for x in p)]
json.dump(bb,open(D+'ufs.json','w'))
for u in bb:
    os.makedirs(D+u)
    for n in('radares','pedagios','lombadas','pontos_atencao'):
        s=f'{R}repo/estados/{u}/{n}.csv'
        if os.path.exists(s):shutil.copy(s,D+u)
fora=0;cel=collections.defaultdict(set)
for u in('SC','RS','PR'):
    for r in csv.DictReader(open(f'{R}rel/{u}/limites_trechos.csv')):
        if r['estimated']!='0':continue
        g=[tuple(map(float,q.split())) for q in r['wkt'][r['wkt'].index('(')+1:-1].split(',')]
        # dado estragado na fonte: ponto fora da região ou salto grande
        ruim=[q for q in g if not(-60<q[0]<-47 and -35<q[1]<-22)] or any(abs(x[0]-y[0])+abs(x[1]-y[1])>.3 for x,y in zip(g,g[1:])) or not 10<=float(r['limit_kmh'])<=120
        if ruim:fora+=1;continue
        v=(int(float(r['limit_kmh'])),1 if r['oneway']=='1' or r['direction_deg'] else 0)+tuple(round(x*1e5) for o,a in g for x in(a,o))
        A=[int((q[1]+90)*5) for q in g];O=[int((q[0]+180)*5) for q in g]
        for a in range(min(A),max(A)+1):
            for o in range(min(O),max(O)+1):cel[a,o].add(v)
os.makedirs(D+'v')
for(a,o),s in cel.items():json.dump(sorted(s),open(f'{D}v/{a}_{o}.json','w'),separators=(',',':'))
open(D+'LEIA.txt','w').write('Dados do projeto Pardal (https://github.com/murkiriel/pardal), a partir de ANTT, DNIT, Inmetro, PRF, orgaos estaduais e municipais e OpenStreetMap.\nLicenca: Open Database License (ODbL) 1.0. https://opendatacommons.org/licenses/odbl/1-0/\n')
print('descartados',fora,len(cel),bb['SC'])
n=0
for u in bb:
    n+=sum(r['active']=='1' for r in csv.DictReader(open(D+u+'/radares.csv')))
json.dump({'total':n},open(D+'brasil.json','w'));print('total',n)
M=[]
for u in sorted(bb):
    for r in csv.DictReader(open(D+u+'/radares.csv')):
        if r['active']=='1':M.append([round(float(r['lat'])*1e5),round(float(r['lng'])*1e5),int(float(r['limit_kmh'] or 0)),1 if r['kind']=='RED_LIGHT' else 0])
json.dump(M,open(D+'mapa.json','w'),separators=(',',':'));print('mapa',len(M))

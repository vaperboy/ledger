import os
import re
import sys

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
E='Engine/Sources'; mods=[m for m in os.listdir(E) if os.path.isdir(E+'/'+m)]
types={}; exp={}
for m in mods:
    for d,_,fs in os.walk(E+'/'+m):
        for f in fs:
            if f.endswith('.swift'):
                s=open(d+'/'+f).read()
                for l in re.findall(r'^public (?:final |indirect )?(?:struct|enum|class|protocol|typealias|actor) (\w+)',s,re.M): types.setdefault(l,set()).add(m)
                for x in re.findall(r'^@_exported import (\w+)',s,re.M): exp.setdefault(m,set()).add(x)
app=set(mods)|{'Ledger'}
found=0
files=[]
for d,_,fs in os.walk('App/Ledger'):
    for f in fs:
        if f.endswith('.swift'):
            files.append(d+'/'+f); app|=set(re.findall(r'\b(?:struct|enum|class|protocol|typealias|actor) (\w+)',open(d+'/'+f).read()))
def plain(s):
    out=[]; i=0; n=len(s)
    def text(i,stop):
        while i<n and not s.startswith(stop,i):
            if s[i]=='\\' and i+1<n and s[i+1]=='(':
                d=1; i+=2; j=i
                while i<n and d>0:
                    if s[i]=='"': i=text(i+1,'"')
                    else:
                        d+=(s[i]=='(')-(s[i]==')'); i+=1
                out.append(' '+plain(s[j:i-1])+' ')
            elif s[i]=='\\': i+=2
            else: i+=1
        return i+len(stop)
    while i<n:
        if s.startswith('"""',i): out.append('""'); i=text(i+3,'"""')
        elif s[i]=='"': out.append('""'); i=text(i+1,'"')
        else: out.append(s[i]); i+=1
    return ''.join(out)
def closure(ms):
    ms=set(ms)
    while True:
        n=ms|set().union(*[exp.get(m,set()) for m in ms]) if ms else ms
        if n==ms: return ms
        ms=n
for d,_,fs in os.walk('App/LedgerTests'):
    files+=[d+'/'+f for f in fs if f.endswith('.swift')]
for p in files:
    s=open(p).read(); im=closure(re.findall(r'^(?:@testable |@_exported |@preconcurrency )?import (?:(?:enum|struct|class|protocol|typealias|func) )?(\w+)',s,re.M))
    c=plain(re.sub(r'#+".*?"#+','""',s))
    used=set(re.findall(r'(?<![.\w])([A-Z]\w+)',c))
    miss={t:types[t] for t in used if t in types and t not in app and not types[t]&im}
    for t,m in sorted(miss.items()):
        found+=1
        print(f'{p}: {t} needs import '+' or '.join(sorted(m)))
print(f'import-check: {len(files)} files, {found} missing')
sys.exit(1 if found else 0)

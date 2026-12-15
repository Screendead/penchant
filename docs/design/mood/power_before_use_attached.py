import numpy as np
rng=np.random.default_rng(11)
base=np.array([.10,.20,.10,.15,.12,.13,.20])
def perm_p(c1,c0,B=400):
    # permutation chi-square on a 2x7 table (small counts)
    lab=np.concatenate([np.repeat(np.arange(7),c1),np.repeat(np.arange(7),c0)]); n1=c1.sum()
    def stat(l):
        a=np.bincount(l[:n1],minlength=7); t=np.bincount(l,minlength=7); e=t*n1/len(l)
        e2=t-e; b=t-a
        with np.errstate(divide='ignore',invalid='ignore'):
            return np.nansum((a-e)**2/e)+np.nansum((b-e2)**2/e2)
    s=stat(lab); k=sum(stat(rng.permutation(lab))>=s for _ in range(B))
    return (k+1)/(B+1)
def run(weeks,upd,ratio,tag=0.6,ans=0.6,reps=120):
    days=weeks*7; found=0; fal=0; shown=0
    for _ in range(reps):
        c0=rng.multinomial(rng.binomial(days*3,ans),base); ps=[];tr=[]
        for ev in range(5):   # 5 event kinds, feeling asked on the entry itself
            p=base.copy()
            if ev<2: p[3]*=ratio; p/=p.sum()
            c1=rng.multinomial(rng.binomial(int(days*upd),tag),p)
            ps.append(perm_p(c1,c0)); tr.append(ev<2)
        ps=np.array(ps);tr=np.array(tr);o=np.argsort(ps);cut=0
        for i,k in enumerate(o,1):
            if ps[k]<=0.1*i/5: cut=i
        hit=np.zeros(5,bool);hit[o[:cut]]=True
        found+=(hit&tr).sum();fal+=(hit&~tr).sum();shown+=hit.sum()
    return found/(2*reps),fal/max(shown,1)
for weeks in (4,8,13):
  for ratio in (2,3):
    for upd in (1,2):
      f,fs=run(weeks,upd,ratio); print(f"attached: weeks {weeks:2d} uses/day {upd} x{ratio}: found {f:.0%}, false share {fs:.2f}")

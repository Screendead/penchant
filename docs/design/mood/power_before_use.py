import numpy as np
from math import comb
rng=np.random.default_rng(7)
def fisher(a,n1,b,n0):
    # two-sided Fisher exact
    K=a+b;N=n1+n0
    def pm(x): return comb(n1,x)*comb(n0,K-x)/comb(N,K)
    p0=pm(a); lo=max(0,K-n0); hi=min(n1,K)
    return min(1,sum(pm(x) for x in range(lo,hi+1) if pm(x)<=p0*(1+1e-9)))
def run(weeks,ans,uses_per_day,ratio,reps=400):
    days=weeks*7; found=0; falses=0; shown=0
    base=np.array([.10,.20,.10,.15,.12,.13,.20])  # 7 family shares at random prompts
    ntests=5*2  # 5 event kinds x before/after ; each tests 7 families
    for _ in range(reps):
        n0=rng.binomial(days*3,ans)                       # answered random prompts
        ps=[];truth=[]
        for ev in range(ntests):
            # prob a use has an answered prompt in the 3 h window: 3 prompts over 12 h
            n_ev=rng.binomial(int(days*uses_per_day), 0.53*ans)
            p=base.copy(); true_f=-1
            if ev<2:  # two real effects: family 3 (bored/tired) raised
                p[3]*=ratio; p/=p.sum(); true_f=3
            c1=rng.multinomial(n_ev,p); c0=rng.multinomial(n0,base)
            for f in range(7):
                ps.append(fisher(int(c1[f]),n_ev,int(c0[f]),n0)); truth.append(f==true_f)
        ps=np.array(ps);truth=np.array(truth);o=np.argsort(ps);m=len(ps);cut=0
        for i,k in enumerate(o,1):
            if ps[k]<=0.1*i/m: cut=i
        hit=np.zeros(m,bool);hit[o[:cut]]=True
        found+=(hit&truth).sum(); falses+=(hit&~truth).sum(); shown+=hit.sum()
    return found/(2*reps), falses/max(shown,1)
for weeks in (4,8,13):
  for ratio in (2,3):
    for upd in (1,2):
      f,fs=run(weeks,0.6,upd,ratio)
      print(f"weeks {weeks:2d} uses/day {upd} ratio x{ratio}: found {f:.0%}, false share {fs:.2f}")

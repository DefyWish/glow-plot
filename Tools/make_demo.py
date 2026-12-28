"""Rebuild the fictional C-alpha helix array. Requires NumPy and MDTraj at build time only."""
from pathlib import Path
import numpy as np
import mdtraj as md

dest = Path(__file__).resolve().parents[1] / 'Resources' / 'Examples' / 'Orbit'
dest.mkdir(exist_ok=True)
pi = np.pi
# Ideal antiparallel helix pairs, connected by an arch. Each pair is one chain.
# Distances below are in Angstrom, MDTraj expects nm.
def hairpin():
    n = np.arange(23)
    theta = (n-22)*np.deg2rad(100)
    x = np.column_stack([-5.3+2.3*np.cos(theta), 2.3*np.sin(theta), (n-11)*1.5])
    bend = np.linspace(pi, 0, 4)[1:-1]
    cap = np.column_stack([3*np.cos(bend), np.zeros_like(bend),16.5+3.35*np.sin(bend)])
    return np.vstack([x,cap,x[::-1]*[-1,-1,1]])

def rot(t, axis):
    c,s=np.cos(t),np.sin(t)
    return np.roll(np.roll(np.array([[c,s,0],[-s,c,0],[0,0,1]]),axis,0),axis,1)

def frame(run,t):
    group = []
    for j in range(6):
        a = (j-2.5)*pi/3
        b = (1.1+0.24*run)*np.sin(2*pi*t*2+j*1.2+run) + 0.55*np.sin(2*pi*t*5+run*j)
        p = hairpin()
        p[:,0] += 0.32*np.sin(0.33*p[:,2]+2*pi*4*t+j+run)
        p=p @ rot(0.14*np.sin(2*pi*t+j+run),0) @ rot(0.16*np.cos(a)+b*0.043,2)
        p[:,1]+=19.9+0.85*b
        p[:,2]+=2.4*np.cos(2*pi*t+run*2+a)
        p=p @ rot(a,0)
        group.append(p)
    return np.vstack(group) @ rot(-0.56+0.10*np.sin(2*pi*t*2+run),1) @ rot(0.30*np.sin(2*pi*t+run),0)

top = md.Topology()
for j in range(6):
    chain=top.add_chain(chain_id=chr(65+j))
    for i in range(48):
        res=top.add_residue('ALA',chain,resSeq=i+1)
        top.add_atom('CA',md.element.carbon,res)
def write_pdb(p, frames):
    lines=['REMARK   1 SYNTHETIC GEOMETRY ONLY. NOT AN EXPERIMENT OR A PHYSICS SIMULATION.']
    for k, xyz in enumerate(frames,1):
        if len(frames)>1: lines.append(f'MODEL     {k:4}')
        for i,(x,y,z) in enumerate(xyz):
            lines.append(f'ATOM  {i+1:5}  CA  ALA {chr(65+i//48)}{1+i%48:4}    {x:8.3f}{y:8.3f}{z:8.3f}  1.00  0.00           C  ')
            if (i+1)%48==0: lines.append('TER')
        if len(frames)>1: lines.append('ENDMDL')
    p.write_text('\n'.join(lines+['END','']))
write_pdb(dest/'Coil.pdb',[frame(0,0)])
write_pdb(dest/'Models.pdb',[frame(0,k/12) for k in range(12)])
for r,name in enumerate(['A.xtc','B.dcd','C.xtc']):
    t=np.linspace(0,1,401)
    xyz=np.array([frame(r,x) for x in t])
    tr=md.Trajectory(xyz/10,top,time=t*40000)
    tr.save(str(dest/name))
    check=md.load(str(dest/name),top=str(dest/'Coil.pdb'))
    assert np.max(np.abs(check.xyz*10-xyz))<0.006
    x=check.xyz*10
    rg=np.sqrt(((x-x.mean(1,keepdims=True))**2).sum(2).mean(1))
    i,j=np.triu_indices(x.shape[1],k=1)
    ok=(j-i>3)|(j//48!=i//48)
    n=np.array([(np.sum((f[i[ok]]-f[j[ok]])**2,axis=1)<=64).sum() for f in x])
    print(name,rg.min(),rg.max(),n.min(),n.max(), [(int(k),int(n[k]),float(rg[k])) for k in [0,200,400]])

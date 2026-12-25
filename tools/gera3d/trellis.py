
import os,sys,time
os.environ["ATTN_BACKEND"]="xformers"; os.environ["SPCONV_ALGO"]="native"
sys.path.insert(0,"/content/TRELLIS")
import numpy as np, trimesh, torch, fast_simplification
from scipy.spatial import cKDTree
from PIL import Image
from trellis.pipelines import TrellisImageTo3DPipeline as T
p=T.from_pretrained("microsoft/TRELLIS-image-large"); p.cuda(); os.makedirs("/content/glb",exist_ok=True)
seed=int(sys.argv[1])
for n in sys.argv[2:]:
    t=time.time(); o=p.run(Image.open(f"/content/flux/{n}.png"),seed=seed,formats=["mesh"],sparse_structure_sampler_params={"steps":25,"cfg_strength":7.5},slat_sampler_params={"steps":25,"cfg_strength":3.5})
    m=o["mesh"][0]; v=m.vertices.float().cpu().numpy(); f=m.faces.cpu().numpy(); c=m.vertex_attrs[:,:3].float().cpu().numpy().clip(0,1)
    np.savez_compressed(f"/content/glb/{n}_{seed}.npz",v=v,f=f,c=(c*255).astype("uint8"))
    v2,f2=fast_simplification.simplify(v.astype("float32"),f,1-min(1,24000/len(f))); c2=c[cKDTree(v).query(v2)[1]]
    # TRELLIS usa Z para cima; glTF usa Y
    v3=v2[:,[0,2,1]]*[1,1,-1]
    trimesh.Trimesh(v3,f2,vertex_colors=(c2*255).astype("uint8"),process=False).export(f"/content/glb/{n}_{seed}.glb")
    print("GLB",n,len(f),len(f2),v2.min(0).round(2),v2.max(0).round(2),round(time.time()-t,1),flush=True)

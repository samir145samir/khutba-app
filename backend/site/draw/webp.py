import sys,os,glob
from PIL import Image
src,dst=sys.argv[1:];os.makedirs(dst,exist_ok=True);t=0
for f in sorted(glob.glob(src+'/*.png')):
    i=Image.open(f);r='room' in f
    if r:i=i.convert('RGB')
    o=f'{dst}/{os.path.basename(f)[:-4]}.webp';i.save(o,quality=56 if r else 70,alpha_quality=70,method=6);print(os.path.basename(o),i.size,os.path.getsize(o)//1024,'KB')

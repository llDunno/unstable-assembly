import sys
from PIL import Image
# usage: sheet.py out.png cols w h files...
out=sys.argv[1]; cols=int(sys.argv[2]); w=int(sys.argv[3]); h=int(sys.argv[4]); files=sys.argv[5:]
ims=[Image.open(f).convert('RGB').resize((w,h)) for f in files]
rows=(len(ims)+cols-1)//cols
sh=Image.new('RGB',(w*cols,h*rows))
for i,im in enumerate(ims): sh.paste(im,((i%cols)*w,(i//cols)*h))
sh.save(out)

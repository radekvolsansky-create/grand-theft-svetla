import sys;from PIL import Image
p,n,o=sys.argv[1],int(sys.argv[2]),sys.argv[3]; I=[Image.open(f'{p}{i}.png').convert('RGB') for i in range(n)]; w,h=I[0].size; S=Image.new('RGB',(2*w,(n+1)//2*h))
for i,a in enumerate(I): S.paste(a,(i%2*w,i//2*h))
S.save(o)

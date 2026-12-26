"""App icon and launch screen for the iOS project, from assets/brand. Run after a brand change: python3 tools/ios_assets.py"""
import os
from PIL import Image
R=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..')
X=os.path.join(R,'mobile/ios/App/App/Assets.xcassets')
def logo(name,w):
    l=Image.open(os.path.join(R,'assets/brand',name)).convert('RGBA');l=l.crop(l.getbbox())
    return l.resize((w,round(l.height*w/l.width)),Image.LANCZOS)
def card(size,bg,l):
    im=Image.new('RGBA',(size,size),bg+(255,));im.alpha_composite(l,((size-l.width)//2,(size-l.height)//2));return im.convert('RGB')  # no alpha: Apple refuses it
card(1024,(245,184,0),logo('Ajarli-logo-reverse.png',594)).save(X+'/AppIcon.appiconset/AppIcon-512@2x.png')  # same look as the site icon
# the square fills the screen height, so 520/2732 of ~900pt is about 170pt wide
s=card(2732,(245,245,242),logo('Ajarli-logo-light.png',520))
for n in ('','-1','-2'): s.save(f'{X}/Splash.imageset/splash-2732x2732{n}.png')

import json,os,sys,re
from PIL import Image, ImageDraw
dev=sys.argv[1]
m=json.load(open(f'{dev}/manifest.json'))
items={}
for t in m:
    for a in t.get('attachments',[]):
        n=a['suggestedHumanReadableName']
        mm=re.match(r'(\d\d-[\w-]+)__([\w-]+?)_\d+_[0-9A-F]{8}-',n)
        if mm: items.setdefault(mm.group(2),{})[mm.group(1)]=f"{dev}/{a['exportedFileName']}"
os.makedirs('sheets',exist_ok=True)
for combo,scr in items.items():
    keys=sorted(scr); thumbs=[]
    for k in keys:
        im=Image.open(scr[k]).convert('RGB'); w=330; h=int(im.height*w/im.width); thumbs.append((k,im.resize((w,h))))
    cols=4; rows=(len(thumbs)+cols-1)//cols; th=max(t[1].height for t in thumbs)+22
    sheet=Image.new('RGB',(cols*340+10,rows*th+10),(128,128,128)); d=ImageDraw.Draw(sheet)
    for i,(k,im) in enumerate(thumbs):
        x=10+(i%cols)*340; y=5+(i//cols)*th; d.text((x,y),k,fill=(255,255,0)); sheet.paste(im,(x,y+14))
    sheet.save(f'sheets/{dev}__{combo}.png'); print(f'sheets/{dev}__{combo}.png',len(thumbs))

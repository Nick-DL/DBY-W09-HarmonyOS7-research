#!/usr/bin/env python3
"""Generate a diagnostic bitmap header from an operator-supplied licensed font (Pillow required)."""
import argparse
from pathlib import Path
def main():
 from PIL import Image,ImageDraw,ImageFont
 a=argparse.ArgumentParser(description=__doc__);a.add_argument('--font',type=Path,required=True);a.add_argument('--output',type=Path,required=True);a.add_argument('--size',type=int,default=14);q=a.parse_args()
 if q.output.exists():raise ValueError('output exists; preserve before regenerating')
 font=ImageFont.truetype(str(q.font),q.size);rows=[]
 for code in range(32,127):
  image=Image.new('1',(8,16));draw=ImageDraw.Draw(image);draw.text((0,-2),chr(code),font=font,fill=1)
  values=[sum((1<<(7-x)) for x in range(8) if image.getpixel((x,y))) for y in range(16)]
  rows.append('  { '+', '.join(f'0x{x:02x}' for x in values)+' }, /* '+str(code)+' */')
 text='/* Locally generated diagnostic font, chars 32..126. Retain your font license. */\nstatic const unsigned char font8x16[95][16] = {\n'+'\n'.join(rows)+'\n};\n'
 q.output.parent.mkdir(parents=True,exist_ok=True);q.output.write_text(text,encoding='utf8',newline='\n')
if __name__=='__main__':main()

#!/usr/bin/env python3
"""Illustrative UI overlay for the brief's safe area, never baked into delivery."""
from PIL import Image,ImageDraw,ImageFont
from pathlib import Path
ROOT=Path(__file__).resolve().parent
font=lambda n:ImageFont.truetype(str(ROOT/'assets/fonts/Poppins-Medium.ttf'),n)
for label,source in [('end','frame-19-at-37s.png'),('compression','frame-09-at-15.95s.png')]:
    im=Image.open(ROOT/'review/v3-9x16-caption-frames'/source).convert('RGBA')
    ui=Image.new('RGBA',im.size);d=ImageDraw.Draw(ui)
    d.rectangle((0,0,1080,192),fill=(0,0,0,150))
    d.rectangle((918,192,1080,1536),fill=(0,0,0,80))
    d.rectangle((0,1536,1080,1920),fill=(0,0,0,170))
    d.text((44,38),'Reels',font=font(44),fill='white')
    d.text((44,112),'Illustrative controls · review only',font=font(25),fill=(255,255,255,220))
    # Heart, comment and send controls drawn as vectors; no third-party UI assets.
    d.ellipse((965,854,999,888),fill='white');d.ellipse((993,854,1027,888),fill='white')
    d.polygon([(967,877),(1025,877),(996,913)],fill='white')
    d.rounded_rectangle((965,995,1027,1043),radius=19,outline='white',width=4)
    d.line([(979,1041),(970,1056),(994,1042)],fill='white',width=4)
    d.polygon([(963,1149),(1031,1128),(1009,1195),(991,1164)],outline='white',width=4)
    d.line([(991,1164),(1031,1128)],fill='white',width=4)
    d.text((982,1260),'•••',font=font(30),fill='white')
    d.text((44,1584),'@TooFarButJustIn',font=font(32),fill='white')
    d.text((44,1642),'Follow for early access',font=font(30),fill='white')
    d.line((40,1776,1040,1776),fill=(255,255,255,100),width=2)
    d.text((44,1810),'9:16 · 1080 × 1920',font=font(28),fill='white')
    d.rectangle((108,192,918,1536),outline=(212,255,140,220),width=3)
    d.text((44,1863),'Safe region from the film brief',font=font(22),fill=(212,255,140,255))
    Image.alpha_composite(im,ui).convert('RGB').save(ROOT/f'review/reels-safe-{label}.png')
print('Reels safe-area proof saved; clean MP4 contains no review overlay.')

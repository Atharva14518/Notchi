"""Generate small OOXML packages, ZIP and PCM fixtures; no downloaded/private data."""
from pathlib import Path
from zipfile import ZipFile, ZIP_STORED, ZIP_DEFLATED
import math
import struct
import wave

root = Path(__file__).resolve().parent.parent / 'Tests/Fixtures'
content = 'http://schemas.openxmlformats.org/package/2006/content-types'
rels = 'http://schemas.openxmlformats.org/package/2006/relationships'
office = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships'
def package(ext, main, mime, xml, images):
    types = f'<Types xmlns="{content}"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Default Extension="jpg" ContentType="image/jpeg"/><Default Extension="png" ContentType="image/png"/><Override PartName="/{main}" ContentType="application/vnd.openxmlformats-officedocument.{mime}.main+xml"/></Types>'
    files = {'[Content_Types].xml': types, '_rels/.rels': f'<Relationships xmlns="{rels}"><Relationship Id="rId1" Type="{office}/officeDocument" Target="{main}"/></Relationships>', main: xml}
    files.update(images)
    with ZipFile(root / f'images.{ext}', 'w', ZIP_STORED) as z:
        for name, value in files.items(): z.writestr(name, value)

w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
a = 'http://schemas.openxmlformats.org/drawingml/2006/main'
pic = 'http://schemas.openxmlformats.org/drawingml/2006/picture'
wp = 'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing'
doc = f'''<w:document xmlns:w="{w}" xmlns:r="{office}" xmlns:wp="{wp}" xmlns:a="{a}" xmlns:pic="{pic}"><w:body><w:p><w:r><w:t>Notchi compression fixture</w:t></w:r></w:p><w:p><w:r><w:drawing><wp:inline><wp:extent cx="5486400" cy="4114800"/><wp:docPr id="1" name="Test image"/><a:graphic><a:graphicData uri="{pic}"><pic:pic><pic:nvPicPr><pic:cNvPr id="1" name="Test"/><pic:cNvPicPr/></pic:nvPicPr><pic:blipFill><a:blip r:embed="rImage"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="5486400" cy="4114800"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p><w:sectPr/></w:body></w:document>'''
package('docx', 'word/document.xml', 'wordprocessingml.document', doc, {
    'word/media/image1.jpg': (root / 'large.jpg').read_bytes(),
    'word/_rels/document.xml.rels': f'<Relationships xmlns="{rels}"><Relationship Id="rImage" Type="{office}/image" Target="media/image1.jpg"/></Relationships>'})
p = 'http://schemas.openxmlformats.org/presentationml/2006/main'
package('pptx', 'ppt/presentation.xml', 'presentationml.presentation',
    f'<p:presentation xmlns:p="{p}" xmlns:r="{office}"><p:sldIdLst><p:sldId id="256" r:id="slide1"/></p:sldIdLst><p:sldSz cx="9144000" cy="6858000"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>', {
    'ppt/media/image1.jpg': (root / 'large.jpg').read_bytes(),
    'ppt/_rels/presentation.xml.rels': f'<Relationships xmlns="{rels}"><Relationship Id="slide1" Type="{office}/slide" Target="slides/slide1.xml"/></Relationships>',
    'ppt/slides/slide1.xml': f'<p:sld xmlns:p="{p}" xmlns:a="{a}" xmlns:r="{office}"><p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/><p:pic><p:nvPicPr><p:cNvPr id="2" name="Test"/><p:cNvPicPr/><p:nvPr/></p:nvPicPr><p:blipFill><a:blip r:embed="image1"/><a:stretch><a:fillRect/></a:stretch></p:blipFill><p:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="9144000" cy="6858000"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic></p:spTree></p:cSld></p:sld>',
    'ppt/slides/_rels/slide1.xml.rels': f'<Relationships xmlns="{rels}"><Relationship Id="image1" Type="{office}/image" Target="../media/image1.jpg"/></Relationships>',
})
# Office needs a slide content type in addition to the package's main part.
with ZipFile(root / 'images.pptx') as z: parts = {n: z.read(n) for n in z.namelist()}
parts['[Content_Types].xml'] = parts['[Content_Types].xml'].replace(b'</Types>', b'<Override PartName="/ppt/slides/slide1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/></Types>')
with ZipFile(root / 'images.pptx', 'w', ZIP_STORED) as z:
    for name, data in parts.items(): z.writestr(name, data)
with ZipFile(root / 'archive.zip', 'w', ZIP_DEFLATED, compresslevel=9) as z: z.write(root / 'large.jpg', 'image.jpg')
with wave.open(str(root / 'audio.wav'), 'wb') as out:
    out.setnchannels(1); out.setsampwidth(2); out.setframerate(44100)
    out.writeframes(b''.join(struct.pack('<h', int(math.sin(i * math.tau * 440 / 44100) * 10000)) for i in range(44100 * 3)))
print('Generated Office, ZIP and audio fixtures')

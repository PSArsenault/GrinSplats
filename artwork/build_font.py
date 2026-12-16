"""Build the original Grin Pixel numbers and a separate, proportional text face."""
from pathlib import Path
root = Path(__file__).resolve().parent.parent
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

patterns = {
'0': ['01110','10001','10001','10001','10001','10001','01110'],
'1': ['00100','01100','00100','00100','00100','00100','01110'],
'2': ['01110','10001','00001','00010','00100','01000','11111'],
'3': ['11110','00001','00001','01110','00001','00001','11110'],
'4': ['00010','00110','01010','10010','11111','00010','00010'],
'5': ['11111','10000','10000','11110','00001','00001','11110'],
'6': ['01110','10000','10000','11110','10001','10001','01110'],
'7': ['11111','00001','00010','00100','01000','01000','01000'],
'8': ['01110','10001','10001','01110','10001','10001','01110'],
'9': ['01110','10001','10001','01111','00001','00001','01110'],
}
# Five-pixel lowercase, with two rows below the baseline for descenders.
letters = {
    '!': '1 1 1 1 1 0 1',
    '"': '101 101 101',
    '#': '01010 01010 11111 01010 11111 01010 01010',
    '$': '00100 01111 10100 01110 00101 11110 00100',
    '%': '11001 11001 00010 00100 01000 10011 10011',
    '&': '01100 10010 10100 01000 10101 10010 01101',
    "'": '1 1 1',
    '(': '001 010 100 100 100 010 001',
    ')': '100 010 001 001 001 010 100',
    '*': '00000 00100 10101 01110 10101 00100 00000',
    '+': '00000 00100 00100 11111 00100 00100 00000',
    ',': '00 00 00 00 00 00 01 01 10',
    '-': '0000 0000 0000 1111',
    '.': '0 0 0 0 0 0 1',
    '/': '00001 00001 00010 00100 01000 10000 10000',
    ':': '0 0 1 0 0 1',
    ';': '00 00 01 00 00 01 01 10',
    '<': '0001 0010 0100 1000 0100 0010 0001',
    '=': '0000 0000 1111 0000 1111',
    '>': '1000 0100 0010 0001 0010 0100 1000',
    '?': '01110 10001 00001 00010 00100 00000 00100',
    '@': '01110 10001 10111 10101 10111 10000 01111',
    'A': '01110 10001 10001 11111 10001 10001 10001',
    'B': '11110 10001 10001 11110 10001 10001 11110',
    'C': '01111 10000 10000 10000 10000 10000 01111',
    'D': '11110 10001 10001 10001 10001 10001 11110',
    'E': '11111 10000 10000 11110 10000 10000 11111',
    'F': '11111 10000 10000 11110 10000 10000 10000',
    'G': '01111 10000 10000 10111 10001 10001 01110',
    'H': '10001 10001 10001 11111 10001 10001 10001',
    'I': '111 010 010 010 010 010 111',
    'J': '00111 00010 00010 00010 00010 10010 01100',
    'K': '10001 10010 10100 11000 10100 10010 10001',
    'L': '1000 1000 1000 1000 1000 1000 1111',
    'M': '10001 11011 10101 10101 10001 10001 10001',
    'N': '10001 11001 11001 10101 10011 10011 10001',
    'O': '01110 10001 10001 10001 10001 10001 01110',
    'P': '11110 10001 10001 11110 10000 10000 10000',
    'Q': '01110 10001 10001 10001 10101 10010 01101',
    'R': '11110 10001 10001 11110 10100 10010 10001',
    'S': '01111 10000 10000 01110 00001 00001 11110',
    'T': '11111 00100 00100 00100 00100 00100 00100',
    'U': '10001 10001 10001 10001 10001 10001 01110',
    'V': '10001 10001 10001 10001 10001 01010 00100',
    'W': '10001 10001 10001 10101 10101 10101 01010',
    'X': '10001 10001 01010 00100 01010 10001 10001',
    'Y': '10001 10001 01010 00100 00100 00100 00100',
    'Z': '11111 00001 00010 00100 01000 10000 11111',
    '[': '111 100 100 100 100 100 111',
    '\\': '10000 10000 01000 00100 00010 00001 00001',
    ']': '111 001 001 001 001 001 111',
    '^': '00100 01010 10001',
    '_': '00000 00000 00000 00000 00000 00000 00000 11111',
    '`': '10 01',
    'a': '0000 0000 0110 0001 0111 1001 0111',
    'b': '1000 1000 1110 1001 1001 1001 1110',
    'c': '0000 0000 0111 1000 1000 1000 0111',
    'd': '0001 0001 0111 1001 1001 1001 0111',
    'e': '0000 0000 0110 1001 1111 1000 0111',
    'f': '0011 0100 1110 0100 0100 0100 0100',
    'g': '0000 0000 0111 1001 1001 1001 0111 0001 1110',
    'h': '1000 1000 1110 1001 1001 1001 1001',
    'i': '1 0 1 1 1 1 1',
    'j': '001 000 001 001 001 001 001 101 010',
    'k': '1000 1000 1001 1010 1100 1010 1001',
    'l': '10 10 10 10 10 10 01',
    'm': '00000 00000 11010 10101 10101 10101 10101',
    'n': '0000 0000 1110 1001 1001 1001 1001',
    'o': '0000 0000 0110 1001 1001 1001 0110',
    'p': '0000 0000 1110 1001 1001 1001 1110 1000 1000',
    'q': '0000 0000 0111 1001 1001 1001 0111 0001 0001',
    'r': '0000 0000 1011 1100 1000 1000 1000',
    's': '0000 0000 0111 1000 0110 0001 1110',
    't': '000 010 111 010 010 010 001',
    'u': '0000 0000 1001 1001 1001 1001 0111',
    'v': '00000 00000 10001 10001 10001 01010 00100',
    'w': '00000 00000 10001 10001 10101 10101 01010',
    'x': '00000 00000 10001 01010 00100 01010 10001',
    'y': '0000 0000 1001 1001 1001 1001 0111 0001 1110',
    'z': '0000 0000 1111 0001 0110 1000 1111',
    '{': '011 010 010 100 010 010 011',
    '|': '1 1 1 1 1 1 1',
    '}': '110 010 010 001 010 010 110',
    '~': '00000 00000 01001 10110',
}
def draw_letter(pen, rows):
    # Drop interior edges so a pixel stroke rasterizes as one continuous shape.
    edges = {}
    for y, row in enumerate(rows):
        for x, cell in enumerate(row):
            if cell != '1':
                continue
            box = [(x, y+1), (x, y), (x+1, y), (x+1, y+1), (x, y+1)]
            for start, end in zip(box, box[1:]):
                if (end, start) in edges:
                    del edges[end, start]
                else:
                    edges[start, end] = None
    def point(p):
        return p[0]*100, (7-p[1])*100
    while edges:
        start, end = next(iter(edges))
        pen.moveTo(point(start))
        current = start
        while True:
            del edges[current, end]
            if end == start:
                break
            pen.lineTo(point(end))
            current = end
            end = next(b for a, b in edges if a == current)
        pen.closePath()

def draw_number(pen, rows):
    # Preserve the original contours and metrics of the combat number face.
    for y,row in enumerate(rows):
        for x,cell in enumerate(row):
            if cell == '1':
                left,bottom=x*100,(6-y)*100
                pen.moveTo((left,bottom)); pen.lineTo((left,bottom+100))
                pen.lineTo((left+100,bottom+100)); pen.lineTo((left+100,bottom)); pen.closePath()


def build(filename, family, version, created, rows_by_char, draw):
    fb = FontBuilder(1000, isTTF=True)
    # Stable timestamps make the numeric output byte-identical to dev.22.
    fb.font.recalcTimestamp = False
    fb.font['head'].created = fb.font['head'].modified = created
    cmap = {32: 'space'}
    glyphs = {name: TTGlyphPen(None).glyph() for name in ('.notdef', 'space')}
    metrics = {'.notdef': (600, 0), 'space': (300 if draw == draw_letter else 600, 0)}
    for char, rows in rows_by_char.items():
        assert len(rows) <= 9 and all(len(row) == len(rows[0]) and set(row) <= {'0','1'} for row in rows)
        name = 'digit'+char if char.isdigit() else 'uni%04X' % ord(char)
        pen = TTGlyphPen(None)
        draw(pen, rows)
        cmap[ord(char)] = name
        glyphs[name] = pen.glyph()
        metrics[name] = ((len(rows[0])+1)*100, 0)
    fb.setupGlyphOrder(list(glyphs))
    fb.setupCharacterMap(cmap)
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=800, descent=-200)
    ps = family.replace(' ', '')
    fb.setupNameTable({'familyName': family, 'styleName': 'Regular',
                       'uniqueFontIdentifier': f'{ps}-{version}', 'fullName': family,
                       'psName': ps, 'version': f'Version {version}.0'})
    fb.setupOS2(sTypoAscender=800, sTypoDescender=-200, usWinAscent=800, usWinDescent=200)
    fb.setupPost()
    fb.setupMaxp()
    fb.save(root/'GrinHits'/filename)


if __name__ == '__main__':
    text = {**patterns, **{c: rows.split() for c, rows in letters.items()}}
    assert set(map(ord, text)) == set(range(33, 127))
    build('GrinPixelNumbersFine.ttf', 'Grin Pixel Numbers', 2, 3879199654, patterns, draw_number)
    build('GrinPixelText.ttf', 'Grin Pixel Text', 1, 3880310400, text, draw_letter)

# msgrw.py -- minimal reader/writer for RE Engine .msg.23 (format per dtlnor/REMSG_Converter, reimplemented)
import struct, uuid
KEY = [0xCF, 0xCE, 0xFB, 0xF8, 0xEC, 0x0A, 0x33, 0x66, 0x93, 0xA9, 0x1D, 0x93, 0x50, 0x39, 0x5F, 0x09]

def dec(b):
    o = bytearray(b); prev = 0
    for i, c in enumerate(b): o[i] = c ^ prev ^ KEY[i & 15]; prev = c
    return bytes(o)
def enc(b):
    o = bytearray(b); prev = 0
    for i, c in enumerate(b): o[i] = c ^ prev ^ KEY[i & 15]; prev = o[i]
    return bytes(o)
def mm3(data, seed=0xFFFFFFFF):
    c1, c2 = 0xcc9e2d51, 0x1b873593; h = seed; M = 0xFFFFFFFF
    rotl = lambda x, r: ((x << r) | (x >> (32 - r))) & M
    n = len(data) // 4
    for i in range(n):
        k = struct.unpack_from('<I', data, i * 4)[0]
        k = (k * c1) & M; k = rotl(k, 15); k = (k * c2) & M
        h ^= k; h = rotl(h, 13); h = (h * 5 + 0xe6546b64) & M
    t = data[n * 4:]; k = 0
    if len(t) >= 3: k ^= t[2] << 16
    if len(t) >= 2: k ^= t[1] << 8
    if len(t) >= 1:
        k ^= t[0]; k = (k * c1) & M; k = rotl(k, 15); k = (k * c2) & M; h ^= k
    h ^= len(data); h ^= h >> 16; h = (h * 0x85ebca6b) & M; h ^= h >> 13; h = (h * 0xc2b2ae35) & M; h ^= h >> 16
    return h
def namehash(s): return mm3(s.encode('utf-16-le'))

class Msg:
    def __init__(self, path):
        d = open(path, 'rb').read()
        self.ver, magic, hoff, ne, na, nl = struct.unpack_from('<I4sQIII', d, 0)
        assert magic == b'GMSG' and self.ver == 23
        p = 32
        doff, unk, loff, aoff, anoff = struct.unpack_from('<5Q', d, p); p += 40
        eoffs = struct.unpack_from('<%dQ' % ne, d, p)
        self.langs = list(struct.unpack_from('<%di' % nl, d, loff))
        self.atypes = list(struct.unpack_from('<%di' % na, d, aoff))
        anames = struct.unpack_from('<%dQ' % na, d, anoff)
        pool = dec(d[doff:])
        def S(off):
            o = off - doff; e = o
            while pool[e:e + 2] != b'\0\0': e += 2
            return pool[o:e].decode('utf-16-le')
        self.anames = [S(x) for x in anames]
        self.entries = []
        for eo in eoffs:
            g = uuid.UUID(bytes_le=d[eo:eo + 16]); snd, h, no, ao = struct.unpack_from('<IIQQ', d, eo + 16)
            co = struct.unpack_from('<%dQ' % nl, d, eo + 40)
            attrs = []
            for i, t in enumerate(self.atypes):
                raw = d[ao + 8 * i: ao + 8 * i + 8]
                attrs.append(S(struct.unpack('<Q', raw)[0]) if t in (2, -1) else raw)
            name = S(no); assert namehash(name) == h, name
            self.entries.append(dict(guid=g, sound=snd, name=name, attrs=attrs, text=[S(x) for x in co]))

    def add(self, guid, name, text, like=0):
        """new entry; `text` = one string used for every language; attributes copied from entry `like`"""
        src = self.entries[like]
        self.entries.append(dict(guid=uuid.UUID(guid), sound=src['sound'], name=name, attrs=list(src['attrs']), text=[text] * len(self.langs)))

    def build(self):
        ne, na, nl = len(self.entries), len(self.atypes), len(self.langs)
        strs = []
        for e in self.entries:
            strs.append(e['name']); strs += e['text']
            strs += [a for a, t in zip(e['attrs'], self.atypes) if t in (2, -1)]
        strs += self.anames
        pos = {}; pool = bytearray()
        for s in sorted(set(strs)):
            pos[s] = len(pool); pool += (s + '\0').encode('utf-16-le')
        o = bytearray(struct.pack('<I4sQIII', 23, b'GMSG', 16, ne, na, nl)); o += b'\0' * ((-len(o)) % 8)
        hdr = len(o); o += b'\0' * 40
        eo_pos = len(o); o += b'\0' * (8 * ne)
        unk = len(o); o += b'\0' * 8
        loff = len(o); o += struct.pack('<%di' % nl, *self.langs); o += b'\0' * ((-len(o)) % 8)
        aoff = len(o); o += struct.pack('<%di' % na, *self.atypes); o += b'\0' * ((-len(o)) % 8)
        anoff = len(o); o += b'\0' * (8 * na)
        eoffs = []
        for e in self.entries:
            eoffs.append(len(o)); o += e['guid'].bytes_le + struct.pack('<II', e['sound'], namehash(e['name'])) + b'\0' * (16 + 8 * nl)
        aoffs = []
        for e in self.entries:
            aoffs.append(len(o)); o += b'\0' * (8 * na)
        doff = len(o)
        P = lambda s: doff + pos[s]
        struct.pack_into('<5Q', o, hdr, doff, unk, loff, aoff, anoff)
        struct.pack_into('<%dQ' % ne, o, eo_pos, *eoffs)
        struct.pack_into('<%dQ' % na, o, anoff, *[P(s) for s in self.anames])
        for e, eo, ao in zip(self.entries, eoffs, aoffs):
            struct.pack_into('<QQ', o, eo + 24, P(e['name']), ao)
            struct.pack_into('<%dQ' % nl, o, eo + 40, *[P(s) for s in e['text']])
            for i, (a, t) in enumerate(zip(e['attrs'], self.atypes)):
                o[ao + 8 * i: ao + 8 * i + 8] = struct.pack('<Q', P(a)) if t in (2, -1) else a
        return bytes(o) + enc(bytes(pool))

if __name__ == '__main__':
    import sys
    m = Msg(sys.argv[1]); b = m.build(); o = open(sys.argv[1], 'rb').read()
    print('entries', len(m.entries), 'langs', m.langs, 'attrs', list(zip(m.anames, m.atypes)), 'rebuild', 'IDENTICAL' if b == o else 'differs %d/%d' % (len(b), len(o)))
    open(sys.argv[1] + '.rt', 'wb').write(b); m2 = Msg(sys.argv[1] + '.rt')
    print('reparse equal', m2.entries == m.entries)
    for e in m.entries: print(str(e['guid'])[:8], e['name'], '|', e['text'][1])

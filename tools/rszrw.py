# rszrw.py -- read / write the RSZ block of a .user.3 file (no embedded userdata supported)
# values are raw bytes per field (arrays: list of bytes); helpers i32()/b() convert
import struct, json

def i32(v): return struct.pack('<i', v)
def u(b): return struct.unpack('<i', b)[0]

class Rsz:
    def __init__(self, path, J):
        d = open(path, 'rb').read(); self.J = J
        base = d.find(b'RSZ\0'); self.pre = d[:base]
        magic, ver, nobj, ninst, nud, res = struct.unpack_from('<4s5i', d, base)
        io, do, uo = struct.unpack_from('<3q', d, base + 24)
        assert nud == 0, 'userdata not supported'
        self.ver, self.res = ver, res
        self.objs = list(struct.unpack_from('<%di' % nobj, d, base + 48))
        self.info = [struct.unpack_from('<II', d, base + io + 8 * i) for i in range(ninst)]
        self.inst = [None]
        D = base + do; p = D
        def al(p, a):
            r = (p - D) % a; return p if r == 0 else p + a - r
        for i in range(1, ninst):
            c = J['%x' % self.info[i][0]]; vals = []
            for f in c['fields']:
                def rd(p):
                    if f['type'] in ('String', 'Resource'):
                        p = al(p, 4); n = struct.unpack_from('<i', d, p)[0]
                        return d[p:p + 4 + n * 2], p + 4 + n * 2
                    p = al(p, f['align']); return d[p:p + f['size']], p + f['size']
                if f['array']:
                    p = al(p, 4); n = struct.unpack_from('<i', d, p)[0]; p += 4; arr = []
                    for _ in range(n):
                        v, p = rd(p); arr.append(v)
                    vals.append(arr)
                else:
                    v, p = rd(p); vals.append(v)
            self.inst.append(vals)
        self.tail = d[p:]

    def cls(self, i): return self.J['%x' % self.info[i][0]]
    def get(self, i, name):
        for f, v in zip(self.cls(i)['fields'], self.inst[i]):
            if f['name'] == name: return v
        raise KeyError(name)
    def set(self, i, name, val):
        for k, f in enumerate(self.cls(i)['fields']):
            if f['name'] == name: self.inst[i][k] = val; return
        raise KeyError(name)

    def insert(self, at, info, vals):
        """insert an instance before index `at`; fixes every Object reference and the object table"""
        for i in range(1, len(self.inst)):
            for k, f in enumerate(self.cls(i)['fields']):
                if f['type'] in ('Object', 'UserData'):
                    v = self.inst[i][k]
                    if f['array']: self.inst[i][k] = [i32(u(x) + 1) if u(x) >= at else x for x in v]
                    elif u(v) >= at: self.inst[i][k] = i32(u(v) + 1)
        self.objs = [o + 1 if o >= at else o for o in self.objs]
        self.info.insert(at, info); self.inst.insert(at, vals)

    def build(self):
        nobj, ninst = len(self.objs), len(self.info)
        io = 48 + 4 * nobj
        uo = io + 8 * ninst; uo += (-uo) % 16
        do = uo
        out = bytearray()
        def al(a):
            out.extend(b'\0' * ((-len(out)) % a))
        for i in range(1, ninst):
            for f, v in zip(self.cls(i)['fields'], self.inst[i]):
                def wr(x):
                    al(4 if f['type'] in ('String', 'Resource') else f['align']); out.extend(x)
                if f['array']:
                    al(4); out.extend(i32(len(v)))
                    for x in v: wr(x)
                else: wr(v)
        h = struct.pack('<4s5i3q', b'RSZ\0', self.ver, nobj, ninst, 0, self.res, io, do, uo)
        h += struct.pack('<%di' % nobj, *self.objs)
        h += b''.join(struct.pack('<II', *x) for x in self.info)
        h += b'\0' * (do - len(h))
        return self.pre + h + bytes(out) + self.tail

if __name__ == '__main__':
    import sys
    J = json.load(open(sys.argv[2], encoding='utf-8'))
    for p in sys.argv[3:] or [sys.argv[1]]:
        r = Rsz(p, J); o = open(p, 'rb').read(); n = r.build()
        print(p[-40:], 'roundtrip', 'IDENTICAL' if n == o else 'DIFF %d vs %d' % (len(n), len(o)), 'inst', len(r.inst), 'tail', len(r.tail))

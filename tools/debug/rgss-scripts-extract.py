import sys, zlib, json
d = open(sys.argv[1], 'rb').read(); p = 2; syms = []
def rint():
    global p
    c = d[p] if d[p] < 128 else d[p] - 256; p += 1
    if c == 0: return 0
    if 5 <= c <= 127: return c - 5
    if -128 <= c <= -5: return c + 5
    if c > 0:
        v = int.from_bytes(d[p:p+c], 'little'); p += c; return v
    n = -c; v = int.from_bytes(d[p:p+n], 'little'); p += n; return v - (1 << (8*n))
def rbytes():
    global p
    n = rint(); b = d[p:p+n]; p += n; return b
def r():
    global p
    t = chr(d[p]); p += 1
    if t == '[': return [r() for _ in range(rint())]
    if t == 'i': return rint()
    if t == '"': return rbytes()
    if t == 'I':
        v = r(); [(r(), r()) for _ in range(rint())]; return v
    if t == ':': s = rbytes(); syms.append(s); return s
    if t == ';': return syms[rint()]
    if t in 'TF0': return None
    raise Exception(t)
out = sys.argv[2]; man = []
for i, (sid, name, data) in enumerate(r()):
    src = zlib.decompress(data)
    fn = '%s/src_%03d.rb' % (out, i)
    open(fn, 'wb').write(src)
    man.append({'i': i, 'name': name.decode('utf-8', 'replace'), 'crc': '%08x' % zlib.crc32(src), 'size': len(src), 'src': fn})
json.dump(man, open(out + '/manifest.json', 'w'), ensure_ascii=False)
print(len(man))

# The beta's boost glow ties its four spark sources to joints of the bracer model. This build has no bracer model, so they are tied
# to the left forearm instead, at the places those joints have on the model. Writes out/vfx/11_pl_gauntlet_000_arm.efx.
import struct
import mmh3
from efx_walk import walk

SOURCE, TARGET = 'out/vfx/beta/11_pl_gauntlet_000.efx', 'out/vfx/11_pl_gauntlet_000_arm.efx'
JOINT = 'L_ForearmTwist_HJ_02'
# the bracer's joints as seen from that joint, measured in the running beta, the same in every pose
BRACER_POINTS = {'parts_01_HJ_VFX': (-0.002, 0.022, -0.083), 'parts_02_HJ_VFX': (-0.060, 0.028, -0.091),
                 'parts_03_HJ_VFX': (-0.118, 0.033, -0.099), 'parts_04_HJ_VFX': (-0.177, 0.039, -0.106)}
HEADER, TRANSFORM, PARENT = 48, 10, 15
JOINT_COUNT_AT, STRINGS_SIZE_AT = 36, 12


def wide(text): return (text + '\0').encode('utf-16le')


def table_name(text): return text.encode() + b'\0' + wide(text)


def move_sources(efx):
    """Gives every source that names a bracer joint the forearm joint and the bracer joint's place."""
    _, _, sources, _ = walk(efx)
    edits = []
    for source in sources:
        blocks = {kind: (start, body) for kind, start, body in source}
        if PARENT not in blocks: continue
        start, body = blocks[PARENT]
        point = next((p for p in BRACER_POINTS if wide(p) in body), None)
        if not point: continue
        old = struct.pack('<i', len(wide(point))) + wide(point)
        new = struct.pack('<i', len(wide(JOINT))) + wide(JOINT)
        assert body.endswith(old)
        size_at = start - 8
        edits.append((size_at, 4, struct.pack('<i', struct.unpack_from('<i', efx, size_at)[0] + len(new) - len(old))))
        edits.append((start + len(body) - len(old), len(old), new))
        at = blocks[TRANSFORM][0]
        place = [a + b for a, b in zip(struct.unpack_from('<3f', efx, at), BRACER_POINTS[point])]
        edits.append((at, 12, struct.pack('<3f', *place)))
    assert len(edits) == 3 * len(BRACER_POINTS)
    for at, length, new in sorted(edits, reverse=True): efx = efx[:at] + new + efx[at + length:]
    return efx


def replace_joint_table(efx):
    """One joint in the file's table instead of four, and every source that used one of them points at it."""
    head = struct.unpack('<12i', efx[:HEADER])
    strings, parameters, joints, links = head[3], head[6], head[9], head[10]
    assert joints == len(BRACER_POINTS)
    names = efx[HEADER:HEADER + strings]
    old = b''.join(table_name(p) for p in BRACER_POINTS)
    assert names.count(old) == 1
    names = names.replace(old, table_name(JOINT))
    hashes_at = HEADER + strings + 24 * parameters
    links_at = hashes_at + 8 * joints
    hashed = struct.pack('<Ii', mmh3.hash(JOINT.encode('utf-16le'), 0xffffffff, False), 0)
    numbers = struct.unpack_from('<%dh' % links, efx, links_at)
    pointed = struct.pack('<%dh' % links, *(0 if n >= 0 else n for n in numbers))
    header = bytearray(efx[:HEADER])
    struct.pack_into('<i', header, STRINGS_SIZE_AT, len(names))
    struct.pack_into('<i', header, JOINT_COUNT_AT, 1)
    return bytes(header) + names + efx[HEADER + strings:hashes_at] + hashed + pointed + efx[links_at + 2 * links:]


if __name__ == '__main__':
    beta = open(SOURCE, 'rb').read()
    moved = replace_joint_table(move_sources(beta))
    before, after = walk(beta), walk(moved)
    assert [[b[0] for b in s] for s in before[2]] == [[b[0] for b in s] for s in after[2]]
    assert len(beta) - before[3] == len(moved) - after[3]          # the part behind the sources is untouched
    open(TARGET, 'wb').write(moved)
    for source in after[2]:
        blocks = {kind: body for kind, _, body in source}
        if wide(JOINT) in blocks.get(PARENT, b''): print([round(v, 3) for v in struct.unpack_from('<3f', blocks[TRANSFORM])])

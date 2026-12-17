"""Lists the functions and fields of the game's classes, read straight from MonsterHunterWilds.exe.

    python tdb.py via.gui.GUI via.gui.View        everything in these classes
    python tdb.py ~PlayState                      class and function names that contain the text

Set TDB_GAME to the beta's folder to read the beta instead.

The table layout (version 81) is the one in REFramework's RETypeDB.hpp.
"""
import mmap
import os
import struct
import sys

import paths

EXE = os.path.join(os.environ.get('TDB_GAME', paths.GAME), 'MonsterHunterWilds.exe')
TYPE_SIZE, TYPE_IMPL_SIZE, METHOD_SIZE, METHOD_IMPL_SIZE, PARAM_SIZE = 0x50, 0x30, 12, 12, 12

file = open(EXE, 'rb')
data = mmap.mmap(file.fileno(), 0, access=mmap.ACCESS_READ)
base = data.find(b'TDB\0' + struct.pack('<I', 81))
header = struct.unpack_from('<24I', data, base)
type_count, method_count, field_count = header[2], header[5], header[6]
(_, TYPES, TYPE_IMPLS, METHODS, METHOD_IMPLS, FIELDS, FIELD_IMPLS, _, _, _, PARAMS, _, _, _, _, STRINGS, BYTES, _) = \
    (base + offset for offset in struct.unpack_from('<18Q', data, base + 0x60))


def text(offset):
    start = STRINGS + offset
    return data[start:data.find(b'\0', start)].decode('utf-8', 'replace')


def type_name(index, depth=0):
    """Full name with namespace and outer classes; generic arguments are not resolved."""
    first, second = struct.unpack_from('<2Q', data, TYPES + index * TYPE_SIZE)
    outer = first >> 38 & 0x7FFFF
    name, space = struct.unpack_from('<2i', data, TYPE_IMPLS + (second >> 38 & 0x3FFFF) * TYPE_IMPL_SIZE)
    if outer and depth < 6:
        return type_name(outer, depth + 1) + '.' + text(name)
    return (text(space) + '.' if space and text(space) else '') + text(name)


def parent(index):
    return struct.unpack_from('<Q', data, TYPES + index * TYPE_SIZE)[0] >> 19 & 0x7FFFF


def parameter(index):
    """Type and name; the return value is stored as a parameter too."""
    name, kind = struct.unpack_from('<II', data, PARAMS + index * PARAM_SIZE + 4)
    return f'{type_name(kind & 0x7FFFF)} {text(name & 0x3FFFFFFF)}'


def signature(index):
    low, high, code = struct.unpack_from('<IIi', data, METHODS + index * METHOD_SIZE)
    flags, _, name = struct.unpack_from('<HHI', data, METHOD_IMPLS + (high & 0x7FFFF) * METHOD_IMPL_SIZE + 4)
    params = BYTES + (low >> 19 | high >> 19 << 13)
    count, _, returns = struct.unpack_from('<HHI', data, params)
    arguments = [parameter(struct.unpack_from('<I', data, params + 8 + 4 * i)[0]) for i in range(count)]
    static = 'static ' if flags & 0x10 else ''
    return f'{static}{parameter(returns).strip()} {text(name & 0xFFFFFFF)}({", ".join(arguments)})'


def members(index):
    """Functions and fields declared by the class itself."""
    record = TYPES + index * TYPE_SIZE
    methods, = struct.unpack_from('<Q', data, record + 0x20)
    _, second = struct.unpack_from('<2Q', data, record)
    impl = TYPE_IMPLS + (second >> 38 & 0x3FFFF) * TYPE_IMPL_SIZE
    field_number = struct.unpack_from('<Q', data, impl + 0x10)[0] >> 33 & 0xFFFFFF
    method_number, = struct.unpack_from('<H', data, impl + 0x18)
    first_method, first_field = methods >> 22 & 0x3FFFFF, methods >> 44
    for i in range(first_field, first_field + field_number):
        field, = struct.unpack_from('<Q', data, FIELDS + i * 8)
        _, _, _, name = struct.unpack_from('<HHII', data, FIELD_IMPLS + (field >> 19 & 0x7FFFF) * 12)
        yield f'field {type_name(field >> 38 & 0x7FFFF)} {text(name & 0xFFFFFFF)}'
    for i in range(first_method, first_method + method_number):
        yield signature(i)


def main():
    wanted = [a for a in sys.argv[1:] if not a.startswith('~')]
    parts = [a[1:].lower() for a in sys.argv[1:] if a.startswith('~')]
    for index in range(1, type_count):
        name = type_name(index)
        if name in wanted:
            print(f'== {name} : {type_name(parent(index))}')
            for member in members(index):
                print('  ', member)
        elif any(part in name.lower() for part in parts):
            print(name)


if __name__ == '__main__':
    main()

"""Adds the beta's Boost icon to this game's icon font, so that the tag <ICON BOOST> works in texts.

The font has a list of names, a table of picture areas and the pictures. The beta's picture sheet is shipped under a name of
its own, so the game's sheets stay as they are. Every old entry stays too, which check() proves.
Run from the work folder. Writes out/icon/pkg/.
"""
import os
import struct

from pk import get

OUTPUT = 'out/icon/pkg/'
FONT = 'GUI/ui_font/ift_iconFont_00.ift.7'
AREAS = 'GUI/ui_texture/tex_font/UVS_iconFont.uvs.8.X64'
BETA_SHEET = 'GUI/ui_texture/tex_font/iconFont_KB00_IMLM4.tex.241106027'
SHEET = 'gs_bracr/ui/iconFont_boost_IMLM4.tex'
SHEET_VERSION = '.241106027'
ICON = 'BOOST'


def read(game, path):
    return get(game, 'natives/stm/' + path.lower())


class Areas:
    """Sprite table (.uvs): textures, groups of areas and the areas, followed by the texture names."""
    HEADER, TEXTURE, GROUP, AREA = 0x38, 40, 8, 32

    def __init__(self, data):
        textures, groups, areas = struct.unpack_from('<3I', data, 4)
        at_textures, at_groups, at_areas, at_names = struct.unpack_from('<4Q', data, 0x18)
        self.start = data[:4]
        self.textures = [data[at_textures + self.TEXTURE * i:][:self.TEXTURE] for i in range(textures)]
        self.groups = [struct.unpack_from('<2I', data, at_groups + self.GROUP * i) for i in range(groups)]
        self.areas = [data[at_areas + self.AREA * i:][:self.AREA] for i in range(areas)]
        self.names = data[at_names:].decode('utf-16le').rstrip('\0').split('\0')
        self.names_size = len(data) - at_names

    def area(self, group, number):
        return self.areas[self.groups[group][1] + number]

    def add_texture(self, name):
        last, position = struct.unpack_from('<2Q', self.textures[-1])
        self.textures.append(struct.pack('<2Q6i', last + 1, position + len(self.names[-1]) + 1, *[-1] * 6))
        self.names.append(name)
        return len(self.textures) - 1

    def add_area(self, group, area):
        count, first = self.groups[group]
        self.areas.insert(first + count, area)
        self.groups[group] = count + 1, first
        self.groups[group + 1:] = [(size, start + 1) for size, start in self.groups[group + 1:]]
        return count

    def build(self):
        at_groups = self.HEADER + self.TEXTURE * len(self.textures)
        at_areas = at_groups + self.GROUP * len(self.groups)
        at_names = at_areas + self.AREA * len(self.areas)
        names = ('\0'.join(self.names) + '\0').encode('utf-16le')
        assert len(names) <= self.names_size
        return b''.join([
            self.start, struct.pack('<5I4Q', len(self.textures), len(self.groups), len(self.areas), 0, 0,
                                    self.HEADER, at_groups, at_areas, at_names),
            *self.textures, *[struct.pack('<2I', *group) for group in self.groups], *self.areas,
            names.ljust(self.names_size, b'\0')])


class Font:
    """Icon font (.ift): names, each with its group, area and size, followed by the path of the sprite table."""
    LIST, ENTRY = 0x48, 24

    def __init__(self, data):
        count, at_path = struct.unpack_from('<2Q', data, 0x38)
        self.start = data[:0x20]
        self.entries = []
        for i in range(count):
            at_name, *values = struct.unpack_from('<QHHIff', data, self.LIST + self.ENTRY * i)
            self.entries.append((self.text(data, at_name), values))
        self.path = self.text(data, at_path)

    @staticmethod
    def text(data, start):
        end = start
        while data[end:end + 2] != b'\0\0':
            end += 2
        return data[start:end].decode('utf-16le')

    def add(self, name, group, area, size):
        position = max(i for i, (_, values) in enumerate(self.entries) if values[1] == group) + 1
        self.entries.insert(position, (name, [1, group, area, size, size]))

    def build(self):
        at_end_list = self.LIST + self.ENTRY * len(self.entries)
        position = at_end_list + 16
        entries, texts = b'', b''
        for name, values in self.entries:
            entries += struct.pack('<QHHIff', position + len(texts), *values)
            texts += (name + '\0').encode('utf-16le')
        at_path = position + len(texts)
        texts += (self.path + '\0').encode('utf-16le')
        data = b''.join([self.start, struct.pack('<5Q', at_end_list, 0, 0, len(self.entries), at_path),
                         entries, struct.pack('<2Q', 0, position + len(texts)), texts])
        return data + b'\0' * (-len(data) % 8)


def check(font, areas, group, number):
    """The classes write the game's files back byte for byte, and without the new entry the new files are the old ones."""
    old_font, old_areas = read('retail', FONT), read('retail', AREAS)
    assert Font(old_font).build() == old_font and Areas(old_areas).build() == old_areas
    new = Font(font)
    assert [entry for entry in new.entries if entry[0] != ICON] == Font(old_font).entries
    old, now = Areas(old_areas), Areas(areas)
    assert all(now.area(g, i) == old.area(g, i) for g, (count, _) in enumerate(old.groups) for i in range(count))
    assert now.names[:-1] == old.names and now.textures[:-1] == old.textures
    assert struct.unpack_from('<I', now.area(group, number), 24)[0] == len(now.names) - 1


def main():
    beta_entry = next(values for name, values in Font(read('beta', FONT)).entries if name == ICON)
    _, group, beta_area, size, _ = beta_entry
    picture = bytearray(Areas(read('beta', AREAS)).area(group, beta_area))

    areas = Areas(read('retail', AREAS))
    struct.pack_into('<I', picture, 24, areas.add_texture(SHEET))
    number = areas.add_area(group, bytes(picture))
    font = Font(read('retail', FONT))
    font.add(ICON, group, number, size)

    check(font.build(), areas.build(), group, number)
    for path, data in ((FONT, font.build()), (AREAS, areas.build()), (SHEET + SHEET_VERSION, read('beta', BETA_SHEET))):
        os.makedirs(os.path.dirname(OUTPUT + path), exist_ok=True)
        with open(OUTPUT + path, 'wb') as file:
            file.write(data)
    print('icon font: %s added, old entries unchanged' % ICON)


if __name__ == '__main__':
    main()

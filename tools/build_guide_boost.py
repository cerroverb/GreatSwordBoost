"""Adds the action guide rows of the boosted moves to the game's three great sword guide files.

The input is the Surge Slash Combo mod's version of the files, which holds every row of the game and of that mod,
so one set of files works with and without it. Every old row, name and text stays as it is, which check() proves.
As in the beta there are no rows for starting a boost: that hint is part of the boost gauge.
While the boost is on, the beta swaps some rows of the game's own moves for boosted ones, orange and with the Boost icon.
This game picks rows by move alone, so each of these moves gets a boosted copy of its rows, which guide_part.lua asks for.
The icon itself comes from build_icon.py.
Run from the work folder. Writes out/guide/.
"""
import json
import os
import re
import sys
import uuid

import paths
from guide_beta import boosted_swaps

sys.path.insert(0, paths.REPO + 'action-guide')
from msgrw import Msg
from rszrw import Rsz, i32, u

SOURCE = paths.MODS + 'Surge Slash Combo (script test)/natives/STM/GameDesign/'
OUTPUT = 'out/guide/'
SCRIPT = 'out/bracer/guide_part.lua'
ROWS = 'Common/Player/ActionGuide/ActionGuideData_Wp00.user.3'
NAMES = 'Common/Player/ActionGuide/ActionGuideData_Wp00Name.user.3'
TEXTS = 'Text/Excel_Action/ActionGuideDataNameText_Wp00.msg.23'
TEXT_NAMESPACE = uuid.UUID('6f0e2c1a-5d2b-4c8e-9b57-0d5a3c9e7a11')

# app.PlayerKey.PAD_Fixed
KEY_Y, KEY_B, KEY_GUARD, KEY_EVADE, KEY_NONE = 15, 14, 13, 9, 1629007360
PRESS, HOLD, RELEASE = 0, 1, 2

# the game's own guide states, whose names are already translated
STANDBY, SIDE_SLASH, LEAPING_WIDE_SLASH, TACKLE, EVADE = 965163840, 225253952, -101683424, 1652940800, -1048909184
CHARGE, TRUE_CHARGED_SLASH = -1156222080, 2095506176
OFFSET_CHARGE, OFFSET_RISING_SLASH = 1055490688, -2072799872
OFFSET_ATTACK, CROSS_SLASH = -37629476, 1516761216
FIRST_CHARGE, SECOND_CHARGE = -421454208, -1811259392
CHARGED_SLASH, STRONG_CHARGED_SLASH = 971250048, -1769468672
JUMPING_CHARGED_SLASH, CHARGED_RISING_SLASH = 1329235968, 1743462016
WIDE_SLASH, STRONG_WIDE_SLASH, GUARD = 1081794688, 1405301888, -981607168
NO_CHARGE = -523017824
# the Surge mod's, without and with its slashes
RAGE_SLASH, RAGE_SLASH_WITH_SURGE = 95000329, 95000330

# the boosted states. guide_part.lua uses the same numbers
BOOST_DRIVER, BOOST_CHARGE, RETURN_CHARGE, BOOST_OFFSET, RETURN_STROKE, BOOST_CROSS_SLASH, BOOST_OFFSET_CHARGE, \
    DESTRUCTION, BOOST_OFFSET_ATTACK = range(96000001, 96000010)

# The same moves as entries of the list. They are orange there, while the title of the running move keeps the game's own look.
DESTRUCTION_IN_LIST, BOOST_OFFSET_IN_LIST, RETURN_STROKE_IN_LIST, BOOST_CROSS_SLASH_IN_LIST, CHARGED_SLASH_IN_LIST, \
    STRONG_CHARGED_SLASH_IN_LIST, GUARD_IN_LIST, JUMPING_CHARGED_SLASH_IN_LIST, CHARGED_RISING_SLASH_IN_LIST = range(96000011, 96000020)
IN_LIST = {
    DESTRUCTION_IN_LIST: DESTRUCTION,
    BOOST_OFFSET_IN_LIST: BOOST_OFFSET,
    RETURN_STROKE_IN_LIST: RETURN_STROKE,
    BOOST_CROSS_SLASH_IN_LIST: BOOST_CROSS_SLASH,
    CHARGED_SLASH_IN_LIST: CHARGED_SLASH,
    STRONG_CHARGED_SLASH_IN_LIST: STRONG_CHARGED_SLASH,
    GUARD_IN_LIST: GUARD,
    JUMPING_CHARGED_SLASH_IN_LIST: JUMPING_CHARGED_SLASH,
    CHARGED_RISING_SLASH_IN_LIST: CHARGED_RISING_SLASH,
}
# what the game's own moves turn into while the boost is on
BOOSTED_MOVE = {
    CHARGED_SLASH: CHARGED_SLASH_IN_LIST,
    STRONG_CHARGED_SLASH: STRONG_CHARGED_SLASH_IN_LIST,
    TRUE_CHARGED_SLASH: DESTRUCTION_IN_LIST,
    OFFSET_RISING_SLASH: BOOST_OFFSET_IN_LIST,
    GUARD: GUARD_IN_LIST,
    JUMPING_CHARGED_SLASH: JUMPING_CHARGED_SLASH_IN_LIST,
    CHARGED_RISING_SLASH: CHARGED_RISING_SLASH_IN_LIST,
    RAGE_SLASH: DESTRUCTION_IN_LIST,
    RAGE_SLASH_WITH_SURGE: DESTRUCTION_IN_LIST,
}
# The boosted copy of a state has a number this much higher. guide_part.lua adds the same.
BOOSTED_COPY = 1
# The states of the Surge mod follow each other, so their copies lie further away. Seen while boosted: the Surge moveset
# and the three third slashes.
SURGE_NUMBERS, SURGE_COPY = range(95000000, 96000000), 10000
SURGE_STATES = {*range(95001000, 95002000), 95000217, 95000219, 95000221}
# the orange of the LongSwordBoost and ChargeBladeBoost mods, so all three look the same
BOOST_TEXT = '<COLOR F0C281>%s</COLOR><ICON BOOST>'

# names from the official Ascendance great sword guide
NEW_TEXTS = {
    BOOST_DRIVER: 'Boosted Leaping Slash',
    RETURN_STROKE: 'Offset Return Stroke',
    DESTRUCTION: 'True Charged Slash: Destruction',
}
SAME_NAME_AS = {
    BOOST_CHARGE: CHARGE,
    RETURN_CHARGE: CHARGE,
    BOOST_OFFSET: OFFSET_RISING_SLASH,
    BOOST_CROSS_SLASH: CROSS_SLASH,
    BOOST_OFFSET_CHARGE: OFFSET_CHARGE,
    BOOST_OFFSET_ATTACK: OFFSET_ATTACK,
}

# state, move it leads to, buttons, how they are pressed, charge state in between
NEW_ROWS = [
    (BOOST_DRIVER, DESTRUCTION_IN_LIST, [KEY_Y], HOLD, BOOST_CHARGE),
    (BOOST_DRIVER, LEAPING_WIDE_SLASH, [KEY_B], PRESS, None),
    (BOOST_DRIVER, BOOST_OFFSET_IN_LIST, [KEY_Y, KEY_B], HOLD, BOOST_OFFSET_CHARGE),
    (BOOST_CHARGE, TACKLE, [KEY_B], PRESS, None),
    (BOOST_CHARGE, DESTRUCTION_IN_LIST, [KEY_Y], RELEASE, None),
    (RETURN_CHARGE, RETURN_STROKE_IN_LIST, [KEY_Y, KEY_B], RELEASE, None),
    (RETURN_CHARGE, EVADE, [KEY_EVADE], PRESS, None),
    (BOOST_OFFSET, RETURN_STROKE_IN_LIST, [KEY_Y, KEY_B], HOLD, RETURN_CHARGE),
    (BOOST_OFFSET, CHARGED_SLASH_IN_LIST, [KEY_Y], HOLD, FIRST_CHARGE),
    (BOOST_OFFSET, WIDE_SLASH, [KEY_B], PRESS, None),
    (BOOST_OFFSET, GUARD_IN_LIST, [KEY_GUARD], PRESS, None),
    (RETURN_STROKE, RETURN_STROKE_IN_LIST, [KEY_Y, KEY_B], HOLD, RETURN_CHARGE),
    (RETURN_STROKE, STRONG_CHARGED_SLASH_IN_LIST, [KEY_Y], HOLD, SECOND_CHARGE),
    (RETURN_STROKE, STRONG_WIDE_SLASH, [KEY_B], PRESS, None),
    (RETURN_STROKE, GUARD_IN_LIST, [KEY_GUARD], PRESS, None),
    (BOOST_CROSS_SLASH, DESTRUCTION_IN_LIST, [KEY_Y], HOLD, BOOST_CHARGE),
    (BOOST_CROSS_SLASH, LEAPING_WIDE_SLASH, [KEY_B], PRESS, None),
    (BOOST_CROSS_SLASH, BOOST_OFFSET_IN_LIST, [KEY_Y, KEY_B], HOLD, BOOST_OFFSET_CHARGE),
    (BOOST_OFFSET_CHARGE, BOOST_OFFSET_IN_LIST, [KEY_Y, KEY_B], RELEASE, None),
    (BOOST_OFFSET_CHARGE, EVADE, [KEY_EVADE], PRESS, None),
    (BOOST_OFFSET_ATTACK, BOOST_CROSS_SLASH_IN_LIST, [KEY_Y], PRESS, None),
]


def row_ids(table):
    return [i for i in range(1, len(table.inst)) if table.cls(i)['name'].endswith('cData')]


def table_id(table):
    """The object that lists all rows is the last one in the file."""
    return len(table.inst) - 1


def append_row(table, source, changes):
    """Copies a row to the end of the table and changes some of its values."""
    position = table_id(table)
    values = [list(value) if isinstance(value, list) else value for value in table.inst[source]]
    table.insert(position, table.info[source], values)
    owner = table_id(table)
    rows = table.get(owner, '_Values')
    number = i32(len(rows))
    for field, value in changes.items():
        table.set(position, field, value)
    table.set(position, '_Index', number)
    if any(field['name'] == '_UniqueIndex' for field in table.cls(position)['fields']):
        table.set(position, '_UniqueIndex', number)
    table.set(owner, '_Values', rows + [i32(position)])


def copy_keys(rows, key_ids, values):
    """A row's keys are objects of their own and have to stand before the row in the file."""
    copies = []
    for key_id, value in zip(key_ids, values):
        position = table_id(rows)
        rows.insert(position, rows.info[key_id], list(rows.inst[key_id]))
        rows.set(position, '_Value', value)
        copies.append(i32(position))
    return copies


def key_ids(rows, row, field):
    return [u(x) for x in rows.get(row, field)]


def copy_row(rows, source, state, move):
    changes = {'_Action': i32(state), '_TransitionAction': i32(move)}
    for field in ('_Input', '_MkbInput'):
        ids = key_ids(rows, source, field)
        changes[field] = copy_keys(rows, ids, [rows.get(key, '_Value') for key in ids])
    append_row(rows, source, changes)


def swapped_rows(rows):
    """{(state, move)} of the rows that turn into a boosted one: where the beta does it, and all such moves of the Surge moveset."""
    present = {(u(rows.get(i, '_Action')), u(rows.get(i, '_TransitionAction'))) for i in row_ids(rows)}
    swaps = boosted_swaps()
    return {(state, move) for state, move in present
            if move in BOOSTED_MOVE and (state in SURGE_STATES or (state, move) in swaps)}


def boosted_states(rows):
    return sorted({state for state, _ in swapped_rows(rows)})


def boosted_copy(state):
    return state + (SURGE_COPY if state in SURGE_NUMBERS else BOOSTED_COPY)


def add_boosted_copies(rows):
    swapped, old_rows = swapped_rows(rows), row_ids(rows)
    for state in boosted_states(rows):
        for source in old_rows:
            if u(rows.get(source, '_Action')) == state:
                move = u(rows.get(source, '_TransitionAction'))
                copy_row(rows, source, boosted_copy(state), BOOSTED_MOVE[move] if (state, move) in swapped else move)


def add_rows(rows):
    old_rows = row_ids(rows)
    template = next(i for i in old_rows if u(rows.get(i, '_Action')) == STANDBY and u(rows.get(i, '_TransitionAction')) == SIDE_SLASH)
    pad_keys, mouse_keys = key_ids(rows, template, '_Input'), key_ids(rows, template, '_MkbInput')
    no_mouse_key = rows.get(mouse_keys[-1], '_Value')
    for state, move, buttons, press, charge in NEW_ROWS:
        keys = (buttons + [KEY_NONE] * 3)[:3]
        append_row(rows, template, {
            '_Input': copy_keys(rows, pad_keys, [i32(key) for key in keys]),
            '_MkbInput': copy_keys(rows, mouse_keys, [no_mouse_key] * len(mouse_keys)),
            '_Action': i32(state),
            '_TransitionAction': i32(move),
            '_InputType': [i32(press if key != KEY_NONE else 0) for key in keys],
            '_ViewType': i32(1),
            '_IsBeforeCharge': b'\1' if charge else b'\0',
            '_BeforeChargeAction': i32(charge or NO_CHARGE)})
    # after Destruction the same moves follow as after the True Charged Slash
    for source in old_rows:
        if u(rows.get(source, '_Action')) == TRUE_CHARGED_SLASH:
            move = u(rows.get(source, '_TransitionAction'))
            copy_row(rows, source, DESTRUCTION, BOOSTED_MOVE.get(move, move))


def add_text(names, texts, template, state, translations):
    guid = uuid.uuid5(TEXT_NAMESPACE, 'boost-guide-%d' % state)
    texts.add(str(guid), 'ActionGuideDataNameText_Wp00_%d' % state, '')
    texts.entries[-1]['text'] = translations
    append_row(names, template, {'_Action': i32(state), '_ActionName': guid.bytes_le})


def add_names(names, texts, copied_states):
    old_names = {u(names.get(i, '_Action')): i for i in row_ids(names)}
    for state, same in SAME_NAME_AS.items():
        append_row(names, old_names[same], {'_Action': i32(state)})
    for state in copied_states:
        append_row(names, old_names[state], {'_Action': i32(boosted_copy(state))})
    for state, text in NEW_TEXTS.items():
        add_text(names, texts, old_names[SIDE_SLASH], state, [text] * len(texts.langs))
    states = {u(names.get(i, '_Action')): i for i in row_ids(names)}
    for entry, move in IN_LIST.items():
        guid = uuid.UUID(bytes_le=bytes(names.get(states[move], '_ActionName')))
        translations = next(x['text'] for x in texts.entries if x['guid'] == guid)
        add_text(names, texts, old_names[SIDE_SLASH], entry, [BOOST_TEXT % text if text else text for text in translations])


def check_table(old, new):
    old_owner, new_owner = table_id(old), table_id(new)
    assert old.inst[1:old_owner] == new.inst[1:old_owner]
    old_list = old.get(old_owner, '_Values')
    assert old_list == new.get(new_owner, '_Values')[:len(old_list)]


def check(schema):
    for path in (ROWS, NAMES):
        check_table(Rsz(SOURCE + path, schema), Rsz(OUTPUT + path, schema))
    old, new = Msg(SOURCE + TEXTS), Msg(OUTPUT + TEXTS)
    written = {str(entry['guid']): (entry['name'], entry['text']) for entry in new.entries}
    assert all(written[str(entry['guid'])] == (entry['name'], entry['text']) for entry in old.entries)

    rows = Rsz(OUTPUT + ROWS, schema)
    names = Rsz(OUTPUT + NAMES, schema)
    named = {u(names.get(i, '_Action')) for i in row_ids(names)}
    charge_moves = [u(rows.get(i, '_TransitionAction')) for i in row_ids(rows) if u(rows.get(i, '_Action')) == BOOST_CHARGE]
    assert charge_moves == [TACKLE, DESTRUCTION_IN_LIST]
    assert all(state in named and move in named for state, move, *_ in NEW_ROWS)

    old_rows = Rsz(SOURCE + ROWS, schema)
    states = boosted_states(old_rows)
    used = {u(old_rows.get(i, '_Action')) for i in row_ids(old_rows)}
    assert not used & {boosted_copy(state) for state in states}
    listed = re.search(r'BOOSTED_COPIES = \{(.*?)\}', open(SCRIPT, encoding='utf-8').read(), re.S).group(1)
    assert sorted(int(x) for x in re.findall(r'-?\d+', listed)) == states, states


def main():
    schema = json.load(open('dl/rszw_fixed/rszmhwilds.json', encoding='utf-8'))
    rows, names, texts = Rsz(SOURCE + ROWS, schema), Rsz(SOURCE + NAMES, schema), Msg(SOURCE + TEXTS)
    copied_states = boosted_states(rows)
    add_boosted_copies(rows)
    add_rows(rows)
    add_names(names, texts, copied_states)
    for path, table in ((ROWS, rows), (NAMES, names), (TEXTS, texts)):
        os.makedirs(os.path.dirname(OUTPUT + path), exist_ok=True)
        with open(OUTPUT + path, 'wb') as file:
            file.write(table.build())
    check(schema)
    print('action guide: %d rows, %d names, old ones unchanged' % (len(row_ids(rows)), len(row_ids(names))))


if __name__ == '__main__':
    main()

"""Turn compact trade rows into PoB item texts for tools/headless/eval_weapon.lua.

Usage: python tools/trade/dagger_rows_to_items.py <rows.txt> <items.txt> W1|W2

One row per listing, fields separated by "~":
    id~price~name~base~sN~tokens[~CORR]
sN is the number of rune sockets. The tokens are separated by ",":
    P/F/C/L/Ch<a>-<b>   Adds a to b Physical/Fire/Cold/Lightning/Chaos Damage
    PP<n>               n% increased Physical Damage
    AS<n>               n% increased Attack Speed
    LA<n> LM<n> LP<n>   +n to Level of all Attack/Melee/Projectile Skills
    CC<n> CD<n>         +n% to Critical Hit Chance / Critical Damage Bonus
    MA<n>               n% increased Magnitude of Damaging Ailments you inflict
    AA<n>               +n to all Attributes
    D<n> S<n> I<n>      +n to Dexterity/Strength/Intelligence

W1 is the dagger with "Trigger Engulf In Darkness", W2 the dagger with "Trigger Toxic Pustule".
Every item gets item level 81 and quality 20. Runes are not part of a listing's value, so every
item gets the runes that the build uses:
    W1 with a socket       Farrul's Rune of the Hunt
    W2 with two sockets    Soul Core of Tacati + Fenumus' Rune of Agony
    W2 with one socket     two variants, one for each of these runes
Farrul's Rune of the Hunt and Fenumus' Rune of Agony have limit 1. Check a pair of daggers by hand.
The MA line gets the tag "ailment", so PoB counts the item for the Affinity of Pale Sovereign's Demand.
"""
import re
import sys

src, dst, slot = sys.argv[1], sys.argv[2], sys.argv[3]
TYPES = {'P': 'Physical', 'F': 'Fire', 'C': 'Cold', 'L': 'Lightning', 'Ch': 'Chaos'}
ATTRIBUTES = {'D': 'Dexterity', 'S': 'Strength', 'I': 'Intelligence'}
FARRUL = ("Farrul's Rune of the Hunt", ['{enchant}{rune}50% increased Attack Damage against Rare or Unique Enemies', '{enchant}{rune}Bonded: +1 to Level of all Attack Skills'])
FENUMUS = ("Fenumus' Rune of Agony", ['{enchant}{rune}Gain 13% of Damage as Extra Chaos Damage', '{enchant}{rune}Bonded: Gain 8% of Damage as Extra Physical Damage'])
TACATI = ("Soul Core of Tacati", ['{enchant}{rune}25% increased Magnitude of Poison you inflict'])
GRANTED, TRIGGER = {
    'W1': ('Grants Skill: Level 18 Grasp of Darkness', 'Trigger Engulf In Darkness on Hit with Chaos Skills'),
    'W2': ('Grants Skill: Level 18 Poison Pustule', 'Trigger Toxic Pustule when you Poison an enemy'),
}[slot]
PREFIXES = [
    ('PP', '%s%% increased Physical Damage'),
    ('AS', '%s%% increased Attack Speed'),
    ('LM', '+%s to Level of all Melee Skills'),
    ('LA', '+%s to Level of all Attack Skills'),
    ('LP', '+%s to Level of all Projectile Skills'),
    ('CC', '+%s%% to Critical Hit Chance'),
    ('CD', '+%s%% to Critical Damage Bonus'),
    ('MA', '{tags:ailment}%s%% increased Magnitude of Damaging Ailments you inflict'),
    ('AA', '+%s to all Attributes'),
]


def mod_line(token):
    flat = re.match(r'(Ch|P|F|C|L)(\d+)-(\d+)$', token)
    if flat:
        return 'Adds %s to %s %s Damage' % (flat.group(2), flat.group(3), TYPES[flat.group(1)])
    for prefix, text in PREFIXES:
        if token.startswith(prefix):
            return text % token[len(prefix):]
    if token[0] in ATTRIBUTES and token[1:].isdigit():
        return '+%s to %s' % (token[1:], ATTRIBUTES[token[0]])
    raise SystemExit('bad token ' + token)


def item_text(parts, runes, tag):
    listing_id, price, name, base, sockets, tokens = parts[:6]
    lines = ['# %s|%s|%s, %s|%s%s%s' % (listing_id, price, name, base, sockets, '|C' if 'CORR' in parts else '', tag),
             'Rarity: RARE', name, base, 'Item Level: 81', 'Quality: 20']
    implicits = []
    if runes:
        lines.append('Sockets: ' + ' '.join(['S'] * len(runes)))
        for rune_name, rune_lines in runes:
            lines.append('Rune: ' + rune_name)
            implicits += rune_lines
    implicits.append(GRANTED)
    lines += ['Implicits: %d' % len(implicits)] + implicits
    lines += [mod_line(token) for token in tokens.split(',')]
    lines.append(TRIGGER)
    return '\n'.join(lines)


items = []
for row in open(src, encoding='utf-8'):
    row = row.strip()
    if not row:
        continue
    parts = row.split('~')
    socket_count = int(parts[4][1:])
    if slot == 'W1':
        items.append(item_text(parts, [FARRUL] if socket_count >= 1 else [], ''))
    elif socket_count >= 2:
        items.append(item_text(parts, [TACATI, FENUMUS], ''))
    elif socket_count == 1:
        items.append(item_text(parts, [FENUMUS], '|rune Fenumus'))
        items.append(item_text(parts, [TACATI], '|rune Tacati'))
    else:
        items.append(item_text(parts, [], ''))
open(dst, 'w', encoding='utf-8').write('\n---\n'.join(items) + '\n')
print(slot, len(items), 'items')

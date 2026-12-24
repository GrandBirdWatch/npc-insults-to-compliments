"""Build NPC Insults to Compliments's static lookup from local Ped data and simplified Chinese subtitles."""
import argparse
import csv
import json
import struct
from collections import Counter, defaultdict
from pathlib import Path

root = Path(__file__).resolve().parents[1]
here = root / "data"

def table(path):
    with path.open(encoding='utf-8-sig') as f:
        return list(csv.reader(f, delimiter='\t'))[1:]

# Subtitle labels in 1.0.2.1 combine the voice with the finalized context.
# The game's label lookup is case insensitive. The hex field has no zero padding.
def finish(h):
    h = h * 9 & 0xffffffff
    return (h ^ (h >> 11)) * 32769 & 0xffffffff

def subtitle_key(voice, context, take):
    h = 0
    for c in f'{voice ^ finish(context):x}_{take:02d}'.encode('ascii'):
        h = (h + c) * 1025 & 0xffffffff
        h ^= h >> 6
    return finish(h)

def read_banks(path, named):
    data = path.read_bytes()
    def u32(pos):
        return struct.unpack_from('<I', data, pos)[0]
    limit = 8 + u32(4)
    end = limit - u32(limit-8)*8 - 13
    assert data[end:end+9] == bytes.fromhex('0000000001000000ff')
    start = next(p+4 for p in range(end-4, 0, -8) if u32(p)*8+p+4 == end)
    peds = {int(row[0], 16) for row in table(named / 'NPC-Voices.tsv')}
    assert len(peds) == 704 and peds.isdisjoint({0x257e5bac, 0x2fe5af54})
    banks = {}
    for voice, off in struct.iter_unpack('<II', data[start:end]):
        if voice in peds:
            count = u32(off+8)
            banks[voice] = {k:n for k, _, n in struct.iter_unpack('<IHH', data[off+12:off+12+8*count])}
            assert len(banks[voice]) == count
    assert banks.keys() == peds
    return banks

def read_texts(folder, banks):
    # Keys can collide across dictionaries. Match each bank to a single dictionary
    # by the keys of all of its takes and only accept text from that dictionary.
    wanted = {int(row[4], 16) for row in table(here / 'Picks.tsv')}
    labels = defaultdict(list)
    for path in folder.glob('*.zldbmt.json'):
        for key, text in json.loads(path.read_text(encoding='utf-8-sig')).items():
            if key.startswith('0x'):
                label = int(key,16)
                labels[label].append((path.name, text if label in wanted else None))
    texts = {}
    for voice, bank in banks.items():
        matches = [(k,i,file,s) for k,n in bank.items() for i in range(1,n+1)
                   for file,s in labels.get(subtitle_key(voice,k,i),())]
        votes = Counter(file for k,i,file,s in matches).most_common(2)
        if not votes or votes[0][1] < 3 or (len(votes)>1 and votes[1][1] == votes[0][1]):
            continue
        texts.update({(voice,k,i):s for k,i,file,s in matches if file == votes[0][0] and s is not None})
    return texts

def build(banks, texts, named):
    # The only input policy is membership in a whole context group.
    # No source subtitle, speaker-specific blacklist or take is consulted.
    named_rows = table(named / 'NPC-Named.tsv')
    names = {int(r[0],16):r[1] for r in named_rows}
    descriptions = {int(r[0],16):r[2] for r in named_rows}
    descriptions[0xc7a60290] = '司机对有人爬上车的反应'
    ids = {s:k for k,s in names.items()}
    def ordinary(bank):
        return (ids['generic_greet'] in bank and
                any(ids[s] in bank for s in ('thanks_friendly','thanks_compliment')) and
                not any(ids[s] in bank for s in ('combat_riff','chase_male','arrest_calm')))
    civilians = {v:bank for v,bank in banks.items() if ordinary(bank)}
    assert len(civilians) == 402
    groups = {}
    for group,h in table(here / 'Contexts.tsv'):
        k = int(h,16)
        assert group in ('retort','taunt','street','road','pushback','distress') and k not in groups
        groups[k] = group
    counts = Counter(k for bank in civilians.values() for k,n in bank.items() if n)
    assert set(groups) <= counts.keys()
    inputs = sorted(groups)
    words = (len(inputs)+63)//64
    picks = defaultdict(list)
    seen = set()
    for v,k,i,pool,key in table(here / 'Picks.tsv'):
        v,k,i = int(v,16),int(k,16),int(i)
        assert v in civilians and pool in ('car','sweet','thanks') and k not in groups
        assert 1 <= i <= banks[v][k] and (v,k,i) not in seen
        assert int(key,16) == subtitle_key(v,k,i) and texts[v,k,i].strip()
        seen.add((v,k,i))
        picks[v].append((pool,k,i))

    entries, takes = [], []
    for v,bank in sorted(banks.items()):
        mask = sum(1 << j for j,k in enumerate(inputs) if v in civilians and bank.get(k,0))
        assert bool(mask) == (v in civilians)
        has_road = any(groups.get(k)=='road' and count for k,count in bank.items())
        start = len(takes)
        choices = sorted(pick for pick in picks[v] if mask and (pick[0]!='car' or has_road))
        cars = sum(pool=='car' for pool,k,i in choices)
        assert not mask or len(choices)>cars, f'No general response in {v:08X}'
        takes.extend(choices)
        entries.append((v,mask,start,cars,len(choices)-cars))
    assert len(takes) < 65536 and all(c+o<256 for v,m,s,c,o in entries)
    def label(k):
        return names.get(k, f'ped_{k:08X}')
    with (root / 'src' / 'Catalog.inc').open('w',encoding='utf-8',newline='\n') as f:
        def emit(s):
            print(s,file=f)
        emit('// Generated by catalog.py. Core.Speech.Ped 1.0.2.1, no audio or subtitles.')
        emit('struct Trigger { uint32_t id; const char *name; bool road; };')
        emit('constexpr Trigger negative[] = {')
        for k in inputs:
            road = 'true' if groups[k]=='road' else 'false'
            emit(f'    {{0x{k:08X}u,"{label(k)}",{road}}},')
        emit('};')
        emit('struct Take { uint32_t id; const char *name; uint8_t number; };')
        emit('constexpr Take takes[] = {')
        for pool,k,i in takes:
            emit(f'    {{0x{k:08X}u,"{label(k)}",{i}}},')
        emit('};')
        emit('struct Bank { uint32_t voice; uint64_t mask[%d]; uint16_t start; uint8_t cars, other; };' % words)
        emit('constexpr Bank banks[] = {')
        for v,mask,start,cars,other in entries:
            chunks = ','.join(f'0x{(mask>>(64*j)) & ((1<<64)-1):016X}ULL' for j in range(words))
            emit(f'    {{0x{v:08X}u,{{{chunks}}},{start},{cars},{other}}},')
        emit('};')
    labels = dict(distress='惊恐、受伤与求饶', pushback='拒绝、抗议与驱赶',
                  retort='回骂与反驳', road='司机与交通反应', street='街头抱怨与质问', taunt='挑衅与威胁')
    with (root / 'Coverage.tsv').open('w',encoding='utf-8-sig',newline='') as report:
        rows = csv.writer(report,delimiter='\t')
        rows.writerow(['触发分组','语音类别ID','候选名称','类别说明','普通声线数','原录音变体数'])
        for k in sorted(groups,key=lambda k:(groups[k],-counts[k],k)):
            rows.writerow([labels[groups[k]],f'0x{k:08X}',label(k),descriptions.get(k,''),
                           counts[k],sum(bank.get(k,0) for bank in civilians.values())])
    print('Voices:',sum(bool(m) for v,m,s,c,o in entries),'car pools:',sum(c>0 for v,m,s,c,o in entries))
    print('Contexts:',len(groups),'of',len(counts),'takes:',len(takes))
    print('Source pairs:',sum(counts[k] for k in groups),'source takes:',
          sum(n for bank in civilians.values() for k,n in bank.items() if k in groups))
if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('zh', type=Path, help='folder of decoded simplified Chinese *.zldbmt.json files')
    parser.add_argument('--core', type=Path, required=True)
    parser.add_argument('--named', type=Path, required=True, help='folder of NPC-Voices.tsv and NPC-Named.tsv')
    if not __debug__:
        parser.error('Run without Python optimization to enable validation.')
    args = parser.parse_args()
    banks = read_banks(args.core, args.named)
    build(banks,read_texts(args.zh,banks),args.named)

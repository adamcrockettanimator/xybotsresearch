"""Create selectively recolorable regular and Solidify-expanded enemy sprites."""
import argparse
import hashlib
import json
import re
import statistics
from pathlib import Path
from PIL import Image, ImageOps
from integrate_orthographic_character_batch import parse_resource, write_resource

PROJECT = Path(__file__).resolve().parents[1]
ART = PROJECT / 'assets/Characters'
DEFAULT_STAGE = PROJECT.parents[1] / 'Blender/renders/synty_enemy_variants_20261127_01'
OPPOSITE = {'N':'N','NE':'NW','E':'W','SE':'SW','S':'S','SW':'SE','W':'E','NW':'NE'}
MIRROR = 'Cowboy2_DiveRollRight_8Dir'


def encode(source, mask, destination):
    original = Image.open(source).convert('RGBA')
    semantic = Image.open(mask).convert('RGBA')
    assert original.size == semantic.size, (source, mask)
    box = original.getchannel('A').getbbox()
    assert box and min(box[:2]) > 0 and box[2] < original.width and box[3] < original.height, (source, box)
    pixels = list(original.get_flattened_data())
    result = []
    changed = 0
    for color, selected in zip(pixels, semantic.get_flattened_data()):
        if selected[0] > 127 and color[3] > 0:
            luma = round(color[0]*.299 + color[1]*.587 + color[2]*.114)
            result.append((luma, 0, round(luma*.75), color[3]))
            changed += 1
        else:
            result.append(color)
    output = Image.new('RGBA', original.size)
    output.putdata(result)
    assert output.getchannel('A').tobytes() == original.getchannel('A').tobytes()
    destination.parent.mkdir(parents=True, exist_ok=True)
    output.save(destination)
    return changed


def install(stage, variant, asset_name):
    manifest_name = 'regular_mask' if variant == 'regular' else 'strong_color'
    manifest = json.loads((stage / manifest_name / 'manifest.json').read_text())
    assert not manifest['status']['running'] and manifest['status']['error'] is None
    assert len(manifest['records']) == 1448
    destination = ART / asset_name
    assert not destination.exists(), f'Preserve or inspect the previous installation: {destination}'
    source_art = ART / 'SyntyHero'
    records = {}
    edited_pixels = 0
    for record in manifest['records']:
        folder = Path(record['path']).parts[-3]
        relative = Path(folder) / record['direction'] / f"{record['direction']}_{record['frame']:03d}.png"
        color = source_art / relative if variant == 'regular' else Path(record['path'])
        mask = Path(record['path']) if variant == 'regular' else Path(record['mask_path'])
        assert record['Gun.L'] == next(s[4] for s in manifest['specs'] if s[1] == folder)
        edited_pixels += encode(color, mask, destination / relative)
        records[folder,record['direction'],record['frame']] = record
    assert edited_pixels > 10000
    for direction, source_direction in OPPOSITE.items():
        for frame in range(1,14):
            source = destination / 'Cowboy2_DiveRollLeft_8Dir' / source_direction / f'{source_direction}_{frame:03d}.png'
            target = destination / MIRROR / direction / f'{direction}_{frame:03d}.png'
            target.parent.mkdir(parents=True, exist_ok=True)
            ImageOps.mirror(Image.open(source)).save(target)
    _, source_rows = parse_resource(source_art / 'SyntyHeroAnimations.tres')
    assert len(source_rows) == 184
    anchors = {}
    for row in source_rows:
        old_paths = list(row['paths'])
        row['paths'] = [p.replace('/SyntyHero/', f'/{asset_name}/') for p in old_paths]
        folder,direction = Path(old_paths[0]).parts[-3:-1]
        if folder == MIRROR:continue
        clip = [records[folder,direction,frame] for frame in range(1,len(old_paths)+1)]
        hands = set().union(*(r['muzzles'] for r in clip))
        anchors[row['name']] = {h:[round(statistics.median(r['muzzles'][h][axis] for r in clip if h in r['muzzles'])) for axis in (0,1)] for h in hands}
    resource = destination / f'{asset_name}Animations.tres'
    write_resource(resource, '[gd_resource type="SpriteFrames" format=3]', source_rows)
    old = (source_art / 'SyntyHeroMuzzleAnchors.tres').read_text()
    prefix = re.sub(r' uid="[^"]+"', '', old[:old.index('anchors = {')])
    prefix = re.sub(r'sprite_frames_path = "[^"]+"', f'sprite_frames_path = "res://assets/Characters/{asset_name}/{asset_name}Animations.tres"', prefix)
    lines = [prefix+'anchors = {']
    for i,(name,hands) in enumerate(sorted(anchors.items())):
        values = ', '.join(f'"{h}": Vector2i({p[0]}, {p[1]})' for h,p in sorted(hands.items()))
        lines.append(f'"{name}": {{{values}}}' + (',' if i+1<len(anchors) else ''))
    (destination/f'{asset_name}MuzzleAnchors.tres').write_text('\n'.join(lines+['}','']))
    assert len(list(destination.rglob('*.png'))) == 1552
    return {'variant':variant,'asset_name':asset_name,'images':1552,'animations':184,'masked_pixels':edited_pixels,'ppu':manifest['pixels_per_world_unit'],'solidify':variant=='strong','anchors':len(anchors)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--stage', type=Path, default=DEFAULT_STAGE)
    args = parser.parse_args()
    status = json.loads((args.stage/'status.json').read_text())
    assert not status['running'] and status['error'] is None and status['done'] == 2896
    reports = [install(args.stage,'regular','SyntyEnemy'),install(args.stage,'strong','SyntyEnemyStrong')]
    (args.stage/'integration_report.json').write_text(json.dumps(reports,indent=2))
    print(json.dumps(reports,indent=2))


if __name__ == '__main__':main()

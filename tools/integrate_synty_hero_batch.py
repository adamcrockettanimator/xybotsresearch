"""Install the isolated Synty hero batch; never overwrite the enemy artwork."""
import hashlib
import json
import statistics
import shutil
import argparse
from pathlib import Path
from PIL import Image, ImageOps
from integrate_orthographic_character_batch import parse_resource, write_resource

PROJECT = Path(__file__).resolve().parents[1]
ART = PROJECT / 'assets/Characters'
STAGE = PROJECT.parents[1] / 'Blender/renders/synty_hero_20261127'
DEST = ART / 'SyntyHero'
MIRROR = 'Cowboy2_DiveRollRight_8Dir'


def main(replace=False):
    manifest = json.loads((STAGE / 'manifest.json').read_text())
    assert not manifest['status']['running'] and manifest['status']['error'] is None
    assert len(manifest['records']) == 1448
    assert replace or not DEST.exists(), 'Pass --replace to back up and replace the installed hero'
    specs = {s[1]: s for s in manifest['specs']}
    records = {}
    for r in manifest['records']:
        path = Path(r['path'])
        im = Image.open(path).convert('RGBA')
        box = im.getchannel('A').getbbox()
        assert box and min(box[:2]) > 0 and box[2] < im.width and box[3] < im.height, (path, box)
        assert r['Gun.L'] == specs[path.parent.parent.name][4]
        assert im.size == (r['canvas'], r['canvas'])
        records[path.parent.parent.name, r['direction'], r['frame']] = r
    idle = Image.open(STAGE / 'Cowboy2_Idle_8Dir/N/N_001.png')
    box = idle.getchannel('A').getbbox()
    native_body_pixels = box[3] - box[1] - 2
    assert native_body_pixels > 0, box
    opposite = {'N':'N','NE':'NW','E':'W','SE':'SW','S':'S','SW':'SE','W':'E','NW':'NE'}
    for direction, source_direction in opposite.items():
        for frame in range(1, 14):
            src = STAGE / 'Cowboy2_DiveRollLeft_8Dir' / source_direction / f'{source_direction}_{frame:03d}.png'
            dst = STAGE / MIRROR / direction / f'{direction}_{frame:03d}.png'
            dst.parent.mkdir(parents=True, exist_ok=True)
            ImageOps.mirror(Image.open(src)).save(dst)
    rows_by_name = {}
    for resource in sorted(ART.glob('Cowboy2_*/*.tres')):
        if resource.name == 'Cowboy2_Run_8Dir.tres':
            continue  # The combined strafe resource owns the 24 runtime run names.
        _, rows = parse_resource(resource)
        for row in rows:
            if not row['paths'] or row['name'] == 'default' or row['name'].startswith('IdleRun'):
                continue
            folder = Path(row['paths'][0]).parts[-3]
            if folder not in specs and folder != MIRROR:
                continue
            assert row['name'] not in rows_by_name, (resource, row['name'])
            rows_by_name[row['name']] = row
    assert len(rows_by_name) == 184, len(rows_by_name)
    anchors = {}
    for name, row in rows_by_name.items():
        folder, direction = Path(row['paths'][0]).parts[-3:-1]
        count = 13 if folder == MIRROR else specs[folder][3]
        row['paths'] = [f'res://assets/Characters/SyntyHero/{folder}/{direction}/{direction}_{f:03d}.png' for f in range(1, count+1)]
        if name.startswith('Dive'):
            row.update(loop=False, speed=12.0)
        elif name.startswith('IdleReload'):
            row.update(loop=False, speed=6.0)
        elif name.startswith('CrouchIdleReload'):
            row.update(loop=True, speed=6.0)
        elif name.startswith(('RunReload', 'CrouchWalkReload')):
            row.update(loop=True, speed=8.0)
        if folder == MIRROR:
            continue
        clip = [records[folder, direction, f] for f in range(1, count+1)]
        hands = set().union(*(r['muzzles'] for r in clip))
        anchors[name] = {h: [round(statistics.median(r['muzzles'][h][axis] for r in clip if h in r['muzzles'])) for axis in (0,1)] for h in hands}
    backup = STAGE / 'previous_game_hero'
    previous_hashes = {}
    if DEST.exists():
        assert not backup.exists(), 'Backup already exists: inspect before retrying installation'
        previous_hashes = {str(p.relative_to(DEST)):hashlib.sha256(p.read_bytes()).hexdigest() for p in DEST.rglob('*.png')}
        shutil.copytree(DEST, backup)
    frames_path = DEST / 'SyntyHeroAnimations.tres'
    header = frames_path.read_text().splitlines()[0] if frames_path.exists() else '[gd_resource type="SpriteFrames" format=3]'
    for folder in set(specs) | {MIRROR}:
        shutil.copytree(STAGE / folder, DEST / folder, dirs_exist_ok=True)
    write_resource(frames_path, header, list(rows_by_name.values()))
    old = (ART / 'Cowboy2_MuzzleAnchors.tres').read_text()
    prefix = old[:old.index('anchors = {')]
    # A new resource must not reuse the source library's UID.
    import re
    prefix = re.sub(r' uid="[^"]+"', '', prefix)
    prefix = re.sub(r'sprite_frames_path = "[^"]+"', 'sprite_frames_path = "res://assets/Characters/SyntyHero/SyntyHeroAnimations.tres"', prefix)
    lines = [prefix + 'anchors = {']
    for i, (name, hands) in enumerate(sorted(anchors.items())):
        values = ', '.join(f'"{h}": Vector2i({p[0]}, {p[1]})' for h,p in sorted(hands.items()))
        lines.append(f'"{name}": {{{values}}}' + (',' if i+1 < len(anchors) else ''))
    (DEST / 'SyntyHeroMuzzleAnchors.tres').write_text('\n'.join(lines + ['}', '']))
    installed = list(DEST.rglob('*.png'))
    assert len(installed) == 1552
    for path in installed:
        assert hashlib.sha256(path.read_bytes()).digest() == hashlib.sha256((STAGE / path.relative_to(DEST)).read_bytes()).digest()
    changed = sum(previous_hashes.get(str(p.relative_to(DEST))) != hashlib.sha256(p.read_bytes()).hexdigest() for p in installed)
    report = {'installed_pngs':len(installed), 'changed_pngs':changed, 'animations':len(rows_by_name), 'anchor_animations':len(anchors), 'native_body_pixels':native_body_pixels, 'pixels_per_world_unit':manifest['pixels_per_world_unit'], 'destination':str(DEST), 'backup':str(backup) if previous_hashes else None, 'enemy_assets_modified':False}
    (STAGE / 'integration_report.json').write_text(json.dumps(report, indent=2))
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--stage', type=Path, default=STAGE)
    parser.add_argument('--replace', action='store_true')
    args = parser.parse_args()
    STAGE = args.stage.resolve()
    main(replace=args.replace)

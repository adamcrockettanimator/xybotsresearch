"""Audit installed PNGs against their render-time barrel projections; opt in to repair."""
import argparse
import hashlib
import json
import math
import re
from pathlib import Path

from PIL import Image, ImageDraw
from integrate_orthographic_character_batch import parse_resource

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / 'assets/Characters'
STAGE = ROOT.parents[1] / 'Blender/renders/native_character_scale_20261128_01'
VARIANTS = {
    'hero': (ART, ART / 'Cowboy2_MuzzleAnchors.tres'),
    'yellow': (ART / 'SyntyEnemy', ART / 'SyntyEnemy/SyntyEnemyMuzzleAnchors.tres'),
    'green': (ART / 'SyntyEnemyGreen', ART / 'SyntyEnemyGreen/SyntyEnemyGreenMuzzleAnchors.tres'),
    'red': (ART / 'SyntyEnemyStrong', ART / 'SyntyEnemyStrong/SyntyEnemyStrongMuzzleAnchors.tres'),
}
MIRROR = {'N': 'N', 'NE': 'NW', 'E': 'W', 'SE': 'SW', 'S': 'S', 'SW': 'SE', 'W': 'E', 'NW': 'NE'}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def audit(output, apply=False):
    output.mkdir(parents=True, exist_ok=True)
    _, clips = parse_resource(ART / 'SyntyEnemy/SyntyEnemyAnimations.tres')
    summary = {}
    for variant, (dest, resource) in VARIANTS.items():
        manifest = json.loads((STAGE / variant / 'manifest.json').read_text())
        records = {(Path(r['path']).parts[-3], r['direction'], r['frame']): r for r in manifest['records']}
        old = resource.read_text()
        def parse_hands(text):
            return {h: (int(x), int(y)) for h, x, y in re.findall(r'"(right|left)": Vector2i\((-?\d+), (-?\d+)\)', text)}
        blocks = dict(re.findall(r'^"([^"]+)": \{(.*?)(?=^"[^"]+": \{|\Z)', old, re.M | re.S))
        defaults = {name: parse_hands(body.split('"frames":', 1)[0]) for name, body in blocks.items()}
        overrides = {name: {int(index): parse_hands(fields) for index, fields in re.findall(r'^(\d+): \{([^}]*)\}', body, re.M)}
                     for name, body in blocks.items()}
        expected, errors, samples, verified = {}, [], [], set()
        for clip in clips:
            folder, direction = Path(clip['paths'][0]).parts[-3:-1]
            per_frame = {}
            for index, path in enumerate(clip['paths']):
                rel = Path(*Path(path).parts[-3:])
                installed = dest / rel
                prepared = STAGE / 'prepared' / variant / rel
                if rel not in verified:
                    assert digest(installed) == digest(prepared), f'PNG no longer matches native batch: {installed}'
                    verified.add(rel)
                mirrored = folder == 'Cowboy2_DiveRollRight_8Dir'
                source_key = ('Cowboy2_DiveRollLeft_8Dir', MIRROR[direction], index + 1) if mirrored else (folder, direction, index + 1)
                record = records[source_key]
                points = {h: (record['canvas'] - 1 - p[0], p[1]) if mirrored else tuple(p) for h, p in record['muzzles'].items()}
                per_frame[index] = points
                for hand, point in points.items():
                    prior = overrides.get(clip['name'], {}).get(index, {}).get(hand, defaults.get(clip['name'], {}).get(hand))
                    drift = math.dist(prior, point) if prior is not None else None
                    sample = {'animation': clip['name'], 'frame': index, 'hand': hand, 'old': prior, 'expected': point,
                              'drift_pixels': drift, 'image': str(installed)}
                    samples.append(sample)
                    if prior != point:
                        errors.append(sample)
            expected[clip['name']] = per_frame
        # One worst frame per clip, spread across the animation families.
        worst = {}
        for sample in samples:
            score = sample['drift_pixels'] if sample['drift_pixels'] is not None else 999
            previous = worst.get(sample['animation'])
            if previous is None or score > previous[0]:
                worst[sample['animation']] = (score, sample)
        selected = [v[1] for _, v in sorted(worst.items()) if not any(x in v[1]['animation'] for x in ['Death', 'Reload'])]
        for page in range(0, len(selected), 32):
            batch = selected[page:page + 32]
            sheet = Image.new('RGB', (8 * 208, math.ceil(len(batch) / 8) * 242), '#b9b2a1')
            draw = ImageDraw.Draw(sheet)
            for cell, sample in enumerate(batch):
                im = Image.open(sample['image']).convert('RGBA')
                factor = min(3, 192 // max(im.size))
                scaled = im.resize((im.width * factor, im.height * factor), Image.Resampling.NEAREST)
                x, y = (cell % 8) * 208, (cell // 8) * 242
                sheet.paste(scaled, (x, y + 24), scaled)
                draw.text((x + 2, y + 2), sample['animation'], fill='black')
                draw.text((x + 2, y + 14), f"frame {sample['frame'] + 1}; {sample['hand']}", fill='black')
                for point, color in [(sample['old'], '#ff1850'), (sample['expected'], '#00eaff')]:
                    if point is None:
                        continue
                    px, py = x + (point[0] + 0.5) * factor, y + 24 + (point[1] + 0.5) * factor
                    draw.line((px - 4, py, px + 4, py), fill=color, width=1)
                    draw.line((px, py - 4, px, py + 4), fill=color, width=1)
            sheet.save(output / f'{variant}-audit-{page // 32 + 1}.png')
        report = {'pngs_verified': len(verified), 'clips': len(expected), 'samples': len(samples),
                  'differing_samples': len(errors), 'missing_samples': sum(s['old'] is None for s in samples),
                  'maximum_anchor_drift_pixels': max(s['drift_pixels'] or 0 for s in samples), 'differences': errors}
        (output / f'{variant}.json').write_text(json.dumps(report, indent=2))
        # Save the exact expectations for a runtime regression test, including
        # mirrored roll frames. Coordinates are zero-based PNG pixels.
        (output / f'{variant}-expected.json').write_text(json.dumps(expected, indent=2))
        if apply:
            backup = output / resource.name
            assert not backup.exists(), f'Backup already exists: {backup}'
            backup.write_text(old)
            # Keep existing defaults for compatibility/manual animation-level edits.
            lines = [old[:old.index('anchors = {')] + 'anchors = {']
            for name, frames in sorted(expected.items()):
                defaults_for_clip = defaults.get(name, frames[0])
                fields = ', '.join(f'"{h}": Vector2i({p[0]}, {p[1]})' for h, p in sorted(defaults_for_clip.items()))
                lines.append(f'"{name}": {{{fields}, "frames": {{')
                for index, points in frames.items():
                    hands = ', '.join(f'"{h}": Vector2i({p[0]}, {p[1]})' for h, p in sorted(points.items()))
                    lines.append(f'{index}: {{{hands}}},')
                lines.append('}},')
            resource.write_text('\n'.join(lines + ['}', '']))
        summary[variant] = {k: v for k, v in report.items() if k != 'differences'}
    (output / 'summary.json').write_text(json.dumps(summary, indent=2))
    print(json.dumps(summary, indent=2))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    audit(args.output, args.apply)

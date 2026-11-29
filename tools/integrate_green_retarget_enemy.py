"""Install retargeted green-only art without changing yellow or red PNGs."""
from pathlib import Path
import json
import statistics
import re
import shutil
import argparse
import hashlib
from PIL import Image, ImageOps
from integrate_orthographic_character_batch import parse_resource, write_resource

PROJECT=Path(__file__).resolve().parents[1]
ART=PROJECT/'assets/Characters'
STAGE=PROJECT.parents[1]/'Blender/renders/green_retarget_20261128_01'
DEST=ART/'SyntyEnemyGreen'
MIRROR='Cowboy2_DiveRollRight_8Dir'


def main(replace=False):
    manifest=json.loads((STAGE/'manifest.json').read_text())
    assert not manifest['status']['running'] and manifest['status']['error'] is None
    assert len(manifest['records'])==1448
    assert replace or not DEST.exists(), 'Pass --replace to preserve and replace the installed green assets'
    records={}
    for r in manifest['records']:
        p=Path(r['path']);im=Image.open(p).convert('RGBA');box=im.getchannel('A').getbbox()
        assert box and min(box[:2])>0 and box[2]<im.width and box[3]<im.height,(p,box)
        assert im.size==(r['canvas'],r['canvas'])
        assert r['Gun.L']==next(s[4] for s in manifest['specs'] if s[1]==p.parts[-3])
        records[p.parts[-3],r['direction'],r['frame']]=r
    opposite={'N':'N','NE':'NW','E':'W','SE':'SW','S':'S','SW':'SE','W':'E','NW':'NE'}
    for direction,old in opposite.items():
        for f in range(1,14):
            src=STAGE/'Cowboy2_DiveRollLeft_8Dir'/old/f'{old}_{f:03d}.png';dst=STAGE/MIRROR/direction/f'{direction}_{f:03d}.png';dst.parent.mkdir(parents=True,exist_ok=True);ImageOps.mirror(Image.open(src)).save(dst)
    previous={}
    if DEST.exists():
        backup=STAGE/'previous_game_green'
        assert not backup.exists(), 'Previous backup already exists; inspect before retrying'
        previous={str(p.relative_to(DEST)):hashlib.sha256(p.read_bytes()).hexdigest() for p in DEST.rglob('*.png')}
        shutil.copytree(DEST,backup)
    header=(DEST/'SyntyEnemyGreenAnimations.tres').read_text().splitlines()[0] if (DEST/'SyntyEnemyGreenAnimations.tres').exists() else '[gd_resource type="SpriteFrames" format=3]'
    anchor_file=DEST/'SyntyEnemyGreenMuzzleAnchors.tres'
    anchor_template=anchor_file if anchor_file.exists() else ART/'SyntyEnemy/SyntyEnemyMuzzleAnchors.tres'
    text=anchor_template.read_text()
    for folder in {s[1] for s in manifest['specs']}|{MIRROR}:shutil.copytree(STAGE/folder,DEST/folder,dirs_exist_ok=True)
    _,rows=parse_resource(ART/'SyntyEnemy/SyntyEnemyAnimations.tres')
    assert len(rows)==184
    anchors={}
    for row in rows:
        old=list(row['paths']);row['paths']=[p.replace('/SyntyEnemy/','/SyntyEnemyGreen/') for p in old]
        folder,direction=Path(old[0]).parts[-3:-1]
        if folder==MIRROR:continue
        clip=[records[folder,direction,f] for f in range(1,len(old)+1)];hands=set().union(*(r['muzzles'] for r in clip))
        anchors[row['name']]={h:[round(statistics.median(r['muzzles'][h][a] for r in clip if h in r['muzzles'])) for a in (0,1)] for h in hands}
    write_resource(DEST/'SyntyEnemyGreenAnimations.tres',header,rows)
    prefix=text[:text.index('anchors = {')]
    if anchor_template!=anchor_file:prefix=re.sub(r' uid="[^"]+"','',prefix)
    prefix=prefix.replace('/SyntyEnemy/SyntyEnemyAnimations.tres','/SyntyEnemyGreen/SyntyEnemyGreenAnimations.tres');lines=[prefix+'anchors = {']
    for i,(name,hands) in enumerate(sorted(anchors.items())):
        values=', '.join(f'"{h}": Vector2i({p[0]}, {p[1]})' for h,p in sorted(hands.items()));lines.append(f'"{name}": {{{values}}}'+(',' if i+1<len(anchors) else ''))
    (DEST/'SyntyEnemyGreenMuzzleAnchors.tres').write_text('\n'.join(lines+['}','']))
    count=len(list(DEST.rglob('*.png')));assert count==1552
    changed=sum(previous.get(str(p.relative_to(DEST)))!=hashlib.sha256(p.read_bytes()).hexdigest() for p in DEST.rglob('*.png'))
    report={'installed_images':count,'changed_images':changed,'animations':184,'anchors':len(anchors),'destination':str(DEST),'backup':str(STAGE/'previous_game_green') if previous else None,'authored_green':True,'palette_encoding':False,'yellow_and_red_assets_modified':False,'ppu':manifest['pixels_per_world_unit']};(STAGE/'integration_report.json').write_text(json.dumps(report,indent=2));print(json.dumps(report,indent=2))


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--stage',type=Path,default=STAGE);parser.add_argument('--replace',action='store_true');args=parser.parse_args();STAGE=args.stage.resolve();main(replace=args.replace)

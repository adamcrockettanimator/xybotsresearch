"""Validate a completed Blender batch before replacing the local game's art."""
import hashlib
import json
import re
import shutil
import statistics
from pathlib import Path
from PIL import Image, ImageOps

PROJECT = Path(__file__).resolve().parents[1]
STAGING = PROJECT.parents[1] / 'Blender/renders/cowboy_ortho_20261127'
CHARACTERS = PROJECT / 'assets/Characters'

def parse_resource(path):
    text = path.read_text(encoding='utf-8')
    ext = {m[2]:m[1] for m in re.finditer(r'\[ext_resource[^\]]*path="([^"]+)"[^\]]*id="([^"]+)"\]',text,re.S)}
    rows=[]
    pattern=r'"frames": \[(.*?)\],\s*"loop": (true|false|0|1),\s*"name": &"([^"]+)",\s*"speed": ([\d.]+)'
    for m in re.finditer(pattern,text,re.S):
        ids=re.findall(r'ExtResource\("([^"]+)"\)',m[1])
        rows.append({'name':m[3],'loop':m[2] in ('true','1'),'speed':float(m[4]),'paths':[ext[i] for i in ids]})
    return text.splitlines()[0], rows

def write_resource(path,header,rows):
    paths=list(dict.fromkeys(p for row in rows for p in row['paths']))
    ids={p:f't_{i}' for i,p in enumerate(paths)}
    out=[header,'']+[f'[ext_resource type="Texture2D" path="{p}" id="{ids[p]}"]' for p in paths]
    out+=['','[resource]','animations = [']
    for i,row in enumerate(rows):
        if i:out[-1]+=','
        out+=['{','"frames": [']
        for j,p in enumerate(row['paths']):
            out.append('{"duration": 1.0, "texture": ExtResource("'+ids[p]+'")}'+(',' if j+1<len(row['paths']) else ''))
        out+= ['],',f'"loop": {str(row["loop"]).lower()},',f'"name": &"{row["name"]}",',f'"speed": {row["speed"]}','}']
    out+= [']','']
    path.write_text('\n'.join(out),encoding='utf-8')

def main():
    manifest=json.loads((STAGING/'manifest.json').read_text())
    assert not manifest['status']['running'] and manifest['status']['error'] is None
    assert len(manifest['records'])==1448
    specs={s[1]:s for s in manifest['specs']}
    frames={}; checks=[]
    for record in manifest['records']:
        path=Path(record['path']); image=Image.open(path).convert('RGBA'); alpha=image.getchannel('A'); bbox=alpha.getbbox()
        assert image.size==(record['canvas'],record['canvas']),path
        assert bbox and min(bbox[:2])>0 and bbox[2]<image.width and bbox[3]<image.height, ('Clipped/empty',path,bbox)
        assert record['Gun.L']==specs[path.parent.parent.name][4],path
        for point in record['muzzles'].values():assert 0<=point[0]<image.width and 0<=point[1]<image.height,(path,point)
        frames[(path.parent.parent.name,record['direction'],record['frame'])]=record
        checks.append({'path':str(path),'bbox':bbox})
    idle=Image.open(STAGING/'Cowboy2_Idle_8Dir/N/N_001.png');bbox=idle.getchannel('A').getbbox()
    assert bbox[3]-bbox[1]-2==48,('Native scale',bbox)
    # Preserve the existing frame/direction convention for the mirrored roll.
    # The opposite camera is reflected around the world Y axis.
    mirror_dirs={'N':'N','NE':'NW','E':'W','SE':'SW','S':'S','SW':'SE','W':'E','NW':'NE'}
    mirror_folder='Cowboy2_DiveRollRight_8Dir'
    for direction,source_direction in mirror_dirs.items():
        for f in range(1,14):
            src=STAGING/'Cowboy2_DiveRollLeft_8Dir'/source_direction/f'{source_direction}_{f:03d}.png'
            dst=STAGING/mirror_folder/direction/f'{direction}_{f:03d}.png'
            dst.parent.mkdir(parents=True,exist_ok=True);ImageOps.mirror(Image.open(src)).save(dst)
    resource_rows=[]
    folders=set(specs)|{mirror_folder}
    for path in CHARACTERS.rglob('*.tres'):
        if 'type="SpriteFrames"' not in path.read_text(encoding='utf-8'):continue
        header,rows=parse_resource(path)
        if not any(row['paths'] and Path(row['paths'][0]).parts[-3] in folders for row in rows):continue
        for row in rows:
            if not row['paths']:continue
            first=Path(row['paths'][0]);folder=first.parts[-3];direction=first.parts[-2]
            if folder not in folders:continue
            count=13 if folder==mirror_folder else specs[folder][3]
            row['paths']=[f'res://assets/Characters/{folder}/{direction}/{direction}_{f:03d}.png' for f in range(1,count+1)]
        resource_rows.append((path,header,rows))
    # Backup only the integration-owned assets, including current local metadata.
    backup=STAGING/'previous_game_assets'
    assert not backup.exists(), 'Integration already ran; inspect before retrying'
    backup.mkdir()
    for folder in folders:
        if (CHARACTERS/folder).exists():shutil.copytree(CHARACTERS/folder,backup/folder)
    shutil.copy2(CHARACTERS/'Cowboy2_MuzzleAnchors.tres',backup/'Cowboy2_MuzzleAnchors.tres')
    for folder in folders:
        for src in (STAGING/folder).rglob('*.png'):
            dst=CHARACTERS/src.relative_to(STAGING);dst.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(src,dst)
    anchors={};clips=0
    for path,header,rows in resource_rows:
        write_resource(path,header,rows)
        for row in rows:
            if not row['paths']:continue
            first=Path(row['paths'][0]);folder,direction=first.parts[-3:-1]
            if folder==mirror_folder:continue
            records=[frames[(folder,direction,f)] for f in range(1,len(row['paths'])+1)]
            hands={h for r in records for h in r['muzzles']}
            anchors[row['name']]={h:[round(statistics.median(r['muzzles'][h][axis] for r in records if h in r['muzzles'])) for axis in (0,1)] for h in hands}
            clips+=1
    anchorpath=CHARACTERS/'Cowboy2_MuzzleAnchors.tres'
    original=anchorpath.read_text(encoding='utf-8');prefix=original[:original.index('anchors = {')]
    lines=[prefix+'anchors = {']
    for i,(name,hands) in enumerate(sorted(anchors.items())):
        values=', '.join(f'"{h}": Vector2i({p[0]}, {p[1]})' for h,p in sorted(hands.items()))
        lines.append(f'"{name}": {{{values}}}'+(',' if i+1<len(anchors) else ''))
    lines+=['}',''];anchorpath.write_text('\n'.join(lines),encoding='utf-8')
    # All installed pixels must still match the reviewed staging batch.
    installed=[]
    for folder in folders:
        for src in (STAGING/folder).rglob('*.png'):
            dst=CHARACTERS/src.relative_to(STAGING)
            assert hashlib.sha256(src.read_bytes()).digest()==hashlib.sha256(dst.read_bytes()).digest()
            installed.append(str(dst.relative_to(PROJECT)))
    report={'installed_pngs':len(installed),'resources':[str(p.relative_to(PROJECT)) for p,_,_ in resource_rows],'anchor_animations':len(anchors),'native_body_pixels':48,'backup':str(backup),'github_backup_branch':'codex/backup-character-pngs-20261127','validated_bounds':checks}
    (STAGING/'integration_report.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
    print(json.dumps({k:v for k,v in report.items() if k!='validated_bounds'},indent=2))

if __name__=='__main__':main()

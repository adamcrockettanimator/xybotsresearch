"""Validate and install all native-size character renders; preserve resources and prior PNGs."""
from pathlib import Path
import json,shutil,statistics,hashlib
from PIL import Image,ImageOps
from integrate_orthographic_character_batch import parse_resource
from build_synty_enemy_variants import encode,OPPOSITE,MIRROR
ROOT=Path(__file__).resolve().parents[1];ART=ROOT/'assets/Characters'
STAGE=ROOT.parents[1]/'Blender/renders/native_character_scale_20261128_01'
DESTS={'hero':ART,'green':ART/'SyntyEnemyGreen','yellow':ART/'SyntyEnemy','red':ART/'SyntyEnemyStrong'}
ANCHORS={'hero':ART/'Cowboy2_MuzzleAnchors.tres','green':ART/'SyntyEnemyGreen/SyntyEnemyGreenMuzzleAnchors.tres','yellow':ART/'SyntyEnemy/SyntyEnemyMuzzleAnchors.tres','red':ART/'SyntyEnemyStrong/SyntyEnemyStrongMuzzleAnchors.tres'}

def main():
 status=json.loads((STAGE/'status.json').read_text());assert not status['running'] and status['error'] is None and status['done']==5792,status
 _,rows=parse_resource(ART/'SyntyEnemy/SyntyEnemyAnimations.tres');assert len(rows)==184
 datasets={};report={}
 for v,dest in DESTS.items():
  m=json.loads((STAGE/v/'manifest.json').read_text());assert len(m['records'])==1448
  records={};encoded=0;prepared=STAGE/'prepared'/v
  for r in m['records']:
   p=Path(r['path']);im=Image.open(p).convert('RGBA');box=im.getchannel('A').getbbox();assert box and min(box[:2])>0 and box[2]<im.width and box[3]<im.height,(v,p,box)
   assert im.size==(r['canvas'],r['canvas']);assert r['Gun.L']==next(s[4] for s in m['specs'] if s[0]==r['family'])
   for point in r['muzzles'].values():assert 0<=point[0]<im.width and 0<=point[1]<im.height,(v,p,point)
   rel=Path(*p.parts[-3:]);out=prepared/rel;out.parent.mkdir(parents=True,exist_ok=True)
   if v in ['yellow','red']:encoded+=encode(p,Path(r['mask_path']),out)
   else:shutil.copy2(p,out)
   records[rel.parts[0],r['direction'],r['frame']]=r
  if v in ['yellow','red']:assert encoded>10000,(v,encoded)
  for d,old in OPPOSITE.items():
   for f in range(1,14):
    src=prepared/'Cowboy2_DiveRollLeft_8Dir'/old/f'{old}_{f:03d}.png';out=prepared/MIRROR/d/f'{d}_{f:03d}.png';out.parent.mkdir(parents=True,exist_ok=True);ImageOps.mirror(Image.open(src)).save(out)
  assert len(list(prepared.rglob('*.png')))==1552
  anchors={}
  for row in rows:
   folder,d=Path(row['paths'][0]).parts[-3:-1]
   if folder==MIRROR:continue
   rs=[records[folder,d,f] for f in range(1,len(row['paths'])+1)];hands=set().union(*(r['muzzles'] for r in rs))
   anchors[row['name']]={h:[round(statistics.median(r['muzzles'][h][a] for r in rs if h in r['muzzles'])) for a in [0,1]] for h in hands}
  old=ANCHORS[v].read_text(encoding='utf-8');prefix=old[:old.index('anchors = {')];lines=[prefix+'anchors = {']
  for i,(name,hands) in enumerate(sorted(anchors.items())):
   values=', '.join(f'"{h}": Vector2i({p[0]}, {p[1]})' for h,p in sorted(hands.items()));lines.append(f'"{name}": {{{values}}}'+(',' if i+1<len(anchors) else ''))
  (prepared/'anchors.tres').write_text('\n'.join(lines+['}','']),encoding='utf-8')
  idle=Image.open(prepared/'Cowboy2_Idle_8Dir/N/N_001.png');box=idle.getchannel('A').getbbox();height=box[3]-box[1]-2
  if v=='hero':assert height==64,(box,height)
  datasets[v]=prepared;report[v]={'images':1552,'animations':184,'muzzle_clips':len(anchors),'standing_body_pixels':height,'masked_pixels':encoded,'ppu':m['pixels_per_world_unit']}
 backup=STAGE/'previous_game_assets';assert not backup.exists(),'Already installed or partially installed; inspect backup before retrying'
 backup.mkdir();previous={}
 for v,prepared in datasets.items():
  dest=DESTS[v]
  for src in prepared.rglob('*.png'):
   target=dest/src.relative_to(prepared);rel=target.relative_to(ART);saved=backup/rel;saved.parent.mkdir(parents=True,exist_ok=True)
   if target.exists():shutil.copy2(target,saved);previous[str(rel)]=hashlib.sha256(target.read_bytes()).hexdigest()
  a=ANCHORS[v];saved=backup/a.relative_to(ART);saved.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(a,saved)
 (backup/'sha256.json').write_text(json.dumps(previous,indent=2))
 for v,prepared in datasets.items():
  for src in prepared.rglob('*.png'):
   target=DESTS[v]/src.relative_to(prepared);target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(src,target);assert target.read_bytes()==src.read_bytes()
  shutil.copy2(prepared/'anchors.tres',ANCHORS[v])
 (STAGE/'integration_report.json').write_text(json.dumps(report,indent=2));print(json.dumps(report,indent=2))
if __name__=='__main__':main()

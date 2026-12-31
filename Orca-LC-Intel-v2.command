#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Local iPhone build from OrcaSlicer/OrcaSlicer and angelo-hub/orcaslicer.
set -euo pipefail
export PATH="/usr/local/bin:/usr/local/sbin:$PATH"
export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
export ENGINE=2.5.5 REV=3c88cf761ea11187b6b7fb48b2e0dd85ddf8a49a
export APP_VERSION="$ENGINE" APP_BUILD_NUMBER=1 APP_VARIANT=production EXPO_NO_TELEMETRY=1
export CMAKE_BUILD_PARALLEL_LEVEL=2
fail(){ echo "Stopp – $*" >&2; exit 1; }
[[ "$(uname -s)" == Darwin && "$(uname -m)" == x86_64 ]] || fail 'Dieses Skript ist für Intel-Macs.'
best=0
for app in /Applications/Xcode*.app "$HOME"/Applications/Xcode*.app; do
  dev="$app/Contents/Developer"
  [[ -x "$dev/usr/bin/xcodebuild" ]] || continue
  ver=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist" 2>/dev/null || true)
  case "$ver" in 26|26.*) ;; *) continue ;; esac
  score=$(echo "$ver"|awk -F. '{print $1*10000+$2*100+$3}')
  if (( score > best )); then best=$score; export DEVELOPER_DIR="$dev"; fi
done
if (( best == 0 )); then
  echo 'Xcode 26.3 Universal laden, XIP entpacken und Xcode.app nach Programme verschieben.'
  echo 'Xcode einmal öffnen, Lizenz selbst prüfen, Einrichtung mit iOS abschließen. Danach dieses Skript erneut starten.'
  open 'https://developer.apple.com/download/all/?q=Xcode%2026.3' || true
  exit 2
fi
echo "Verwende $DEVELOPER_DIR"
/usr/bin/xcodebuild -version || fail 'Xcode öffnen und Ersteinrichtung abschließen.'
/usr/bin/xcodebuild -checkFirstLaunchStatus || fail 'Xcode öffnen und Ersteinrichtung abschließen.'
xcrun --sdk iphoneos --show-sdk-version || fail 'In Xcode die iOS-Plattform installieren.'
if [[ "${1:-}" == '--check' ]]; then echo 'Xcode und iOS-SDK gefunden.'; exit 0; fi
[[ "$HOME" != *" "* ]] || fail 'Das Build-Verzeichnis darf keine Leerzeichen haben.'
root="$HOME/OrcaLC-2.5.5-Intel-v2"
mkdir -p "$root"
cd "$root"
mkdir .running 2>/dev/null || fail "Build läuft oder wurde hart beendet. Prüfe $root/.running."
trap 'rmdir "$root/.running" 2>/dev/null || true' EXIT
log="$root/Build-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$log") 2>&1
trap 'echo "Fehler in Zeile $LINENO. Protokoll unter $log" >&2' ERR
echo "Protokoll unter $log"
/usr/bin/caffeinate -i -w $$ >/dev/null 2>&1 &
export PATH="$root/tools/bin:/opt/local/bin:/opt/local/sbin:$PATH"
mkdir -p "$root/tools/bin"
if [[ ! -x /opt/local/bin/port ]]; then
  [[ "$(sw_vers -productVersion)" == 15.* ]] || fail 'Das Installationspaket ist für macOS 15 vorgesehen.'
  echo 'MacPorts für macOS 15 installieren. Die Installation benötigt dein lokales Mac-Passwort.'
  read -r -p 'MacPorts installieren? [j/N] ' ans
  case "$ans" in j|J|ja|Ja) ;; *) exit 1 ;; esac
  pkg=MacPorts-2.12.7-15-Sequoia.pkg
  curl -fL --retry 4 "https://github.com/macports/macports-base/releases/download/v2.12.7/$pkg" -o "$pkg"
  echo "87b2e87ed7adc4aca947b42eb7ff991614cc0edfccb486237f2bbc75f28aae63  $pkg" | shasum -a 256 -c -
  /usr/sbin/pkgutil --check-signature "$pkg"
  sudo /usr/sbin/installer -pkg "$root/$pkg" -target /
fi
ports=(cmake ninja automake libtool texinfo pkgconfig ruby33)
if [[ ! -f .ports-ready || ! -x /opt/local/bin/ruby3.3 || ! -x /opt/local/bin/ninja || ! -x /opt/local/bin/cmake ]]; then
  echo "MacPorts-Pakete: ${ports[*]}"
  read -r -p 'Fehlende Pakete installieren? [j/N] ' ans
  case "$ans" in j|J|ja|Ja) ;; *) exit 1 ;; esac
  sudo /opt/local/bin/port -N selfupdate
  sudo /opt/local/bin/port -N install "${ports[@]}"
  touch .ports-ready
fi
ruby=/opt/local/bin/ruby3.3
[[ -x "$ruby" ]] || fail 'Ruby 3.3 fehlt in MacPorts.'
ln -sf "$ruby" "$root/tools/bin/ruby"
export GEM_HOME="$root/tools/gems"
export GEM_PATH="$GEM_HOME:$("$ruby" -rrubygems -e 'puts Gem.default_dir')"
export PATH="$GEM_HOME/bin:$PATH"
if [[ ! -x "$GEM_HOME/bin/pod" ]]; then
  "$ruby" -rrubygems/gem_runner -e 'Gem::GemRunner.new.run(ARGV)' -- install cocoapods -v 1.16.2 --no-document --install-dir "$GEM_HOME" --bindir "$GEM_HOME/bin"
fi
pod --version
for cmd in cmake ninja pod python3 git; do command -v "$cmd" || fail "$cmd fehlt"; done
if [[ ! -x tools/bin/node ]]; then
  curl --retry 4 -fsSL https://nodejs.org/dist/v22.24.0/node-v22.24.0-darwin-x64.tar.gz -o node.tar.gz
  echo 'c31d8e8e0312aa534472f9bbc08745cc00df11ec32038a29a52c34a486478741  node.tar.gz'|shasum -a 256 -c -
  mkdir -p tools
  tar xzf node.tar.gz --strip-components=1 -C tools
fi
if [[ ! -x tools/bin/pnpm ]]; then npm install -g --prefix "$root/tools" pnpm@12.4.0; fi
node -v
pnpm -v
snapshot(){
  [[ ! -d "$1" ]] || return 0
  tmp=$(mktemp -d "$root/download.XXXXXX")
  curl -fL --retry 4 "https://codeload.github.com/$2/orcaslicer/tar.gz/$3" -o "$tmp.tar.gz"
  tar -xzf "$tmp.tar.gz" --strip-components=1 -C "$tmp"
  mv "$tmp" "$1"
  rm "$tmp.tar.gz"
}
if [[ ! -f .prepared ]]; then
  snapshot mob angelo-hub 27e37d759cad2987abee6a76a63b47e1e26c177b
  snapshot base OrcaSlicer 3880f2c58ec392ed2bd5938ab31c9c7c496c0eb2
  if [[ -d new ]]; then mv new "partial-$(date +%s)"; fi
  snapshot new OrcaSlicer "$REV"
  python3 - <<'PY'
# SPDX-License-Identifier: AGPL-3.0-or-later
# Run in a disposable directory with base, mob and new extracted from the pinned snapshots.
from pathlib import Path as P
import shutil,json,os,subprocess,re
root=P('new')
engine=os.getenv('ENGINE','2.5.5')
commit=os.getenv('REV','3c88cf761ea11187b6b7fb48b2e0dd85ddf8a49a')
assert re.fullmatch(r'\d+\.\d+\.\d+',engine) and re.fullmatch('[a-f0-9]{40}',commit)
assert f'SoftFever_VERSION "{engine}"' in (root/'version.inc').read_text()
assert P('mob/src/mobile/upstream-commit.txt').read_text().strip()=='3880f2c58ec392ed2bd5938ab31c9c7c496c0eb2'
def edit(p,old,new):
 s=p.read_text()
 if old not in s:raise RuntimeError(f'{p} missing {old[:45]}')
 p.write_text(s.replace(old,new,1))
for a in P('mob').rglob('*'):
 if not a.is_file():continue
 p=a.relative_to('mob')
 if p.parts[0] in ['.github','tests','docs','resources','.git'] or str(p).startswith('src/slic3r/plugin/'):continue
 b,c=P('base')/p,root/p
 if b.exists() and b.read_bytes()==a.read_bytes():continue
 if str(p)=='deps/PNG/PNG.cmake':
  edit(c,'-DPNG_PREFIX=prusaslicer_','-DPNG_ARM_NEON=off')
  continue
 if not b.exists() or (c.exists() and c.read_bytes()==b.read_bytes()):
  c.parent.mkdir(parents=True,exist_ok=True)
  shutil.copy2(a,c)
 elif c.exists():
  args=['git','merge-file','-p']
  if str(p) in ('CMakeLists.txt','deps/CMakeLists.txt','deps/OpenCV/OpenCV.cmake','src/libslic3r/CMakeLists.txt'):args+=['--ours']
  c.write_bytes(subprocess.check_output([*args,a,b,c]))
 else: raise RuntimeError(f'Upstream removed {p}')
(root/'src/mobile/upstream-commit.txt').write_text(commit+'\n')
app=root/'mobile/apps/orca'
edit(app/'app.config.ts','io.github.angelohub.orcaslicer','io.github.orcamobilelc.slicer')
edit(app/'app.config.ts',"'Orca Mobile',","'Orca LC',")
edit(app/'app.config.ts',": 'orcaslicer',",": 'orcalc',")
lib=app/'lib'
p=lib/'profiles.ts'
edit(p,"ref: 'main'",f"ref: '{commit}'")
edit(p,"'OrcaSlicer', 'resources'","'OrcaSlicer', 'resources-"+engine+"'")
edit(p,'export function ensureDirectories(): void {',"""
function bundled(v: string): boolean {
  return v === 'Creality' || v === 'OrcaFilamentLibrary'
}
function seedProfiles(): void {
  const dst = profilesDirectory()
  const src = new Directory(Paths.bundle, 'LCProfiles')
  for (const id of ['OrcaFilamentLibrary','Creality']) {
    const index = new File(dst, id + '.json')
    const dir = new Directory(dst, id)
    if (index.exists && dir.exists) continue
    // Dedicated, versioned factory resources. Never touch the user's data directory.
    if (index.exists) index.delete()
    if (dir.exists) dir.delete()
    new Directory(src, id).copy(dir)
    new File(src, id + '.json').copy(index)
  }
}
export function ensureDirectories(): void {""")
edit(p,'\n}\n\n/** Vendor ids that have','\n  seedProfiles()\n}\n\n/** Vendor ids that have')
edit(p,'return list.length === 1', 'if (bundled(vendor)) return list.some(m => m.name === model)\n    return list.length === 1')
edit(p,'const vendors = await availableVendors(source)',"""const catalog = new File(Paths.bundle, 'LCProfiles', 'catalog.json')
  if (catalog.exists) return JSON.parse(catalog.textSync()) as AvailablePrinter[]
  const vendors = await availableVendors(source)""")
edit(p,'if (vendor !== ORCA_FILAMENT_LIBRARY)', 'if (bundled(vendor)) return\n  if (vendor !== ORCA_FILAMENT_LIBRARY)')
edit(p,'export function removeVendor(vendor: string): void {','export function removeVendor(vendor: string): void {\n  if (bundled(vendor)) return')
p=lib/'cloud/sync.ts'
edit(p,'report.pulled = pull.upserts.length',"""report.pulled = Math.max(0, pull.upserts.length - applied.unresolved.length)
    if (report.unresolved.length) report.errors.push('Missing parent profiles: ' + report.unresolved.join(', '))
    if (report.errors.length) return report""")
edit(p,"if (ctx === null || userId === '') return null","""await Promise.resolve() // let inflight be assigned before the early return
    if (ctx === null || userId === '') {
      store.setStatus('error', ctx === null ? 'Slicer not ready' : 'Sign in again')
      return null
    }""")
edit(p,'installed = true\n          break','installed = true')
edit(p,'for (const u of installable) {',"""const attempted = new Set<string>()
      for (const u of installable) {
        if (u.vendorHint && attempted.has(u.vendorHint)) continue
        if (u.vendorHint) attempted.add(u.vendorHint)""")
# Force MMKV into this guest's Documents folder, independently of app groups.
p=lib/'storage.ts'
edit(p,'import { createMMKV }',"""import { Directory, Paths } from 'expo-file-system'
import { createMMKV }""")
edit(p,"export const storage = createMMKV({ id: 'orcaslicer' })","""const prefs = new Directory(Paths.document, 'OrcaSlicer', 'preferences')
if (!prefs.exists) prefs.create({intermediates:true})
export const storage = createMMKV({ id: 'orcaslicer', path: decodeURIComponent(prefs.uri.replace(/^file:\\/\\//, '')) })""")
res=root/'resources/profiles'
out=root/'LCProfiles'
out.mkdir()
catalog=[]
for path in sorted(res.glob('*.json')):
 manifest=json.loads(path.read_text(encoding='utf-8-sig'))
 for m in manifest.get('machine_model_list',[]):
  catalog.append(dict(vendor=path.stem,vendorName=manifest.get('name',path.stem),model=m['name']))
for vendor in ['Creality','OrcaFilamentLibrary']:
 shutil.copytree(res/vendor,out/vendor)
 shutil.copy2(res/(vendor+'.json'),out)
 manifest=json.loads((out/(vendor+'.json')).read_text())
 for items in manifest.values():
  if isinstance(items,list):
   for item in items:
    if isinstance(item,dict) and 'sub_path' in item:assert (out/vendor/item['sub_path']).is_file(),item
assert all(any(r['model']=='Creality Ender-3 S1 '+suffix for r in catalog) for suffix in ('Plus','Pro'))
(out/'catalog.json').write_text(json.dumps(sorted(catalog,key=lambda r:r['model'])))
print('Offline catalog',len(catalog),'models. Core',engine,commit)
p=lib/'cloud/sync.ts'
edit(p,"""    } finally {
      inflight = null
    }
  })()""","""    }
  })().finally(() => { inflight = null })""")
klipper={'machine_start_gcode': 'G90\nM83\nM140 S[bed_temperature_initial_layer_single]\nM104 S150\nM190 S[bed_temperature_initial_layer_single]\nG28\nG1 Z5 F300\nG1 X5 Y15 F3000\nM109 S[nozzle_temperature_initial_layer]\nG92 E0\nG1 Z0.28 F240\nG1 Y135 E9 F1200\nG1 X5.5 F3000\nG1 Y15 E9 F1200\nG92 E0\nG1 Z2 F300', 'machine_end_gcode': 'M400\nM83\nG1 E-0.8 F1800\nM104 S0\nM140 S0\nM107\n{if max_layer_z < printable_height - 5}\nG91\nG1 Z4 F300\nG90\nG1 X10 Y210 F3600\n{endif}\nM400\nM84', 'gcode_flavor': 'klipper', 'use_relative_e_distances': '1', 'machine_pause_gcode': 'PAUSE', 'emit_machine_limits_to_gcode': '0', 'retraction_length': ['0.8'], 'retraction_speed': ['30'], 'deretraction_speed': ['30'], 'max_layer_height': ['0.32'], 'machine_max_acceleration_e': ['5000', '5000'], 'machine_max_acceleration_extruding': ['5000', '5000'], 'machine_max_acceleration_retracting': ['1000', '1000'], 'machine_max_acceleration_x': ['5000', '5000'], 'machine_max_acceleration_y': ['5000', '5000'], 'machine_max_acceleration_z': ['100', '100'], 'machine_max_speed_e': ['60', '60'], 'machine_max_speed_x': ['300', '300'], 'machine_max_speed_y': ['300', '300'], 'machine_max_speed_z': ['10', '10'], 'machine_max_acceleration_travel': ['5000', '5000']}
index=out/'Creality.json'
manifest=json.loads(index.read_text())
# Keep the original presets for cloud inheritance. Add a separate Klipper variant.
target='Creality Ender-3 S1 Pro 0.4 nozzle'
entry=next(i for i in manifest['machine_list'] if i['name']==target)
profile=json.loads((out/'Creality'/entry['sub_path']).read_text())
profile.update(klipper)
profile.update(name='Creality Ender-3 S1 Pro Klipper LC 0.4 nozzle', setting_id='LcS1ProKlipper04')
path='machine/'+profile['name']+'.json'
(out/'Creality'/path).write_text(json.dumps(profile,indent=2))
manifest['machine_list'].append(dict(name=profile['name'],sub_path=path))
index.write_text(json.dumps(manifest,indent=2))
edit(app/'app.config.ts',"scheme: beta ? 'orcaslicer-beta' : 'orcaslicer'","scheme: beta ? 'orcaslicer-beta' : 'orcalc'")
PY
  touch .prepared
fi
node --input-type=module <<'JS'
import fs from 'node:fs'
import {stripTypeScriptTypes} from 'node:module'
import assert from 'node:assert/strict'
const dir='new/mobile/apps/orca/lib/'
const src=fs.readFileSync(dir+'cloud/sync.ts','utf8').replace(/^import .*$/gm,'').replace(/^export /gm,'')
let status='', online=false, pulls=0, missing=false, id=''
const store={setStatus:s=>status=s,markSynced:()=>status='done'}
const api={pull:async()=>{pulls++;return {upserts:[{}]}}}
const session={cloudPendingDeletes:()=>[],cloudDirtyPresets:()=>[],cloudApplyPull:async()=>({error:'',unresolved:missing?[{name:'Ender',vendorHint:'',inherits:''}]:[]})}
const [register,sync]=new Function('Network','useCloudStore','storedCloudUserId','cloudApi',stripTypeScriptTypes(src)+'\nreturn [registerSyncContext,syncNow]')({getNetworkStateAsync:async()=>({isInternetReachable:online})},{getState:()=>store},()=>id,api)
await sync();assert.equal(status,'error')
id='test';register({session})
await sync();assert.equal(status,'offline')
online=true;missing=true
await sync();assert.equal(status,'error')
missing=false;await Promise.all([sync(),sync()]);assert.equal(status,'done')
assert.equal(pulls,2)
console.log('PASS auth, offline retry, missing parent, reconnect, deduplication')
const fsSrc=stripTypeScriptTypes(fs.readFileSync(dir+'profiles.ts','utf8').replace(/^import .*$/gm,'').replace(/^export /gm,''))
const temp=fs.mkdtempSync('/tmp/orcatest-')
const path=(...a)=>a.map(v=>v.path||v).join('/')
class Directory{
 constructor(...args){this.path=path(...args)}
 get exists(){return fs.existsSync(this.path)}
 create(){fs.mkdirSync(this.path,{recursive:true})}
 copy(to){fs.cpSync(this.path,to.path,{recursive:true})}
 delete(){fs.rmSync(this.path,{recursive:true})}
 list(){return fs.readdirSync(this.path).map(v=>new File(this,v))}
}
class File extends Directory{
 textSync(){return fs.readFileSync(this.path,'utf8')}
 get name(){return this.path.split('/').pop()}
}
const p=new Function('Directory','File','Paths','fetch',fsSrc+'\nreturn {ensureDirectories,hasPrinterModelFiles,availablePrinters,dataDirectory,installVendor,profilesDirectory}')(
 Directory,File,{bundle:'new',document:temp},()=>{throw Error('offline')})
p.ensureDirectories()
let models=await p.availablePrinters()
assert.ok(models.length>=400)
for(const model of ['Creality Ender-3 S1 Pro','Creality Ender-3 S1 Plus'])assert.ok(p.hasPrinterModelFiles('Creality',model))
let data=path(p.dataDirectory(),'printers.json')
fs.writeFileSync(data,'KEEP')
fs.unlinkSync(path(p.profilesDirectory(),'Creality.json'))
p.ensureDirectories()
await p.installVendor('Creality')
assert.equal(fs.readFileSync(data,'utf8'),'KEEP')
assert.ok(p.hasPrinterModelFiles('Creality','Creality Ender-3 S1 Pro'))
fs.rmSync(temp,{recursive:true})
console.log('PASS offline models, Creality install, repair, persistent printers file')
JS

cd "$root/new"
(
set -euo pipefail
recipe=deps/Draco/Draco.cmake
url=$(sed -nE 's/^ *URL +(https:[^ ]+).*/\1/p' "$recipe")
sha=$(sed -nE 's/^ *URL_HASH +SHA256=([0-9a-fA-F]+).*/\1/p' "$recipe")
dest="deps/DL_CACHE/Draco/$(basename "$url")"
if [ -f "$dest" ] && echo "$sha  $dest" | shasum -a 256 -c --status; then
  echo "$dest already cached"
  exit 0
fi
mkdir -p "$(dirname "$dest")"
for attempt in 1 2 3 4 5; do
  if curl -fsSL --http2 --retry 3 --retry-all-errors -o "$dest" "$url" &&
    echo "$sha  $dest" | shasum -a 256 -c; then
    exit 0
  fi
  echo "Attempt $attempt failed; got $(wc -c < "$dest" 2>/dev/null || echo 0) bytes"
  sleep $((attempt * 15))
done
rm -f "$dest"
echo "::error::Could not download $url intact" >&2
exit 1

)
if [[ ! -f "$root/.core" ]]; then
set -euo pipefail
./scripts/build_ios_core.sh -d -r -a device
./scripts/build_ios_core.sh -s -a device -x
dest=mobile/packages/orca-core/ios/OrcaCore.xcframework
if [[ -e "$dest" ]]; then mv "$dest" "$root/old-core-$(date +%s)"; fi
cp -R build/ios-xcframework/OrcaCore.xcframework "$dest"
test -s "$dest/ios-arm64/libOrcaCore.a"
test "$(cat src/mobile/upstream-commit.txt)" = "$REV"

touch "$root/.core"
fi
cd "$root/new/mobile"
if [[ ! -f "$root/.pods" ]]; then
set -euo pipefail
pnpm install --frozen-lockfile
pnpm i18n
cd apps/orca
pnpm exec expo prebuild -p ios --clean --no-install
(cd ios && pod install --repo-update)

touch "$root/.pods"
fi
cd "$root/new/mobile/apps/orca"
set -euo pipefail
xcodebuild -jobs 2 -workspace ios/OrcaSlicer.xcworkspace -scheme OrcaSlicer -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
set -euo pipefail
app=build/dd/Build/Products/Release-iphoneos/OrcaSlicer.app
test -d "$app"
rm -rf "$app/LCProfiles" build/Payload
cp -R ../../../LCProfiles "$app/LCProfiles"
test -s "$app/LCProfiles/Creality.json"
echo "$ENGINE $REV" > "$app/Engine.txt"
# No widget extensions in the guest app.
rm -rf "$app/PlugIns"
if [ -d "$app/Frameworks" ]; then
  find "$app/Frameworks" -maxdepth 1 \( -name '*.framework' -o -name '*.dylib' \) -exec codesign --force --sign - {} \;
fi
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
mkdir -p build/Payload
cp -R "$app" build/Payload/
cd build
ipa="Orca-LC-$ENGINE.ipa"
rm -f "$ipa"
zip -qry "$ipa" Payload
unzip -tq "$ipa"
shasum -a 256 "$ipa" > SHA256SUMS

out="$HOME/Downloads/Orca-LC-$ENGINE.ipa"
if [[ -e "$out" ]]; then out="$HOME/Downloads/Orca-LC-$ENGINE-$(date +%s).ipa"; fi
cp "$ipa" "$out"
echo "IPA erstellt in $out"
shasum -a 256 "$out"
open -R "$out"

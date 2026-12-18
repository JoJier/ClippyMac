"""Prepare the animation data locally. Never execute the upstream JavaScript."""
import argparse, base64, hashlib, io, json, os, re, subprocess, tarfile, tempfile, urllib.request
from pathlib import Path

URL = 'https://registry.npmjs.org/clippyjs/-/clippyjs-0.1.0.tgz'
DIGEST = 'XnchzSR8H8X43TvwnAktK5xDewKGSyfGu8DagBZCbOUdx0dWAFrFdxdCWlaJkyfx4M3Amvvu13jbHQ/IYQOD+w=='
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--archive', type=Path, help='Existing clippyjs-0.1.0.tgz')
parser.add_argument('--output', type=Path, default=Path(__file__).resolve().parents[1]/'Resources')
args = parser.parse_args()
if args.archive:
    blob = args.archive.read_bytes()
else:
    with urllib.request.urlopen(URL, timeout=120) as response:
        blob = response.read(20*1024*1024)
if base64.b64encode(hashlib.sha512(blob).digest()).decode() != DIGEST:
    raise SystemExit('Invalid clippyjs archive (SHA-512)')
with tarfile.open(fileobj=io.BytesIO(blob),mode='r:gz') as package:
    def read(name):
        entry = package.getmember('package/dist/agents/clippy/'+name+'.mjs')
        if not entry.isfile():
            raise ValueError('Invalid data file')
        return package.extractfile(entry).read().decode()
    raw = read('agent').split(' = ',1)[1].rsplit(';',2)[0]
    actions = json.loads(re.sub(r'(?<=\s)([A-Za-z_0-9]+):',r'"\1":',raw))
    frames = base64.b64decode(read('map').split('base64,')[1].split('"')[0],validate=True)
    sounds = dict(re.findall(r'(\d+): "data:audio/mpeg;base64,([^"]+)',read('sounds-mp3')))
if len(actions['animations'])!=43 or set(sounds)!={str(i) for i in range(1,16)}:
    raise SystemExit('Unexpected animation or sound count')
args.output.mkdir(parents=True,exist_ok=True)
with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp)/'input.mp3'
    for key,data in sounds.items():
        source.write_bytes(base64.b64decode(data,validate=True))
        subprocess.run([os.environ.get('FFMPEG','ffmpeg'),'-nostdin','-y','-v','error','-i',str(source),
                        '-ac','1','-ar','44100','-c:a','pcm_s16le',str(args.output/(key+'.wav'))],check=True)
(args.output/'actions.json').write_text(json.dumps(actions,separators=(',',':')),encoding='utf-8')
(args.output/'frames.png').write_bytes(frames)
print('Prepared 43 animations and 15 sound effects in',args.output)

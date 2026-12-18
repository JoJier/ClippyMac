"""Build an arm64 CPU inference helper from a pinned llama.cpp checkout."""
import concurrent.futures, hashlib, os, subprocess, sys, tarfile, tempfile, urllib.request
from pathlib import Path

root = Path(__file__).resolve().parents[1]
rev = '79efbb1339648f11c6135af95703a6eeb2ed06cf'
src = Path(os.environ.get('LLAMA_SRC',root/'build'/'llama.cpp')).resolve()
obj = root/'build'/('arm64-'+rev[:10])
obj.mkdir(exist_ok=True,parents=True)
if not src.is_dir():
    # The upstream npm source package ships an exact git snapshot of b7698.
    # Read only the data bundle. No npm installation or package scripts.
    url='https://registry.npmjs.org/node-llama-cpp/-/node-llama-cpp-3.15.0.tgz'
    with tempfile.TemporaryDirectory() as tmp:
        bundle=Path(tmp)/'llama.bundle'
        if os.environ.get('LLAMA_BUNDLE'):
            bundle=Path(os.environ['LLAMA_BUNDLE']).resolve()
        else:
            print('Downloading llama.cpp source snapshot b7698...', flush=True)
            with urllib.request.urlopen(url,timeout=120) as stream, tarfile.open(fileobj=stream,mode='r|gz') as package:
                for item in package:
                    if item.name=='package/llama/gitRelease.bundle' and item.isfile():
                        bundle.write_bytes(package.extractfile(item).read(40*1024*1024))
                        break
        if not bundle.is_file() or hashlib.sha256(bundle.read_bytes()).hexdigest() != '0ebab4aa47eaf52b11b090be18c17e46db6d150792578fa712bfe7e6a369e4ab':
            sys.exit('Invalid llama.cpp git bundle')
        subprocess.run(['git','clone','--no-checkout',str(bundle),str(src)],check=True)
        subprocess.run(['git','-C',str(src),'checkout','--detach',rev],check=True)
if subprocess.check_output(['git','-C',str(src),'rev-parse','HEAD'],text=True).strip() != rev:
    sys.exit("Expected llama.cpp "+rev)
os.chdir(src)
cpu=Path('ggml/src/ggml-cpu')
files=[]
for folder in (Path('src'),Path('src/models'),Path('ggml/src'),cpu,cpu/'amx',cpu/'arch/arm'):
    for suffix in ('*.c','*.cpp'):
        files.extend(p for p in sorted(folder.glob(suffix)) if p.name!='cpu-feats.cpp')
files.append(root/'Native/infer.cpp')
flags=['-arch','arm64','-mmacosx-version-min=14.0','-mcpu=apple-m1','-O3','-DNDEBUG','-DGGML_USE_CPU',
       '-DGGML_USE_ACCELERATE','-DACCELERATE_NEW_LAPACK','-DGGML_VERSION="0.9.5"', '-DGGML_COMMIT="'+rev[:10]+'"',
       '-Iinclude','-Isrc','-Iggml/include','-Iggml/src','-Iggml/src/ggml-cpu','-Wno-deprecated-declarations']
def compile_file(p):
    out=obj/(hashlib.sha256((str(p)+repr(flags)).encode()).hexdigest()[:12]+'.o')
    if not out.exists() or out.stat().st_mtime < p.stat().st_mtime:
        command=['xcrun','clang','-std=gnu11'] if p.suffix=='.c' else ['xcrun','clang++','-std=c++17']
        subprocess.run(command+flags+['-c',str(p),'-o',str(out)],check=True)
    return str(out)
with concurrent.futures.ThreadPoolExecutor(max_workers=5) as ex:
    objects=list(ex.map(compile_file,files))
exe=root/'build'/'ClippyLLM'
subprocess.run(['xcrun','clang++','-arch','arm64','-mmacosx-version-min=14.0','-Wl,-dead_strip','-framework','Accelerate',*objects,'-o',str(exe)],check=True)
subprocess.run(['strip','-x',str(exe)],check=True)
subprocess.run(['codesign','-s','-','-f',str(exe)],check=True)
(root/'build'/'llama-LICENSE.txt').write_bytes((src/'LICENSE').read_bytes())
print(exe)

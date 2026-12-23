"""Check the finished app: its names, its helpers, and that it links no WebKit or Apple Intelligence framework."""
import mmap
import pathlib
import plistlib
import subprocess
import sys
import tempfile

app = pathlib.Path(sys.argv[1]).resolve() / 'Contents'
# The prebuilt engine is Pesto Browser with Pesto Host helpers and Pst… names. One built from source has the names in engine/chromium.
patched = (app / 'Frameworks/Pesto Browser.framework').is_dir()
name, helper_name = ('Pesto Browser', 'Pesto Host') if patched else ('Pesto Framework', 'Pesto Helper')
fw = app / f'Frameworks/{name}.framework'
bundle = 'local.armaan.pestobrowser'
framework = fw / name
def info(path):
    return plistlib.loads(path.read_bytes())

def check_binary(path):
    # Also read UTF-16 strings, as used for native Chromium UI labels.
    markers = ['WebKitBrowser', 'WebKitStores', 'WKWebViewConfiguration', 'webKitProtectedMedia']
    with path.open('rb') as f, mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) as data:
        for marker in markers:
            for encoding in ('utf-8','utf-16le'):
                assert data.find(marker.encode(encoding)) < 0, (path, marker)
        if path == framework:
            for symbol in ((b'Pesto Login Keys', b'PstBrowser', b'pst.sidebar') if patched else
                           (b'_PestoEngineMain', b'Pesto Safe Storage', b'PestoBrowser', b'pesto.sidebar')):
                assert data.find(symbol) >= 0, symbol
    # otool takes "Pesto Host (GPU)" for a member of an archive, so it reads the file through a link.
    with tempfile.TemporaryDirectory() as folder:
        link = pathlib.Path(folder) / 'binary'
        link.symlink_to(path)
        links = subprocess.check_output(['otool', '-L', str(link)], text=True)
    for dep in ('WebKit.framework/', 'WebKitLegacy.framework/', 'FoundationModels.framework/', 'Translation.framework/'):
        assert dep not in links, (path,dep)
    if path == app/'MacOS/Pesto' or path == framework:
        assert f'{name}.framework/Versions/' in links, path

assert info(app/'Info.plist')['CFBundleIdentifier'] == bundle
assert info(fw/'Resources/Info.plist')['CFBundleIdentifier'].startswith(bundle + '.')
for binary in [app/'MacOS/Pesto',app/'MacOS/PestoPluginHost',framework]:
    check_binary(binary)
helpers = list((fw/'Versions/Current/Helpers').glob('*.app'))
assert any('Renderer' in p.name for p in helpers)
assert any('GPU' in p.name for p in helpers)
for helper in helpers:
    metadata = info(helper/'Contents/Info.plist')
    assert helper.stem.startswith(helper_name) and metadata['CFBundleExecutable'] == helper.stem
    assert patched or metadata['CFBundleDisplayName'] == metadata['CFBundleName'] == helper.stem
    assert metadata['CFBundleIdentifier'].startswith(bundle+'.')
    check_binary(helper/'Contents/MacOS'/helper.stem)
print(f'Checked Pesto, framework, {len(helpers)} helper apps and desktop resources.')

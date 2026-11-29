"""Give the Flutter loader and app release-specific URLs without clearing shop data."""
import hashlib
from pathlib import Path

root = Path(__file__).resolve().parent.parent
web = root / 'build' / 'web'
release = hashlib.sha256((web / 'main.dart.js').read_bytes()).hexdigest()[:16]
bootstrap = web / 'flutter_bootstrap.js'
bootstrap.write_text(bootstrap.read_text(encoding='utf-8').replace('__KIRANA_RELEASE__', release), encoding='utf-8')
loader_version = hashlib.sha256(bootstrap.read_bytes()).hexdigest()[:16]
index = web / 'index.html'
index.write_text(index.read_text(encoding='utf-8').replace(
    'src="flutter_bootstrap.js"', f'src="flutter_bootstrap.js?v={loader_version}"'), encoding='utf-8')
print(f'Prepared browser release {release}')

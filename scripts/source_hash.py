"""Record the source digest used for the committed browser release."""
import hashlib
from pathlib import Path
root = Path(__file__).resolve().parent.parent
paths = [*root.glob('lib/**/*.dart'), *root.glob('web/**/*'), *root.glob('assets/**/*'), root/'pubspec.yaml', root/'pubspec.lock']
h = hashlib.sha256()
for p in sorted(p for p in paths if p.is_file()):
    h.update(str(p.relative_to(root)).encode()); h.update(p.read_bytes())
print(h.hexdigest())

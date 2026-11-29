"""Record the source digest used for the committed browser release."""
import hashlib
from pathlib import Path
root = Path(__file__).resolve().parent.parent
paths = [*root.glob('lib/**/*.dart'), *root.glob('web/**/*'), *root.glob('assets/**/*'), root/'pubspec.yaml', root/'pubspec.lock']
h = hashlib.sha256()
for p in sorted(p for p in paths if p.is_file()):
    # Match Git's source content across Windows and Linux checkouts.
    content = p.read_bytes()
    if p.suffix in {'.dart', '.html', '.svg', '.json', '.yaml', '.lock', '.js', '.css'}:
        content = content.replace(b'\r\n', b'\n')
    h.update(p.relative_to(root).as_posix().encode()); h.update(content)
print(h.hexdigest())

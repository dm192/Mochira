import ctypes as c
import errno
import json
from pathlib import Path
import resource
import sys

resource.setrlimit(resource.RLIMIT_AS, (768 << 20, 768 << 20))
resource.setrlimit(resource.RLIMIT_CPU, (30, 30))
lib = c.CDLL("libseccomp.so.2")
lib.seccomp_init.restype = c.c_void_p
ctx = c.c_void_p(lib.seccomp_init(0x7FFF0000))
if not ctx:
    sys.exit("Isolation unavailable")
for name in (b"socket", b"connect", b"execve", b"execveat"):
    if lib.seccomp_rule_add(ctx, 0x50000 | errno.EPERM, lib.seccomp_syscall_resolve_name(name), 0):
        sys.exit("Invalid isolation rule")
if lib.seccomp_load(ctx):
    sys.exit("Cannot isolate")
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "motion"))
from pack import preview

try:
    result = preview(sys.argv[1], role_thumbnails=True)
    if sum(map(len, result["images"].values())) > 4 << 20:
        raise ValueError("Preview budget exceeded")
    print(json.dumps(result))
except Exception as exc:
    sys.exit(str(exc)[:500])

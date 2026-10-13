import glob
import json
import os
import subprocess
from collections import Counter
from datetime import datetime

home = os.path.expanduser("~/.codex")
files = glob.glob(home + "/sessions/**/*.jsonl*", recursive=True) + glob.glob(home + "/archived_sessions/**/*.jsonl*", recursive=True)


def ts(s):
    return datetime.fromisoformat(s.replace("Z", "+00:00")).timestamp()


def lines(path):
    if path.endswith(".zst"):
        p = subprocess.Popen(["zstd", "-dc", path], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        if p.stdout is not None:
            yield from (l.decode("utf-8", "replace") for l in p.stdout)
        p.kill()
    else:
        with open(path, encoding="utf-8", errors="replace") as f:
            yield from f


def is_child(meta):
    if isinstance(meta.get("forked_from_id"), str) or isinstance(meta.get("parent_thread_id"), str):
        return True
    source = meta.get("source")
    sub = source.get("subagent") if isinstance(source, dict) else None
    spawn = sub.get("thread_spawn") if isinstance(sub, dict) else None
    return bool(isinstance(spawn, dict) and spawn.get("parent_thread_id"))


buckets = Counter()
children = 0
detail = []
for path in files:
    start = None
    seen_meta = False
    per = Counter()
    try:
        for line in lines(path):
            try:
                o = json.loads(line)
            except ValueError:
                continue
            t = o.get("type")
            if t == "session_meta" and not seen_meta:
                seen_meta = True
                if not is_child(o.get("payload") or {}):
                    break
                start = ts(o["timestamp"])
                children += 1
                continue
            if start is None:
                continue
            if t == "event_msg" and (o.get("payload") or {}).get("type") == "token_count" and "timestamp" in o:
                d = ts(o["timestamp"]) - start
                if d > 10:
                    break
                key = ("<0" if d < 0 else "==0(<1ms)" if d < 0.001 else "1ms-100ms" if d < 0.1
                       else "100ms-1s" if d < 1 else "1s-2s" if d < 2 else "2s-10s")
                per[key] += 1
            elif "timestamp" in o:
                if ts(o["timestamp"]) - start > 10:
                    break
    except OSError:
        continue
    for k, v in per.items():
        buckets[k] += v
    if per.get("100ms-1s") or per.get("1s-2s"):
        detail.append((os.path.basename(path)[:60], dict(per)))
print("filhas:", children)
for k in ["<0", "==0(<1ms)", "1ms-100ms", "100ms-1s", "1s-2s", "2s-10s"]:
    print(f"{k:12} {buckets[k]}")
print("arquivos com eventos entre 100ms e 2s:", len(detail))
for d in detail[:15]:
    print(d)
